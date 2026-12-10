# Deep Dive — Realtime Communication and Synchronization

> **Goal:** Choose a communication mechanism from product requirements, then build a client that tolerates reconnects, duplicated or reordered events, backgrounding, and missed updates without treating a live connection as the source of truth.
>
> **Stability note:** WebSocket and HTTP semantics are protocol-level concepts; Flutter lifecycle, OS background delivery, and package APIs vary across platforms and versions. Validate transport behavior and delivery guarantees with the server contract and target devices. No mobile transport provides guaranteed continuous connectivity.

**Prerequisites:** [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md), [server-state and query caching](../state-management/05-server-state-and-query-caching.md), [persistence and offline-first](../../08-persistence-and-offline-first.md), and [mobile system design](../../15-scalability-and-system-design.md).

## 1. Start with requirements, not WebSocket

“Realtime” is a latency requirement, not a protocol. Clarify:

- How quickly must the user see a remote change: sub-second, a few seconds, or eventually?
- Is communication one-way from server to client, or bidirectional?
- Must the app work in background, after process death, or only while foregrounded?
- Is each event durable, ordered, replayable, or merely a transient hint?
- What is the expected connection count, event rate, payload size, and battery/network budget?
- How does authentication, authorization, account switching, and revocation work?
- Can the client recover missed updates from a cursor or snapshot endpoint?

The most important reliability question is usually not “can we keep a socket open?” but “how do we recover after we miss events?” A robust design combines a transport with authoritative HTTP snapshot/history APIs, stable event identity, and reconciliation.

## 2. Compare delivery mechanisms

| Mechanism | Direction / fit | Advantages | Costs and limitations |
|---|---|---|---|
| Periodic polling | Client asks server at an interval; simple status/feed refresh | Easy to reason about; works over ordinary HTTP; natural request cancellation/cache policies | Delay bounded by interval; repeated idle traffic; polling can synchronize into load spikes |
| Long polling | Client request held until data/timeout, then immediately reissued | Lower idle traffic and latency than frequent polling; HTTP-friendly in many deployments | Repeated request lifecycle; proxy/server timeout handling; reconnect logic still needed |
| Server-sent events (SSE) | Server-to-client event stream over HTTP | One-way stream, event IDs/reconnection concepts, simpler than bidirectional messaging | Client cannot send over same stream; browser/runtime/client support differs; proxy buffering/timeouts must be configured |
| WebSocket | Persistent bidirectional connection | Low-latency two-way events; suited to interactive collaboration/chat/control | Connection, heartbeat, backoff, ordering, auth renewal, scale-out, and background lifecycle become app/system concerns |
| Push notification | Platform/provider delivers a user-visible or silent signal | Can reach an app outside an active foreground connection, subject to OS policy | Best effort, delayed/dropped/coalesced; permission and platform limits; payload/privacy constraints; not a transaction log |

Select the least complex mechanism meeting measured requirements. A feed that may be stale for 30 seconds often needs refresh-on-resume or polling, not a continuously active socket. Typing/collaboration may benefit from a socket while foregrounded; durable messages still need server history and acknowledgments. Push is commonly a wake-up/navigation hint, followed by authenticated fetch of authoritative data.

## 3. Separate connection state from feature data

A live transport's state (`connecting`, `connected`, `reconnecting`, `closed`, `unauthorized`) is not the same as the feature's data state (`cached`, `fresh`, `stale`, `loading`, `failed`). Keep them separate. A connected socket does not prove the local collection is complete or current; a disconnected socket does not mean cached content must disappear.

A useful service boundary exposes domain-oriented operations and a typed stream of events rather than the raw socket to widgets:

```dart
sealed class RoomEvent {
  const RoomEvent({required this.eventId, required this.sequence});

  final String eventId;
  final int sequence;
}

final class MessageCreated extends RoomEvent {
  const MessageCreated({
    required super.eventId,
    required super.sequence,
    required this.messageId,
    required this.body,
  });

  final String messageId;
  final String body;
}

abstract interface class RoomRealtimeService {
  Stream<RoomEvent> watchRoom(String roomId);
  Future<void> sendMessage(String roomId, String clientMessageId, String body);
}
```

This is a domain-facing contract sketch. A production implementation also needs event parse/version errors, connection state, subscription ownership, cancellation, and recovery policy. Avoid exposing package-specific frames and channel objects through the feature layer.

