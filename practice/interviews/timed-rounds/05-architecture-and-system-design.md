# Timed Round 05 — Architecture and Mobile System Design: Offline Team Activity

**Time:** 60 minutes

**Focus:** Requirements, client architecture, offline synchronization, failure modes, scale, and operational trade-offs

**Goal:** Turn an ambiguous product request into a traceable mobile design, identify the riskiest decisions, and defend or revise the design as constraints change.

> **Candidate note:** Read the prompt only before starting. Do not read the interviewer injections or debrief until the round is over. Use the board or paper to show components and at least one important data flow. There is no single required package or architecture label; explain why the boundaries fit the requirements.

## Interviewer run sheet

|      Time | Activity                                                            |
| --------: | ------------------------------------------------------------------- |
|   0–7 min | Clarify users, workflows, offline requirements, and constraints     |
|  7–13 min | State scope, quality attributes, assumptions, and non-goals         |
| 13–25 min | Draw mobile/client/backend components and data ownership            |
| 25–38 min | Walk through local writes, synchronization, conflicts, and recovery |
| 38–48 min | Deep dive on one failure/scaling/security scenario                  |
| 48–55 min | Testing, observability, rollout, and compatibility                  |
| 55–60 min | Summarize trade-offs, revise assumptions, and self-review           |

## Candidate prompt

Design a Flutter mobile application for teams to follow a shared activity feed for a project. Members can browse recent activity, post comments, react to entries, and receive updates while moving between iOS and Android devices. The app should remain useful during intermittent connectivity.

The product manager has not specified exact scale, retention, or offline behavior. You are responsible for clarifying the scope and proposing the mobile-side architecture and its contracts with backend services. You may state reasonable assumptions; focus on the client and its interaction with backend capabilities rather than designing every server internals detail.

Your design should make clear:

1. What the first release supports online and offline.
2. How a feed screen reads data and reflects a new comment or reaction.
3. How offline edits are stored, retried, reconciled, and represented to the user.
4. How live updates and pagination avoid lost or duplicated feed entries.
5. How the app handles account changes, process death, old clients, partial backend failure, and rollout.
6. How you would test and observe the design in production.

Draw components and one end-to-end flow. Name important data fields or API guarantees where they affect correctness. Do not begin by choosing a state-management package.

## High-value clarifying questions

Prioritize questions that change the design:

- Which actions must work offline? (For this round, browsing cached feed and composing comments/reactions offline are desired. Creating projects and managing membership are out of scope.)
- Is an offline comment a confirmed server record or a pending user intent? (It must be clearly shown as pending until accepted.)
- What ordering matters: chronological activity, project-specific order, or server-defined ranking? How fresh must the feed be?
- Can users edit or delete a comment before it syncs? Can they undo a reaction? (Assume unsent actions can be edited/coalesced or canceled where safe; submitted actions require server reconciliation.)
- What is the expected scale and retention? (Use an initial assumption of thousands of members across an organization, with a feed that can grow without being loaded all at once.)
- Can one account switch between multiple organizations on the same device? (Yes; local data must remain scoped and must not leak across accounts.)
- Are push notifications or a real-time connection required for freshness? (A reasonable design may use push/live events as hints, with API-based recovery.)
- Are there privacy, accessibility, data-retention, or regulatory constraints? (Call these out and identify what must be confirmed.)

Do not spend the round inventing exact request-per-second numbers. State assumptions and explain which architecture choices depend on them.

## Interviewer injections

Reveal one at a time around the indicated time. Ask the candidate to update the design rather than defend an obsolete assumption.

### At about 25 minutes: connectivity and process death

> A member writes three comments while offline, force-quits the app, and later opens the project on another device before reconnecting the first device. What state is durable, and what can the other device truthfully show?

### At about 35 minutes: conflict and retries

> The server accepts the first comment, but the response is lost. The client retries after reconnect. How do you prevent duplicate comments? What if the member had edited that pending comment before reconnecting?

### At about 42 minutes: live event gap

> The app receives live events while open, then is suspended for several hours. On resume, the feed is missing updates. How do you recover without trusting a long-lived socket or blindly reloading every record?

