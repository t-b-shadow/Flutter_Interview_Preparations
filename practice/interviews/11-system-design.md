# Interview Collection 11 — Mobile System Design

> **Practice rule:** A system-design answer is a reasoned proposal under stated constraints, not a hunt for one canonical diagram. Clarify scope and success, state assumptions, draw the smallest useful end-to-end flow, identify ownership/contracts, then deep-dive the riskiest failure modes, validation, rollout, and trade-offs.

## A reusable interview answer structure

Use this sequence for each prompt; adjust the time spent to the interviewer and allotted round:

1. **Clarify:** users/actions, platforms, scope (client/backend/both), scale, latency/freshness, online/offline, privacy/security, and constraints.
2. **Prioritize:** separate essential functional requirements from non-functional goals; name non-goals and assumptions.
3. **Model:** identify entities/IDs, source of truth, mutations, API contracts, consistency, and lifecycle.
4. **Sketch:** show the client, backend/external systems, local persistence/cache, and important data/request/event paths.
5. **Deep-dive:** choose one or two high-risk areas—offline sync, payment idempotency, media transfer, event recovery, privacy, or performance.
6. **Close:** cover failure states, tests, observability, rollout/backward compatibility, alternatives, and what you would measure before scaling further.

Avoid spending the full interview drawing boxes. Keep the happy path and one important failure path explicit.

## SYS-001 — How do you start a mobile system-design interview?

**Tags:** `system-design` `method` `beginner`
**Expected depth:** 3 minutes
**Related:** [Mobile system-design framework](../../15-scalability-and-system-design.md)

**Question:** How do you approach an ambiguous product-design prompt?

**Concise answer:** Clarify user actions, scope, platforms, constraints, scale, quality goals, and data sensitivity. State assumptions when answers are unavailable; prioritize requirements; sketch components/data flow; then focus on the riskiest technical decision and close with testing, operations, and trade-offs.

**Example:** For “design a chat app,” ask about one-to-one/groups, delivery/read guarantees, attachments, offline compose, foreground/background, retention, encryption expectations, and whether the backend is in scope before choosing WebSocket.

**Trade-off / misconception:** Endless clarification avoids making a design. Ask high-value questions, state reasonable assumptions, and move forward when uncertainty is bounded.

**Follow-up:** Which three questions would you ask first if the interview is only 45 minutes?

## SYS-002 — Separate functional requirements from quality attributes

**Tags:** `system-design` `requirements` `beginner`
**Expected depth:** 3 minutes
**Related:** [Repeatable interview method](../../15-scalability-and-system-design.md)

**Question:** Why separate “what the system does” from “how well it does it”?

**Concise answer:** Functional requirements define user-visible capabilities; non-functional requirements constrain latency, freshness, reliability, privacy, accessibility, platform support, resource usage, and maintainability. Prioritize them because they drive different data and architecture choices.

**Example:** A feed supports refresh, pagination, and opening details; quality goals might require instant cached rendering, a defined freshness target, bounded memory, offline reads, and accessible loading/error announcements.

**Trade-off / misconception:** Listing every quality attribute as equally critical makes scope impossible. Rank goals and state what the first release does not promise.

**Follow-up:** How would you resolve a conflict between offline availability and strict freshness?

## SYS-003 — State assumptions and scope

**Tags:** `system-design` `communication` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Mobile system-design framework](../../15-scalability-and-system-design.md)

**Question:** How do you proceed when an interviewer cannot provide scale or backend details?

**Concise answer:** State conservative, explicit assumptions and design an evolvable first version. Call out which decisions depend on the unknown and what data or experiment would validate them; do not invent precise traffic numbers as facts.

**Example:** “I’ll assume cursor pagination, read-mostly content, and offline cached reads but no offline writes. If write volume or freshness is stricter, the sync design changes.”

**Trade-off / misconception:** A design cannot be validated by ungrounded capacity arithmetic. Use order-of-magnitude estimates only to expose bottlenecks and label assumptions.

**Follow-up:** Which assumptions are safe to defer and which could make the architecture fundamentally wrong?

## SYS-004 — Estimate scale without false precision

**Tags:** `system-design` `capacity` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Capacity and performance](../../15-scalability-and-system-design.md), [mobile system design](../../deep-dives/production/README.md)

