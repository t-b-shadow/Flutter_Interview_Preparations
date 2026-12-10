# State Management Deep Dive 00 — State Modeling and Ownership

> **Prerequisite:** [State management and data flow](../../05-state-management-and-data-flow.md). This chapter makes the categories and ownership rules more precise before comparing libraries.

## 1. The word “state” hides different problems

State-management discussions go wrong when every value is treated as one kind of state. A tab selection, a cached server response, a form draft, and a login session have different owners, lifetimes, consistency rules, and storage requirements.

| Category                  | Examples                                                              | Typical owner                                       | Lifetime / source of truth                             |
| ------------------------- | --------------------------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------ |
| Ephemeral UI state        | Expanded tile, selected tab, password visibility, animation progress  | Widget or small UI subtree                          | Until the UI element is removed; often not persisted   |
| Form/draft state          | Field values, touched/dirty state, validation errors                  | Form or feature controller                          | Route/session lifetime; may be saved deliberately      |
| Feature/client state      | Search filters, a multi-step workflow, selected local sort            | Feature controller/view model/BLoC                  | Feature lifetime or restored state                     |
| Session/application state | Signed-in account, app-wide preference, selected workspace            | App/session-scoped owner                            | Session/app lifetime; persists only by explicit policy |
| Server state              | Profile/feed/search response, remote inventory, server-owned settings | Repository/query cache plus backend source of truth | Cache has a freshness and invalidation policy          |
| Persisted/offline state   | Local records, outbox operations, saved drafts                        | Database/repository                                 | Process-independent; migration and sync rules apply    |

These categories can overlap in presentation: server data may be copied into a screen state, or local data may be edited before synchronization. The design question is not “which package owns everything?” but “which component owns each transition and which source is authoritative?”

## 2. Client state versus server state

**Client state** is owned by the app: current display mode, unsaved form draft, expanded sections, or an in-progress wizard step. It can often be changed locally with immediate, deterministic rules.

**Server state** is owned by a remote service. The client holds a potentially stale replica. It brings concerns such as request identity, freshness, refetching, cache invalidation, pagination, concurrent updates, retry, authorization, and offline display. A state-management library can expose it, but it does not remove the need to define those policies.

**Persisted state** describes storage durability, not authority. Persisting a server response does not make the device its source of truth. A local-first feature may intentionally make local storage authoritative for the immediate UI and synchronize mutations later; that requires an explicit protocol.

### Decision table

| Question                                                   | If yes, likely implication                                                                      |
| ---------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| Is the value purely presentational and used in one widget? | Keep it local (`setState`, controller/focus state, or a small notifier).                        |
| Do several parts of one feature coordinate transitions?    | Use a feature-level state owner with explicit inputs, outputs, and lifetime.                    |
| Is the backend authoritative and data can become stale?    | Define a server-state/cache policy, not only a boolean `isLoading`.                             |
| Must the value survive process death?                      | Add a deliberate persistence/restoration policy and migration story.                            |
| Can users edit while offline?                              | Model pending operations, idempotency, conflicts, retry, and account isolation.                 |
| Is it a secret or sensitive personal data?                 | Apply security/privacy storage and telemetry rules; do not infer safety from persistence alone. |

## 3. State ownership and lifetime

For each value, answer:

1. Who creates it?
2. Who may mutate it?
3. Who reads it?
4. What event makes it invalid?
5. When is it disposed or cleared?
6. Does it survive route changes, app suspension, process death, sign-out, or account switching?
7. How can a test provide deterministic values and events?

Choose the narrowest owner that can coordinate all consumers. Lifting state too far creates broad invalidation and hidden coupling; keeping shared state too low creates duplicated requests and inconsistent copies. Multiple widgets can consume one well-owned feature state without turning it into global app state.

### Example ownership map: search screen

- Text cursor/selection: `TextEditingController`, owned and disposed by the screen or form.
- Query text: local screen state unless other routes need it.
- Selected filters: feature state if they coordinate results and restoration.
- Search response: server state, keyed by normalized query + filters + account/locale context.
- Cached prior results: repository/query cache with a freshness policy.
- Saved search: persisted user data, synchronized according to product rules.

Do not store the same value independently in a widget, global notifier, repository, and database unless each copy has a documented purpose and synchronization direction.

## 4. Model legal states, not combinations of flags

Three independent booleans (`loading`, `hasData`, `hasError`) allow eight combinations, most of which may be impossible or ambiguous. Use a closed state model for mutually exclusive states, or separate data from refresh metadata when stale data remains visible.

```dart
sealed class SearchState {
  const SearchState();
}

final class SearchIdle extends SearchState {
  const SearchIdle();
}

final class SearchLoading extends SearchState {
  const SearchLoading(this.query);
  final String query;
}

final class SearchReady extends SearchState {
  const SearchReady({required this.query, required this.items});
  final String query;
  final List<String> items;
}

final class SearchFailed extends SearchState {
  const SearchFailed({required this.query, required this.failure});
  final String query;
  final SearchFailure failure;
}

class SearchFailure {
  const SearchFailure(this.code);
  final String code;
}
```

This sample uses `String` items for focus. A real failure model should distinguish expected failure classes and keep localized presentation copy out of low-level exceptions.

For refresh, replacing `SearchReady` with full-screen `SearchLoading` can cause a visual jump and discard usable content. A richer representation can retain data while indicating that a refresh is running or failed:

```dart
class SearchSnapshot {
  const SearchSnapshot({
    required this.items,
    required this.isRefreshing,
    this.refreshFailure,
  });

  final List<String> items;
  final bool isRefreshing;
  final SearchFailure? refreshFailure;
}
```

This is an example of a product decision: can a failed refresh coexist with previously successful data? If yes, model it. If not, keep the simpler exclusive state.

## 5. Transitions, events, and effects

A state transition is easier to reason about when inputs and outputs are explicit:

```text
User intent / system event
        ↓
Feature logic validates and coordinates
        ↓
Repository / external effect
        ↓
New state (or recoverable failure)
        ↓
UI renders and offers next actions
```

Navigation, dialogs, analytics, and external launches are effects, not durable facts about the screen. Avoid launching them as a side effect of `build`. Frameworks differ in how they represent effects; use a clear one-time/event mechanism and define whether effects may be replayed after restoration.

A reducer can make a pure transition explicit:

```dart
sealed class SearchEvent {
  const SearchEvent();
}

final class SearchSubmitted extends SearchEvent {
  const SearchSubmitted(this.query);
  final String query;
}

final class SearchCleared extends SearchEvent {
  const SearchCleared();
}

final class SearchSucceeded extends SearchEvent {
  const SearchSucceeded({required this.query, required this.items});
  final String query;
  final List<String> items;
}

final class SearchFailedEvent extends SearchEvent {
  const SearchFailedEvent({required this.query, required this.failure});
  final String query;
  final SearchFailure failure;
}

SearchState reduce(SearchState current, SearchEvent event) {
  return switch ((current, event)) {
    (_, SearchSubmitted(query: final query)) when query.trim().isEmpty =>
      const SearchIdle(),
    (_, SearchSubmitted(query: final query)) => SearchLoading(query.trim()),
    (_, SearchCleared()) => const SearchIdle(),
    (_, SearchSucceeded(query: final query, items: final items)) =>
      SearchReady(query: query, items: items),
    (_, SearchFailedEvent(query: final query, failure: final failure)) =>
      SearchFailed(query: query, failure: failure),
  };
}
```

The event types are sealed so this switch can be exhaustive. In asynchronous code, include request identity so an old completion cannot transition the current state.

## 6. Async races and state lifetime

For each asynchronous action, decide whether the policy is:

- **Every result matters:** queue/serialize operations or merge all results.
- **Latest wins:** ignore responses/errors from older generations (search/filter changes).
- **First wins:** stop or ignore additional submissions while one is active.
- **Concurrent merge:** apply independent updates by stable identity.
- **Cancel previous:** request cancellation if supported, while still guarding against late completion.

Cancellation alone is not a correctness guarantee; an operation may already have completed or the transport may not support cancellation. Guard state application with identity/version checks. On disposal or account change, invalidate callbacks and stop owned work where practical.

## 7. Rebuilds are not state architecture

A large state object does not automatically mean every consumer must rebuild. Select/derive the smallest values each UI subtree needs, keep transient values local, and use framework/package mechanisms appropriate to the chosen approach. Measure build/layout work before adding caching or micro-managing widget boundaries.

Derived values should have one source of truth: compute a cheap `isEmpty` from the list rather than storing both and risking divergence. Cache an expensive derivation only with clear invalidation rules and evidence it matters.

## 8. Interview examples

### “Where should a shopping-cart badge count live?”

Clarify whether the cart is server-owned, guest-persisted, shared across devices, or optimistically edited. The badge is derived presentation; cart contents and pending mutations need a session/repository owner. Avoid maintaining a separate mutable badge count that can diverge from cart items.

### “Should a selected theme use a global state package?”

Not automatically. If it is app-wide and persists, a small settings owner with explicit persistence may suffice. A state framework is only useful if it improves access, lifecycle, testing, or team consistency.

### “Why separate server state from client state?”

Server state is a remote replica with freshness, synchronization, and failure concerns. Client state is locally owned and often changed deterministically. Treating both as the same mutable global map obscures authority, invalidation, and offline behavior.

## 9. Exercises

1. Classify at least 15 values in a commerce app by category, owner, lifecycle, and source of truth.
2. Replace a set of loading/data/error booleans with legal states. Decide whether stale data remains visible during refresh.
3. Specify race policy for search, payment submission, pagination, and independent background refresh.
4. Draw where a feature's data is copied or transformed. Remove duplicates that have no documented purpose.
5. Explain how account switching invalidates query cache, controllers, local drafts, and persisted data.

## Checklist

- [ ] Distinguish UI/client, feature, session, server, and persisted state.
- [ ] Name the source of truth and owner for each state value.
- [ ] Define lifetime, invalidation, and disposal.
- [ ] Model legal transitions and preserve stale data only when intended.
- [ ] Choose a race policy per async operation.
- [ ] Separate state transitions from effects and avoid side effects in `build`.

## Next deep dives

- [Server state and query caching](05-server-state-and-query-caching.md)
- [Redux, MobX, and GetX](04-other-state-approaches.md)
- [Flutter primitives and Provider](01-built-in-state-and-provider.md), [Riverpod](02-riverpod.md), [BLoC/Cubit](03-bloc-and-cubit.md), [Redux/MobX/GetX](04-other-state-approaches.md), the [side-by-side comparison lab](06-state-management-comparison-lab.md), and [forms/validation](07-forms-and-validation.md) are available.
