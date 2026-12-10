# State Management Deep Dive 03 — BLoC and Cubit

> **Version note:** The official `bloclibrary.dev` guides were checked on 2026-12-10. Examples use modern `on<Event>` handlers; do not copy the deprecated `mapEventToState` style from older tutorials. Check the versions of `bloc`, `flutter_bloc`, `bloc_concurrency`, and `bloc_test` in your project before relying on exact APIs.

> **Prerequisite:** [State modeling and ownership](00-state-modeling-and-ownership.md), [Flutter primitives and Provider](01-built-in-state-and-provider.md), and [server-state/query caching](05-server-state-and-query-caching.md).

## 1. What BLoC and Cubit provide

The `bloc` package provides a predictable state-transition model for Dart. `flutter_bloc` adds Flutter widgets and dependency/lifecycle helpers. A Cubit exposes methods that emit state. A Bloc accepts typed events and maps them to state transitions.

Both approaches expose state as an output stream and can be tested independently of widgets. BLoC adds an explicit event layer and event-handler concurrency controls; Cubit has fewer concepts and is often the better fit when named method calls are sufficient.

Neither approach dictates your backend, repository, query-cache freshness, or offline conflict policy. A Bloc can call a repository; it should not become a second uncoordinated server cache.

## 2. Cubit: direct commands, state output

Use Cubit when the state transitions are clear from a small set of method calls and an event object would mostly duplicate the method name.

```dart
import 'package:bloc/bloc.dart';

class CounterCubit extends Cubit<int> {
  CounterCubit() : super(0);

  void increment() => emit(state + 1);
  void decrement() => emit(state - 1);
  void reset() => emit(0);
}
```

A Cubit starts with an initial state. Methods act as commands; `emit` publishes a new state. In production, expose domain-level operations (`submitOrder`, `refreshFeed`) instead of generic setters that let any caller violate invariants.