## 4. Reconnect state machine and backoff

A connection should have explicit states and transitions. For example:

```text
idle -> connecting -> connected
                    |     |
                    |     +-> server close / network loss -> waiting to retry
                    +-> auth denied -> unauthenticated / refresh policy
waiting to retry -> connecting
any state -> disposed (no new work)
```

Reconnection strategy:

1. Distinguish intentional close, transient network loss, server shutdown, protocol error, and authentication rejection.
2. Retry transient failures with capped exponential backoff plus jitter; reset the backoff only after a meaningful stable connection period, not instantly on TCP open.
3. Respect server retry guidance where the protocol provides it; stop or require user/session action for permanent failures.
4. Add a connection-attempt timeout and bound retries by lifecycle/product policy.
5. On reconnect, authenticate again if required, resubscribe, send the last durable cursor, and reconcile gaps.
6. Avoid reconnect storms across many clients; jitter startup and retry times.
7. Cancel timers, subscriptions, and pending connection attempts when the owner is disposed or the session changes.

A connectivity plugin's “online” result is only a hint. The actual request/connection result is authoritative. Avoid waiting only for a connectivity event before retrying; networks can report connected while DNS, TLS, captive portal, or the backend is unavailable.

### Heartbeats and liveness

A connection can appear open while the peer or network path is unusable. Protocol ping/pong, server heartbeats, or application-level liveness messages can detect stale connections. Choose intervals with battery, mobile radio, server load, proxies, and platform behavior in mind. Heartbeats prove only that a path recently responded; they do not prove that all events were delivered or persisted.

## 5. Delivery, ordering, deduplication, and gaps

Assume a client can receive the same event more than once, miss an event during disconnection, or observe a retry/replay. Design idempotent event application.

### Stable identity and sequence

Prefer server-issued stable event IDs and a cursor/sequence scoped to the stream or aggregate. Do not infer global ordering from timestamps: device clocks drift, events can be generated concurrently, and timestamp resolution may be insufficient. Establish the server's ordering guarantee (per room, per entity, partition, or none) explicitly.

A common client algorithm:

1. Validate event schema and account/room scope.
2. Ignore an event ID already applied (bounded durable deduplication if replay spans process restarts).
3. Compare its sequence/cursor with the last applied value for that stream.
4. If it is the expected next event, apply transactionally and advance the cursor.
5. If it is older/duplicate, ignore or reconcile according to the contract.
6. If there is a gap, buffer only within a bounded limit and request replay/snapshot; do not silently advance past missing durable events.
7. Persist related data and cursor atomically when offline recovery requires it.

The exact rule depends on delivery semantics. If the backend only offers at-least-once delivery, idempotent application is essential. “Exactly once” end-to-end behavior generally requires deduplication and transactional coordination across client/server boundaries; a socket alone cannot guarantee it.

### Event application example

```dart
class EventCursor {
  int lastAppliedSequence = 0;
  final Set<String> _recentIds = <String>{};
  final List<String> _idOrder = <String>[];

  bool get hasRecentIds => _recentIds.isNotEmpty;

  bool alreadyApplied(String eventId) => _recentIds.contains(eventId);

  void recordApplied(String eventId, int sequence) {
    _recentIds.add(eventId);
    _idOrder.add(eventId);
    lastAppliedSequence = sequence;

    const maxRememberedIds = 512;
    if (_idOrder.length > maxRememberedIds) {
      _recentIds.remove(_idOrder.removeAt(0));
    }
  }
}
```

This bounded in-memory sketch only protects against recent duplicates during one process lifetime; it is not a durable dedupe store and does not detect sequence gaps by itself. In a real implementation, validate the expected sequence before updating data, and commit event effects plus cursor together when persistence guarantees matter. Use an efficient bounded queue if event volume makes front-removal from a list costly.

### Snapshot plus replay

A robust recovery endpoint often accepts a cursor: “give me changes after cursor C,” or returns a consistent snapshot plus its cursor. The server contract must define whether the snapshot and cursor represent one consistent point. The client then applies replayed changes idempotently before resuming live events.

If replay is unavailable, refetch an authoritative snapshot and replace/reconcile local state. Do not merge an arbitrary stale snapshot over newer local optimistic actions without a conflict policy.

## 6. Realtime mutations and optimistic UI

For a user action such as sending a chat message, separate client intent from server acknowledgment:

