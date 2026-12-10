# State Management Deep Dive 02 — Riverpod

> **Version note:** Riverpod documentation was reviewed on 2026-12-10. Examples use the Riverpod 3-style API concepts, with manual provider declarations unless marked otherwise. Riverpod changes between major versions; check the package constraints, current docs, and migration guide before copying code. Code generation is optional.

> **Prerequisite:** [State modeling and ownership](00-state-modeling-and-ownership.md), [Flutter primitives and Provider](01-built-in-state-and-provider.md), and [server-state/query caching](05-server-state-and-query-caching.md).

## 1. What Riverpod is—and is not

Riverpod is a provider-based dependency and state-management framework. A provider declaration describes how to create or derive a value; provider state is stored in a `ProviderContainer`, which Flutter apps expose through `ProviderScope`. Providers are not mutable global state themselves. Multiple containers can hold independent instances of the same provider declarations, which is useful for tests and scoped environments.

Riverpod provides dependency composition, caching within a container, reactive invalidation, lifecycle hooks, overrides, and convenient async values. It does **not** automatically choose your domain model, server freshness policy, offline conflict strategy, or API error semantics. Those remain design decisions.

Add the Flutter integration package `flutter_riverpod` to a Flutter app. Pure Dart applications use the `riverpod` package. Code generation may also involve `riverpod_annotation`, `riverpod_generator`, and `build_runner`; exact dependency commands/versions belong to the project setup and are deliberately not embedded here.

## 2. Core mental model

```text
Provider declaration (recipe, usually top-level)
       ↓ evaluated/cached inside
ProviderContainer (Flutter: ProviderScope)
       ↓ observed by
Consumer / ConsumerWidget / ConsumerStatefulWidget
       ↓
ref.watch / ref.read / ref.listen
```

- **Provider:** a typed recipe for creating or deriving a value; the provider declaration itself is not the mutable instance.
- **Container:** stores the state associated with provider declarations and resolves dependencies.
- **Scope:** a widget that creates/exposes a container in a Flutter subtree.
- **Consumer:** gives a widget access to `WidgetRef`.
- **Ref:** lets provider logic watch/read/listen to dependencies and register lifecycle behavior.

A provider can be recomputed when a watched dependency changes, explicitly invalidated, or disposed based on its lifecycle. Treat provider lifetime as a design choice rather than assuming every value lives for the whole app.

## 3. Install the root scope and expose a dependency

A Flutter app needs a `ProviderScope` above Riverpod consumers. Build the dependency graph at an application boundary and override abstract dependencies with concrete implementations.

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  final repository = HttpTodoRepository(/* configured client */);
  runApp(
    ProviderScope(
      overrides: [
        todoRepositoryProvider.overrideWithValue(repository),
      ],
      child: const TodoApp(),
    ),
  );
}

