# 05 — State Management and Data Flow

> **Goal:** Choose where state belongs, represent it safely, and make UI updates predictable and testable without treating any state-management package as universally best.

## 1. What counts as state?

State is data that can affect what the user sees or what the application does. Start by classifying it:

- **Ephemeral UI state:** current tab, whether a password is visible, an animation toggle. Usually local to a widget or a small subtree.
- **Feature state:** search results, form submission, selected filters. Often owned by a feature-level controller/view model.
- **Application/session state:** signed-in user, app-wide preferences, or shared domain data. It needs an explicit owner and lifecycle.
- **Server state:** data owned by a backend, with freshness, pagination, retries, and cache concerns. Do not confuse a copy in memory with the source of truth.
- **Persistent state:** data intended to survive process restarts; persistence policy belongs in a data boundary, not implicitly in widget fields.

A useful rule: keep state as close as practical to the smallest set of consumers that need to coordinate it. Lift it only when there is a real sharing or lifecycle requirement.

## 2. Start with Flutter primitives

`setState` is appropriate for small local state. `ValueNotifier`/`ValueListenableBuilder` can expose one value without introducing a broader state framework. `InheritedWidget` and `InheritedNotifier` provide lower-level mechanisms for passing dependencies down a subtree. `ChangeNotifier`/`Listenable` can represent observable state with Flutter's `ListenableBuilder`.

```dart
class SearchController extends ChangeNotifier {
  SearchController(this._repository);

  final SearchRepository _repository;
  SearchState _state = const SearchIdle();
  SearchState get state => _state;

  Future<void> search(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) {
      _state = const SearchIdle();
      notifyListeners();
      return;
    }

    _state = const SearchLoading();
    notifyListeners();
    try {
      final results = await _repository.search(normalized);
      _state = SearchSuccess(results);
    } catch (error) {
      _state = SearchFailure(error);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    // Dispose owned subscriptions/resources here.
    super.dispose();
  }
}
```

The UI observes state and renders it:

```dart
ListenableBuilder(
  listenable: controller,
  builder: (context, _) => switch (controller.state) {
    SearchIdle() => const Text('Search for something'),
    SearchLoading() => const CircularProgressIndicator(),
    SearchSuccess(results: final results) => SearchResults(results: results),
    SearchFailure() => const Text('Search failed'),
  },
)
```

This illustrates unidirectional flow: user intent enters the controller, the controller invokes a boundary, state changes, and the UI renders the new state. Production code should classify expected failures and avoid leaking raw exception details to users.

### Handle stale requests

If requests can overlap, an older request may finish after a newer one and overwrite its result. Use request IDs, cancellation supported by the client, or a serialized/debounced strategy. For example, increment a generation and ignore responses not matching the latest generation. The right policy depends on whether every request matters or only the latest query does.

Also define controller ownership: who creates it, who disposes it, whether it survives route changes, and whether multiple screens share it.

## 3. Common state-management approaches

| Approach                           | Often fits                                                                    | Trade-offs to evaluate                                                                             |
| ---------------------------------- | ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| `setState`                         | Local, short-lived UI state                                                   | Simple, but coordination can become awkward if state is shared widely.                             |
| `ValueNotifier` / `ChangeNotifier` | Small observable models or integration with Flutter listenables               | Mutable APIs can make transitions less explicit; listener granularity and disposal need attention. |
| Provider-style dependency exposure | Convenient access to objects and listenable state in a subtree                | Scope and rebuild behavior depend on usage; dependency registration should remain understandable.  |
| Riverpod                           | Explicit providers, test overrides, and flexible dependency/state composition | Adds concepts and package conventions; provider lifetimes and invalidation require understanding.  |
| BLoC/Cubit                         | Explicit event/state or method/state flows and structured transitions         | More structure/boilerplate; can be valuable where consistency and traceability outweigh ceremony.  |
| Redux-like reducers                | Centralized, immutable transitions and predictable event logs                 | Can be verbose; best when the consistency/debugging model benefits the product.                    |

Choose by requirements: team familiarity, app complexity, state lifecycle, testability, debugging needs, rebuild granularity, and ecosystem support. A small app can reasonably use built-in primitives. A large team may value conventions and explicit transitions. Package popularity alone is not an architecture decision.

## 4. Model state as valid alternatives