```text
create stable clientMessageId
  -> render pending message immediately
  -> submit command (HTTP or socket with defined ack)
  -> server validates, stores, assigns canonical ID/order
  -> acknowledge / echo event arrives
  -> reconcile pending item with canonical item
  -> on failure, preserve retryable draft or show failed state
```

Use a stable client-generated idempotency/client ID to correlate a retry and server echo. Do not append both the optimistic row and echoed server event as separate messages. Define behavior if an ack is lost but the server committed, or if the stream event arrives before the command response. Server acknowledgments, history fetch, and dedupe must converge on one canonical item.

For financial or irreversible commands, optimistic visuals must not imply confirmed success. Use explicit pending/confirmed/failed states and server-defined idempotency/reconciliation.

## 7. Presence and typing are ephemeral

Typing indicators, cursor position, and online presence are often ephemeral, high-churn events. They should not be treated like durable messages.

- Throttle/debounce updates and send only meaningful changes.
- Use a server-side or client-side expiry/lease; a missing “offline” event should not leave a user permanently online.
- Drop stale typing/presence updates and avoid persisting them as durable domain history unless product requirements say otherwise.
- Consider privacy, user controls, and whether presence should be exposed at all.
- Under load or reconnect, prioritize durable events over ephemeral updates.

A “user is online” status is an estimate based on recent signals and policy, not proof that the person is actively using the app.

## 8. Push notifications are hints, not synchronization

Push delivery can be delayed, duplicated, collapsed, or suppressed by OS policies, user settings, permissions, power management, or connectivity. Payloads can be visible on a lock screen and should not include sensitive content unless the privacy model explicitly permits it.

Treat a push as a signal to refresh or navigate after validating the target and current authorization. Fetch canonical data from an authenticated API. Deduplicate notifications where useful, handle notification taps after cold start and warm start, and do not depend on silent background pushes to perform guaranteed work. Durable commands and synchronization need server-side records and retry/reconciliation paths.

## 9. Lifecycle, account scope, and resource ownership

Mobile apps are backgrounded, suspended, killed, and recreated. Do not assume a socket remains alive or can execute while suspended. A common strategy is:

- keep a realtime connection only while the relevant foreground feature/session needs it;
- pause, close, or let OS/network conditions suspend work when backgrounded, according to product requirements;
- refresh canonical state or resume from cursor when foregrounded;
- use push for user-visible wake-up/navigation hints where appropriate;
- schedule durable work using platform-supported mechanisms, never promising exact execution time.

Connection ownership should match a session or feature scope. On logout/account switch, close old subscriptions, discard account-scoped cursors/cache as policy requires, and prevent late events from the previous account mutating current state. On route changes, shared subscriptions should not be closed just because one screen listener is disposed if other features still depend on them.

## 10. Backpressure and bounded memory

A stream can deliver faster than the UI or persistence layer can process. Decide which events may be coalesced, dropped, buffered, or must be durably processed.

- Durable business events: preserve/replay, use bounded queues, surface overflow, and resynchronize rather than silently dropping.
- Ephemeral values (typing, pointer telemetry): coalesce to latest or sample at a safe rate.
- UI state: batch related updates to avoid one expensive rebuild per wire frame.
- Large payloads: send references/metadata and fetch data separately when appropriate.

Never use an unbounded in-memory queue as an offline strategy. Define maximum buffering, overflow handling, persistence, and recovery. Dart `Stream` delivery is not automatically end-to-end backpressure to a remote WebSocket server; check the transport's buffering and flow-control support.

## 11. Testing realtime behavior

Use a fake transport that can control event timing and connection outcomes. Test state transitions and business invariants, not exact wall-clock delay.

Important scenarios:

- duplicate event ID and replay after reconnect;
- out-of-order sequence and detected gap;
- missed event followed by replay/snapshot reconciliation;
- event arrives before command acknowledgment;
- ack lost after server commit, then command retry;
- reconnect with auth expiry and account switch;
- intentional close does not reconnect;
- multiple consumers sharing one subscription;
- foreground/background transitions and disposed owners;
- push delivered twice, late, or after logout;
- high event rate and bounded queue overflow;
- malformed/unknown event type and schema version.

Use fake timers for reconnect/expiry logic. Contract tests should verify server ordering/cursor/replay guarantees. Device tests are still needed for OS background and push behavior; a fake Dart transport cannot prove platform delivery guarantees.

## 12. Interview questions with model answers