### At about 48 minutes: account and release compatibility

> A user signs out while pending writes remain, and the next user signs in. Separately, an older client version may still submit the old payload shape. What isolation and compatibility controls are needed?

## Suggested architecture whiteboard

A coherent client-side design might include these boundaries; candidates may choose different names or layering if responsibilities remain clear.

```text
Flutter feature UI
  ├── Feed screen / comment composer / pending & error states
  ├── Feature state or view model
  │     ├── query, filters, visible feed, pending-operation status
  │     └── pagination and refresh coordination
  ├── Feed repository (feature-facing source of truth)
  │     ├── local database: cached pages, sync cursor, outbox
  │     ├── remote API: page fetch, comment/reaction writes
  │     └── event adapter: push/socket hints -> refresh/reconcile
  └── account/session boundary
        ├── scoped database/cache/outbox ownership
        └── secure credentials and sign-out cleanup policy

Backend contract: authorization, canonical records/order, idempotent writes,
version/cursor semantics, pagination, and reconciliation responses
```

This is a discussion aid, not a required architecture diagram. Be explicit about whether the repository returns a local stream, a one-shot result, or another contract, and what guarantees it provides.

## Follow-up prompts

1. Is the local database a cache, a durable source of pending writes, or the UI's source of truth? Explain the distinction.
2. How do you model a local comment before the server assigns its canonical ID? What happens when the server response arrives?
3. What idempotency key and request lifecycle would you use for retrying a write after a timeout with unknown server outcome?
4. How should a reaction toggle behave if the member taps it repeatedly offline?
5. Which conflict policy is appropriate for comments versus reactions? Would last-write-wins be safe for both?
6. What cursor or version contract does pagination need if new records arrive while the user scrolls older pages?
7. Why can a push notification or socket event not be the sole source of truth? How do you recover a gap?
8. What happens when a local schema migration fails or the user upgrades with an outbox created by an older app version?
9. How do you prevent one signed-in account from seeing another account's cached feed or pending operations?
10. Which tasks belong in foreground work versus platform background scheduling, and what delivery guarantees can the client honestly make?
11. What would you deliberately defer from the first release, and what evidence would make you revisit it?
12. How do you measure sync health without logging comment contents or other sensitive data?

## Interviewer evaluation rubric

| Dimension                         | 0                                                                                           | 2                                                                             | 4                                                                                                                       |
| --------------------------------- | ------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Requirement framing               | Starts with a package/diagram without clarifying behavior                                   | Identifies core workflows but leaves offline or freshness semantics ambiguous | Establishes user-visible guarantees, constraints, assumptions, and non-goals before selecting components                |
| Architecture and ownership        | UI directly coordinates unrelated persistence/network concerns or data ownership is unclear | Reasonable layers but source of truth or scope boundaries are underspecified  | Clear data flow, account/feature boundaries, local durability, backend authority, and migration seams                   |
| Offline and consistency design    | Treats queued local writes as confirmed server success                                      | Identifies an outbox or retry but omits unknown outcomes/conflicts            | Models pending intent, idempotency, retry/reconciliation, per-operation conflict policy, and truthful UI states         |
| Reliability and evolution         | Assumes connectivity/events/backend always work                                             | Covers basic retry/cache but misses gap recovery or old clients               | Plans cursor recovery, partial failure, process death, schema/API compatibility, and safe degradation                   |
| Senior judgment and communication | Overdesigns or cannot explain trade-offs                                                    | Gives a workable design with limited prioritization                           | Prioritizes highest risks, states alternatives/non-goals, adapts to injections, and connects design to tests/operations |

Use intermediate scores (1 and 3). Record evidence for each score; this is a practice aid, not a hiring prediction.

## Debrief: one strong design outline

### 1. Clarify guarantees before components

Separate requirements into functional behavior and quality attributes. A sensible first-release contract might be:

- Cached feed pages are readable offline and clearly marked with their freshness when useful.
- Comments and reactions can be composed offline and are durable locally before the UI reports them as pending.
- Pending is not the same as accepted. The UI distinguishes queued/sending, accepted, and failed/retryable states.
- Server authorization, canonical ordering, membership, and accepted records remain authoritative.
- Live events improve freshness but are not required for eventual recovery.
- Account-scoped data and pending writes never cross a sign-in boundary.