Several booleans often permit contradictory states (`isLoading` and `hasError` both true). Prefer an enum for simple mutually exclusive values or a sealed hierarchy when variants carry different data.

```dart
sealed class DetailState {
  const DetailState();
}

final class DetailLoading extends DetailState {
  const DetailLoading();
}

final class DetailLoaded extends DetailState {
  const DetailLoaded(this.item);
  final Item item;
}

final class DetailFailed extends DetailState {
  const DetailFailed(this.message);
  final String message;
}
```

Real screens may need to preserve existing data while refreshing. Model that deliberately (for example, data plus a refresh status) rather than forcing every request into a full-screen loading state. Keep domain errors separate from presentation strings so they can be localized and handled consistently.

## 5. State, events, and side effects

A clean feature flow usually separates:

- **Intent/event:** what the user or system requested.
- **State transition:** what the app now knows and what the UI should represent.
- **Side effect:** I/O, navigation, analytics, notifications, or other work outside a pure state update.

Not all side effects must be forced into a complex framework. The important part is to make ownership, ordering, error behavior, and test seams explicit. Avoid triggering network requests, navigation, or analytics as a side effect of `build`, because builds can occur repeatedly.

## 6. Rebuilds and performance

A rebuild is normal in Flutter. Optimize only when measurement or state boundaries show unnecessary work. Keep fast-changing state local, select only the values a subtree needs when the chosen library supports it, use `const` where valid, and avoid expensive work in `build`. Do not split every line into a widget or introduce memoization without a measured reason.

## 7. Testing strategy

Test the state transition independently from layout when possible:

- Given initial state and an action, assert the new state.
- Use a fake repository to simulate success, expected failure, delays, and stale responses.
- Test that disposal cancels subscriptions/resources owned by the controller.
- Add widget tests for important rendering and interaction behavior.

Package-specific providers often offer test overrides or dependency replacement. Keep tests focused on observable behavior rather than private fields or implementation details.

## 8. Interview questions

### Q1. How do you choose a state-management solution?

**Answer:** I first classify the state by scope and lifetime, then consider how many consumers coordinate it, how asynchronous transitions and errors are modeled, what testing/debugging is needed, and the team's existing conventions. I use local primitives for local state and introduce a package when it solves an actual coordination or consistency need.

### Q2. Is `setState` bad for large apps?

**Answer:** No. It is a useful local mechanism. Problems arise when ownership and sharing become unclear or updates rebuild broad unrelated UI. I would locate state at the right boundary and introduce a larger solution only for the requirements that justify it.

### Q3. How do you prevent an older search response replacing a newer one?

**Answer:** Define latest-query-wins semantics, then use cancellation if supported or a monotonically increasing request token and discard responses that are no longer current. I would test out-of-order completion explicitly.

### Q4. Why use sealed state variants?

**Answer:** They make legal alternatives explicit and allow exhaustive handling, while carrying variant-specific data. This prevents contradictory combinations that often appear with multiple independent flags.

## 9. Exercises and checklist

1. Model a login flow including idle, submitting, success, validation error, and service failure. Separate user-safe messages from low-level exceptions.
2. Build a search controller with overlapping requests; test an older request completing last.
3. Decide which state belongs to a text field, feature controller, session, repository cache, or persistent store in a sample app.
4. [ ] Explain state scope and ownership. [ ] Compare at least two approaches fairly. [ ] Model loading, empty, success, refresh, and failure. [ ] Avoid side effects in `build`. [ ] Test transitions and races.

## Related material

- [Dart fundamentals](01-dart-fundamentals.md)
- [Networking, serialization, and caching](07-networking-serialization-and-caching.md)
- [Architecture and modularization](09-architecture-and-modularization.md)
- [State modeling and ownership](deep-dives/state-management/00-state-modeling-and-ownership.md)
- [Flutter primitives and Provider](deep-dives/state-management/01-built-in-state-and-provider.md)
- [Riverpod](deep-dives/state-management/02-riverpod.md)
- [BLoC and Cubit](deep-dives/state-management/03-bloc-and-cubit.md)
- [Redux, MobX, and GetX](deep-dives/state-management/04-other-state-approaches.md)
- [Server state and query caching](deep-dives/state-management/05-server-state-and-query-caching.md)
- [State-management comparison lab](deep-dives/state-management/06-state-management-comparison-lab.md)
- [Forms and validation](deep-dives/state-management/07-forms-and-validation.md)
