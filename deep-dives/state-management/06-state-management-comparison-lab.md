# State Management Deep Dive 06 — Side-by-Side Comparison Lab

> **Purpose:** Implement the same debounced search behavior with Flutter primitives, Riverpod, and Cubit/BLoC, then compare the designs using requirements and tests rather than package preference. The examples are teaching sketches; pin compatible package versions and compile them in a sample app before copying them into production.

> **Prerequisites:** [State modeling and ownership](00-state-modeling-and-ownership.md), [Flutter primitives and Provider](01-built-in-state-and-provider.md), [Riverpod](02-riverpod.md), [BLoC and Cubit](03-bloc-and-cubit.md), and [server state/query caching](05-server-state-and-query-caching.md).

## 1. The feature contract

We will implement a product search screen with these requirements:

1. Wait 300 ms after the latest non-empty query edit before requesting results.
2. Trim query whitespace; blank input cancels pending work and returns to idle.
3. Show a debouncing/loading state, results (including an empty result list), or a recoverable service failure.
4. A refresh bypasses the debounce and searches the current query immediately.
5. Only the latest query/refresh may update the screen. Older responses and errors must be ignored.
6. Cancel timers and invalidate callbacks when the owner is disposed.
7. Keep the repository as the I/O boundary. This exercise does **not** implement a server cache, persistence, retry policy, or offline synchronization.

This policy is **latest request wins**, not “all requests must complete.” That is appropriate for search text; it would be wrong for independent writes such as placing two separate orders.

## 2. Shared domain contract and state model

All implementations below use the same contract. This makes the comparison meaningful: different syntax, same observable feature behavior.

```dart
class SearchResult {
  const SearchResult({required this.id, required this.title});

  final String id;
  final String title;
}

class SearchException implements Exception {
  const SearchException(this.code);
  final String code;
}

abstract interface class SearchRepository {
  Future<List<SearchResult>> search(String normalizedQuery);
}

class SearchFailure {
  const SearchFailure(this.code);
  final String code;
}

sealed class SearchState {
  const SearchState();
}

final class SearchIdle extends SearchState {
  const SearchIdle();
}

final class SearchDebouncing extends SearchState {
  const SearchDebouncing(this.query);
  final String query;
}

final class SearchLoading extends SearchState {
  const SearchLoading(this.query);
  final String query;
}

final class SearchData extends SearchState {
  SearchData(
    this.query,
    List<SearchResult> results, {
    this.isRefreshing = false,
    this.refreshFailure,
  }) : results = List.unmodifiable(results);

  final String query;
  final List<SearchResult> results;
  final bool isRefreshing;
  final SearchFailure? refreshFailure;
}

final class SearchFailed extends SearchState {
  const SearchFailed(this.query, this.failure);
  final String query;
  final SearchFailure failure;
}
```

`SearchData` preserves prior successful results during a refresh. A refresh failure can coexist with those results, while a failed first search uses `SearchFailed`. That is a product decision encoded in the state model, not a requirement imposed by a state package.

In production, give states meaningful value equality (manually or with a code generator), especially when a framework suppresses equal emissions or you want precise tests. Also define how backend error codes map to localized, user-safe messages.

### Shared rendering idea

Each library can render the state with its own builder. Keep the rendering policy consistent so comparison focuses on state ownership:

```dart
Widget buildSearchBody(SearchState state) => switch (state) {
  SearchIdle() => const Center(child: Text('Search for products')),
  SearchDebouncing() || SearchLoading() =>
    const Center(child: CircularProgressIndicator()),
  SearchFailed(:final failure) => SearchErrorView(code: failure.code),
  SearchData(:final results, :final isRefreshing, :final refreshFailure) =>
    Column(
      children: [
        if (isRefreshing) const LinearProgressIndicator(),
        if (refreshFailure != null)
          SearchRefreshWarning(code: refreshFailure.code),
        Expanded(
          child: results.isEmpty
              ? const Center(child: Text('No results'))
              : ProductList(results: results),
        ),
      ],
    ),
};
```

`SearchErrorView`, `SearchRefreshWarning`, `ProductList`, and `Product` are UI-specific types omitted from this lab. In a real screen, preserve the text field and its focus/cursor state independently from request state.

## 3. Implementation A — Flutter primitives (`ChangeNotifier`)

