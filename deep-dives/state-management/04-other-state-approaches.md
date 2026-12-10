# State Management Deep Dive 04 — Redux, MobX, and GetX

> **Version note:** Package documentation and pub.dev metadata were reviewed on 2026-12-10. Package APIs and maintenance change; check current versions, supported Flutter/Dart SDKs, release history, open issues, and migration guidance before choosing a dependency. Examples focus on concepts, not an endorsement of any package.

> **Prerequisite:** [State modeling and ownership](00-state-modeling-and-ownership.md), [Flutter primitives and Provider](01-built-in-state-and-provider.md), [Riverpod](02-riverpod.md), and [BLoC/Cubit](03-bloc-and-cubit.md).

## 1. Why compare these approaches?

A senior candidate should understand the data-flow model behind a state library and be able to read codebases that use it. Memorizing a package's syntax is not enough. Compare:

- how state changes are expressed and observed,
- whether updates are explicit or tracked reactively,
- how async side effects and error states are owned,
- how dependencies and lifetimes are scoped,
- how tests isolate state,
- how much code generation or global access is involved,
- whether the package is maintained for the target SDK/team.

No state-management package automatically solves server cache freshness, offline synchronization, authorization, or persistence. Keep those responsibilities explicit.

## 2. Redux/reducer model

Redux centers state around a store and pure reducers. An action describes an intent/event; a reducer receives prior state plus the action and returns the next state. Reducers should be deterministic and side-effect free. Middleware or another application boundary coordinates asynchronous work and dispatches results.

```dart
enum CounterAction { increment, decrement, reset }

int counterReducer(int state, CounterAction action) {
  return switch (action) {
    CounterAction.increment => state + 1,
    CounterAction.decrement => state - 1,
    CounterAction.reset => 0,
  };
}
```

For a larger app, state is usually an immutable value tree, and reducers update only the affected branch. Selectors derive view-specific values. Normalization can prevent duplicated entities from diverging, but adds schema and update complexity.

### Flutter Redux integration

The `redux` Dart package and `flutter_redux` package provide the store and Flutter connection widgets. A simplified usage shape is:

```dart
// Conceptual package integration; exact constructor/API details depend on
// the versions of redux and flutter_redux pinned in the app.
StoreProvider<CounterState>(
  store: store,
  child: StoreConnector<CounterState, int>(
    converter: (store) => store.state.value,
    builder: (context, value) => Text('$value'),
  ),
)
```

A connector converts global state to a smaller view model for one widget. Ensure the view model has useful equality if using distinct/rebuild filtering. For async work, middleware or a service/use-case boundary can handle effects; keep HTTP calls out of pure reducers.

### Strengths and costs

**Strengths:** explicit state transitions, reproducible reducer tests, clear action history, and a centralized model that can support time-travel/debugging tooling.

**Costs:** immutable state updates/actions can be verbose, one central store may become a dumping ground, and adding indirection for local state is unnecessary. Middleware/effect conventions and selector performance need discipline. Global ownership can obscure feature boundaries if the state tree is poorly organized.

## 3. MobX: observables, actions, computed values, reactions

MobX is a reactive model built around:

- **Observable:** state that can be tracked.
- **Action:** a mutation/operation that changes observable state.
- **Computed:** a derived value that updates when its tracked inputs change.
- **Reaction:** a side effect or UI observer that reruns when values it read change.

The `Observer` widget tracks observable reads during its builder and rebuilds when those observables change.

```dart
import 'package:mobx/mobx.dart';

class CounterStore {
  final value = Observable(0);
  late final Computed<int> doubled = Computed(() => value.value * 2);

  late final Action increment = Action(() {
    value.value++;
  });
}

// Read the cached derivation with: counterStore.doubled.value
```

A Flutter view can observe the value with the `flutter_mobx` package:

```dart
Observer(
  builder: (_) => Text('Count: ${counterStore.value.value}'),
)
```

In idiomatic MobX Dart apps, annotations and generated code are common:

```dart
// Example shape; generated part file and build_runner setup are omitted.
class CartStore = CartStoreBase with _$CartStore;

abstract class CartStoreBase with Store {
  @observable
  int itemCount = 0;

  @computed
  bool get isEmpty => itemCount == 0;

  @action
  void addOne() => itemCount++;
}
```

Computed values should remain derivations, not separately mutable copies. Dispose manually-created reactions/subscriptions when their owner ends. Be aware that MobX for Dart does not transparently deep-observe every field of an arbitrary object tree; mark/structure observable fields deliberately.

### Strengths and costs

**Strengths:** concise reactive UI wiring, computed derived values, and fine-grained rebuilds around observed values. It can be expressive when the domain naturally consists of observable stores and derivations.

**Costs:** dependency tracking is implicit at read sites; a missing observable or broad reaction can make behavior surprising. Actions/computed boundaries need conventions, and generated-code setup adds a workflow. Debugging requires understanding which observable reads registered a reaction.

