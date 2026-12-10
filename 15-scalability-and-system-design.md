# 15 — Scalability and Mobile System Design

> **Goal:** Lead a structured design discussion for a Flutter/mobile feature, make constraints visible, and justify a design that remains reliable as users, data, and teams grow.

## 1. What interviewers are evaluating

A system-design interview usually evaluates how you handle ambiguity, not whether you guess the exact architecture the company uses. Strong candidates clarify goals, prioritize constraints, identify data ownership, draw a comprehensible flow, find failure modes, and explain trade-offs. In a mobile role, include client lifecycle, offline behavior, app-store rollout, device variability, privacy, and backend compatibility—not just widget structure.

## 2. A repeatable interview method

### Step 1: Clarify the problem

Ask concise questions about:

- user actions and essential success path,
- platforms and supported app versions,
- expected scale and geographic distribution,
- online/offline expectations,
- latency, reliability, and freshness requirements,
- data sensitivity, authentication, and authorization,
- accessibility, localization, and device constraints,
- what is in scope (mobile client only, backend/API, or both).

If an answer is unknown, state a reasonable assumption and proceed. Avoid spending the entire interview clarifying.

### Step 2: State functional and non-functional requirements

Separate core behavior from quality attributes. For example, a feed must load, paginate, refresh, and open details; quality concerns include startup time, stale-data behavior, memory, privacy, and accessibility. Rank the requirements and identify what you will not solve in the first iteration.

### Step 3: Sketch the architecture and data flow

Name the major components and directions. A common client shape is:

```mermaid
flowchart TD
    UI[Flutter UI] --> State[Feature state/controller]
    State --> Repo[Repository]
    Repo --> Local[Local database/cache]
    Repo --> API[API client]
    API --> Backend[Backend services]
    Local --> Repo
```

State assumptions clearly. The diagram is an aid to reasoning, not a requirement for Clean Architecture layers everywhere.

### Step 4: Define data and API contracts

Identify core entities, identifiers, pagination/update tokens, error semantics, versioning, idempotency, and authorization. Explain which values are server-owned and which are local-only. Include loading, empty, stale, unavailable, and partial states.

### Step 5: Deep dive into the riskiest parts

Choose a small number of high-impact areas: offline synchronization, media transfer, ordering, consistency, privacy, performance, or cross-platform background work. Explain the happy path and at least one failure/retry path.

### Step 6: Close with testing, operations, and trade-offs

Describe tests at unit/widget/integration/contract boundaries, telemetry that avoids sensitive data, rollout/rollback controls, and the compromises made for the first version. Be explicit about what you would validate with production measurements.

## 3. Mobile-specific concerns to raise

- Intermittent network, captive portals, timeouts, and app suspension.
- Battery, memory, storage, CPU, and varying display refresh rates.
- Different screen sizes, accessibility settings, localization, and input modes.
- Duplicate requests, stale responses, retries, and idempotent writes.
- Store rollout delays and clients that remain on older versions.
- Deep links, authentication/session changes, and account-specific cache isolation.
- Privacy-safe telemetry, secure local data, and server-side authorization.
- Feature flags, kill switches, and backward-compatible API changes.

## 4. Worked design: offline-capable activity feed

### Assumptions and requirements

Users can view a paginated feed, refresh it, and open an item. Previously loaded entries should remain viewable offline. New items should eventually appear without requiring a restart. Assume the backend provides cursor pagination and an update cursor; if it does not, negotiate a compatible contract.

### Components and data flow

- Flutter page renders feed states and sends refresh/load-more intents.
- Feature controller owns visible loading/error/refresh state.
- Repository coordinates local persistence and remote refresh.
- Database stores normalized feed items and page/update cursors.
- API returns stable IDs, opaque cursors, and server-owned timestamps/version data.

### Read policy

On opening, render the local snapshot promptly, then refresh in the background. Track freshness separately so the UI can indicate stale content without blocking the user. Preserve existing items during refresh failure and expose a retry. Pagination requests should be serialized or keyed by cursor to avoid duplicate pages.

### Updates and consistency

Use a backend cursor or change token rather than relying only on device time. Upsert by stable ID and transactionally persist data plus the next cursor. Deduplicate entries across pages. Define ordering for pinned/updated items, deletion/tombstone behavior, and what happens if a cursor expires (for example, reset and fetch a fresh snapshot).

### Failure modes and trade-offs