Use this when a feature needs a small, explicitly owned observable model and the app does not need another state abstraction. Provider can expose the instance, but it is dependency exposure—not the source of the debounce or race policy.

```dart
import 'dart:async';
import 'package:flutter/foundation.dart';

class PrimitiveSearchModel extends ChangeNotifier {
  PrimitiveSearchModel(
    this._repository, {
    this.debounceDuration = const Duration(milliseconds: 300),
  });

  final SearchRepository _repository;
  final Duration debounceDuration;

  SearchState _state = const SearchIdle();
  SearchState get state => _state;

  Timer? _debounce;
  int _generation = 0;
  bool _disposed = false;

  void setQuery(String input) {
    final query = input.trim();
    _debounce?.cancel();
    final generation = ++_generation;

    if (query.isEmpty) {
      _setState(const SearchIdle());
      return;
    }

    _setState(SearchDebouncing(query));
    _debounce = Timer(debounceDuration, () {
      unawaited(_load(query, generation));
    });
  }

  Future<void> refresh() async {
    final query = switch (_state) {
      SearchDebouncing(:final query) ||
      SearchLoading(:final query) ||
      SearchData(:final query) ||
      SearchFailed(:final query, failure: _) => query,
      SearchIdle() => '',
    };
    if (query.isEmpty) return;

    _debounce?.cancel();
    final generation = ++_generation;
    await _load(query, generation, isRefresh: true);
  }

  Future<void> _load(
    String query,
    int generation, {
    bool isRefresh = false,
  }) async {
    if (!_isCurrent(generation)) return;

    final previousResults = switch (_state) {
      SearchData(:final results) => results,
      _ => null,
    };
    _setState(
      isRefresh && previousResults != null
          ? SearchData(query, previousResults, isRefreshing: true)
          : SearchLoading(query),
    );

    try {
      final results = await _repository.search(query);
      if (!_isCurrent(generation)) return;
      _setState(SearchData(query, results));
    } on SearchException catch (error) {
      if (!_isCurrent(generation)) return;
      final failure = SearchFailure(error.code);
      _setState(
        isRefresh && previousResults != null
            ? SearchData(
                query,
                previousResults,
                refreshFailure: failure,
              )
            : SearchFailed(query, failure),
      );
    }
    // Unexpected exceptions should reach the app's error-reporting policy;
    // do not silently turn programming errors into an ordinary empty result.
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _setState(SearchState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _debounce?.cancel();
    super.dispose();
  }
}
```

**Important implementation note:** the code catches only the expected `SearchException`. Unexpected errors from the timer-started `unawaited` future need an explicit application error boundary/reporter in a real app; uncaught asynchronous errors are not a user-facing state policy. One option is inject an error reporter and report unexpected errors inside `_load`, then expose a generic safe failure if product requirements say the screen should recover.

A `ChangeNotifier` can be exposed with `ChangeNotifierProvider(create: (_) => PrimitiveSearchModel(repository))`. Use `create` when Provider owns and disposes the new instance. Use `.value` only to expose an already-owned instance.

**Trade-offs:** few concepts and easy unit testing; broad `notifyListeners()` is less selective, and developers must manage ownership, async races, and disposal themselves. Add selectors/smaller notifiers only when the feature's update pattern warrants them.

## 4. Implementation B — Riverpod `Notifier`

Riverpod makes dependencies and test overrides explicit through a provider container. The notifier still implements the same debounce and latest-request-wins policy; Riverpod does not infer it from the UI.

