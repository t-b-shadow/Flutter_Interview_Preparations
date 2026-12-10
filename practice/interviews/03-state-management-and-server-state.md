# Interview Collection 03 — State Management and Server State

> **Practice rule:** First classify the state and its owner; then choose an implementation. In senior answers, discuss lifecycle, stale data, failure behavior, testing, and what the chosen library does *not* solve.

## STATE-001 — Where should state live?

**Tags:** `state` `ownership` `beginner`
**Expected depth:** 2 minutes
**Related:** [State management foundations](../../05-state-management-and-data-flow.md), [state modeling/ownership](../../deep-dives/state-management/00-state-modeling-and-ownership.md)

**Question:** How do you decide where a piece of state belongs?

**Concise answer:** Keep it close to the smallest set of consumers that must coordinate it, and choose an owner whose lifetime matches the state. I distinguish ephemeral widget state, feature/client state, session state, server-owned remote state, and durable local data.

**Example:** Password visibility can live in a widget; a multi-screen checkout draft may need feature scope; a remote product record needs a cache/freshness policy; an offline edit needs durable persistence.

**Trade-off / misconception:** “Global” is not a default solution for shared state. Broad scope increases coupling and stale/account-leak risk.

**Follow-up:** What questions would you ask before lifting state above a route?

## STATE-002 — `setState` versus a state-management package

**Tags:** `state` `Flutter` `beginner`
**Expected depth:** 2 minutes with a scenario
**Related:** [State management foundations](../../05-state-management-and-data-flow.md), [Flutter primitives/Provider](../../deep-dives/state-management/01-built-in-state-and-provider.md)

**Question:** Is `setState` inappropriate for a large app?

**Concise answer:** No. It is appropriate for local, short-lived state. I introduce a broader state mechanism when multiple consumers, async workflows, lifecycle ownership, testability, or team consistency justify it.

**Example:** A local expansion toggle stays in a widget; a shared account/session state likely needs a deliberate owner and exposure mechanism.

**Trade-off / misconception:** A package does not automatically improve architecture or performance. A poorly scoped global notifier can be worse than local state.

**Follow-up:** How would you reduce rebuild scope if a local `setState` affects too much UI?

## STATE-003 — Provider, Riverpod, BLoC/Cubit, and reducers

**Tags:** `state` `comparison` `senior`
**Expected depth:** 3–4 minutes; compare using requirements
**Related:** [Provider](../../deep-dives/state-management/01-built-in-state-and-provider.md), [Riverpod](../../deep-dives/state-management/02-riverpod.md), [BLoC/Cubit](../../deep-dives/state-management/03-bloc-and-cubit.md), [comparison lab](../../deep-dives/state-management/06-state-management-comparison-lab.md)

**Question:** How do you choose among common Flutter state-management approaches?

**Concise answer:** I compare state ownership/lifetime, async/error flow, rebuild granularity, dependency composition, test overrides, debugging needs, package/API stability, and team conventions. I use the least complex approach that makes the required transitions and ownership clear.

**Example:** A local form may use widget state; a feature with explicit event auditing may benefit from BLoC; provider/container composition may fit scoped dependencies; reducer architecture can fit when centralized immutable transitions are valuable.

**Trade-off / misconception:** None is universally best, and state-management libraries do not automatically provide correct server-cache invalidation or durable offline sync.

**Follow-up:** What feature would make you migrate from one approach to another, and how would you do it incrementally?

## STATE-004 — Model loading, refresh, empty, and failure

**Tags:** `state` `modeling` `intermediate`
**Expected depth:** 3 minutes and a state diagram
**Related:** [State modeling/ownership](../../deep-dives/state-management/00-state-modeling-and-ownership.md), [server state](../../deep-dives/state-management/05-server-state-and-query-caching.md)

**Question:** Why can one `isLoading` boolean be insufficient for a data screen?

**Concise answer:** It cannot express whether old data exists during refresh, whether a next page is loading, whether an error is partial/recoverable, or whether an empty result is success. Model valid states and retain data when product UX calls for stale-while-refresh behavior.

**Example:** `InitialLoading`, `Loaded(data, refreshing, nextPageState)`, and `InitialFailure` can distinguish initial load from refresh failure while retaining content.