- Offline: show cached items with offline/stale status; retain no new remote state falsely.
- Refresh failure: keep current data and report retryable status.
- Account switch: partition or clear data per security policy.
- Schema change: migrate local data and handle old app/server versions.
- Huge feed: bound local retention and image cache; paginate/evict deliberately.

Testing should cover empty first launch, cache + failed refresh, duplicate pages, cursor expiration, account changes, and migration. Telemetry should record latency/failure categories and cache hit behavior without recording feed contents or sensitive identifiers.

## 5. Other case-study prompts

### Chat

Clarify delivery guarantees, ordering, read receipts, typing indicators, attachments, and offline send behavior. Use stable message IDs and server acknowledgments; represent pending/sent/failed states. Reconnection may duplicate events, so deduplicate and reconcile. Decide whether real-time transport is required or polling is acceptable. Push notifications are hints, not the source of truth. Define retention, encryption/security expectations, and pagination before selecting a transport.

### Media upload

Consider large files, backgrounding, limited connectivity, user cancellation, storage pressure, and progress. Use resumable/chunked upload only when the backend and product require it. Keep upload state durable enough to resume according to OS constraints, use idempotent session identifiers, validate content and size server-side, and clean up abandoned temporary files. Treat local progress as provisional until the server acknowledges completion.

### Authenticated commerce

The backend is authoritative for prices, inventory, payment authorization, and order status. The client can improve UX but must not decide whether a purchase is authorized or complete. Use idempotency for order/payment attempts, handle duplicate taps/timeouts with status reconciliation, protect account data, and communicate uncertain outcomes without prompting an unsafe retry.

## 6. Capacity, performance, and reliability

Estimate order-of-magnitude needs only when useful. State assumptions rather than inventing precise traffic numbers. Translate product goals into budgets: startup, interaction latency, frame smoothness, memory, network payload, and error rate. Profile representative low/high-end devices and networks.

At scale, consider pagination, bounded caches, backpressure, concurrency limits, request coalescing, database indexes, CDN/media delivery, and server rate limits. On the client, protect against unbounded queues, duplicate work, large decoded images, and uncontrolled retries. Prefer graceful degradation to a blank or blocked app when optional services fail.

## 7. API evolution and rollout

Mobile clients can be old for a long time. Prefer additive API changes, tolerate unknown optional fields where safe, version breaking behavior deliberately, and monitor supported client versions. Release risky features gradually; retain a rollback/kill-switch plan and ensure flag defaults are safe. App binaries are not instantly reversible, so server compatibility is part of mobile reliability.

## 8. Interview questions

### Q1. How do you start a mobile system-design question?

**Answer:** I clarify user actions, scale, constraints, and scope, then state assumptions and prioritize requirements. I sketch a simple component/data flow before choosing packages or detailed implementation. I reserve time for failure behavior, tests, observability, and trade-offs.

### Q2. How would you support offline reads without showing misleading data?

**Answer:** I render the local snapshot with explicit freshness state, refresh from the source of truth, and preserve usable cached content if the request fails. I use server cursors/versions rather than device-clock assumptions and define how to resolve stale or expired cursors.

### Q3. How do you prevent duplicate purchase or upload operations?

**Answer:** The client prevents accidental repeat actions for UX, but correctness needs a backend contract: idempotency keys or stable operation IDs, explicit status lookup, and reconciliation after timeouts. A timeout does not prove the server did not complete the operation.

### Q4. What changes when the app must support old versions?

**Answer:** API changes need compatibility windows and safe defaults because users upgrade gradually. I track client versions, prefer additive contracts, and plan deprecation/feature rollout with backend and product teams.

## 9. Practice rubric and checklist

After each design practice, score 0–2 for each item: 0 absent, 1 partial, 2 clear and justified.

- [ ] Requirements and assumptions stated.
- [ ] Data ownership and trust boundaries clear.
- [ ] Components/data flow understandable.
- [ ] Offline, retry, and partial failure behavior considered.
- [ ] Security, privacy, accessibility, and platform limits included.
- [ ] Performance/reliability choices tied to measurements or budgets.
- [ ] Testing, telemetry, and rollout described.
- [ ] Trade-offs and deferred scope explicit.

## Related material

- [Architecture and modularization](09-architecture-and-modularization.md)
- [Networking and caching](07-networking-serialization-and-caching.md)
- [Persistence and offline-first](08-persistence-and-offline-first.md)
- [Senior engineering and leadership](16-senior-engineering-and-leadership.md)
- [Tagged mobile system-design interview questions](practice/interviews/11-system-design.md)