### Flutter UI

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class CounterPage extends StatelessWidget {
  const CounterPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: BlocBuilder<CounterCubit, int>(
          builder: (context, count) => Text('Count: $count'),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: context.read<CounterCubit>().increment,
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

`BlocBuilder` is for rendering and should remain a pure function of state. Use `context.read` for a one-time action, not to read state that the widget needs to keep in sync.

## 3. Bloc: explicit events and transitions

Use Bloc when the event is meaningful independently of the method call: multiple input sources can dispatch it, event ordering/concurrency matters, the team benefits from event logs, or a complex workflow needs explicit intent types.

```dart
sealed class CounterEvent {
  const CounterEvent();
}

final class IncrementPressed extends CounterEvent {
  const IncrementPressed();
}

final class DecrementPressed extends CounterEvent {
  const DecrementPressed();
}

class CounterBloc extends Bloc<CounterEvent, int> {
  CounterBloc() : super(0) {
    on<IncrementPressed>((event, emit) => emit(state + 1));
    on<DecrementPressed>((event, emit) => emit(state - 1));
  }
}
```

The event describes an input/intent; state describes the current output. In real features, events are commonly immutable and carry only the data required for the transition.

Avoid events that simply mirror every private implementation detail. An event should represent an action or occurrence that matters to the feature's behavior.

## 4. State modeling and equality

A state should represent valid, user-relevant facts. Prefer immutable state and explicit alternatives for mutually exclusive conditions. Avoid `isLoading`, `hasError`, and `hasData` combinations that can conflict.

Many teams use a value-equality solution (for example, Equatable or generated immutable models) so duplicate equivalent states compare predictably and tests are readable. Those are dependencies, not requirements. If state uses identity equality, structurally equivalent instances may not compare as equal. Ensure collection fields are not mutated after emission; mutating emitted state undermines predictable transitions and selectors.

For an async search, consider whether refresh preserves prior results. A `SearchState` might carry query, items, phase, and a typed failure; or use sealed loading/data/error variants when data should not coexist with failure. The correct state shape follows UX semantics, not the BLoC API.

## 5. Concurrency: events are not automatically sequential

Modern Bloc processes event handlers concurrently by default. Each `on<E>` registration is a handler bucket; an event transformer applies to that registration, not necessarily globally across different event types. Two event types can still run concurrently even if one handler is sequential.

The `bloc_concurrency` package provides common transformers:

| Transformer | Typical intent | Example |
| --- | --- | --- |
| `concurrent()` | Allow overlapping independent work (default behavior) | Independent analytics/report loads |
| `sequential()` | Process a handler's events FIFO, one at a time | Ordered local writes or a command queue |
| `droppable()` | Ignore new events while one handler is active | Prevent repeated submit taps while processing |
| `restartable()` | Stop the prior handler's output when a newer event arrives | Latest-query-wins search/filter changes |

Select a transformer based on semantics, not just perceived performance. `sequential` can build an unbounded queue under a burst; `droppable` intentionally loses events; `restartable` controls handler processing but does not universally abort underlying network/CPU work. Different registered event types may need cross-type coordination.

### Race-policy example

For a search box, latest query generally wins. A Bloc handler may use `restartable()` for `QueryChanged`; the repository/client should still support cancellation where possible, and code should avoid applying stale completions. For a payment submission, dropping repeated UI taps is a UX guard, not a correctness guarantee: server-side idempotency and status reconciliation remain necessary.

For ordered edits, sequential processing may be appropriate, but consider persistence and app suspension. For truly independent loads, concurrent handling is often better.

## 6. Async search with Bloc

The example shows event registration, request state, and a transformer. `SearchRepository`, `SearchResult`, and immutable value equality are feature-specific. It is an implementation sketch; production code should classify expected errors, preserve stale results when desired, and use a cancellable request abstraction if the transport supports it.

```dart
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';

sealed class SearchEvent {
  const SearchEvent();
}

final class QueryChanged extends SearchEvent {
  const QueryChanged(this.query);
  final String query;
}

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

final class SearchLoaded extends SearchState {
  const SearchLoaded(this.query, this.results);
  final String query;
  final List<SearchResult> results;
}

final class SearchFailed extends SearchState {
  const SearchFailed(this.query, this.failure);
  final String query;
  final SearchFailure failure;
}

class SearchBloc extends Bloc<SearchEvent, SearchState> {
  SearchBloc(this._repository) : super(const SearchIdle()) {
    on<QueryChanged>(_onQueryChanged, transformer: restartable());
  }

  final SearchRepository _repository;

  Future<void> _onQueryChanged(
    QueryChanged event,
    Emitter<SearchState> emit,
  ) async {
    final query = event.query.trim();
    if (query.isEmpty) {
      emit(const SearchIdle());
      return;
    }

    emit(SearchLoading(query));
    try {
      final results = await _repository.search(query);
      if (emit.isDone) return;
      emit(SearchLoaded(query, List.unmodifiable(results)));
    } on SearchException catch (error) {
      if (emit.isDone) return;
      emit(SearchFailed(query, SearchFailure(error.code)));
    }
  }
}
```

`Emitter.isDone` is used to avoid emitting after a handler has completed/canceled; verify exact package-version API. `restartable` does not promise to stop the underlying HTTP request. If the repository supports cancellation, connect the cancellation lifecycle explicitly. Unexpected programming errors should not be silently converted to ordinary user-facing failures; let the app's error-reporting policy observe them.

The simplified state drops old data while loading. A production search may preserve the last good results and represent `isRefreshing` separately. The key invariant is that obsolete handlers cannot overwrite the latest query's state.

## 7. Flutter integration widgets

`flutter_bloc` supplies widgets with distinct responsibilities:

- `BlocProvider`: makes a Bloc/Cubit available to descendants and commonly owns/ closes an instance created by `create`.
- `BlocBuilder`: rebuilds UI from state; builder should be pure.
- `BlocSelector`: rebuilds from an immutable selected projection when it changes.
- `BlocListener`: performs one-time side effects such as navigation or a snackbar; it is not called for the initial state.
- `BlocConsumer`: combines builder and listener when both genuinely belong at the same boundary.
- `RepositoryProvider`: exposes repository/dependency instances, often disposed with the scope when created there.

Example ownership boundary:

```dart
BlocProvider(
  create: (context) => SearchBloc(context.read<SearchRepository>()),
  child: const SearchPage(),
)
```

A Bloc created via `BlocProvider(create: ...)` is owned by that provider and closed when removed. `BlocProvider.value` exposes an existing instance; its lifecycle belongs elsewhere, so the provider does not close it. Do not create a fresh bloc with `.value` on each build or close an instance from multiple owners.

Use `MultiBlocProvider`/`MultiRepositoryProvider` to reduce nesting when useful; it does not change the ownership model. Keep blocs scoped to the feature/route lifetime unless the state must survive longer.

## 8. Side effects and state listeners

Use `BlocListener` for one-off actions. Do not navigate or show dialogs in a builder because builders can run repeatedly.

```dart
BlocListener<CheckoutCubit, CheckoutState>(
  listenWhen: (previous, current) =>
      previous.status != current.status,
  listener: (context, state) {
    if (state.status == CheckoutStatus.completed) {
      Navigator.of(context).pop(true);
    } else if (state.status == CheckoutStatus.failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checkout could not be completed')),
      );
    }
  },
  child: const CheckoutForm(),
)
```

A listener may not replay an effect after restoration/recreation. If an action must be durable, model it as state/data and reconcile it rather than relying on a transient one-time effect. Avoid duplicate effects when multiple listeners are mounted.

## 9. Dependency injection and lifecycle

Constructor injection keeps Bloc/Cubit dependencies explicit:

```dart
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit(this._repository) : super(const ProfileInitial());
  final ProfileRepository _repository;
}
```

Compose concrete repositories near the app/feature boundary, then create the bloc with the scope that owns it. `BlocProvider` can own a created Bloc/Cubit; manually created instances must be closed by their owner. Any stream subscriptions, controllers, or timers created by a bloc need cleanup in `close()` where appropriate before/with `super.close()` according to API contract.

Avoid using `BuildContext` as a service locator throughout domain logic. Resolve an owned dependency at the composition boundary and inject it.

## 10. Testing

Use plain `test` for Cubit/Bloc behavior and `bloc_test` when its emitted-state assertion API improves readability. Inject fakes for repositories and control async completion with `Completer`; avoid live services and arbitrary sleeps.

```dart
import 'package:bloc_test/bloc_test.dart';
import 'package:test/test.dart';

void main() {
  group('CounterCubit', () {
    blocTest<CounterCubit, int>(
      'emits one incremented value',
      build: CounterCubit.new,
      act: (cubit) => cubit.increment(),
      expect: () => [1],
    );
  });
}
```

For async Bloc tests, assert initial state, event-to-state output, errors, and ordering/concurrency behavior. Test transformers explicitly when correctness depends on them: e.g. start two delayed events and complete them in reverse order. Close manually created Cubit/Bloc instances in tests that do not use a helper managing lifecycle.

Widget tests should cover rendering and interaction with `BlocProvider` and fakes. Test `BlocListener` side effects at the widget boundary. `buildWhen`/`listenWhen` are performance/behavior filters, not correctness substitutes for a well-modeled state.

## 11. Observability and debugging

A `BlocObserver` can observe creation, events, transitions, errors, and closure across Blocs/Cubits. Use it to add useful diagnostic context and debug unexpected transitions. Redact credentials, personal data, and sensitive event payloads before logging; event names are not automatically safe if payloads contain user data.

When debugging, trace: which event entered, which handler bucket received it, which transformer applies, what dependencies completed, whether another event overlapped, and which state was emitted. For duplicate rebuilds, inspect state equality and selector outputs before adding broad filters.

## 12. Bloc/Cubit versus Riverpod, Provider, and `setState`

| Approach | Strong fit | Costs / questions |
| --- | --- | --- |
| `setState` | Tiny local UI state | Does not coordinate independent consumers. |
| Provider + `ChangeNotifier` | Straightforward mutable feature model and tree-scoped DI | Explicit notification discipline; no built-in event log or server cache contract. |
| Cubit | Feature state with a small set of direct commands | Fewer concepts, but intent/concurrency semantics may be implicit in method calls. |
| Bloc | Explicit event-driven transitions, observable intent, and per-event concurrency policy | More types/boilerplate; avoid event classes for trivial actions without value. |
| Riverpod | Provider dependency graph, scoped overrides, reactive async composition | Different lifecycle mental model; provider invalidation is not domain event history. |

Choosing Bloc does not automatically make code more testable or scalable. A clear Cubit or Provider model may be more maintainable for simple features. Conversely, explicit Bloc events and transformers can be valuable for workflows where intent, ordering, and auditing matter.

## 13. Common mistakes

- Assuming all Bloc events are sequential; modern handlers are concurrent by default.
- Assuming `sequential()` applies across all event types; transformers are attached to handler registrations/buckets.
- Using `restartable` as if it always aborts an HTTP request.
- Using `droppable` for a user action where dropping an event loses required work.
- Emitting mutable objects or relying on identity equality for value state.
- Putting network/cache policy directly in the Bloc and duplicating a repository cache.
- Calling navigation/dialog APIs inside `BlocBuilder`.
- Creating a bloc with the wrong Provider constructor or closing it from multiple owners.
- Treating `BlocListener` as durable event storage or expecting it to fire for the initial state.
- Catching every exception and converting programming errors into ordinary error UI.
- Logging all events/transitions without redacting payloads.

## 14. Interview questions and model answers

### Q1. When do you choose Cubit over Bloc?

**Answer:** I choose Cubit when a small set of direct commands clearly describes the feature and event objects would add little value. I choose Bloc when explicit intent types, event tracing, multiple event sources, or event-specific concurrency policies improve correctness and team understanding.

### Q2. Are Bloc events sequential?

**Answer:** Not by default in modern Bloc. Event handlers run concurrently unless a transformer changes behavior. A transformer is applied to its registered handler type; different event handlers may still overlap. I define ordering/dropping/restart behavior per event and test races.

### Q3. Does `restartable()` cancel a network request?

**Answer:** It cancels/replaces the handler's event-processing stream, but underlying work may continue unless cancellation is connected to the transport. I also guard stale emissions and let the repository/client own actual cancellation semantics.

### Q4. What belongs in state versus a listener effect?

**Answer:** State describes durable facts the UI can render, such as loading/data/failure. A listener handles one-time actions such as navigation or a snackbar. If something must survive recreation or be reconciled, it should not exist only as a transient effect.

### Q5. How would you choose between a Bloc and a query/cache library?

**Answer:** They solve different concerns. Bloc models feature events and state transitions; a query/cache layer models server data identity, freshness, invalidation, and refetch. I can combine them, but define one cache owner and avoid duplicated sources of truth.

## 15. Exercises

1. Implement a Cubit for a two-step local wizard. Decide which values belong in state and test back/forward transitions.
2. Rewrite a simple counter Cubit as a Bloc. Explain whether explicit event types improve anything.
3. Build a search Bloc with `restartable()` and fake requests that complete out of order. Prove stale results do not win and verify whether underlying work was actually canceled.
4. Implement a sequential save queue and a droppable submit action; state the user-visible semantics and test bursts of events.
5. Use BlocProvider/RepositoryProvider and verify creation/closure occurs exactly once at the intended scope.
6. Add `BlocListener` for a completed flow; test that rebuilding does not repeat navigation/snackbar effects.
7. Compare a Cubit, Bloc, and Riverpod notifier for the same feature, including test burden and async race policy.

## Readiness checklist

- [ ] Explain the difference between Cubit commands and Bloc events.
- [ ] Model immutable states and event/state boundaries.
- [ ] Explain concurrent default event handling and transformer scope.
- [ ] Choose concurrent/sequential/droppable/restartable semantics deliberately.
- [ ] Distinguish handler cancellation from underlying I/O cancellation.
- [ ] Use Builder/Selector for pure rendering and Listener for effects.
- [ ] Own/close blocs and dependencies at the right scope.
- [ ] Test transitions, races, lifecycle, and effects with fakes.
- [ ] Compare BLoC/Cubit fairly with Provider/Riverpod and server-state caching.

## References

- [Bloc concepts](https://bloclibrary.dev/bloc-concepts/)
- [Flutter Bloc concepts](https://bloclibrary.dev/flutter-bloc-concepts/)
- [Testing](https://bloclibrary.dev/testing/)
- [Getting started and package list](https://bloclibrary.dev/getting-started/)
- [Bloc migration guide](https://bloclibrary.dev/migration/)
- [`bloc_concurrency` API](https://pub.dev/packages/bloc_concurrency)
- [`bloc_test` package](https://pub.dev/packages/bloc_test)

## Related material

- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [Flutter primitives and Provider](01-built-in-state-and-provider.md)
- [Riverpod](02-riverpod.md)
- [Server state and query caching](05-server-state-and-query-caching.md)
- [Core state-management overview](../../05-state-management-and-data-flow.md)
- [Expansion roadmap](../../plan.md)