**Trade-off / misconception:** More state variants are not automatically better; represent distinctions the UI/product actually needs and avoid contradictory flags.

**Follow-up:** How would you show a refresh error while preserving the previous successful content?

## STATE-005 — One-way data flow and side effects

**Tags:** `state` `architecture` `intermediate`
**Expected depth:** 2–3 minutes with a flow
**Related:** [State management foundations](../../05-state-management-and-data-flow.md), [architecture styles](../../deep-dives/architecture/01-architecture-styles-and-evolution.md)

**Question:** Explain unidirectional data flow in a Flutter feature.

**Concise answer:** User/system intent enters an owner such as a controller/notifier/BLoC; it performs or coordinates effects through dependencies; a state transition is emitted; the UI renders that state. This makes ownership and testable transitions explicit.

**Example:** `SearchSubmitted(query) -> repository.search(query) -> SearchLoaded/Error -> widget renders result`.

**Trade-off / misconception:** This does not require a large framework for every screen. Avoid network/navigation/analytics side effects inside `build`, which can run repeatedly.

**Follow-up:** How do you represent one-time effects like navigation or a snackbar without replaying them unexpectedly?

## STATE-006 — Server state versus client state

**Tags:** `server-state` `caching` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md)

**Question:** What makes server state different from client-owned feature state?

**Concise answer:** Server state is owned by a remote authority and may become stale or change elsewhere. It needs identity, freshness, retention, refetch/invalidation, pagination, retries, and account isolation. A local copy is a cache, not automatically the source of truth.

**Example:** Search text is client/UI state; product details fetched from an API are server state; a locally edited offline draft is durable user intent and needs separate sync policy.

**Trade-off / misconception:** A state-management library may expose async values but not define cache freshness or mutation reconciliation.

**Follow-up:** Which properties would you store in a query key for a user-specific feed?

## STATE-007 — Query keys and cache identity

**Tags:** `server-state` `cache-keys` `advanced`
**Expected depth:** 3 minutes with an example
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md)

**Question:** Why is query identity a correctness and security concern?

**Concise answer:** The cache key must include every input that changes the result: resource ID, filters, sort, pagination scope, locale/tenant/account where relevant. Missing dimensions can show stale/wrong data or leak one account's cached result into another session.

**Example:** `['orders', accountId, statusFilter, sortOrder]` is safer than a single global `['orders']` cache key when results are account/filter-specific.

**Trade-off / misconception:** Overly broad keys cause collisions; unstable object keys or unnecessary dimensions can prevent deduplication/cache reuse. Normalize identity deterministically.

**Follow-up:** What should happen to account-scoped query cache on logout or account switch?

## STATE-008 — Freshness, retention, and invalidation

**Tags:** `server-state` `cache-policy` `advanced`
**Expected depth:** 3 minutes; distinguish terms
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md), [networking/cache](../../07-networking-serialization-and-caching.md)

**Question:** Distinguish cache freshness, retention, and invalidation.

**Concise answer:** Freshness determines whether data is considered current and should refetch; retention determines how long unused data remains stored; invalidation marks data outdated after known changes/events. They are separate policies and should be chosen from product semantics.

**Example:** Keep a profile query in memory for navigation reuse, mark it stale after profile mutation, refetch on revisit, and evict after an idle retention window.

**Trade-off / misconception:** Increasing cache lifetime does not guarantee correctness; invalidating everything after every mutation can cause excess traffic and flicker.

**Follow-up:** How would you invalidate list and detail queries after updating one item?

## STATE-009 — Stale-while-revalidate

**Tags:** `server-state` `UX` `intermediate`
**Expected depth:** 2–3 minutes with failure behavior
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md)

**Question:** Explain stale-while-revalidate and when it is useful.

**Concise answer:** Render cached data immediately while a background request checks for newer data. It improves perceived responsiveness when stale content is acceptable, but the UI must communicate refresh/loading/error without misrepresenting stale information as confirmed current.

**Example:** Retain a feed during pull-to-refresh; if refresh fails, keep items and show a non-blocking stale/error indicator.

**Trade-off / misconception:** It is inappropriate when stale data could cause unsafe action (e.g. a balance/availability decision) unless freshness is clearly validated before the action.