**Question:** How do you reason about capacity in a design interview when exact numbers are unknown?

**Concise answer:** Ask for or state approximate active users, requests/events per user, payload sizes, retention, peakiness, and geography only where they change a decision. Show simple order-of-magnitude calculations, identify dominant costs, and defer detailed sizing until telemetry/load requirements exist.

**Example:** If a feed opens multiple times per day and returns a bounded page, estimate requests per active user and payload per page to discuss caching/CDN and pagination—not claim a precise server count.

**Trade-off / misconception:** Capacity estimates are sensitivity analysis, not a performance guarantee. Validate actual traffic shape, compression, cache hit rate, and service behavior.

**Follow-up:** What change in assumptions would make you revisit a client-side cache or backend delivery choice?

## SYS-005 — Draw a client-to-backend architecture

**Tags:** `system-design` `architecture` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Architecture and data flow](../../15-scalability-and-system-design.md), [architecture styles](../../deep-dives/architecture/01-architecture-styles-and-evolution.md)

**Question:** What belongs in a useful high-level diagram for a Flutter feature?

**Concise answer:** Show user/UI intent, feature state/application logic, repository/data boundary, local store/cache, transport/API, backend services, and external systems only where they affect the design. Mark direction of commands/data/events and trust/ownership boundaries.

**Example:** `Widget → FeatureController → Repository → API client → Backend`, with repository reading local DB and writing remote results back; annotate auth, cursor, and error/retry flow.

**Trade-off / misconception:** A generic “Flutter → server → database” picture hides ownership and failure behavior. Too much implementation detail can obscure the architecture being evaluated.

**Follow-up:** Which part would you collapse for a small app and which boundary would you preserve?

## SYS-006 — Data ownership and source of truth

**Tags:** `system-design` `data` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Data and API contracts](../../15-scalability-and-system-design.md), [server-state questions](03-state-management-and-server-state.md)

**Question:** How do you decide which data is server-owned, local-only, cached, or derived?

**Concise answer:** Classify by authority, durability, freshness, offline needs, and user impact. Keep canonical business decisions on the server; persist only durable local intent/data needed for product behavior; treat cache as a freshness policy, not automatically as authority; derive ephemeral UI values where possible.

**Example:** A confirmed order status is server-owned; a pending offline note edit is locally durable intent; the displayed relative timestamp is derived; a feed snapshot is cached with an explicit stale marker.

**Trade-off / misconception:** “The database is the source of truth” is incomplete if there are local and remote sources. State which one wins for each state transition and conflict.

**Follow-up:** What source should be shown after a failed refresh when a valid cache exists?

## SYS-007 — Offline-capable activity feed

