# Interview Collection 06 — Networking and Data

> **Practice rule:** Treat every remote response as untrusted and every network operation as fallible, delayed, duplicable, and potentially obsolete. A senior answer explains the contract, ownership, failure/recovery policy, compatibility, observability, and user-visible behavior—not just which HTTP package is used.

## NET-001 — Trace a request through a Flutter app

**Tags:** `networking` `architecture` `beginner`
**Expected depth:** 3 minutes
**Related:** [Networking foundations](../../07-networking-serialization-and-caching.md), [HTTP lifecycle and resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** Walk through a user action that loads remote data. Where should each responsibility live?

**Concise answer:** The widget sends intent to feature/state logic; a repository or query boundary coordinates data policy; an API/transport adapter builds and sends the request; a parser validates the wire response; mapping produces app-facing data/failures; state is updated and UI renders an actionable outcome. Small apps can combine layers, but raw transport and JSON concerns should not leak into widgets.

**Example:** A product page asks `ProductRepository.load(id)`. The API adapter issues `GET`, the DTO parser validates fields, the mapper creates a `Product`, the repository decides whether cached data is available, and the controller exposes loading/data/error state.

**Trade-off / misconception:** More classes do not guarantee a good boundary. Keep the path traceable and add seams where they protect policy, testability, or external change.

**Follow-up:** Which layer should decide whether stale cached content remains visible after a refresh failure?

## NET-002 — HTTP errors versus transport and contract failures

**Tags:** `http` `error-modeling` `beginner`
**Expected depth:** 4 minutes
**Related:** [Typed failures and HTTP lifecycle](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** Why is an HTTP status code not a complete request failure model?

**Concise answer:** A request can fail before a response due to DNS, TLS, connectivity, timeout, or cancellation. It can receive an HTTP error, malformed payload, or syntactically valid payload that violates the endpoint/domain contract. Classify these outcomes at the data boundary and translate expected cases into stable application errors.

**Example:** Distinguish `RequestTimedOut`, `AuthenticationRequired`, `RateLimited(retryAfter)`, `InvalidPayload`, and an unexpected server failure. The UI can offer different recovery actions without understanding a transport package's exception classes.

**Trade-off / misconception:** Mapping every exception to “network error” hides authorization, validation, and programming failures. Conversely, exposing raw server text or exception messages can leak sensitive information and produce poor UX.

**Follow-up:** How would you represent user cancellation so it is not reported as an application crash?

## NET-003 — Configure timeouts and operation budgets

**Tags:** `http` `reliability` `intermediate`
**Expected depth:** 4 minutes
**Related:** [HTTP lifecycle and resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** How do you choose timeouts for a mobile request?

**Concise answer:** Define finite connect/send/receive or overall operation budgets based on user expectations, operation type, server behavior, and retry policy. Propagate cancellation and decide what the feature does when the budget expires. Avoid a retry policy that can exceed the user-visible total deadline.

**Example:** A type-ahead search should have a short response budget and be superseded by newer input; a large upload may have a longer transfer budget, progress reporting, resumability, and explicit user cancellation.

**Trade-off / misconception:** One timeout value for every endpoint is rarely appropriate. A timeout does not prove the server did not complete a write; the client may have lost the response after the server committed it.

**Follow-up:** Why does a client timeout on a payment request require special treatment?

## NET-004 — Cancellation and obsolete requests

**Tags:** `http` `async` `lifecycle` `intermediate`
**Expected depth:** 4 minutes
**Related:** [HTTP lifecycle and resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [Dart async/concurrency](../../02-dart-advanced-and-concurrency.md)

**Question:** How should cancellation work when a user leaves a screen or changes a search query?

**Concise answer:** Give cancellation to the owner whose work is no longer needed and propagate it through state/repository/API/transport where supported. Also guard publication: cancellation can be best-effort, and an old future may still complete. Use request identity or a generation token to prevent obsolete results from replacing current state.

**Example:** A search controller increments `queryGeneration`; each request captures its generation and only applies results if that value is still current. Disposing the route also cancels its timer/subscription/request when the client supports cancellation.

**Trade-off / misconception:** Canceling a client future does not necessarily undo server-side work. Never treat local cancellation as transaction rollback.

**Follow-up:** What should happen if an old request succeeds after the user has logged out?

## NET-005 — Where should failures be mapped?

**Tags:** `networking` `architecture` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Networking error mapping](../../07-networking-serialization-and-caching.md), [HTTP failure model](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** How do you translate transport failures into errors a feature can handle?

**Concise answer:** Preserve low-level causes and safe diagnostic context at the adapter boundary, map expected protocol/transport outcomes into typed failures, and let feature logic decide recovery and UI semantics. Do not make widgets inspect HTTP status codes or plugin-specific exceptions.

**Example:** HTTP 404 for a product lookup could become `ProductNotFound`; a 401 can trigger the session policy; malformed required fields become `InvalidPayload`; an unexpected 5xx remains observable and may have a retry affordance.

**Trade-off / misconception:** Converting all errors to `null` erases the difference between absent data, invalid data, and failed requests. Avoid catching programming errors as if they were ordinary offline outcomes.

**Follow-up:** Should a 404 be modeled as an exception or a successful “not found” result?

## NET-006 — Coordinate concurrent token refresh

**Tags:** `http` `authentication` `concurrency` `senior`
**Expected depth:** 5 minutes
**Related:** [Coordinated token refresh](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [Security and privacy](../../12-security-and-privacy.md)

**Question:** Several requests receive 401 at once. How do you prevent a refresh storm and replay safely?

**Concise answer:** Coordinate refresh through one in-flight refresh operation per session; concurrent callers await the same result. Retry an original request at most once when the contract says it is safe, with updated credentials. If refresh fails or the session changes, stop replaying and transition authentication state consistently.

**Example:** Request A and B both receive 401; A starts refresh and stores a shared future, B awaits it. On success they may each retry once using the new token; on failure both receive the same session-expired outcome.

**Trade-off / misconception:** Blindly replaying every request after refresh can duplicate writes, loop forever, or replay under a different user. Exclude refresh endpoints and bind work to a session generation.

**Follow-up:** What if the refresh succeeds after the user has explicitly logged out?

## NET-007 — Design a safe retry policy

**Tags:** `http` `resilience` `intermediate`
**Expected depth:** 5 minutes
**Related:** [Retries, timeouts, and idempotency](../../07-networking-serialization-and-caching.md), [HTTP lifecycle and resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** Which requests should be retried, and how?

**Concise answer:** Retry only failures likely to be transient and operations safe to repeat under the server contract. Bound attempts and total time, use exponential backoff with jitter, respect server guidance such as `Retry-After`, and avoid retrying validation/auth failures unchanged. Writes need idempotency support or another deduplication contract.

**Example:** A read can often retry a transient connection reset; a create-order request should use a stable idempotency key so a repeated delivery does not create a second order.

**Trade-off / misconception:** HTTP method alone is not enough to prove application-level safety. A nominal `GET` can be misused by a backend; a write can be safely retried if the endpoint defines idempotent operation identity.

**Follow-up:** How do retries from the client, proxy, and backend combine during an outage?

## NET-008 — Idempotency and uncertain write outcomes

**Tags:** `http` `data-integrity` `senior`
**Expected depth:** 4 minutes
**Related:** [Idempotency and retries](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [persistence and synchronization](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** The client times out after submitting a write. How can it safely determine whether to retry?

**Concise answer:** A timeout leaves the outcome uncertain. Use a server-supported idempotency key or client operation ID that the server deduplicates, then retry/query using the same identity according to the API contract. Preserve the operation identity across app restarts if it is a durable offline command.

**Example:** A checkout submission creates one `operationId`; every retry carries that same idempotency key. The backend returns the original result for duplicate submissions rather than charging twice.

**Trade-off / misconception:** Generating a new key for each retry defeats deduplication. A client-side button disable reduces accidental taps but cannot guarantee exactly-once delivery across networks/process death.

**Follow-up:** What retention and payload-matching rules should the server define for idempotency keys?

## NET-009 — Interceptors and middleware

**Tags:** `http` `cross-cutting` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Middleware and interceptors](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** What belongs in an HTTP interceptor, and what should remain explicit in feature/repository logic?

**Concise answer:** Cross-cutting transport behavior such as request IDs, current auth headers, safe timing/status telemetry, and transport mapping can fit middleware. Product-specific retry eligibility, cache policy, operation identity, and user-visible recovery need endpoint/feature semantics and should not be hidden in a global interceptor.

**Example:** An interceptor may attach a correlation ID and sanitized duration; a repository decides whether a create-order operation can be retried with its idempotency key.

**Trade-off / misconception:** Middleware order affects behavior. Unconditional logging, token refresh, retries, or body mutation can leak data, create loops, or silently change request semantics.

**Follow-up:** How would you test interceptor ordering and prove credentials are redacted from logs?

## NET-010 — REST semantics and API contract design

**Tags:** `http` `rest` `intermediate`
**Expected depth:** 4 minutes
**Related:** [REST, GraphQL, and gRPC](../../deep-dives/networking/03-rest-graphql-and-grpc.md)

**Question:** What makes an API operation safe or idempotent, and why should a mobile client care?

**Concise answer:** A safe operation is intended not to change server state; an idempotent operation has the same intended effect when repeated. These semantics guide retries, caching, and user recovery, but must be defined by the actual endpoint contract rather than guessed from its URL.

**Example:** Repeating “set notification preference to enabled” can be idempotent; “increment balance” is not naturally idempotent unless the operation has a stable deduplication key.

**Trade-off / misconception:** Idempotent does not mean a response is byte-for-byte identical or that no logs/metadata change. Understand application effects and conditional request semantics.

**Follow-up:** How do ETags or conditional updates help avoid overwriting a newer server version?

## NET-011 — Compare REST, GraphQL, and gRPC

**Tags:** `protocols` `api-design` `senior`
**Expected depth:** 5 minutes
**Related:** [REST/GraphQL/gRPC comparison](../../deep-dives/networking/03-rest-graphql-and-grpc.md)

**Question:** How would you choose among REST, GraphQL, and gRPC for a mobile product?

**Concise answer:** Compare client data-shape needs, interoperability, caching, schema/tooling ownership, streaming, proxy/platform support, operational observability, and team capability. REST is often pragmatic for resource APIs; GraphQL can help flexible related-field selection with schema/query governance; gRPC offers typed RPC and streaming where toolchain and deployment support it.

**Example:** A multi-client commerce API with cacheable resources may fit REST; a data-heavy screen composed from many teams may benefit from GraphQL; a controlled first-party service with typed streaming needs may consider gRPC after validating Flutter/web/proxy support.

**Trade-off / misconception:** Protocol choice alone does not guarantee performance or clean architecture. Benchmark representative flows and include server execution, payload, connection setup, codegen, and operational costs.

**Follow-up:** How does the choice change if the same app must support Flutter web behind a corporate proxy?

## NET-012 — Validate responses at a trust boundary

**Tags:** `serialization` `validation` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Serialization and contract evolution](../../deep-dives/networking/04-serialization-and-contract-evolution.md), [networking foundations](../../07-networking-serialization-and-caching.md)

**Question:** What validation is required after JSON decoding?

**Concise answer:** JSON decoding establishes syntax and dynamic shape, not that fields have correct types, satisfy the wire contract, or obey domain invariants. Validate required fields and representations at the boundary, then map to app-facing values with explicit handling for recoverable optional data.

**Example:** `jsonDecode` can produce a map whose `id` is an integer even when the app requires a non-empty string. Reject or classify that payload instead of letting `dynamic` travel into widgets.

**Trade-off / misconception:** Permissive defaults can keep a screen rendering while silently corrupting meaning. Be tolerant of genuinely optional/additive data but strict about fields required for safe domain behavior.

**Follow-up:** Which malformed fields can be safely defaulted, and which must fail the operation?

## NET-013 — Forward and backward contract compatibility

**Tags:** `serialization` `compatibility` `senior`
**Expected depth:** 5 minutes
**Related:** [Contract evolution](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** How do you evolve an API while old app versions remain installed?

**Concise answer:** Assume client and server versions overlap. Prefer additive compatible changes, keep old fields/semantics during a migration window, avoid changing meaning or nullability unexpectedly, and coordinate deprecation/removal with usage data and release policy. Clients should handle unknown optional fields and define unknown enum behavior.

**Example:** Add `deliveryInstructions` as optional, let older clients ignore it, and only make it required after supported clients and server rollout can guarantee its presence—or keep a safe explicit fallback.

**Trade-off / misconception:** “We released the app update” does not mean all devices updated. Backend changes must account for installed clients, staged rollouts, offline devices, and rollback.

**Follow-up:** How should a client handle a new enum value that it does not recognize?

## NET-014 — Unknown fields, enums, and defaults

**Tags:** `serialization` `robustness` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Safe parsing and unknown values](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** Should unknown values be rejected, ignored, or mapped to `unknown`?

**Concise answer:** Decide based on whether the value is optional, whether safe behavior exists, and whether ignoring it could violate security or business rules. Unknown additive fields are often ignorable; unknown enum values may map to an explicit `unknown` state for display-safe behavior, but critical commands/statuses may need to fail closed.

**Example:** An unknown product badge can be omitted while the rest of the product renders; an unknown payment settlement state should not be treated as `paid` or silently ignored if that would permit fulfillment.

**Trade-off / misconception:** Forward compatibility is not “accept everything.” Parsing should preserve safety and make unsupported critical behavior observable.

**Follow-up:** What telemetry can help detect new enum values without logging sensitive payloads?

## NET-015 — Generated versus handwritten serialization

**Tags:** `serialization` `tooling` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Serialization strategies](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** When do you choose generated serialization code?

**Concise answer:** Use handwritten parsing when the number and complexity of models are small and custom validation is clearer. Generated serialization can improve consistency and reduce boilerplate across larger schemas, but requires pinned generators, reproducible builds, reviewed null/enum/default behavior, and tests.

**Example:** For a small login response with strict validation, a short handwritten parser may be easiest to audit. For hundreds of nested API DTOs, code generation can reduce drift if CI verifies generation and schema compatibility.

**Trade-off / misconception:** Generated code is not automatically correct or a domain model. Keep business invariants and mapping policy outside generated files.

**Follow-up:** Should generated files be committed or created in CI, and what factors decide?

## NET-016 — DTO, domain, and persistence mappings

**Tags:** `architecture` `data-modeling` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Wire DTOs versus domain models](../../deep-dives/networking/04-serialization-and-contract-evolution.md), [persistence and sync](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** Why might an app use separate API, domain, and local database models?

**Concise answer:** They represent different contracts and evolve for different reasons: wire format, business meaning/invariants, and storage/query/sync needs. Map at boundaries when that separation protects policy or compatibility; reuse a simple immutable type when separate representations add no value.

**Example:** An API `priceMinorUnits` plus `currencyCode` can map to a validated domain `Money`; the local row may additionally track account ID and server revision for sync.

**Trade-off / misconception:** Mapping every field through several identical classes adds maintenance. Exposing backend DTOs throughout a complex offline domain can instead spread schema changes everywhere.

**Follow-up:** Where should conversion failures be surfaced and tested?

## NET-017 — Offset, page, and cursor pagination

**Tags:** `pagination` `api-design` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Pagination foundations](../../07-networking-serialization-and-caching.md), [REST/GraphQL/gRPC pagination](../../deep-dives/networking/03-rest-graphql-and-grpc.md)

**Question:** Compare offset/page pagination with cursor pagination.

**Concise answer:** Offset/page pagination is simple and supports arbitrary page positions, but concurrent inserts/deletes can shift boundaries and large offsets may be costly. Cursor pagination continues from an opaque position and often behaves better for evolving ordered feeds, but requires stable ordering and careful cursor invalidation.

**Example:** A chronological feed cursor can encode `(createdAt, id)` as a stable tie-break; a cursor should be treated as an API token, not reconstructed by the client unless the contract says so.

**Trade-off / misconception:** Cursors do not eliminate duplicates, deleted items, or stale sort keys. The client still needs end-of-list, refresh, overlap, and filter-change policies.

**Follow-up:** What should happen to a cursor when the user changes sort order or account?

## NET-018 — Coordinate concurrent requests and partial failure

**Tags:** `http` `concurrency` `senior`
**Expected depth:** 4 minutes
**Related:** [Request coordination and resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** A screen loads profile, recommendations, and notifications. Should requests be sequential or parallel?

**Concise answer:** Run independent requests concurrently to reduce latency; sequence only true dependencies. Define whether the screen requires all-or-nothing success or can show partial sections with independent loading/errors. Bound concurrency and apply cancellation/lifecycle policies to work no longer needed.

**Example:** Profile and recommendations may load in parallel; recommendations may be omitted with a local retry section if profile succeeds. A payment confirmation flow may require a stricter coordinated outcome.

**Trade-off / misconception:** Parallelism can increase load and produce partial/stale combinations. `Future.wait` behavior alone does not define product-level partial failure or cancellation semantics.

**Follow-up:** How would you keep one failed section from replacing the whole page with an error?

## NET-019 — Cache validators and freshness

**Tags:** `http` `caching` `intermediate`
**Expected depth:** 4 minutes
**Related:** [HTTP caching foundations](../../07-networking-serialization-and-caching.md), [server-state questions](03-state-management-and-server-state.md)

**Question:** What is the difference between a cached response and a fresh response?

**Concise answer:** A cache stores data; freshness policy decides whether it can be used without revalidation. Define age/validation behavior, stale display, invalidation, user/account scope, and size limits. HTTP validators such as ETag can allow conditional revalidation without retransmitting an unchanged body when the server supports it.

**Example:** Store an ETag with a catalog response; send `If-None-Match` on refresh; a not-modified response updates validation time while retaining the cached representation.

**Trade-off / misconception:** A cache is not automatically authoritative or safe for user-specific data. Coordinate HTTP caching with repository/server-state caches so different layers do not contradict each other.

**Follow-up:** How would you invalidate cached data after a mutation or logout?

## NET-020 — Choose a realtime transport

**Tags:** `realtime` `protocols` `senior`
**Expected depth:** 5 minutes
**Related:** [Realtime communication and synchronization](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** Compare polling, long polling, SSE, WebSocket, and push notifications for a mobile feature.

**Concise answer:** Start with latency, directionality, durability, foreground/background, delivery recovery, battery, and server-scale requirements. Polling is simple for relaxed freshness; SSE is server-to-client streaming; WebSocket supports bidirectional sessions; push can notify while backgrounded but is best-effort. Durable state still needs an authoritative fetch/history path.

**Example:** A support chat may use WebSocket while foregrounded, push as a wake-up hint, and HTTP history/cursor reconciliation after reconnect.

**Trade-off / misconception:** “Realtime” does not imply guaranteed delivery or continuous mobile background connectivity. Choose the least complex mechanism that meets measured product requirements.

**Follow-up:** Which requirements would make periodic refresh preferable to an always-open socket?

## NET-021 — Reconnect state machine and backoff

**Tags:** `realtime` `resilience` `advanced`
**Expected depth:** 5 minutes
**Related:** [Reconnect state machine](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** How do you make a realtime connection resilient to mobile network changes?

**Concise answer:** Model connection states explicitly, distinguish intentional close, transient loss, auth failure, and protocol failure, and retry transient failures with capped exponential backoff plus jitter. Bound attempts by lifecycle/session policy, renew auth as defined, resubscribe, then recover missed data from a cursor or snapshot.

**Example:** On network loss, transition `connected -> waitingToRetry`; when the app resumes, reconnect with jitter, authenticate, send last acknowledged sequence, and request recovery for any gap.

**Trade-off / misconception:** A connectivity plugin reporting “online” is only a hint; DNS, captive portals, TLS, or the service can still fail. Resetting backoff immediately at TCP connect may create a rapid failure loop.

**Follow-up:** Which close/failure codes should stop retries and require user/session action?

## NET-022 — Duplicated, reordered, and missed realtime events

**Tags:** `realtime` `consistency` `senior`
**Expected depth:** 5 minutes
**Related:** [Event identity, ordering, and gaps](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** What delivery assumptions should a mobile client make about realtime events?

**Concise answer:** Design for duplicates, disconnections, gaps, and possibly reordering unless the server contract guarantees otherwise. Give durable events stable IDs or sequence/cursor values, apply idempotently, detect gaps, and reconcile from an authoritative snapshot/history endpoint.

**Example:** Store the last applied sequence per conversation; ignore a duplicate event ID, apply the next sequence, and request missing events if a later sequence arrives first.

**Trade-off / misconception:** A socket being connected does not prove the local data is complete. Event deduplication alone cannot recover a missed event.

**Follow-up:** When should the client persist an acknowledgement/cursor relative to applying an event locally?

## NET-023 — App lifecycle and background networking

**Tags:** `realtime` `flutter` `platform` `senior`
**Expected depth:** 4 minutes
**Related:** [Realtime lifecycle](../../deep-dives/networking/02-realtime-communication-and-sync.md), [Lifecycle and process death](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** Can a Flutter app rely on a WebSocket or timer to keep syncing in the background?

**Concise answer:** No universal guarantee exists. Mobile OSes suspend or terminate apps and constrain background execution. Design foreground connections to pause/resume appropriately, persist durable work, use platform-supported background mechanisms where justified, and reconcile on resume/process restart. Push is a best-effort signal, not a durable queue.

**Example:** A chat client closes or lets the OS suspend its foreground socket, then refreshes conversation history from the last durable cursor on resume.

**Trade-off / misconception:** A Dart timer, isolate, or open socket does not override OS lifecycle and battery policy. Validate behavior on target platforms and versions.

**Follow-up:** What information must survive process death to safely resume synchronization?

## NET-024 — Define offline-first behavior

**Tags:** `offline` `data-architecture` `senior`
**Expected depth:** 5 minutes
**Related:** [Persistence and offline-first](../../08-persistence-and-offline-first.md), [persistence/synchronization lab](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** What does offline-first mean beyond “cache the last response”?

**Concise answer:** Define a local read/write contract, durable source of truth for supported flows, freshness and synchronization policy, conflict behavior, process-death recovery, account isolation, and UI indication of pending/failed sync. Offline capability is a product behavior, not just a database choice.

**Example:** A note edit is committed locally and shown immediately; a durable outbox command syncs later; the UI marks it pending until acknowledged and exposes conflict resolution if the server changed the same record.

**Trade-off / misconception:** Cached reads do not imply safe offline writes. A local-first write needs transactional persistence, retry/dedup semantics, and clear conflict ownership.

**Follow-up:** Which product requirements would argue for stale-read support but not offline writes?

## NET-025 — Transactional outbox and durable commands

**Tags:** `offline` `transactions` `advanced`
**Expected depth:** 5 minutes
**Related:** [Transactional outbox](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** How do you prevent a local edit from appearing saved while its sync command is lost?

**Concise answer:** In one local database transaction, persist both the updated local entity and a durable outbox operation. A worker sends pending operations with stable operation IDs, records attempts/backoff, applies acknowledgements idempotently, and never holds the database transaction open across network I/O.

**Example:** Update a note to `pendingSync` and insert an outbox row containing operation ID, account ID, payload, base revision, and retry metadata in the same transaction.

**Trade-off / misconception:** Writing the row first and sending immediately without durable state can lose the operation on process death. The outbox provides at-least-once delivery behavior; server-side idempotency and client acknowledgment handling prevent duplicate effects.

**Follow-up:** How would you recover an outbox item stuck in an in-progress state after a crash?

## NET-026 — Conflict resolution strategies

**Tags:** `offline` `consistency` `advanced`
**Expected depth:** 5 minutes
**Related:** [Conflict handling](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** Two devices edit the same record offline. How do you resolve the conflict?

**Concise answer:** Choose from server-wins, client-wins, field-level merge, version/revision rejection with user resolution, or domain-specific merge based on data semantics and loss impact. Carry a base revision/version and make conflict outcomes visible and testable.

**Example:** Independent checklist items may merge by item ID, while concurrent edits to a legal document may require preserving both versions and asking the user rather than silently choosing the newest timestamp.

**Trade-off / misconception:** Last-write-wins by device clock can be wrong because clocks drift and data fields have different semantics. CRDTs are useful for certain concurrent structures but add modeling and operational complexity.

**Follow-up:** What should happen to the local outbox operation after the server rejects its base revision?

## NET-027 — Choose persistence by access pattern and guarantees

**Tags:** `persistence` `data-modeling` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Persistence foundations](../../08-persistence-and-offline-first.md), [storage and transactions](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** How would you choose between preferences, a relational database, a document store, files, and secure storage?

**Concise answer:** Start with data semantics, query patterns, durability, transaction needs, data volume, migrations, platform support, and threat model. Preferences suit small settings; relational stores suit indexed relationships/transactions; file storage suits large media; secure key stores suit small secrets, not general application records.

**Example:** Store a user preference as a small key-value value, messages in a queryable transactional database, downloaded video as a file with metadata, and a refresh credential in the platform secure store according to the threat model.

**Trade-off / misconception:** Package popularity or one benchmark is not enough. Verify encryption, backup/restore, migration guarantees, query behavior, and supported platforms.

**Follow-up:** Why should a token not be stored in an ordinary preferences file?

## NET-028 — Schema migrations on installed devices

**Tags:** `persistence` `migration` `senior`
**Expected depth:** 5 minutes
**Related:** [Persistence migrations](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** How do you safely evolve a local database schema in a shipped app?

**Concise answer:** Version the schema, write deterministic ordered migrations, test from each supported prior schema, preserve data invariants, and plan for interrupted migration, device storage limits, rollback, and mixed app/backend versions. Prefer expand/backfill/contract when compatibility windows require it.

**Example:** Add a nullable column first, ship code that reads old/new shapes, backfill in bounded restart-safe work if needed, and remove the old representation only when rollout and rollback policy permit.

**Trade-off / misconception:** Testing only a fresh database misses upgrade paths. Users can skip several app releases, so migration paths may need to support more than the immediately previous schema.

**Follow-up:** How would you recover if a migration fails after partially transforming user data?

## NET-029 — Sync cursors and transactional consistency

**Tags:** `offline` `synchronization` `advanced`
**Expected depth:** 5 minutes
**Related:** [Sync cursor and transactions](../../deep-dives/networking/06-persistence-and-sync-lab.md), [realtime gap recovery](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** When is it safe to advance a synchronization cursor?

**Concise answer:** Only after all changes covered by that cursor are durably applied, ideally in the same local transaction as the cursor update. If the app crashes before commit, replay is safe; if it advances first, records can be permanently skipped.

**Example:** Apply a batch of server changes and update `lastSyncCursor` in one transaction. If a duplicate batch is replayed, stable IDs/revisions make applying it idempotent.

**Trade-off / misconception:** A timestamp cursor can miss records with equal timestamps or clock inconsistencies. Use the server's documented cursor/sequence semantics and test interruption at transaction boundaries.

**Follow-up:** How should the client handle a cursor the server has expired or invalidated?

## NET-030 — Account isolation and data cleanup

**Tags:** `persistence` `privacy` `senior`
**Expected depth:** 4 minutes
**Related:** [Persistence and synchronization](../../deep-dives/networking/06-persistence-and-sync-lab.md), [Security and privacy](../../12-security-and-privacy.md)

**Question:** How do you prevent one signed-in account from seeing or syncing another account's cached data?

**Concise answer:** Scope records, caches, requests, outbox work, and realtime subscriptions by account/session identity. On switch/logout, stop old work, invalidate or isolate account-scoped state, prevent late old-session responses from publishing, and apply explicit retention/deletion policy.

**Example:** Include `accountId` in local data keys and outbox rows; capture a session generation per request and reject results if the active account changes before completion.

**Trade-off / misconception:** Clearing only the visible widget state is insufficient if shared databases, caches, background workers, or pending commands still contain prior-account data.

**Follow-up:** Which data should be deleted on logout versus retained as encrypted user-owned offline data?

## NET-031 — Test network and synchronization behavior deterministically

**Tags:** `testing` `networking` `senior`
**Expected depth:** 5 minutes
**Related:** [HTTP resilience tests](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [persistence deterministic tests](../../deep-dives/networking/06-persistence-and-sync-lab.md), [testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do you test retries, token refresh, offline sync, and out-of-order responses without flaky tests?

**Concise answer:** Inject transport/repository, clock, ID generator, and scheduler boundaries. Use controlled fakes/completers or a deterministic test server to force timeouts, duplicate responses, delayed/out-of-order completion, and process-restart states. Assert public outcomes and durable invariants; add adapter/integration tests for real protocol/database semantics.

**Example:** Start two requests, make both receive 401, hold one refresh completer, assert only one refresh starts, then complete it and verify each eligible request retries once. For sync, crash/reopen after local commit and verify the outbox command remains.

**Trade-off / misconception:** Real sleeps and uncontrolled public network calls create slow, flaky tests. Pure mocks cannot prove the HTTP adapter, server contract, or database transaction behavior.

**Follow-up:** Which scenarios belong in a fast unit test versus device/backend integration coverage?

## NET-032 — Network observability without leaking data

**Tags:** `observability` `privacy` `senior`
**Expected depth:** 4 minutes
**Related:** [Networking observability](../../07-networking-serialization-and-caching.md), [observability and incident operations](../../14-observability-debugging-and-operations.md)

**Question:** What network telemetry helps diagnose production failures while protecting users?

**Concise answer:** Capture sanitized endpoint templates, method, duration, outcome/status category, retry count, timeout/cancellation, app version, and correlation IDs where appropriate. Redact credentials, tokens, personal query parameters, and sensitive bodies; set retention/access policy and verify redaction in tests.

**Example:** Record `GET /v1/orders/{id}` rather than a full URL containing a user identifier, plus a request correlation ID and categorized failure.

**Trade-off / misconception:** Logging every request/response body is not observability by default; it can create privacy, security, storage, and cost risks. Use sampled, scoped diagnostics with explicit redaction.

**Follow-up:** How would you investigate a rise in timeouts isolated to one app version or region?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record evidence such as a tested request policy, sync invariant, schema migration, or mock-interview feedback.

| ID | Score | Evidence / next action |
|---|---:|---|
| NET-001–008 |  |  |
| NET-009–016 |  |  |
| NET-017–024 |  |  |
| NET-025–032 |  |  |