final todoRepositoryProvider = Provider<TodoRepository>(
  (ref) => throw UnimplementedError(
    'Override todoRepositoryProvider in the app composition root',
  ),
);
```

The placeholder throws only if consumed without an override, making configuration errors visible. A real application can instead build the concrete dependency in the provider when that is the desired ownership/lifecycle. Do not create a new HTTP client or database connection each time a consumer rebuilds.

An override can supply a fake repository in tests or an environment-specific implementation. Keep secrets out of provider declarations and build-time client configuration.

## 4. Reading, watching, and listening

### `ref.watch`

Use `watch` for a declarative dependency: when the watched provider's value changes, the current provider/widget reacts. In a provider's `build`, this also describes a dependency edge that can trigger recomputation.

```dart
final displayNameProvider = Provider<String>((ref) {
  final profile = ref.watch(profileProvider);
  return '${profile.firstName} ${profile.lastName}';
});
```

In a `ConsumerWidget`, `ref.watch` subscribes the widget to state and rebuilds it when that state changes:

```dart
class TodoCount extends ConsumerWidget {
  const TodoCount({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(todoCountProvider);
    return Text('Todos: $count');
  }
}
```

### `ref.read`

Use `read` for a one-time access, commonly inside a user action. Reading during build to avoid listening when the UI actually depends on the value can result in stale UI.

```dart
onPressed: () => ref.read(counterProvider.notifier).increment(),
```

### `ref.listen`

Use `listen` for imperative reactions/effects such as showing a snackbar or coordinating navigation from a state transition. In Flutter, register the listener from a Consumer build context according to the current API; avoid performing the same effect directly in `build`.

```dart
class SaveButton extends ConsumerWidget {
  const SaveButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<void>>(saveProvider, (previous, next) {
      next.when(
        data: (_) {},
        loading: () {},
        error: (error, stackTrace) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save')),
          );
        },
      );
    });

    return FilledButton(
      onPressed: () => ref.read(saveProvider.notifier).save(),
      child: const Text('Save'),
    );
  }
}
```

The example is illustrative: the save provider and model are feature-specific. Ensure an effect is not replayed unexpectedly and do not show raw exception text to users.

## 5. Choosing a provider shape

Riverpod offers providers for synchronous values, futures, streams, and mutable state via notifiers. Choose based on the data's behavior, not on a desire to put every value in a class.

| Need                                           | Typical provider                                 | Notes                                                                                         |
| ---------------------------------------------- | ------------------------------------------------ | --------------------------------------------------------------------------------------------- |
| Immutable dependency/derived synchronous value | `Provider<T>`                                    | Good for repositories/configuration/derived values.                                           |
| One async computation or remote read           | `FutureProvider<T>`                              | Exposes loading/data/error state; method calls/mutations may belong in a notifier/repository. |
| Ongoing event source                           | `StreamProvider<T>`                              | Consider stream ownership, cancellation, and buffering.                                       |
| Mutable synchronous feature state              | `NotifierProvider<Notifier, State>`              | State transitions and commands live in a `Notifier`.                                          |
| Mutable async feature state                    | `AsyncNotifierProvider<AsyncNotifier, State>`    | Useful when state loads asynchronously and has user-triggered mutations.                      |
| Parameterized state/query                      | `.family` or generated function/class parameters | Each distinct parameter combination has its own provider instance; stable equality matters.   |

Riverpod 3 includes additional provider forms and experimental capabilities. Do not adopt experimental persistence/mutation APIs for critical production behavior without checking support status and migration guarantees.

## 6. Synchronous state with `Notifier`

A simple counter demonstrates the split between provider declaration and notifier logic:

```dart
final counterProvider = NotifierProvider<Counter, int>(Counter.new);

class Counter extends Notifier<int> {
  @override
  int build() => 0;