```dart
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  throw UnimplementedError('Override at the app composition root');
});

final searchControllerProvider =
    NotifierProvider.autoDispose<RiverpodSearchController, SearchState>(
  RiverpodSearchController.new,
);

class RiverpodSearchController extends Notifier<SearchState> {
  static const _debounceDuration = Duration(milliseconds: 300);
  Timer? _debounce;
  int _generation = 0;

  @override
  SearchState build() {
    ref.onDispose(() {
      _generation++;
      _debounce?.cancel();
    });
    return const SearchIdle();
  }

  void setQuery(String input) {
    final query = input.trim();
    _debounce?.cancel();
    final generation = ++_generation;

    if (query.isEmpty) {
      state = const SearchIdle();
      return;
    }

    state = SearchDebouncing(query);
    _debounce = Timer(_debounceDuration, () {
      unawaited(_load(query, generation));
    });
  }

  Future<void> refresh() async {
    final query = switch (state) {
      SearchDebouncing(:final query) ||
      SearchLoading(:final query) ||
      SearchData(:final query) ||
      SearchFailed(:final query, failure: _) => query,
      SearchIdle() => '',
    };
    if (query.isEmpty) return;

    _debounce?.cancel();
    await _load(query, ++_generation, isRefresh: true);
  }

  Future<void> _load(
    String query,
    int generation, {
    bool isRefresh = false,
  }) async {
    if (!ref.mounted || generation != _generation) return;
    final repository = ref.read(searchRepositoryProvider);
    final previousResults = switch (state) {
      SearchData(:final results) => results,
      _ => null,
    };

    state = isRefresh && previousResults != null
        ? SearchData(query, previousResults, isRefreshing: true)
        : SearchLoading(query);

    try {
      final results = await repository.search(query);
      if (!ref.mounted || generation != _generation) return;
      state = SearchData(query, results);
    } on SearchException catch (error) {
      if (!ref.mounted || generation != _generation) return;
      final failure = SearchFailure(error.code);
      state = isRefresh && previousResults != null
          ? SearchData(query, previousResults, refreshFailure: failure)
          : SearchFailed(query, failure);
    }
  }
}
```

Riverpod 3 exposes `Ref.mounted`; retain the post-`await` check because auto-dispose or dependency changes can end the provider's lifetime during a request. As above, route unexpected exceptions through the app's error policy. For production, consider whether an auto-disposed controller is the intended lifetime: while no widget listens, it can be disposed and later recreated. Use a deliberate scope/keep-alive policy if search state must survive route transitions.

UI wiring is concise:

```dart
class SearchPage extends ConsumerWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(searchControllerProvider);
    return Scaffold(
      body: Column(
        children: [
          TextField(
            onChanged: ref.read(searchControllerProvider.notifier).setQuery,
          ),
          Expanded(child: buildSearchBody(state)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: ref.read(searchControllerProvider.notifier).refresh,
        child: const Icon(Icons.refresh),
      ),
    );
  }
}
```

In a more selective UI, watch a derived provider or split widgets according to measured rebuild needs. Do not use `ref.read` in `build` as a substitute for watching values that must update the UI.

**Trade-offs:** explicit dependency graph, easy repository overrides, and scoped lifetimes; provider invalidation and auto-dispose semantics must be understood. A `Notifier` is not automatically a server cache—query identity, freshness, sharing, and invalidation still need design.

## 5. Implementation C — Cubit

Cubit represents commands as methods and emits states. Its explicit `close` lifecycle makes it a good fit when a team already standardizes on BLoC tooling and state-transition observation. This sample owns the debounce timer in the Cubit rather than adding an event transformer.

```dart
import 'dart:async';
import 'package:bloc/bloc.dart';

class SearchCubit extends Cubit<SearchState> {
  SearchCubit(
    this._repository, {
    this.debounceDuration = const Duration(milliseconds: 300),
  }) : super(const SearchIdle());

  final SearchRepository _repository;
  final Duration debounceDuration;

  Timer? _debounce;
  int _generation = 0;

  void setQuery(String input) {
    final query = input.trim();
    _debounce?.cancel();
    final generation = ++_generation;

    if (query.isEmpty) {
      emit(const SearchIdle());
      return;
    }

    emit(SearchDebouncing(query));
    _debounce = Timer(debounceDuration, () {
      unawaited(_load(query, generation));
    });
  }

  Future<void> refresh() async {
    final query = switch (state) {
      SearchDebouncing(:final query) ||
      SearchLoading(:final query) ||
      SearchData(:final query) ||
      SearchFailed(:final query, failure: _) => query,
      SearchIdle() => '',
    };
    if (query.isEmpty) return;

    _debounce?.cancel();
    await _load(query, ++_generation, isRefresh: true);
  }

  Future<void> _load(
    String query,
    int generation, {
    bool isRefresh = false,
  }) async {
    if (isClosed || generation != _generation) return;
    final previousResults = switch (state) {
      SearchData(:final results) => results,
      _ => null,
    };
    emit(
      isRefresh && previousResults != null
          ? SearchData(query, previousResults, isRefreshing: true)
          : SearchLoading(query),
    );

    try {
      final results = await _repository.search(query);
      if (isClosed || generation != _generation) return;
      emit(SearchData(query, results));
    } on SearchException catch (error) {
      if (isClosed || generation != _generation) return;
      final failure = SearchFailure(error.code);
      emit(
        isRefresh && previousResults != null
            ? SearchData(query, previousResults, refreshFailure: failure)
            : SearchFailed(query, failure),
      );
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _debounce?.cancel();
    return super.close();
  }
}
```