### Q1. When would you choose WebSocket instead of polling?

**Answer:** I start with latency, directionality, foreground/background needs, event durability, expected concurrency, and infrastructure support. Polling is often simpler and sufficient for data that can be a few seconds stale. WebSocket fits interactive bidirectional foreground features, but requires reconnect, auth, lifecycle, ordering, and recovery design. I compare operational cost, not just latency.

### Q2. Are WebSocket messages delivered exactly once?

**Answer:** Not as an end-to-end application guarantee. A disconnect can occur after the server commits but before the client receives an acknowledgment, and reconnect/replay can produce duplicates. I use stable IDs, idempotent application, cursors/sequence, acknowledgments, and reconciliation; exact semantics come from the server contract.

### Q3. How do you avoid gaps after reconnect?

**Answer:** I persist the last committed cursor, authenticate and resubscribe with it, then request replay. If replay is unavailable or a gap is detected, I fetch a consistent snapshot and reconcile. The cursor and applied durable events should commit atomically where possible.

### Q4. Should push notifications carry the full updated object?

**Answer:** Usually not for sensitive or authoritative state. Push is best-effort and can be stale or duplicated. I use it as a notification/navigation or refresh hint, validate the destination and authorization, then fetch canonical data. Payload content is minimized according to lock-screen privacy needs.

### Q5. How would you model typing indicators?

**Answer:** As expiring, low-priority ephemeral state, not durable chat history. I throttle updates, expire them when a lease lapses, drop stale values, and ensure missing offline events do not leave permanent status. I consider privacy and battery/load cost.

### Q6. What is the difference between delivery order and processing order?

**Answer:** A transport may preserve order within a connection, but reconnect, parallel processing, multiple partitions, or client async work can still reorder application effects. I use server-defined scoped sequence/cursors and serialize or transactionally validate application for the aggregate that requires ordering.

### Q7. How do you test reconnect logic?

**Answer:** I inject a fake transport and fake clock, then simulate close categories, retry timing, repeated failure, auth expiry, duplicate/gapped events, and cancellation. I assert state transitions and data convergence. Real devices are still needed for OS lifecycle and push delivery behavior.

## 13. Exercises

1. Choose a mechanism for a stock-price screen, chat, background order status, and collaborative cursor. State freshness, direction, lifecycle, delivery, and recovery requirements before selecting a protocol.
2. Design a chat event schema with stable IDs, per-room sequence, cursor replay, schema version, and unknown-event handling.
3. Implement a reducer that applies duplicated/out-of-order events idempotently and requests resync on a gap.
4. Simulate a lost acknowledgment after server commit. Prove a retried send converges to one message row.
5. Define reconnect/backoff rules for transient close, auth failure, server maintenance, and user-initiated disconnect.
6. Design presence/typing expiry and load-shedding behavior when the event rate spikes.

## Readiness checklist

- [ ] I choose transports from latency, directionality, lifecycle, durability, and operational requirements.
- [ ] I treat push and connectivity signals as hints, not authoritative data delivery.
- [ ] I can design reconnect, auth renewal, resubscription, cursor replay, and snapshot recovery.
- [ ] I assume duplicates and possible gaps and use IDs/sequences/idempotent reducers.
- [ ] I distinguish durable domain events from ephemeral presence/typing data.
- [ ] I define ownership, account isolation, backpressure, and buffer limits.
- [ ] I can test deterministic transport behavior and identify what still requires device/contract tests.

## References

- [WebSocket Protocol (RFC 6455)](https://www.rfc-editor.org/rfc/rfc6455)
- [Server-Sent Events (WHATWG HTML Standard)](https://html.spec.whatwg.org/multipage/server-sent-events.html)
- [Flutter networking cookbook](https://docs.flutter.dev/cookbook/networking)
- [Flutter app lifecycle](https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html)
- [Flutter background processes](https://docs.flutter.dev/packages-and-plugins/background-processes)
- [Firebase Cloud Messaging for Flutter](https://firebase.google.com/docs/cloud-messaging/flutter/client)

## Related material

- [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md)
- [Networking deep-dive series](README.md)
- [Server state and query caching](../state-management/05-server-state-and-query-caching.md)
- [Persistence and offline-first](../../08-persistence-and-offline-first.md)
- [Mobile system design](../../15-scalability-and-system-design.md)
- [Platform integration and accessibility](../../11-platform-integration-and-accessibility.md)