**Follow-up:** How do you prevent an older in-flight refresh from replacing a newer result?

## STATE-010 — Request deduplication and cancellation

**Tags:** `server-state` `async` `advanced`
**Expected depth:** 3 minutes; distinguish correctness from optimization
**Related:** [HTTP lifecycle/resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [server state](../../deep-dives/state-management/05-server-state-and-query-caching.md)

**Question:** How do deduplication and cancellation differ in a query system?

**Concise answer:** Deduplication coalesces equivalent concurrent requests; cancellation asks obsolete work to stop. Both can save resources, but cancellation may be best-effort and shared requests can have multiple consumers. Correctness still requires query identity and stale-result protection.

**Example:** Two widgets requesting the same query key can share one fetch; a superseded typeahead query can be canceled if no other observer needs it.

**Trade-off / misconception:** Canceling because one screen disappears can break another observer; a canceled write may still have reached the server.

**Follow-up:** How would you manage ownership when two consumers share a request?

## STATE-011 — Optimistic updates and rollback

**Tags:** `server-state` `mutations` `advanced`
**Expected depth:** 3–4 minutes; walk through failure
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md), [HTTP resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** How do you implement an optimistic update safely?

**Concise answer:** Capture the prior state, apply the optimistic change, send an idempotent mutation, then reconcile with canonical server response. On failure, roll back or mark conflict using a policy that accounts for concurrent changes; invalidate/refetch if local reconciliation is uncertain.

**Example:** For a favorite toggle, store prior value and mutation ID, optimistically update one entity and affected list query, then confirm/rollback without overwriting a newer toggle.

**Trade-off / misconception:** Blind rollback to a whole old snapshot can erase a later successful update; serialize, version, or apply targeted patches.

**Follow-up:** How does your strategy change for a payment or irreversible command?

## STATE-012 — Pagination and infinite queries

**Tags:** `server-state` `pagination` `advanced`
**Expected depth:** 3 minutes with edge cases
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md), [HTTP resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** What race and consistency issues arise with paginated server state?

**Concise answer:** Prevent duplicate page loads, scope pages to query/filter/sort identity, handle refresh overlapping next-page fetch, deduplicate overlapping items by stable ID, and reject pages from obsolete query generations. Follow the server's cursor/order contract.

**Example:** If filter A's cursor response arrives after filter B is active, do not append it into B's list.

**Trade-off / misconception:** Offset pagination may shift under inserts; cursor pagination also needs a stable server ordering and does not by itself guarantee a snapshot.

**Follow-up:** What states do you model for initial load, refresh, append, append failure, and end-of-list?

## STATE-013 — Retry policy for queries and mutations

**Tags:** `server-state` `reliability` `advanced`
**Expected depth:** 3 minutes; discuss idempotency
**Related:** [HTTP lifecycle/resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md), [server state](../../deep-dives/state-management/05-server-state-and-query-caching.md)

**Question:** Should every failed query or mutation retry automatically?

**Concise answer:** No. Retry transient failures within a bounded attempt/deadline policy, use backoff/jitter and server guidance, and stop on cancellation/permanent errors. Queries are often replay-safe; mutations need idempotency/replay guarantees and may have uncertain outcomes after timeout.

**Example:** Retry a safe catalog GET on selected transient failures; do not blindly replay a payment POST after a timeout without a server idempotency contract.

**Trade-off / misconception:** A state library's default retry policy may not match product/backend semantics; multiple retry layers can multiply attempts.

**Follow-up:** How would you expose retry affordance and stale data after automatic retries are exhausted?

## STATE-014 — State races and latest-wins policy

**Tags:** `state` `async-race` `senior`
**Expected depth:** 3 minutes with deterministic test
**Related:** [Testing deterministic systems](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [comparison lab](../../deep-dives/state-management/06-state-management-comparison-lab.md)

**Question:** How do you prevent stale async work from overwriting current feature state?

**Concise answer:** Define ownership/order semantics, tag work with a request generation/query identity or version, cancel obsolete work where safe, and validate that the response is still current before committing it. Test out-of-order success and late error using controlled completers.

**Example:** Start A then B; complete B then A; assert B remains visible and A's late exception does not replace its success.

**Trade-off / misconception:** Cancellation alone may be unsupported, too late, or unsafe for shared operations. A loading boolean does not represent request identity.

**Follow-up:** What if A and B are distinct user commands where both results matter?

## STATE-015 — State management versus server cache

**Tags:** `server-state` `architecture` `senior`
**Expected depth:** 3 minutes with library comparison
**Related:** [Server state/query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md), [state comparison lab](../../deep-dives/state-management/06-state-management-comparison-lab.md)

**Question:** Does choosing Riverpod, BLoC, or Redux solve server-state caching?

**Concise answer:** No. These can model state, dependencies, and transitions; server-state policy still needs query identity, freshness, deduplication, invalidation, mutation reconciliation, pagination, retries, and account isolation. A query-cache library or explicit repository policy may provide those concerns.

**Example:** Riverpod providers can compose a fetch, but the team still decides when cached results expire/refetch and how mutations invalidate dependent queries.

**Trade-off / misconception:** Avoid duplicating the same remote entity independently in many controllers with no source-of-truth/reconciliation plan.

**Follow-up:** When would a dedicated query-cache library be justified over repository-managed caching?

## STATE-016 — Provider lifetimes and disposal

**Tags:** `state` `lifecycle` `advanced`
**Expected depth:** 3 minutes
**Related:** [Riverpod](../../deep-dives/state-management/02-riverpod.md), [DI/scopes](../../deep-dives/architecture/02-dependency-injection-and-scopes.md)

**Question:** What lifecycle questions must you answer for a provider/notifier/controller?

**Concise answer:** Who creates it, how long it lives, what invalidates/recreates it, who disposes resources, how async work is canceled/ignored, and whether multiple routes share it. Provider/container lifecycle is part of the design, not just registration syntax.

**Example:** A route-local search controller may be disposed when leaving the route; an account repository may live for a session but must be invalidated on account switch.

**Trade-off / misconception:** “Provider” does not imply app singleton. Exact auto-dispose/scoping behavior depends on package/version.

**Follow-up:** How do you prevent a late completion from an old account scope updating the current UI?

## STATE-017 — Offline state versus cached server data

**Tags:** `server-state` `offline` `senior`
**Expected depth:** 3–4 minutes; distinguish persistence intent
**Related:** [Persistence/offline-first](../../08-persistence-and-offline-first.md), [persistence/sync lab](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** Why is an offline user edit not just another cache entry?

**Concise answer:** Cached server data is often rebuildable; an unsynced user intent is durable work that must not be discarded. Persist local mutation and outbox atomically, use a stable idempotency key, track pending/conflict state, define retry/order/account ownership, and reconcile server acknowledgment.

**Example:** A pending note edit survives process death and cannot be sent under a different account after logout.

**Trade-off / misconception:** A connectivity indicator cannot guarantee network availability; the real request outcome is authoritative. Offline writes need explicit conflict policy.

**Follow-up:** What happens if the server committed the write but the acknowledgment was lost?

## STATE-018 — Testing state and query behavior

**Tags:** `state` `testing` `senior`
**Expected depth:** 3 minutes; outline layers
**Related:** [Testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [state comparison lab](../../deep-dives/state-management/06-state-management-comparison-lab.md)

**Question:** How do you test a stateful async feature without coupling tests to implementation?

**Concise answer:** Inject repository/clock/ID/transport boundaries, use fakes or controlled completers for determinism, assert public state and user-visible outcomes, and test important errors/races/disposal. Add widget tests for rendering/interaction and contract/adapter tests for external semantics.

**Example:** Verify loading appears before a `Completer` completes, then test success, empty, failure, retry, and stale response ordering.

**Trade-off / misconception:** Mocking every internal call sequence makes tests brittle; a fake repository can be clearer. A fake does not prove real cache/database/network behavior.

**Follow-up:** Which behavior needs a device/backend integration test rather than a unit test?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record evidence such as a tested feature, design discussion, or mock feedback.

| ID | Score | Evidence / next action |
|---|---:|---|
| STATE-001–006 |  |  |
| STATE-007–012 |  |  |
| STATE-013–018 |  |  |
