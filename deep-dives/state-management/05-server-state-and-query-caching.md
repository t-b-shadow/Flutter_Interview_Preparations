# State Management Deep Dive 05 — Server State and Query Caching

> **Prerequisite:** [State modeling and ownership](00-state-modeling-and-ownership.md), [networking and caching](../../07-networking-serialization-and-caching.md), and [offline-first design](../../08-persistence-and-offline-first.md).

## 1. What server state means

Server state is data whose authority is a remote service while the app holds a local, possibly stale replica. Examples include a profile, product catalog, feed, permissions/entitlements, and search results. The difficult part is not fetching JSON once; it is deciding when cached data is valid, when to refetch, how concurrent work is coordinated, and what the user sees during failure.

A **query** reads remote state. A **mutation** changes remote state. A **cache** is a performance/resilience layer, not automatically the source of truth. A **repository** is an app-facing boundary that can coordinate network/local sources. These concepts are related but not interchangeable.

## 2. Query identity: the cache key is correctness-critical

A query key must include every input that changes the response:

- resource/operation name,
- normalized search/filter/sort values,
- page/cursor when each page is independently cached,
- account/workspace/tenant identity when data is user-specific,
- locale or other response-varying context.

Do not put raw credentials in a key; include a stable account identity or scope the cache to a session. Omit a relevant input and different queries can display the wrong data. Include irrelevant high-cardinality values and cache reuse collapses.

```dart
typedef ProductQueryKey = ({
  String accountId,
  String normalizedTerm,
  String sort,
  int page,
});

ProductQueryKey productKey({
  required String accountId,
  required String term,
  required String sort,
  required int page,
}) => (
      accountId: accountId,
      normalizedTerm: term.trim().toLowerCase(),
      sort: sort,
      page: page,
    );
```

Records are Dart 3+. A named immutable value object is equally appropriate and may be clearer when keys need methods or compatibility guarantees.

## 3. Freshness, retention, and invalidation are different

- **Freshness (`stale time` in some libraries):** how long cached data can be treated as fresh without revalidation.
- **Retention/garbage collection (`cache time` in some libraries):** how long an unused entry remains stored.
- **Invalidation:** marking data as requiring revalidation after a related event or mutation.
- **Persistence:** whether data survives process death; an in-memory query cache does not necessarily persist.

These terms vary by package; inspect its definitions. Fresh data can still be invalidated after a mutation, and stale data can remain useful while revalidating.

```dart
enum Freshness { fresh, stale }

class CacheEntry<T> {
  const CacheEntry({required this.value, required this.fetchedAt});
  final T value;
  final DateTime fetchedAt;
}

Freshness freshnessOf<T>({
  required CacheEntry<T> entry,
  required DateTime now,
  required Duration freshFor,
}) {
  final age = now.difference(entry.fetchedAt);
  // A clock moving backward must not make an entry fresh indefinitely.
  return age.isNegative || age >= freshFor
      ? Freshness.stale
      : Freshness.fresh;
}
```

Inject a clock so freshness tests are deterministic; do not make tests sleep. Wall-clock time can jump, so use a monotonic elapsed-time source for in-memory TTL where available. Persisted entries need a deliberate timestamp/clock-skew policy; server validators such as ETags can be more reliable than trusting a device clock alone.

## 4. Cache policy choices

| Policy                 | Behavior                                            | Often fits                                                     | Main risk/cost                                          |
| ---------------------- | --------------------------------------------------- | -------------------------------------------------------------- | ------------------------------------------------------- |
| Network-only           | Always request remote data                          | Highly sensitive or must-be-current reads                      | Slow/offline failure; repeated load cost                |
| Cache-first            | Use a cache hit, request only on miss               | Stable/reference data with explicit refresh                    | User may see stale content too long                     |
| Network-first          | Try remote, fall back to cache on failure           | Data where freshness is prioritized but offline fallback helps | Latency before fallback; careful error distinction      |
| Stale-while-revalidate | Show cached data promptly and refresh in background | Feeds/catalogs where stale content remains useful              | Must expose refreshing/failure and invalidate correctly |

There is no globally correct freshness duration. Decide using data volatility, user expectation, risk, server cache directives, and cost. A bank balance, a static country list, and a social feed need different policies.

## 5. Request lifecycle and deduplication

A robust query layer should define:

1. How identical in-flight requests are coalesced (if appropriate).
2. Which caller owns cancellation and whether other observers still need the request.
3. How late responses are rejected after query inputs, account, or screen lifetime change.
4. Whether a cached result is returned immediately, followed by a refresh event.
5. What happens when refresh fails but prior data exists.
6. How retries are bounded and how server guidance/rate limits are respected.

A generation ID solves latest-wins presentation races but does not cancel transport work. Query caching adds a second concern: multiple widgets may observe the same key, so one widget disappearing should not necessarily cancel a request still needed elsewhere.

### Stale-while-revalidate flow

```text
Observe key K
  ├─ cache missing ──> pending state ──> request ──> success/error
  └─ cache exists ────> show cached data
                          └─ stale/forced refresh ──> request
                               ├─ success: replace cache, notify observers
                               └─ failure: keep cache, expose refresh error
```

The UI state should be capable of expressing cached data plus an in-flight refresh or refresh failure. A single `loading` flag that hides all prior data often creates a poor refresh experience.

## 6. Query state example: catalog refresh

Suppose the screen opens a product catalog:

- Build a key from account, normalized filters, sort, locale, and cursor.
- Read a matching local/query cache entry.
- If a fresh entry exists, render it and follow the policy for background revalidation.
- If stale, render it immediately and mark refreshing.
- Start or join the in-flight request for that key.
- On current success, validate/map the response, update the cache atomically, and notify observers.
- On failure, preserve cached data where allowed and expose a retryable, safe error state.
- On account switch, isolate/invalidate account-scoped entries and cancel or ignore old-account work.

The exact controller/repository API depends on the library. The invariants do not: key completeness, stale-result protection, cache authority, and failure presentation must remain explicit.

## 7. Mutations and cache invalidation

After a mutation, decide how affected queries change. Options include:

1. **Invalidate and refetch:** simplest consistency model; may add latency and requests.
2. **Patch/update cache:** immediate and efficient for well-understood changes; requires correct updates to every affected query representation.
3. **Optimistic update:** apply an anticipated result before the server confirms, then reconcile or roll back.

An optimistic update has at least three states: previous data, optimistic data, and server result/failure. A naive rollback to a saved snapshot can erase a newer concurrent update. Serialize conflicting mutations, use operation/version IDs, or apply an inverse patch only when the failed operation is still the latest relevant change.

```text
snapshot = current cache value
apply optimistic change with operationId
send mutation(operationId)
  success -> reconcile with authoritative server response
  failure -> undo only this operation if no newer change superseded it;
             otherwise refetch/reconcile
```

This is intentionally pseudocode: concurrent optimistic mutation correctness depends on the data model and server contract. Do not ship snapshot rollback without deciding how overlapping writes behave.

For a “favorite item” toggle, ask whether the API returns the authoritative favorite value/version, whether rapid toggles can overlap, how failure is shown, and which feed/detail/list query keys require updates or invalidation.

## 8. Pagination and infinite queries

Keep pagination identity separate from the aggregate screen state. Define whether pages are cursor- or offset-based, how duplicate/overlapping entries are deduplicated, what indicates the end, and how filter changes reset cursors. Prevent two concurrent load-more actions for the same cursor. Preserve already loaded pages if a later page fails, and provide retry without discarding earlier results.

Cursor expiration requires a policy: restart from a fresh first page, reconcile, or show a recoverable refresh state. Never infer stable server order from device time.

## 9. Retries, invalidation triggers, and lifecycle

Potential refetch triggers include explicit pull-to-refresh, returning to a route, app foregrounding, account changes, mutation completion, reconnect hints, and time-based freshness. These triggers can multiply network work; configure them intentionally and test duplicate/coalesced behavior. A connectivity indicator is only a hint—request outcomes remain authoritative.

Retry only transient, safe operations with bounded exponential backoff/jitter and respect server rate limits or `Retry-After`. Do not retry authentication/validation failures unchanged or blindly replay non-idempotent mutations. A query cache should not hide a persistent authorization failure by continuing to show protected data after sign-out.

## 10. Choosing a state library for server data

This table compares roles, not exact package APIs. APIs and package capabilities evolve; verify the current package documentation before implementation.