Clarify limits: offline browsing covers data already cached; no claim that every historical record is available. Avoid claiming guaranteed background delivery because mobile operating systems constrain background execution.

### 2. Choose boundaries by responsibility

A feature UI renders screen state and emits user intents. A feature state holder coordinates view concerns such as filters, pagination, refresh, and pending indicators. A repository presents the feature's data contract and coordinates remote access with local persistence. A local database provides durable cached records and an outbox. The remote service owns canonical IDs, authorization, acceptance, and server ordering. An event adapter can translate push/socket notifications into refresh hints or record reconciliation without letting the UI depend on a transport detail.

Do not make the diagram more layered than the team can maintain. The important design point is an explicit ownership contract: which component is authoritative for displayed cached data, and how a remote response updates it.

A possible read path:

1. The screen subscribes to the repository's project-scoped feed and renders local cached records promptly, including their sync/freshness state.
2. The repository requests the next page or refresh cursor from the API.
3. A successful response is validated/mapped and committed to the local database transactionally with the new cursor.
4. Database changes flow to the feature state and UI; duplicate records are reconciled by stable server ID or an explicit local-to-server ID mapping.
5. A live event indicates that the feed may have changed; the client fetches from its last confirmed cursor and commits missing changes.

### 3. Model durable writes as intent plus reconciliation

Represent local work as an outbox record containing, at minimum, a client-generated operation ID, account/project scope, operation type, local entity ID, payload or normalized fields, creation time, attempt/status metadata, and any server version needed for conflict detection. Persist the user's intent and local record in a transaction so the UI does not show a pending item that disappears after process death.

On reconnect, a sync coordinator selects eligible operations, submits them with an idempotency key, and records acknowledged results. If the response is lost, retry the same logical operation with the same idempotency key so the server can return the prior outcome rather than create a duplicate. Backoff should be bounded and classified: retry transient network/server errors, but surface authorization/validation failures for user or session handling. A timeout after submission is an unknown outcome, not proof of failure.

For comments, the backend should support an idempotent create or operation-ID deduplication contract. The client can show a local comment ID and later map it to the canonical server ID without duplicating the visible item. If edits are allowed before sync, update the pending outbox payload when it is still unsent; once submission may have reached the server, reconcile using the operation state instead of silently rewriting history.

For reactions, coalescing repeated unsent toggles to the final desired state can reduce traffic if the API expresses “set reaction state” rather than a non-idempotent “toggle” command. The server still validates current membership and may return a conflict or canonical value.

Do not use one conflict rule for every entity. Append-only comments, mutable edits, and a desired reaction state have different semantics. Define deletion, duplicate, and conflict behavior per operation and communicate failure clearly.

### 4. Keep pagination and live updates recoverable

Use stable server IDs and a server-defined cursor (or snapshot/version plus pagination token) rather than assuming a page number remains stable while new activity is inserted. Deduplicate page overlap by canonical ID and preserve the server's ordering contract. If the API supports a snapshot token, use it while paging older records and refresh from a newer cursor separately.

On resume or reconnect, ask the server for changes after the last confirmed cursor. Apply changes transactionally and advance the cursor only when the corresponding data is durable. If the cursor has expired or a gap cannot be repaired, request a bounded resynchronization/snapshot and reconcile it with local pending operations. Push and socket messages are hints; they can be delayed, duplicated, reordered, or missed.

### 5. Handle account, process, and version boundaries

Scope database rows and outbox operations to a stable account/tenant identity; do not rely on the currently selected account alone to protect data. On sign-out, apply an explicit policy for pending operations: block sign-out until resolved, securely retain them for the same account, or discard with clear user confirmation. Never submit one account's pending queue under another account's credentials. Clear credentials and sensitive in-memory state, and define retention/deletion behavior for account-scoped local data.