## 4. GetX: reactive state, simple updates, and a broader framework

GetX combines several facilities under one package/ecosystem, commonly including state updates, dependency registration, and navigation/dialog utilities. Its state APIs have two widely used styles:

### Reactive (`.obs` / `Obx`)

```dart
class CounterController extends GetxController {
  final count = 0.obs;
  void increment() => count.value++;
}

Obx(() => Text('Count: ${controller.count.value}'))
```

A reactive widget tracks observable values it reads and rebuilds when they change.

### Simple (`GetBuilder` / `update`)

```dart
class SimpleCounterController extends GetxController {
  int count = 0;
  void increment() {
    count++;
    update();
  }
}

GetBuilder<SimpleCounterController>(
  builder: (controller) => Text('Count: ${controller.count}'),
)
```

The reactive approach subscribes to observed values; the simple approach explicitly notifies `GetBuilder` consumers with `update` (optionally using IDs). Choose one intentionally instead of mixing styles without a clear reason.

### Strengths and costs

**Strengths:** low ceremony for common reactive state and a broad integrated API surface. Teams may value the speed and consistent package conventions.

**Costs and review questions:** APIs can be accessed globally without a visible widget-tree/constructor dependency, which can hide ownership and make tests harder to isolate if overused. Combining state management, dependency lookup, and navigation may increase framework coupling and make selective migration more difficult. Teams must standardize lifecycle cleanup, controller scope, and when contextless navigation/DI is permitted. Evaluate the actual package version, supported targets, documentation, team skills, and long-term maintenance rather than relying on project claims or popularity.

Avoid slogans such as “no context means no coupling.” Removing a `BuildContext` parameter can reduce one dependency while a global service locator introduces another, less visible dependency.

## 5. Side-by-side mental model

| Approach      | State update model                                      | Dependency/rebuild model                  | Strong fit                                                               | Common risk                                                              |
| ------------- | ------------------------------------------------------- | ----------------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------ |
| Redux/reducer | Dispatch action → pure reducer → immutable next state   | Store subscriptions/selectors             | Auditable explicit transitions and reducer-centric tests                 | Verbosity, oversized global store, effect/middleware sprawl              |
| MobX          | Mutate observable in action → computed/reaction updates | Dynamically tracks reads                  | Reactive domain stores and derived values                                | Implicit dependencies, reactions that outlive owners, generator workflow |
| GetX reactive | Mutate `.obs` value → `Obx` rebuild                     | Tracks Rx values read in builder          | Rapid reactive feature UI within a team that accepts package conventions | Hidden global lookup/lifetime, broad framework coupling                  |
| GetX simple   | Mutate controller → explicit `update`                   | `GetBuilder` subscribed to controller/IDs | Explicit coarse updates with low setup                                   | Missing/over-broad update calls, mixed reactive/simple styles            |
| BLoC/Cubit    | Event/method → explicit emitted states                  | Stream state + Flutter builder/listener   | Explicit workflows and observable transitions                            | Event/boilerplate overhead for trivial local state                       |
| Riverpod      | Provider graph/notifier transitions                     | Ref dependency graph and container scope  | Composable dependencies/async state and scoped overrides                 | Provider lifecycle/invalidation assumptions and API learning             |

Use the table to understand code and choose trade-offs—not as a benchmark or a popularity ranking.

## 6. Example: choose an approach for a feature

Suppose a feed has saved filters, server-owned pages, a temporary bottom sheet selection, and a favorite toggle.

- The bottom-sheet selection may be widget-local (`setState`).
- Saved filter preferences are client/persisted state with a settings owner.
- Feed pages are server state and need query identity, freshness, pagination, and invalidation policy.
- Favorite toggles may need optimistic updates and rollback against the server contract.

Redux, MobX, or GetX could represent some client/feature state, but none of those labels settles the feed cache and offline-write policy. Keep the query repository/cache boundary clear regardless of the UI state library.

## 7. Choosing and maintaining a less common library

Before adopting Redux/MobX/GetX in a new or existing app, evaluate:

1. Does the team already use it successfully, and are new hires likely to understand the pattern?
2. Is the package actively maintained for the Flutter/Dart SDK targets?
3. Are APIs, migration docs, issue response, tests, and platform support adequate?
4. Can state/dependencies be scoped per feature/account/test rather than accidentally global?
5. How are async side effects, cancellation, error reporting, and cleanup handled?
6. Is code generation required? How does it affect CI, builds, hot reload, and diffs?
7. Can a feature be tested without a widget tree or service locator?
8. How does the architecture handle server-state caching separately?
9. What is the migration path if the library is no longer suitable?

Package metadata is evidence to inspect, not a full health guarantee. Pin compatible versions, review changelogs, licenses, transitive dependencies, and open issues. Be particularly careful with an older wrapper around a stable core framework: confirm it builds with the team's current SDK before committing to it.

## 8. Migration strategy for an existing app

Do not rewrite the whole application because a new state library is fashionable. Choose one bounded feature and:

1. Document current state ownership and observable behavior.
2. Add tests around existing flows and edge cases.
3. Keep the repository/API contract stable.
4. Introduce the new approach at one feature boundary.
5. Avoid duplicate live sources of truth during the transition.
6. Measure build/developer/test impact and revise conventions.
7. Remove old plumbing only after consumers have migrated.

Coexistence is reasonable when boundaries are explicit. A screen can use local state for a toggle, a repository for remote data, and one app-standard feature state tool without forcing all values into one mechanism.

## 9. Testing strategy by model

- **Reducer/Redux:** test reducers as pure functions with state/action inputs; test middleware effects separately with fake services; test selectors independently.
- **MobX:** test observable mutations/actions and computed values; verify reactions/observers are disposed; avoid coupling tests to generated implementation details.
- **GetX:** test controller behavior with injected dependencies and reset/clean up global registrations between tests; widget-test reactive and simple rebuild behavior separately.
- **All approaches:** test failure/loading/empty paths, async ordering, account changes, and actual user-visible output. Do not assert only implementation-specific notification counts unless that contract matters.

If a state layer cannot be tested without initializing unrelated navigation, storage, global services, and platform plugins, treat that as a design signal and introduce clearer boundaries.

## 10. Interview questions and model answers

### Q1. What is the key difference between Redux and MobX?

**Answer:** Redux makes transitions explicit through actions and pure reducers that return new state. MobX tracks observable reads and reacts to mutations, so dependency wiring is more implicit and fine-grained. Redux emphasizes replayable transition history; MobX emphasizes concise reactive derivation. I weigh traceability, team conventions, state size, and testability.

### Q2. Are global stores inherently bad?

**Answer:** No. They can simplify truly app-wide state, but a single global store can create broad coupling and unrelated updates. I use feature boundaries/selectors and explicit ownership, and keep short-lived UI state local.

### Q3. Does a reactive package guarantee only the necessary widgets rebuild?

**Answer:** No universal guarantee. It depends on what the observer tracks, the selected values/equality, widget boundaries, and package behavior. I inspect the dependency path and profile realistic workloads rather than assuming the marketing model guarantees performance.

### Q4. What concerns would you raise in a GetX codebase?

**Answer:** I would first understand the team's conventions rather than assume the code is wrong. I would inspect controller lifecycle, global dependency/navigation usage, feature boundaries, test isolation, and whether package breadth creates unwanted coupling. I would improve incrementally and retain patterns that are clear and well-supported.

### Q5. When might Redux be justified in Flutter?

**Answer:** When explicit immutable transitions, action history, centralized auditability, or reducer testability solve a real product/team problem. It is not justified just because a single local toggle can be represented in a store.

## 11. Exercises

1. Implement a pure reducer for a small immutable cart state. Test increment, decrement-to-zero, reset, and unknown action behavior.
2. Model the same counter with MobX observable/action/computed and a Flutter `Observer`. Identify generated and lifecycle artifacts.
3. Implement GetX reactive and simple-counter variants. Compare their update scopes, ownership, and test cleanup.
4. For a server-backed favorites feature, draw which state belongs to the selected library and which belongs to repository/query cache/offline storage.
5. Review an existing codebase using a state package you have not used. Identify provider/controller lifetimes, hidden globals, async policies, and a safe test seam before proposing a migration.
6. Prepare a balanced two-minute answer explaining a library you have used: what it solved, what it cost, and what requirement would make you choose an alternative.

## Readiness checklist

- [ ] Explain reducer/action/store data flow.
- [ ] Explain MobX observable/action/computed/reaction concepts.
- [ ] Distinguish GetX reactive and simple update styles.
- [ ] Identify implicit dependencies, global lifetime, and generated-code costs.
- [ ] Compare approaches using constraints rather than popularity or slogans.
- [ ] Keep server cache, persistence, and offline policy separate.
- [ ] Describe tests and a low-risk migration path.

## References

- [Redux Dart package](https://pub.dev/packages/redux)
- [Flutter Redux package/API](https://pub.dev/packages/flutter_redux)
- [MobX Dart package](https://pub.dev/packages/mobx)
- [MobX Dart core concepts](https://mobx.netlify.app/concepts)
- [MobX Flutter integration](https://pub.dev/packages/flutter_mobx)
- [MobX code generation](https://pub.dev/packages/mobx_codegen)
- [GetX package](https://pub.dev/packages/get)
- [GetX state management documentation](https://jonataslaw.github.io/getx/documentation/en_US/state_management.html)

## Related material

- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [Flutter primitives and Provider](01-built-in-state-and-provider.md)
- [Riverpod](02-riverpod.md)
- [BLoC and Cubit](03-bloc-and-cubit.md)
- [Server state and query caching](05-server-state-and-query-caching.md)
- `06-state-management-comparison-lab.md` _(planned; see the [expansion roadmap](../../plan.md))_
- [Expansion roadmap](../../plan.md)