Provide the Cubit at the feature/route composition boundary with `BlocProvider`. The provider should own it if created there; do not manually close an instance that a `BlocProvider(create: ...)` owns. As with the other snippets, expected failures are modeled, while unexpected asynchronous exceptions need the app's error-reporting policy.

The equivalent event-driven `Bloc` design would dispatch `QueryChanged` and use an appropriate debounce/restartable policy. Remember that transformers apply to a registered event-handler stream, not as a universal ordering guarantee for every event type; cancellation of a handler does not necessarily abort the underlying HTTP request. See [BLoC concurrency](03-bloc-and-cubit.md#5-concurrency-events-are-not-automatically-sequential).

**Trade-offs:** explicit emitted states and good ecosystem tooling; more conventions and lifecycle code than a local model. Prefer Cubit over Bloc when named methods express the feature intent adequately; prefer events when an explicit event log, event-specific policies, or externally dispatched events materially help.

## 6. Implementation D — reducer core (Redux-style)

Reducers are pure transition functions: they do not own timers or perform HTTP requests. A middleware/effect coordinator observes input/refresh actions, handles debounce and repository calls, then dispatches start/success/failure actions. The reducer remains deterministic and independently testable.

```dart
class SearchFeatureState {
  const SearchFeatureState({
    required this.view,
    required this.latestRequestId,
  });

  final SearchState view;
  final int latestRequestId;
}

sealed class SearchAction {
  const SearchAction();
}

final class SearchInputChanged extends SearchAction {
  const SearchInputChanged(this.query, this.requestId);
  final String query;
  final int requestId;
}

final class SearchRefreshRequested extends SearchAction {
  const SearchRefreshRequested(this.query, this.requestId);
  final String query;
  final int requestId;
}

final class SearchRequestStarted extends SearchAction {
  const SearchRequestStarted(this.query, this.requestId);
  final String query;
  final int requestId;
}

final class SearchRequestSucceeded extends SearchAction {
  const SearchRequestSucceeded(this.query, this.requestId, this.results);
  final String query;
  final int requestId;
  final List<SearchResult> results;
}

final class SearchRequestFailed extends SearchAction {
  const SearchRequestFailed(this.query, this.requestId, this.failure);
  final String query;
  final int requestId;
  final SearchFailure failure;
}

SearchFeatureState reduceSearch(
  SearchFeatureState current,
  SearchAction action,
) {
  return switch (action) {
    SearchInputChanged(query: final raw, requestId: final id) =>
      SearchFeatureState(
        latestRequestId: id,
        view: raw.trim().isEmpty ? const SearchIdle() : SearchDebouncing(raw.trim()),
      ),
    SearchRefreshRequested(query: final query, requestId: final id) =>
      SearchFeatureState(
        latestRequestId: id,
        view: switch (current.view) {
          SearchData(:final results) => SearchData(
              query,
              results,
              isRefreshing: true,
            ),
          _ => SearchLoading(query),
        },
      ),
    SearchRequestStarted(query: final query, requestId: final id)
        when id == current.latestRequestId =>
      SearchFeatureState(
        latestRequestId: id,
        view: switch (current.view) {
          SearchData(:final results) => SearchData(
              query,
              results,
              isRefreshing: true,
            ),
          _ => SearchLoading(query),
        },
      ),
    SearchRequestStarted() => current,
    SearchRequestSucceeded(
      query: final query,
      requestId: final id,
      results: final results,
    ) when id == current.latestRequestId => SearchFeatureState(
        latestRequestId: id,
        view: SearchData(query, results),
      ),
    SearchRequestSucceeded() => current,
    SearchRequestFailed(
      query: final query,
      requestId: final id,
      failure: final failure,
    ) when id == current.latestRequestId => SearchFeatureState(
        latestRequestId: id,
        view: switch (current.view) {
          SearchData(:final results) => SearchData(
              query,
              results,
              refreshFailure: failure,
            ),
          _ => SearchFailed(query, failure),
        },
      ),
    SearchRequestFailed() => current,
  };
}
```

The effect coordinator allocates a monotonically increasing ID for each new query or refresh. `SearchInputChanged` with blank text still advances the ID, invalidating any older in-flight response. For a non-empty query, middleware replaces the pending debounce timer; when it fires, it dispatches `SearchRequestStarted`, calls the repository, then dispatches success/failure with the same ID. The reducer ignores completions whose IDs are no longer current. A refresh effect dispatches `SearchRefreshRequested` and starts immediately without the debounce delay.

Middleware signatures differ between Redux packages, so those APIs are not faked here; implement the coordinator using the version pinned by the app. It must cancel pending timers and invalidate outstanding callbacks when its owning feature/store scope ends. Also define how unexpected exceptions reach error reporting. See [Redux, MobX, and GetX](04-other-state-approaches.md).

**Trade-offs:** transitions are explicit and reducer tests are simple; effect orchestration and immutable state updates add indirection. Use it where action history/auditability or team-wide reducer conventions are valuable, not just to model one field.

## 7. How MobX and GetX map to the same contract

This lab fully implements three popular approaches plus a reducer core. The same requirements can be represented in MobX or GetX, but changing syntax does not change the correctness obligations:

- **MobX:** keep query/results/status as observable fields; put normalization and command behavior in an action; model derived values as computed; own/dispose the debounce reaction/timer. Avoid reactions that outlive the feature.
- **GetX reactive:** use a controller with `.obs` state and render through `Obx`; own/cancel timers in the controller lifecycle. Keep global registration and route ownership explicit.
- **GetX simple:** use a plain state field and call `update()` for intentional updates; do not mix with Rx fields without a documented reason.

For each, test the same observable contract, stale-response policy, and cleanup. Their syntax is covered in [the other approaches chapter](04-other-state-approaches.md); duplicating every package-specific version here would make a comparison lab brittle without adding a new design principle.

## 8. Side-by-side decision matrix

| Concern                 | ChangeNotifier / Provider                     | Riverpod `Notifier`                                | Cubit / Bloc                                                   | Reducer + effects                                            |
| ----------------------- | --------------------------------------------- | -------------------------------------------------- | -------------------------------------------------------------- | ------------------------------------------------------------ |
| State owner             | Explicit object, often feature/route scoped   | Provider container and provider lifecycle          | Cubit/Bloc provided at a boundary                              | Store + reducer; effects owned by middleware/coordinator     |
| Input style             | Public methods                                | Notifier methods                                   | Cubit methods or Bloc events                                   | Actions dispatched to store                                  |
| Async policy            | Hand-coded in model                           | Hand-coded in notifier or composed providers       | Hand-coded in Cubit or event transformers                      | Effect layer coordinates; reducer handles transitions        |
| Dependency substitution | Constructor injection / Provider override     | Provider override                                  | Constructor injection / BlocProvider                           | Middleware/service injection                                 |
| Lifecycle risk          | Forgetting `dispose`/subscription cleanup     | Misunderstood auto-dispose/invalidation            | Forgetting to close manually owned instances                   | Store/effect scope too global; middleware subscriptions leak |
| Test emphasis           | Model transitions and notifications           | Provider overrides, container scope, disposal      | Emitted state sequence, event concurrency                      | Pure reducer plus middleware/effect behavior                 |
| Strong fit              | Small-to-medium feature, minimal dependencies | Explicit composable dependency graph and overrides | Team conventions, observable workflows, structured transitions | Auditable centralized transitions/action history             |
| Main cost               | Mutable model, broad notifications            | Learning/lifecycle concepts                        | Boilerplate and policy choices                                 | Indirection and effect plumbing                              |

There is no benchmark implied by the table. Rebuild count, code volume, team familiarity, feature complexity, and debugging needs should be assessed against the actual app.

## 9. Correctness and async-race walkthrough

Suppose the user types `ca`, then `cat`:

1. `ca` schedules timer T1 and receives generation 1.
2. `cat` cancels T1, schedules T2, and receives generation 2.
3. T2 fires and starts request R2.
4. The user changes to `cater`, starting generation 3 and R3.
5. R2 completes after R3.
6. R2 must not update state because its request generation is no longer current.

Timer cancellation only prevents a timer that has not fired. Request-generation checks protect state correctness after work has started. Transport cancellation can save resources if supported, but it is not a substitute for guarding late results. The repository/API may still process the request.

For production, also decide:

- Should old results remain visible while a new query is loading?
- Is refresh allowed while another request is active?
- Should retry happen automatically, manually, or not at all?
- Are failures classified as offline, unauthorized, rate-limited, validation, or server errors?
- Does search cache by normalized query, locale, account, and filters? If so, this has become server-state/query-cache design; see [server state](05-server-state-and-query-caching.md).

## 10. Testing strategy and examples

Use a fake repository with controllable `Completer`s; do not hit a live endpoint or rely on arbitrary sleeps. Inject the debounce duration/clock where appropriate so tests can advance time deterministically.

```dart
class FakeSearchRepository implements SearchRepository {
  final List<String> queries = [];
  final List<Completer<List<SearchResult>>> requests = [];

  @override
  Future<List<SearchResult>> search(String normalizedQuery) {
    queries.add(normalizedQuery);
    final completer = Completer<List<SearchResult>>();
    requests.add(completer);
    return completer.future;
  }
}
```

A shared behavior matrix makes cross-library tests comparable:

| Case             | Action                                           | Expected observation                                          |
| ---------------- | ------------------------------------------------ | ------------------------------------------------------------- |
| Initial          | Construct controller                             | Idle                                                          |
| Whitespace       | Submit `'   '`                                   | Idle; repository not called                                   |
| Debounce         | Submit `ca`, then `cat` before duration          | Only `cat` is requested                                       |
| Success          | Complete latest request                          | Data with immutable results                                   |
| Empty success    | Complete with `[]`                               | Data with empty list; UI shows empty state, not loading/error |
| Expected failure | Complete with `SearchException`                  | Failure state; retry remains possible                         |
| Out-of-order     | Start old and new requests; finish new, then old | New data remains visible                                      |
| Refresh failure  | Begin with data, refresh, fail                   | Existing data remains plus refresh failure                    |
| Dispose          | Dispose with timer/request outstanding           | Timer canceled; late completion cannot emit/notify            |

### Example reducer race test

For the reducer implementation, the current request ID should be state, so rejecting stale completion is a pure and cheap unit test:

```dart
final current = SearchFeatureState(
  view: const SearchLoading('cat'),
  latestRequestId: 2,
);
final next = reduceSearch(
  current,
  SearchRequestSucceeded('ca', 1, const []),
);
expect(next, current); // old request ID is ignored
```

Also test that stale failures are ignored and a blank query invalidates older IDs. The effect coordinator should have separate deterministic tests for debounce replacement and repository completion.

### What to test in each implementation

- **ChangeNotifier:** test state transitions, notifications on meaningful changes, no notification after dispose, stale completion suppression, and widget rendering through Provider.
- **Riverpod:** create a fresh `ProviderContainer.test`, override `searchRepositoryProvider`, listen to the auto-dispose provider for test lifetime, and verify results and disposal behavior.
- **Cubit/Bloc:** use `bloc_test` or a plain test with a fake repository; assert transitions and reverse-order completion. Test `close` cleanup.
- **Reducer:** exhaustive action cases and stale request-ID no-op as pure tests; separately test debounce/effect coordinator with fake time and repository.
- **Widget tests:** enter text, advance fake time, assert loading/results/error/empty UI, and verify refresh interactions. A state unit test does not prove accessible, correct UI behavior.

### Minimum test checklist

- [ ] Does whitespace clear pending request work?
- [ ] Does debounce call the repository once for the latest input?
- [ ] Can older success and failure responses overwrite a newer query?
- [ ] Are expected and unexpected failures handled differently?
- [ ] Does refresh preserve prior data on failure?
- [ ] Are timers, stream subscriptions, and controllers cleaned up?
- [ ] Does switching user/account clear or isolate the right cached state?
- [ ] Does the screen expose accessible progress, empty, error, and retry behavior?

## 11. Common implementation mistakes

1. **Assuming debounce means cancellation.** Debounce delays starting work; it does not stop an already-running request.
2. **Assuming cancellation means stale results are impossible.** Guard every completion with a request ID/generation.
3. **Catching every exception and showing “no results.”** Empty success and failure are different product states; unexpected bugs need observability.
4. **Starting requests in `build`.** Flutter can call `build` repeatedly; dispatch intent from input/lifecycle boundaries, not rendering.
5. **Making the state manager own HTTP and cache policy accidentally.** Keep repository/query policy explicit and reusable.
6. **Leaving timers alive after the feature ends.** Dispose/cancel at the actual ownership boundary and guard late callbacks.
7. **Using one global controller by default.** Search state may contain private query/results; define account and route scope.
8. **Testing only the happy path.** Race ordering, empty data, refresh failure, and disposal are where correctness defects commonly hide.
9. **Over-optimizing rebuilds before profiling.** Establish correct ownership and transitions first, then measure.
10. **Equating more boilerplate with more architecture.** A framework is valuable only if its conventions improve consistency, observability, or change safety for this team.

## 12. Interview questions and model answers

### Q1. Which implementation would you choose for a new search screen?

**Answer:** I would first ask how the app manages neighboring feature state, what lifecycle the search should have, and whether the results require shared caching. For a small route-scoped feature, a simple notifier/Cubit can be sufficient. If the team standardizes on Riverpod, a provider-backed notifier gives consistent overrides and dependency composition. I would not choose based only on syntax; I would preserve the same race, error, and test policies in any implementation.

### Q2. Why use a generation counter if the timer is canceled?

**Answer:** A timer can be canceled only before it fires. Once a request starts, canceling the timer has no effect. A monotonically increasing generation lets the owner discard completions from obsolete requests even if transport cancellation is unavailable or late.

### Q3. Why retain results for refresh but not every new query?

**Answer:** Refresh asks for the same query, so prior data can remain useful while revalidating. A different query represents a different result set; showing old results without clearly labeling them can mislead users. The UI could choose to preserve them, but the state should identify which query they belong to.

### Q4. Does Riverpod/Cubit/Redux solve server caching here?

**Answer:** No. They can expose request state, but cache key identity, freshness, deduplication, invalidation, pagination, account isolation, and offline semantics remain explicit design decisions or responsibilities of a dedicated query/cache layer.

### Q5. How do you keep these implementations fair to compare?

**Answer:** Hold the contract constant: same state variants, repository, debounce delay, latest-wins rule, refresh behavior, and behavioral test matrix. Then compare ownership, dependency wiring, lifecycle, error observability, test setup, team conventions, and maintenance cost—not line count alone.

### Q6. What is missing before shipping the sample?

**Answer:** Value equality, unexpected-error reporting, transport cancellation if supported, actual package-version compilation, accessibility review, and product-level decisions for localization, retry, cache, authorization, and lifecycle. A teaching sample intentionally omits some of that machinery but should identify it honestly.

## 13. Exercises

1. Implement the same behavior in the library used by your current/target team. Use the shared behavior matrix as acceptance criteria.
2. Change the race policy from latest-wins to serialized writes. Which parts of the code and tests change, and why?
3. Preserve old results while a new query is loading. Add the query label so stale data cannot be mistaken for current results.
4. Add retry with bounded exponential backoff and jitter. Define which failures are retryable and ensure manual refresh does not duplicate a mutation.
5. Extend the query identity to include locale, category filters, and account ID. Explain how account switching invalidates or isolates results.
6. Add a widget test for keyboard submission, progress semantics, empty results, and recoverable error announcement.
7. Review the reducer sketch: complete its request-ID model and write a test proving stale failures are ignored as well as stale successes.
8. Write a short architecture decision record choosing one approach for a 12-person team with several feature squads; include costs, migration path, and reversal signals.

## Readiness checklist

- [ ] State the behavior contract before choosing a package.
- [ ] Explain latest-wins debounce separately from network cancellation.
- [ ] Implement equivalent state transitions in at least two approaches.
- [ ] Identify timer, request, provider, and route lifetimes.
- [ ] Preserve refresh data and distinguish empty success from failure.
- [ ] Test out-of-order completion with deterministic fakes.
- [ ] Distinguish UI/client state from server cache and persistence.
- [ ] Defend the choice with team/product constraints and explicit trade-offs.

## Related material

- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [Flutter primitives and Provider](01-built-in-state-and-provider.md)
- [Riverpod](02-riverpod.md)
- [BLoC and Cubit](03-bloc-and-cubit.md)
- [Redux, MobX, and GetX](04-other-state-approaches.md)
- [Server state and query caching](05-server-state-and-query-caching.md)
- `07-forms-and-validation.md` _(planned; see the [expansion roadmap](../../plan.md))_
- [Expansion roadmap](../../plan.md)