Persist schema versions and make migrations atomic where possible. Keep backend changes backward-compatible during the supported client window: tolerate old optional fields, version capabilities deliberately, and avoid a forced upgrade as the default recovery mechanism. Test upgrades with pending outbox records, not just empty databases.

### 6. Test behavior at boundaries

- Unit tests for operation coalescing, retry classification, idempotency-key reuse, and per-operation conflict handling.
- Repository tests using a local database and fake API for cache-first reads, transaction/cursor advancement, duplicate pages, and offline writes.
- Widget tests for pending/accepted/failed states, retry affordances, stale feed indicators, and accessibility semantics.
- Integration tests for process restart with pending work, account switch/sign-out policy, migration from a prior schema, reconnect after missed events, and timeout-after-server-acceptance.
- Contract tests for API cursor, idempotency, authorization, and compatibility expectations.

Prefer deterministic fakes for ordinary correctness tests. A small set of device-level tests can verify platform lifecycle behavior, but do not make ordinary unit tests depend on real background scheduling or flaky network timing.

### 7. Observe and release safely

Useful privacy-preserving measures include sync queue age/depth buckets, success/failure by error category, retry count, cursor recovery rate, time from local creation to server acknowledgment, migration failures, and feed refresh latency. Do not log comment bodies, tokens, or sensitive identifiers. Ensure dimensions are appropriately aggregated and comply with product privacy rules.

Roll out schema/API and client changes with compatibility in mind. Use staged exposure or feature flags for risky sync behavior, monitor by app version/platform, and define a rollback or kill-switch strategy. A client rollback must account for pending operations written by the newer version; data compatibility is part of rollback planning.

## Trade-offs to articulate

| Decision       | Simpler option                    | More robust option                          | When to pay the added cost                                                                   |
| -------------- | --------------------------------- | ------------------------------------------- | -------------------------------------------------------------------------------------------- |
| Feed reads     | Network-only screen               | Local database with remote reconciliation   | Offline browsing, fast startup, or durable feed state is a product requirement               |
| Offline writes | Disable actions offline           | Durable outbox and reconciliation           | Users need continuity; operation semantics and support cost are understood                   |
| Freshness      | Pull-to-refresh                   | Push/socket hint plus cursor-based recovery | Freshness warrants added operational complexity; recovery still works without a live channel |
| Pagination     | Page numbers                      | Stable cursor/snapshot contract             | Collection changes during paging or duplicates/missing items are costly                      |
| Architecture   | One feature controller/repository | Shared sync engine and modular boundaries   | Multiple features need consistent durable sync and ownership justifies centralization        |

Do not choose the most complex column by default. Explain the cost and the user need that pays for it.

## Common weak design answers

- “Use a local database and sync later.” This omits operation identity, retry semantics, conflict policy, account isolation, and the pending-versus-accepted distinction.
- “The client is the source of truth.” Be precise: it may be the immediate source for rendered cached state, while the server remains authoritative for membership and accepted canonical records.
- “Use WebSockets for real-time updates.” A live connection does not solve suspension, missed events, deduplication, or cursor recovery.
- “Retry on every error.” Validation, authorization, and unknown-outcome failures need different treatment; unbounded retries can drain battery and overload services.
- “Use last-write-wins everywhere.” It can lose meaningful edits and is not equally appropriate for append-only comments and reaction state.
- “The app will sync in the background.” Background execution is best-effort and platform-controlled; design foreground/resume synchronization and communicate delivery limitations.
- “Add clean architecture and lots of layers.” Architecture labels do not prove useful ownership or testability; show concrete data flow and failure handling.

## Debrief checklist

- Did I clarify offline actions and what the UI may call pending versus accepted?
- Did I draw a read path and a durable write/sync path with an explicit source of truth?
- Did I address idempotency, unknown outcomes, operation-specific conflict policy, and account isolation?
- Did I cover cursor/pagination correctness and missed live-event recovery?
- Did I walk through process death, schema/API compatibility, and rollout/rollback implications?
- Did I choose tests and metrics that verify the critical guarantees without exposing sensitive content?
- What assumption would I validate with product/backend partners before implementation?

Write one design decision you would document, its rejected alternative, and the evidence that could change your choice.