| Approach                           | How server data is commonly represented                                 | Strength                                                                        | Trade-off / missing piece                                                                                                        |
| ---------------------------------- | ----------------------------------------------------------------------- | ------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Repository + custom cache          | Repository owns keys, freshness, requests, and cache                    | Maximum policy control; clear domain boundary                                   | Team must implement dedupe, invalidation, observers, retention, and races correctly                                              |
| Provider/`ChangeNotifier`          | Notifier exposes loading/data/error and calls repository                | Familiar Flutter listenable integration; simple feature state                   | Does not itself define query keys, cache freshness, or invalidation semantics                                                    |
| Riverpod async providers/notifiers | Providers compose async dependencies and expose state/cache lifecycle   | Dependency-aware composition and test overrides; can express shared async reads | Provider invalidation/lifetimes are not a complete server-cache policy by default; exact behavior depends on current APIs/design |
| BLoC/Cubit + repository            | Explicit events/methods produce feature states; repository handles data | Traceable transitions and consistent team workflow                              | Query caching/dedupe/refetch often need deliberate repository or additional layer                                                |
| Dedicated query/cache library      | Queries/mutations/caching modeled as first-class operations             | May provide freshness, dedupe, refetch, and mutation utilities                  | Package maturity/platform coverage/API semantics vary; can duplicate repository responsibilities                                 |

Provider, Riverpod, and BLoC are not mutually exclusive data protocols. Teams can use any of them to expose server data, but the cache contract still needs definition. Avoid maintaining the same cache independently in a query library, repository, and global notifier.

## 11. Security, privacy, and multi-account isolation

- Scope private data by account/tenant; do not let one session observe another's cache.
- Clear, partition, or encrypt persisted sensitive data according to logout and retention policy.
- Do not place tokens or sensitive personal values in query keys, logs, analytics, or crash breadcrumbs.
- Re-check authorization after session changes; route visibility is not authorization.
- Avoid persisting server responses by default when they contain sensitive data.

## 12. Interview questions with model answers

### Q1. What is server state, and how is it different from app state?

**Answer:** Server state is owned remotely and cached locally as a replica, so freshness, refetch, invalidation, pagination, races, and offline behavior matter. Client state is owned by the app, such as a local filter or open panel. I choose separate ownership/policies even if one framework exposes both.

### Q2. What makes a good query key?

**Answer:** It includes every response-varying input—resource, normalized filters, pagination, account/tenant, and locale as applicable—and excludes secrets. I test that two semantically different requests cannot collide and equivalent normalized requests can reuse cache.

### Q3. Explain stale-while-revalidate.

**Answer:** Return cached content immediately, then refresh if stale or explicitly requested. On success replace/reconcile it; on failure preserve the usable data while exposing the refresh error. It suits content where stale data is useful, but not every high-risk value.

### Q4. How do you implement optimistic updates safely?

**Answer:** Define rollback and concurrency semantics first. Apply a tagged optimistic change, then reconcile with the authoritative response. On failure, undo only that operation if no newer update superseded it; otherwise refetch or merge. I use idempotent operation identity where needed.

### Q5. Does Riverpod/BLoC solve cache invalidation automatically?

**Answer:** A library can provide useful primitives, but I still define data identity, freshness, mutation effects, account scope, and stale behavior. I verify the current package semantics rather than assuming the state library is also a complete server-state cache.

## 13. Exercises

1. Design query keys for profile, search, paginated feed, localized catalog, and account-scoped saved items. Identify a key collision and a secret that must not be included.
2. Select cache policies for country codes, news feed, inventory, and account balance. Explain acceptable staleness.
3. Implement and test freshness calculation with an injected clock, including clock movement and invalidation.
4. Draw the exact states for cached success → refresh → refresh failure while old data remains visible.
5. Design favorite-toggle optimistic updates with two rapid toggles and out-of-order server responses.
6. Write a plan for account switch/logout, in-flight queries, persisted caches, and pending offline writes.
7. Compare repository-managed cache, Riverpod async state, and BLoC+Cubit/repository for the same search feature; list responsibilities each approach leaves to the app.

## Readiness checklist

- [ ] Explain server-state versus client-state ownership.
- [ ] Design complete, account-safe query identity.
- [ ] Distinguish freshness, retention, invalidation, and persistence.
- [ ] Define loading-with-cache, refresh, empty, error, retry, and cancellation behavior.
- [ ] Prevent duplicate work and stale success/error application.
- [ ] Define mutation invalidation and optimistic rollback under concurrency.
- [ ] Explain pagination and cursor expiration.
- [ ] Compare a state framework with a dedicated query/cache policy honestly.

## Related material

- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [Core state management overview](../../05-state-management-and-data-flow.md)
- [Networking, serialization, and caching](../../07-networking-serialization-and-caching.md)
- [Persistence and offline-first](../../08-persistence-and-offline-first.md)
- [Expansion roadmap](../../plan.md)