**Tags:** `system-design` `offline` `case-study` `intermediate`
**Expected depth:** 6 minutes
**Related:** [Worked offline feed design](../../15-scalability-and-system-design.md), [persistence and sync](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** Design a paginated feed that opens quickly and remains readable offline.

**Model answer outline:** Clarify freshness and retention; use stable item IDs and cursor pagination; render local snapshot first with freshness state; fetch/reconcile in background; transactionally upsert items and cursor; deduplicate overlap; bound cache/storage; preserve current data on refresh failure; handle expired cursors with snapshot reset; partition by account; instrument cache-hit/refresh outcomes without logging content.

**Example:** `Page → FeedController → FeedRepository ↔ local DB/API`. Store cursor alongside applied page in one transaction. “Load more” is keyed/serialized by cursor to avoid duplicate page requests.

**Trade-off / misconception:** A local cache alone does not define offline behavior, freshness, deletion/tombstones, pagination reset, or account isolation.

**Follow-up:** How would the design change if users can also create and edit feed entries offline?

## SYS-008 — Real-time chat

**Tags:** `system-design` `realtime` `case-study` `senior`
**Expected depth:** 6 minutes
**Related:** [Chat case study](../../15-scalability-and-system-design.md), [realtime communication](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** Design a mobile chat experience that tolerates offline use and reconnects.

**Model answer outline:** Clarify group size, delivery/read semantics, ordering, retention, attachments, foreground/background, and privacy expectations. Persist outgoing messages with stable client IDs and pending/sent/failed state; send over a chosen foreground transport; reconcile server acknowledgments/history by cursor; deduplicate and order by server sequence; use push as a hint; paginate history and isolate account/room data.

**Example:** The UI inserts an optimistic pending message with `clientMessageId`; on acknowledgement, server ID/sequence replace provisional metadata; on reconnect, fetch from last durable cursor and merge by stable IDs.

**Trade-off / misconception:** A persistent socket does not guarantee delivery or ordering across disconnections. Durable history and reconciliation remain necessary; encryption/retention requirements must be explicitly scoped.

**Follow-up:** How would you handle an acknowledgment arriving after a retry or duplicate event?

## SYS-009 — Resumable media upload

**Tags:** `system-design` `media` `case-study` `senior`
**Expected depth:** 6 minutes
**Related:** [Media upload case study](../../15-scalability-and-system-design.md), [platform file handling](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** Design a large media upload that may be interrupted by backgrounding or poor connectivity.

**Model answer outline:** Clarify file sizes, platforms, foreground/background expectation, progress/cancel UX, retention, and backend support. Stage file access and temporary storage safely; create an idempotent upload session; use resumable chunks only with server protocol support; persist operation/session identity and progress; handle expiry/retry/cancel/cleanup; verify server completion before treating it as done.

**Example:** Persist upload ID, file metadata/checksum as suitable, chunk progress, and account ID; after process restart ask the server which chunks/session state remain valid before continuing.

**Trade-off / misconception:** A progress bar showing bytes sent is not proof the server committed the media. Background execution and file URI access are platform-constrained and need target-specific validation.

**Follow-up:** How would you handle a server acknowledgment lost after the upload completed?

## SYS-010 — Authenticated commerce and payment

**Tags:** `system-design` `payments` `case-study` `senior`
**Expected depth:** 6 minutes
**Related:** [Authenticated commerce case study](../../15-scalability-and-system-design.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** Design a checkout flow that prevents duplicate purchases after timeouts or repeated taps.

**Model answer outline:** Treat server as authoritative for price, inventory, payment, and order state. Give checkout intent a stable idempotency key; disable duplicate UI actions for UX but rely on server deduplication; model pending/confirmed/failed/unknown outcome; reconcile uncertain timeouts by querying operation/order status; protect session and payment data; keep APIs compatible across old clients; instrument completion/error categories safely.

**Example:** After a payment timeout, show “Checking payment status” and query by operation ID rather than prompting a blind new charge with a new key.

**Trade-off / misconception:** A client-side lock does not ensure exactly-once side effects. Never treat a client callback or optimistic UI state as final payment authority.

**Follow-up:** What should the app do if payment succeeds but order creation is temporarily unavailable?

## SYS-011 — Search and autocomplete

**Tags:** `system-design` `search` `case-study` `intermediate`
**Expected depth:** 5 minutes
**Related:** [Networking request coordination](../../07-networking-serialization-and-caching.md), [async race testing](07-testing-and-quality.md)

**Question:** Design search-as-you-type with responsive UI and correct result ordering.

**Model answer outline:** Clarify latency, minimum query length, offline expectations, ranking/source, privacy, and cancellation. Debounce per UX, cancel where supported, tag each request with query identity/generation, apply only latest results, cache carefully if permitted, preserve prior results with pending state if desirable, and expose empty/error/retry behavior.

**Example:** Query generation 42 returns only if it remains current; a late result from generation 41 is ignored even if transport cancellation failed.

**Trade-off / misconception:** Debounce controls request frequency, not response ordering. Search history can contain sensitive data and needs retention/privacy policy.

**Follow-up:** How would you support offline search over previously downloaded records?

## SYS-012 — Notification-driven navigation

**Tags:** `system-design` `notifications` `intermediate`
**Expected depth:** 5 minutes
**Related:** [Navigation and deep links](../../06-navigation-and-deep-linking.md), [platform/security questions](08-platform-and-accessibility.md)

**Question:** Design notification handling for a user opening protected content from a cold app start.

**Model answer outline:** Treat payload as a hint; validate typed route and identifiers; deduplicate startup/tap intents; restore/bootstrap session and navigation safely; authorize through backend; fetch canonical data; handle signed-out, expired, offline, deleted, and unauthorized states. Keep sensitive content out of lock-screen payloads unless explicitly justified.

**Example:** Store a pending internal `OpenOrder(orderId)` intent, wait for session restore, route to sign-in if needed, then fetch the order and verify access before displaying.

**Trade-off / misconception:** A verified link or push payload proves neither current identity nor authorization. Do not execute irreversible actions directly from untrusted payload data.

**Follow-up:** How should the app behave if the user opens two notifications during startup?

## SYS-013 — Offline edits and synchronization

**Tags:** `system-design` `offline` `sync` `advanced`
**Expected depth:** 6 minutes
**Related:** [Persistence and synchronization lab](../../deep-dives/networking/06-persistence-and-sync-lab.md), [offline-first design](../../08-persistence-and-offline-first.md)

**Question:** Design offline editing for user-authored records with eventual synchronization.

**Model answer outline:** Define local durability and source of truth, entity identity/revision, outbox transaction, stable idempotency ID, retry/lease policy, sync ordering, account binding, conflict strategy, schema evolution for queued operations, and UI pending/conflict/error states. Apply server changes and advance pull cursor transactionally.

**Example:** In one local transaction, update the visible note and enqueue a versioned command; send outside the DB transaction; reconcile canonical server response idempotently; keep a conflict draft if base revision is rejected.

**Trade-off / misconception:** “Sync when online” does not define ordering, conflict, duplicate delivery, process death, or data deletion. Exactly-once delivery cannot be guaranteed by a client-only queue.

**Follow-up:** Which conflict strategy fits independent checklist items, and which fits legal text?

## SYS-014 — Cross-device collaborative editing

**Tags:** `system-design` `collaboration` `advanced`
**Expected depth:** 6 minutes
**Related:** [Realtime synchronization](../../deep-dives/networking/02-realtime-communication-and-sync.md), [conflict resolution](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** Design collaboration where several users can edit a shared object concurrently.

**Model answer outline:** Clarify latency, concurrent operation semantics, offline edits, ordering, permissions, history, and conflict UX. Choose server sequencing/versioning or a domain-appropriate merge model; identify stable operations/events; separate transient presence from durable edits; reconnect from cursor/snapshot; make authorization and retention explicit.

**Example:** A shared checklist can merge item-level operations by stable item ID; a rich text editor may need a proven operational transform/CRDT protocol rather than last-write-wins snapshots.

**Trade-off / misconception:** A WebSocket provides transport, not a conflict-resolution algorithm. CRDTs can help specific data types but add protocol, storage, and testing complexity.

**Follow-up:** How would you recover when an offline client reconnects with operations based on an expired document version?

## SYS-015 — Choose a realtime mechanism

**Tags:** `system-design` `realtime` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Realtime design](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** How do you decide among polling, push, SSE, and WebSocket?

**Concise answer:** Clarify latency, directionality, durability, foreground/background needs, reconnect/replay, connection scale, battery/network cost, and platform/proxy support. Choose the least complex mechanism that meets those needs and pair it with an authoritative recovery API when events can be missed.

**Example:** A mostly static notification count may refresh on resume/poll; collaborative typing may justify a foreground WebSocket, with server history for durable messages and push as a wake-up hint.

**Trade-off / misconception:** “Realtime” is a latency goal, not a protocol, and mobile cannot promise a continuously active background connection.

**Follow-up:** What requirements would rule out push notifications as the only event mechanism?

## SYS-016 — Design cache and eviction policy

**Tags:** `system-design` `caching` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Caching and freshness](../../07-networking-serialization-and-caching.md), [server state](03-state-management-and-server-state.md)

**Question:** How do you design client caching for a growing data set?

**Concise answer:** Define cached data category, scope, freshness/revalidation, memory/disk limits, invalidation after mutations/logout, offline value, and source-of-truth rules. Use bounded caches and measured retention; avoid caching sensitive user data in shared scope without a deliberate policy.

**Example:** Keep a bounded in-memory image/response cache for fast rendering and a separately scoped database for offline records with account ID and freshness metadata.

**Trade-off / misconception:** “Cache everything forever” risks stale data, unbounded storage, account leakage, and migration problems; “always fetch” harms latency/offline usability.

**Follow-up:** Which data can be rebuilt and which must be durably retained as user intent?

## SYS-017 — Design pagination for a changing collection

**Tags:** `system-design` `pagination` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Pagination foundations](../../07-networking-serialization-and-caching.md), [feed design](../../15-scalability-and-system-design.md)

**Question:** How do you keep an infinite scrolling list correct when records change while the user pages?

**Concise answer:** Use stable item identity and server-defined ordering/cursors; prevent concurrent duplicate cursor requests; merge/deduplicate by ID; define refresh/filter reset, moved/updated items, deletions/tombstones, cursor expiry, and memory bounds. Avoid relying on client wall-clock order.

**Example:** A cursor includes server ordering position and a stable tie-breaker; the client upserts overlapping pages by ID and resets to a consistent first-page snapshot when the cursor expires.

**Trade-off / misconception:** Cursor pagination reduces some offset-shift problems but does not remove duplicate, deletion, stale sort, or cache invalidation cases.

**Follow-up:** How would you handle an item whose ranking changes and moves to the top during a session?

## SYS-018 — Identify and plan for partial failure

**Tags:** `system-design` `reliability` `senior`
**Expected depth:** 4 minutes
**Related:** [Mobile failure modes](../../15-scalability-and-system-design.md), [HTTP resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** How do you design a screen that depends on several independent APIs?

**Concise answer:** Identify dependencies and which are required versus optional. Parallelize independent calls; represent per-section loading/error/stale state where partial success is valuable; use bounded timeouts and safe retries; make cancellation/lifecycle explicit; avoid a single optional service blocking the whole screen.

**Example:** Profile details can render while recommendations show a retryable error section. A purchase confirmation may require stricter all-or-reconcile semantics.

**Trade-off / misconception:** `Future.wait` or concurrency alone does not define partial success, cancellation, consistency, or UI recovery.

**Follow-up:** Which data inconsistencies are acceptable between sections and which must be transactionally consistent?

## SYS-019 — Reliability, retries, and idempotency

**Tags:** `system-design` `reliability` `senior`
**Expected depth:** 5 minutes
**Related:** [HTTP resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [idempotency question bank](06-networking-and-data.md)

**Question:** How do you handle a write whose request times out but may have completed on the server?

**Concise answer:** Model the outcome as uncertain, use a stable operation/idempotency key supported by the backend, and reconcile by querying operation status or safely retrying with the same identity. Use bounded backoff/jitter for retryable failures and never equate client timeout with server rollback.

**Example:** A payment screen remains in `processing/unknown` while checking order status using the original operation ID, rather than creating a second charge attempt with a new key.

**Trade-off / misconception:** Exactly-once side effects cannot be delivered by UI disabling alone. Idempotency retention and status-query semantics need a server contract.

**Follow-up:** How does the design change if the backend offers no idempotency or operation-status endpoint?

## SYS-020 — Security and privacy in a system design

**Tags:** `system-design` `security` `senior`
**Expected depth:** 4 minutes
**Related:** [Security and privacy](../../12-security-and-privacy.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What security/privacy topics should appear in a mobile system-design answer?

**Concise answer:** Identify sensitive assets and trust boundaries; enforce authorization server-side; protect session credentials and account-scoped data; validate external inputs; minimize/retain/delete data deliberately; protect telemetry; define threat assumptions and incident controls. Mention client limitations and relevant legal/security partner involvement.

**Example:** A chat design covers access checks on room APIs, account-bound local cache, minimal lock-screen payloads, message retention/encryption expectations, and telemetry that excludes message content.

**Trade-off / misconception:** Security is not a final “add encryption” box. Controls must align with data flows and key/session lifecycle.

**Follow-up:** Which security invariant would you test at the backend rather than rely on the Flutter client to enforce?

## SYS-021 — Accessibility and inclusive requirements

**Tags:** `system-design` `accessibility` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Platform/accessibility](../../11-platform-integration-and-accessibility.md), [accessibility interview questions](08-platform-and-accessibility.md)

**Question:** How do accessibility and localization affect system design, not just widget implementation?

**Concise answer:** Include assistive input/output, semantics, text scaling, focus, localization/RTL, contrast, adaptive layouts, and accessible error/recovery flows in requirements and test plans. Define data/state so UI can expose meaningful labels and status; support interaction modes across target platforms.

**Example:** An upload system exposes textual progress/state and cancel action for screen readers, does not communicate success by color alone, and handles long localized status text at large text scales.

**Trade-off / misconception:** Accessibility is not a late polish task or a single semantics label. Reusable component choices and flow states affect whether the entire feature is operable.

**Follow-up:** Which acceptance criteria would you add before implementation begins?

## SYS-022 — Performance and resource budgets

**Tags:** `system-design` `performance` `senior`
**Expected depth:** 4 minutes
**Related:** [Capacity and performance](../../15-scalability-and-system-design.md), [layout/performance](../../04-layout-rendering-and-performance.md)

**Question:** How do you incorporate mobile performance into an architecture proposal?

**Concise answer:** Set user-journey budgets for startup, first meaningful content, interaction/frame smoothness, memory, storage, network payload, and battery where relevant. Identify likely heavy paths, use bounded work/caches/pagination, profile representative devices, and validate release-like builds before optimizing.

**Example:** For a media feed, paginate metadata, lazy-load/resize images, bound decoded-image and local-data caches, avoid parsing huge payloads synchronously on the UI isolate, and measure scroll/startup on lower-end devices.

**Trade-off / misconception:** Moving work to an isolate, adding a cache, or prefetching is not automatically an optimization; measure transfer/startup/battery and memory costs.

**Follow-up:** How would you respond if a performance target conflicts with offline storage requirements?

## SYS-023 — Testing and observability plan

**Tags:** `system-design` `quality` `senior`
**Expected depth:** 4 minutes
**Related:** [Testing strategy](../../10-testing-and-quality-engineering.md), [observability operations](../../14-observability-debugging-and-operations.md)

**Question:** What testing and telemetry would you propose for a system-design solution?

**Concise answer:** Map tests to claims: unit tests for domain/state rules, widget tests for UI states/accessibility, adapter/contract tests for external schemas, database tests for transactions/migrations, and selected device/backend integration tests for real wiring. Define privacy-safe metrics for user outcomes, latency, failure categories, freshness/sync, and release/platform segmentation with owners/actions.

**Example:** For offline edits, test local entity+outbox atomicity, duplicate retry, account switch, migration, conflict, and UI pending state; observe sync success/failure rates without sending record content.

**Trade-off / misconception:** A diagram without validation or operations is incomplete. More telemetry is not inherently better if it is noisy, unowned, or privacy-invasive.

**Follow-up:** Which failure would you deliberately inject before broad rollout?

## SYS-024 — Version compatibility and rollout

**Tags:** `system-design` `delivery` `senior`
**Expected depth:** 4 minutes
**Related:** [Release and rollout](../../13-build-release-and-devops.md), [rollout lab](../../deep-dives/production/03-build-release-and-rollout-lab.md)

**Question:** How do you account for old clients in a mobile system design?

**Concise answer:** Assume versions coexist. Prefer additive API/schema changes, support migration windows, test old/new client behaviors, use safe defaults and gradual feature exposure, and define mitigation when a binary cannot be instantly rolled back. Keep server authorization and data integrity independent of client flags.

**Example:** Backend accepts old and new sync payloads while a new client feature is gradually enabled; local database migration preserves prior records and a server-side safe path remains available.

**Trade-off / misconception:** A feature flag cannot change code already installed or guarantee config availability. Compatibility is part of API, storage, and operational design.

**Follow-up:** What would you do if only the new client schema has a data-loss defect?

## SYS-025 — Scale a design as users and data grow

**Tags:** `system-design` `scalability` `advanced`
**Expected depth:** 5 minutes
**Related:** [Capacity and reliability](../../15-scalability-and-system-design.md)

**Question:** How do you evolve a working mobile feature when volume increases substantially?

**Concise answer:** Measure the bottleneck before adding complexity. Inspect server/API latency and errors, payload/data size, client CPU/memory/network, cache hit rate, database queries, and queue/backpressure. Improve the constraining layer—pagination, indexes, coalescing, CDN, bounded concurrency, partitioning, or service decomposition—while preserving contracts and observability.

**Example:** If image transfer dominates feed latency, resizing/CDN/cache behavior may matter more than splitting the Flutter app into packages; if DB writes bottleneck sync, batch bounded transactions and inspect indexes.

**Trade-off / misconception:** “Use microservices” or “add a cache” is not a diagnosis. Each solution introduces consistency, invalidation, operational, or team costs.

**Follow-up:** What measurements would convince you the bottleneck is client-side rather than server-side?

## SYS-026 — Team and module boundaries

**Tags:** `system-design` `architecture` `senior`
**Expected depth:** 4 minutes
**Related:** [Architecture and modularization](../../09-architecture-and-modularization.md), [architecture interview questions](05-architecture-and-modularization.md)

**Question:** How do team structure and release ownership affect mobile architecture?

**Concise answer:** Organize boundaries around capabilities and ownership, make public contracts explicit, prevent uncontrolled dependency cycles, and ensure CI/build/test ownership follows the graph. Extract packages when they enable independent change/reuse/build feedback enough to justify tooling and compatibility cost.

**Example:** Several teams can own feature packages behind stable APIs in a monorepo, with app-level composition coordinating workflows and CI testing changed packages plus dependents.

**Trade-off / misconception:** One package per team does not create true independence if shared APIs, app release, or backend changes still require synchronized coordination.

**Follow-up:** How would you start improving boundaries in a monolith without halting feature delivery?

## SYS-027 — Choose the highest-risk deep dive

**Tags:** `system-design` `prioritization` `senior`
**Expected depth:** 4 minutes
**Related:** [Deep-dive method](../../15-scalability-and-system-design.md)

**Question:** How do you decide which part of a broad system prompt to explore in detail?

**Concise answer:** Rank risks by user impact, likelihood, uncertainty, irreversibility, and architectural leverage. Deep-dive the area that could invalidate the design—often data consistency, payment idempotency, offline conflict, privacy, lifecycle, or platform capability—rather than explaining every component equally.

**Example:** For authenticated offline commerce, spend detail on uncertain payment outcomes and durable cart/order state before selecting a state-management library.

**Trade-off / misconception:** Discussing only the happy path hides senior-level failure judgment. Conversely, enumerating every imaginable failure without prioritization consumes time without clarifying the design.

**Follow-up:** What would make a low-probability failure deserve a deeper discussion?

## SYS-028 — Make trade-offs and non-goals explicit

**Tags:** `system-design` `decision-making` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Decision framework](../../15-scalability-and-system-design.md), [architecture styles](../../deep-dives/architecture/01-architecture-styles-and-evolution.md)

**Question:** How do you present trade-offs without sounding indecisive?

**Concise answer:** State the goal and constraint, compare a small number of plausible alternatives against it, choose one for the current assumptions, and identify the cost, residual risk, non-goal, and evidence that would trigger revisiting the decision.

**Example:** “We’ll use cursor-paginated HTTP refresh rather than a persistent socket because a 30-second freshness target is acceptable and background battery matters; if collaboration latency tightens, we’ll evaluate foreground events plus cursor reconciliation.”

**Trade-off / misconception:** Listing alternatives without choosing does not demonstrate judgment. Presenting one choice as universally best ignores requirements.

**Follow-up:** How would you defend a simple first version to a stakeholder asking for future-proofing?

## SYS-029 — Design graceful degradation

**Tags:** `system-design` `reliability` `advanced`
**Expected depth:** 4 minutes
**Related:** [Reliability and failure modes](../../15-scalability-and-system-design.md)

**Question:** What does graceful degradation mean for a mobile feature?

**Concise answer:** Preserve useful, safe user outcomes when optional dependencies fail, while clearly representing stale, pending, partial, or unavailable state. Bound retries and resource use; never imply a critical server action succeeded without confirmation.

**Example:** A cached feed remains readable during network failure, recommendations show a retry state, but a payment remains “pending confirmation” until the backend status is reconciled.

**Trade-off / misconception:** Showing stale data without indicating freshness can mislead. Degradation is not appropriate when stale or partial results could create safety, financial, or data-integrity harm.

**Follow-up:** Which parts of the feature are safe to degrade and which must fail closed?

## SYS-030 — Defend and revise your design under challenge

**Tags:** `system-design` `communication` `senior`
**Expected depth:** 4 minutes
**Related:** [System-design interview questions](../../15-scalability-and-system-design.md), [senior engineering practice](../../deep-dives/production/05-senior-engineering-practice-lab.md)

**Question:** How should you respond when an interviewer introduces a new constraint that breaks your initial design?

**Concise answer:** Acknowledge which assumption changed, identify affected components/invariants, explain alternatives and new costs, and revise the diagram/plan transparently. Preserve constraints that still hold and call out unknowns to validate.

**Example:** “I assumed offline writes were out of scope. With durable offline edits, we need local transactional persistence, a versioned outbox, idempotent server operations, conflict UX, and migration tests; I would not just queue raw HTTP requests.”

**Trade-off / misconception:** Defending the first diagram at all costs is not confidence. Strong design is adaptable while remaining coherent and explicit about new complexity.

**Follow-up:** Which change would require revisiting the source-of-truth decision rather than just adding a component?

## SYS-031 — Close a design interview effectively

**Tags:** `system-design` `communication` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Practice rubric](../../15-scalability-and-system-design.md)

**Question:** What should your final summary contain?

**Concise answer:** Restate the essential requirements and assumptions, summarize core architecture/data ownership, call out the primary reliability/security/performance choices, name a key trade-off and non-goal, and state how you would test, monitor, roll out, and validate the next iteration.

**Example:** End a feed design with local-first reads and cursor reconciliation, bounded cache, account isolation, measured freshness target, tests for duplicates/offline/cursor expiry, and rollout monitoring for load/error/cache behavior.

**Trade-off / misconception:** Ending with only the diagram leaves the interviewer unsure what matters most or how the design behaves under failure.

**Follow-up:** If you had one more day after launch, what evidence would you gather first?

## SYS-032 — Full mock prompt: design an offline-first commerce app

**Tags:** `system-design` `mock-interview` `senior`
**Expected depth:** 35–45 minute practice round
**Related:** [Mobile system-design chapter](../../15-scalability-and-system-design.md), [networking/data questions](06-networking-and-data.md), [release/operations questions](10-release-and-operations.md)

**Prompt:** Design a Flutter commerce app where users browse a catalog, save a cart offline, place orders, and track order status. Assume Android and iOS, intermittent connectivity, and gradual client releases. The interviewer may add promotions, multiple accounts, or live order updates.

**Candidate deliverables:**

- Clarify user flows, scale, freshness, offline scope, account and payment expectations, and what backend components are in scope.
- State functional/non-functional priorities and assumptions.
- Draw Flutter feature/state/data layers, local database/cache, API/backend/payment boundary, and notification/realtime path if needed.
- Define catalog/cart/order data ownership, cursor/version/idempotency contracts, offline command behavior, and conflict/reconciliation policy.
- Walk through timeout-after-payment, account switch, process death, old client, and backend outage behavior.
- Include accessibility, privacy/security, test layers, telemetry, staged rollout, and recovery controls.

**Model answer outline:** Keep prices/inventory/payment/order confirmation authoritative on backend; allow local cached browsing and durable cart editing if product policy permits; represent pending operations locally with stable IDs; use idempotent order submission and status reconciliation; isolate account-scoped cache/outbox; use local DB transactions and schema migrations; fetch order history/status as canonical and use push/live events only as hints with cursor recovery; expose explicit loading/stale/pending/unknown states; test the risky paths and release through compatibility windows and monitored cohorts.

**Trade-off / misconception:** Do not claim offline order placement is fully confirmed without backend acceptance. Decide whether “place order offline” is a queued intent or an actual order and communicate that accurately to users.

**Debrief:** Did you ask enough high-value questions, draw a traceable system, prioritize one or two risks, include mobile lifecycle, and explain what evidence would change the design?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). For case studies, record your diagram, time spent, assumptions, follow-up responses, and feedback from a mock interviewer.

| ID | Score | Evidence / next action |
|---|---:|---|
| SYS-001–008 |  |  |
| SYS-009–016 |  |  |
| SYS-017–024 |  |  |
| SYS-025–032 |  |  |