  void increment() => state++;
  void reset() => state = 0;
}
```

The UI watches the state and reads the notifier to send a command:

```dart
class CounterScreen extends ConsumerWidget {
  const CounterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(counterProvider);
    return Scaffold(
      body: Center(child: Text('Count: $count')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => ref.read(counterProvider.notifier).increment(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
```

Keep the state model meaningful. For larger state, use immutable values or sealed variants and expose domain actions instead of mutable fields. Notifier methods are commands; `build` describes the state/dependencies, not a constructor for hidden one-off side effects.

## 7. Async reads with `FutureProvider`

A `FutureProvider` is useful for an async read whose state is consumed by one or more widgets. `AsyncValue<T>` represents loading, data, or error states.

```dart
final todoRepositoryProvider = Provider<TodoRepository>(
  (ref) => throw UnimplementedError('Override in app setup'),
);

final todosProvider = FutureProvider<List<Todo>>((ref) {
  final repository = ref.watch(todoRepositoryProvider);
  return repository.loadTodos();
});
```

Render each outcome explicitly:

```dart
class TodoList extends ConsumerWidget {
  const TodoList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todos = ref.watch(todosProvider);
    return todos.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => Center(
        child: FilledButton(
          onPressed: () => ref.invalidate(todosProvider),
          child: const Text('Retry'),
        ),
      ),
      data: (items) => items.isEmpty
          ? const Center(child: Text('No todos'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(items[index].id),
                title: Text(items[index].title),
              ),
            ),
    );
  }
}
```

Use `AsyncValue` APIs such as `when`/pattern matching according to the pinned Riverpod version. Keep user-safe presentation messages separate from diagnostic errors. Decide whether a refresh should retain previous data; do not assume a full loading screen is correct for every refetch.

## 8. Mutable async state with `AsyncNotifier`

Use an `AsyncNotifier` when the feature has async initialization plus user actions that mutate/reload that state. The repository owns transport/data policy; the notifier maps operations to UI-visible state.

```dart
final todoListProvider =
    AsyncNotifierProvider<TodoList, List<Todo>>(TodoList.new);

class TodoList extends AsyncNotifier<List<Todo>> {
  @override
  Future<List<Todo>> build() {
    final repository = ref.watch(todoRepositoryProvider);
    return repository.loadTodos();
  }

  Future<void> add(String title) async {
    final repository = ref.read(todoRepositoryProvider);
    final nextState = await AsyncValue.guard(() async {
      await repository.addTodo(title);
      return repository.loadTodos();
    });

    // Riverpod 3: an async operation can finish after this provider is disposed.
    if (!ref.mounted) return;
    state = nextState;
  }
}
```

This simple mutation keeps the previous state visible while the operation runs and assigns either new data or an error afterward. A product may instead expose a submitting state, optimistic update, partial failure, or mutation status separately. Define overlapping `add` semantics: serialize, allow concurrent operations, or use operation IDs/reconciliation. `AsyncValue.guard` captures an operation's failure into `AsyncError`; it does not choose retry/idempotency policy for your domain operation.

Riverpod 3's `Ref.mounted` is important after asynchronous gaps when provider disposal is possible. On older major versions, lifecycle APIs differ; follow that version's guidance and cancel/guard work appropriately.

## 9. Families: parameterized dependencies and query identity

A family maps parameters to separate provider instances. It is useful for a profile by ID or a search by filter/query. Its parameters need value equality for cache identity to behave as intended.

```dart
final userProvider = FutureProvider.family<User, String>((ref, userId) {
  final repository = ref.watch(userRepositoryProvider);
  return repository.loadUser(userId);
});
```

For multiple parameters, prefer an immutable value object with stable `==`/`hashCode`, or a Dart 3 record when a small tuple is sufficient. Include all response-varying inputs, including account/tenant identity, but never raw credentials. This is the same cache-key correctness problem discussed in [server state](05-server-state-and-query-caching.md).

Family instances can accumulate for many parameter values. The official docs recommend automatic disposal for parameterized providers in common cases. Code-generated providers enable automatic disposal by default unless configured to keep alive; manual providers configure lifecycle explicitly. Verify Riverpod 3 syntax/behavior for the exact provider type and avoid retaining unbounded search-key state.

## 10. Dependency graph, invalidation, and refresh

`ref.watch` inside a provider's `build` declares a reactive dependency. If the dependency changes, the provider can recompute, and its previous state/resources are disposed. Register cleanup with `ref.onDispose` for owned subscriptions/controllers; cleanup callbacks should release resources rather than mutate other provider state.

- `ref.invalidate(provider)` marks state for recomputation when next needed; useful after a successful mutation.
- `ref.refresh(provider)` invalidates and reads the provider immediately, returning the new value/result shape; use when the immediate result is needed.

For a mutation that changes a todo list, invalidate the list query after the repository confirms success. Avoid invalidating too broadly (wasted requests) or maintaining two independent caches. If multiple queries are affected, document that relationship or update normalized data through one source of truth.

## 11. Provider lifecycle, scopes, and disposal

Riverpod provides automatic disposal and lifecycle hooks. In Riverpod 3, out-of-view providers may be paused by default, and the lifecycle includes changes from previous versions; do not assume old keep-alive/background behavior. A parameterized provider commonly needs automatic disposal to avoid accumulating one state per parameter combination.

Useful lifecycle tools include `ref.onDispose`, `ref.onCancel`, `ref.onResume`, and `ref.mounted` (check exact availability/signature against the pinned version). Use `onDispose` to close a stream subscription or cancel an owned request if the transport supports it. A cancellation callback does not guarantee the remote operation was undone.

`ProviderScope` can establish overrides and scopes for subtrees. Scoping increases flexibility but also makes dependencies harder to trace if used indiscriminately. Keep the composition root explicit and use nested scopes only for a real isolation/override/lifetime need.

## 12. Automatic retry: useful but not a business policy

Riverpod 3 automatically retries provider failures by default with bounded retry behavior (official docs describe up to 10 attempts by default; consult the current migration guide for exact policy). It can help transient provider computation failures, but it is not a substitute for operation-specific retry design.

- Understand which provider errors are retried and how to customize/disable retry at scope/provider level.
- Avoid treating mutations as safely repeatable unless the server operation is idempotent.
- Respect rate limits and `Retry-After` where relevant.
- Avoid stacking library retries on top of HTTP-client retries without a total attempt/time budget.
- Test retry behavior deterministically; make tests disable or control automatic retry when necessary.

This behavior differs from Riverpod 2 and is a migration/version concern. Do not assume every error, mutation, or SDK version has identical behavior.

## 13. Code generation: optional trade-off

Riverpod supports manual declarations and generated providers. Generated code can improve syntax, support flexible parameter lists, and reduce provider-kind boilerplate, but introduces annotations, generated files, build_runner setup, and build/IDE feedback cost.

Choose code generation when the project already relies on it or the team accepts the workflow and benefits. Keep generator version aligned with runtime/annotation versions, document commands, and ensure CI verifies generated output. Manual providers remain a valid approach. Do not mix examples from codegen and manual APIs without labeling the difference.

## 14. Testing with overrides

A key Riverpod testing pattern is constructing a fresh container for each test and overriding external dependencies. In Riverpod 3, `ProviderContainer.test()` is the preferred test helper and automatically disposes the container at test completion.

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('loads todos from the repository', () async {
    final container = ProviderContainer.test(
      overrides: [
        todoRepositoryProvider.overrideWithValue(
          FakeTodoRepository([const Todo(id: 't-1', title: 'Prepare')]),
        ),
      ],
    );
    final subscription = container.listen(todosProvider, (previous, next) {});

    await container.read(todosProvider.future);

    expect(subscription.read().requireValue.single.title, 'Prepare');
  });
}
```

The `FakeTodoRepository` and `Todo` are feature test types. Keeping a listener is important for auto-dispose providers so the provider remains alive during assertions. Each test should use a fresh container; do not share provider state across tests.

For widget tests, wrap the widget in `ProviderScope(overrides: [...])`. Test loading, error, retry, mutation, and disposal behavior, not only the happy path. Override repositories/clients rather than mocking Riverpod internals. Test asynchronous races with completers, not arbitrary delays.

## 15. Server state and Riverpod

Riverpod can express async dependencies and parameterized reads; this does not mean every server-state concern is solved automatically. Define query identity, freshness, invalidation, deduplication, pagination, mutation reconciliation, account isolation, and persisted-cache policy as described in [Server State and Query Caching](05-server-state-and-query-caching.md).

A useful division is:

- repository/API client: transport, parsing, domain errors, persistence policy;
- provider/family: dependency composition and reactive access for a parameterized resource;
- notifier: feature commands and presentation-relevant mutation state;
- UI: render `AsyncValue` and send user actions.

Avoid fetching the same server data once in a `FutureProvider`, again in a repository cache, and again in a global `ChangeNotifier` without a clear reason.

## 16. Riverpod versus Provider and BLoC/Cubit

| Concern                  | Riverpod                                                          | Provider + `ChangeNotifier`                                             | BLoC/Cubit                                                             |
| ------------------------ | ----------------------------------------------------------------- | ----------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Dependency access        | `Ref`/provider graph; Flutter consumers bridge to widgets         | Inherited tree lookup through `BuildContext`                            | Usually injected bloc/cubit instance, often exposed via `BlocProvider` |
| State storage            | In `ProviderContainer` per scope                                  | Notifier instance in widget/provider ownership scope                    | Bloc/Cubit instance lifecycle                                          |
| Async reads              | `FutureProvider`/`AsyncNotifier` expose async state               | Implement loading/data/error in notifier or use async widget primitives | Emit/return explicit states; repository defines cache behavior         |
| Dependency recomposition | `ref.watch` graph invalidation                                    | Provider/ProxyProvider and widget-tree dependencies                     | Commonly constructor injection and explicit dependency ownership       |
| Test seam                | Provider overrides/container                                      | Fake instance/provider scope                                            | Inject dependencies, bloc test utilities, widget providers             |
| Main cost                | New APIs, lifetime/invalidation learning, version/codegen choices | Mutable notification conventions and context/tree coupling              | More explicit structure/boilerplate and event/effect conventions       |

All can build production apps. Choose based on state complexity, team conventions, test style, migration needs, and operational support. Do not migrate a working `ChangeNotifier` just to use a newer abstraction; Riverpod explicitly supports gradual coexistence/migration patterns.

## 17. Common mistakes and debugging clues

- Missing `ProviderScope`: consumers cannot resolve provider state.
- Using `ref.read` during build for a value the UI must react to: UI can become stale.
- Using `ref.watch` in a callback or long-lived object in a way that creates an unintended dependency.
- Watching dependencies in the wrong lifecycle location or holding `Ref` after provider disposal.
- Forgetting that a watched dependency change recomputes/disposes prior state.
- Using a family with unstable/mutable key equality or unbounded parameters without disposal.
- Assuming provider declarations store global mutable state independently of a container.
- Treating automatic retry as safe for non-idempotent writes or stacking retry layers without bounds.
- Hiding a server cache inside a provider graph without freshness/invalidation policy.
- Updating state after an `await` without checking whether the provider is still mounted in Riverpod 3.
- Using experimental offline persistence/mutations as if their APIs were stable.

Debug from the provider lifecycle/dependency graph: what watched dependency changed, which provider recomputed, how many containers/scopes exist, which widget listens, and whether auto-disposal/pause behavior applies.

## 18. Interview questions and model answers

### Q1. Are Riverpod providers global singletons?

**Answer:** Provider declarations are commonly top-level, but they are recipes. Their state is stored per `ProviderContainer`/`ProviderScope`. This supports isolated tests and scoped overrides; actual lifetime depends on container, listeners, dependencies, and disposal configuration.

### Q2. When would you choose `FutureProvider` versus `AsyncNotifier`?

**Answer:** `FutureProvider` is a good fit for a read-only async computation. `AsyncNotifier` fits async-loaded state that also has explicit feature commands/mutations. I keep network/cache policy in a repository and choose based on behavior rather than class preference.

### Q3. What does `ref.watch` do in a provider's build method?

**Answer:** It declares a dependency. A change can recompute the provider and dispose the previous state/resources. I use `ref.onDispose` for owned cleanup and avoid `watch` in event callbacks where a one-time `read` is intended.

### Q4. How do you refresh a provider after a mutation?

**Answer:** After confirmed success, invalidate the relevant query/provider or reconcile its cache. `refresh` is useful when I need the new value immediately; invalidation is useful when it can recompute when next observed. I target affected keys precisely and avoid duplicate caches.

### Q5. What changed in Riverpod 3 that matters operationally?

**Answer:** The migration guide includes lifecycle/API changes, automatic retry, pausing out-of-view providers, `Ref.mounted`, and new test utilities. I review the migration guide, specifically audit async work after `await`, retry/idempotency, and provider lifetime behavior before upgrading.

### Q6. Does Riverpod provide offline-first behavior automatically?

**Answer:** Not by itself. Riverpod 3 documents experimental provider persistence, but it needs a storage implementation and remains version-sensitive. Offline writes, conflict policy, migrations, account isolation, and synchronization still require explicit product/data architecture.

## 19. Exercises

1. Build a counter using `NotifierProvider`; write unit and widget tests and explain state lifetime.
2. Add a `FutureProvider.family` for a user by ID. Design stable keys and automatic disposal for rapid route/search changes.
3. Implement a `TodoList` `AsyncNotifier` with load/add/retry behavior. Define overlap and stale-result policies.
4. Override the repository with success, empty, and failure fakes; test each outcome using a fresh `ProviderContainer.test`.
5. Create a dependent provider and show how changing an input invalidates the derived result. Register cleanup for an owned stream subscription.
6. Design account switching: invalidate account-scoped families, guard late responses, clear sensitive persistence, and avoid logging keys/secrets.
7. Compare manual declarations and code generation in a project that already uses generated serialization; account for build workflow and generated diffs.
8. Configure Riverpod 3 retry behavior for a transient read and a non-idempotent mutation. Explain why their policies differ.

## Readiness checklist

- [ ] Explain provider declarations, containers/scopes, consumers, and references.
- [ ] Choose among `Provider`, `FutureProvider`, `StreamProvider`, `NotifierProvider`, and `AsyncNotifierProvider` by behavior.
- [ ] Use `watch`, `read`, and `listen` with correct reactive/effect intent.
- [ ] Define provider and family lifetimes, cleanup, and stable parameter equality.
- [ ] Model `AsyncValue` loading/data/error and preserve stale data intentionally.
- [ ] Use overrides/fresh containers for deterministic tests.
- [ ] Explain Riverpod 3 retry, pause, and mounted lifecycle concerns.
- [ ] Separate Riverpod reactivity from server-state caching and offline persistence.
- [ ] Defend code generation/manual API trade-offs for the team.

## References

- [Riverpod providers](https://riverpod.dev/docs/concepts2/providers)
- [Provider containers and scopes](https://riverpod.dev/docs/concepts2/containers)
- [Refs](https://riverpod.dev/docs/concepts2/refs)
- [Families](https://riverpod.dev/docs/concepts2/family)
- [Automatic disposal](https://riverpod.dev/docs/concepts2/auto_dispose)
- [Provider overrides](https://riverpod.dev/docs/concepts2/overrides)
- [Testing providers](https://riverpod.dev/docs/how_to/testing)
- [Code generation](https://riverpod.dev/docs/concepts/about_code_generation)
- [Riverpod 3.0 changes](https://riverpod.dev/docs/whats_new)
- [Riverpod 2-to-3 migration](https://riverpod.dev/docs/3.0_migration)

## Related material

- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [Flutter primitives and Provider](01-built-in-state-and-provider.md)
- [Server state and query caching](05-server-state-and-query-caching.md)
- [Core state-management overview](../../05-state-management-and-data-flow.md)
- [Expansion roadmap](../../plan.md)
