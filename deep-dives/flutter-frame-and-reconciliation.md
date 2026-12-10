# Deep Dive — Flutter Frames and Widget Reconciliation

> **Goal:** Explain how Flutter turns changed configuration into the next visible frame, how identity/state are preserved, what rebuilds do (and do not) imply, and how to diagnose work in the right pipeline stage.

> **Stability note:** The widget, element, render-object, key, and scheduler APIs are public concepts. Exact dirty-list traversal, child reconciliation algorithms, layer reuse, and engine scheduling are implementation details that can change. This chapter labels simplified implementation models and recommends checking the Flutter SDK source/docs when a detail matters to a version-specific investigation.

> **Prerequisites:** [Flutter fundamentals and widget system](../03-flutter-fundamentals-and-widget-system.md), [Layout/rendering/performance](../04-layout-rendering-and-performance.md), and [Dart async lab](dart-async-and-concurrency-lab.md).

## 1. The three-tree mental model

Flutter UI work is easier to reason about when the related structures are distinguished:

| Structure | Role | Typical lifetime |
| --- | --- | --- |
| Widget tree | Immutable configuration describing desired UI | Frequently recreated during builds |
| Element tree | Persistent mounted instances connecting configuration to state/context | Reused while compatible; mounted/unmounted as structure changes |
| Render tree | Render objects responsible for layout, painting, hit testing, and related render work | Reused or updated according to widget/render-object configuration |

Not every widget has a render object. Some widgets compose children, provide inherited data, manage state, or configure another layer. There is not a one-widget-to-one-render-object mapping.

```text
Widget configuration (new, immutable descriptions)
                   ↓ reconcile by location/type/key
Element tree (persistent identity, State, BuildContext)
                   ↓ configure render widgets/objects
Render tree (layout, paint, hit testing, semantics-related work)
                   ↓ layer scene submitted to engine/platform
Pixels / accessibility representation
```

This is a conceptual model, not a promise that every state update traverses each tree from root to leaf or that every stage runs for every changed widget.

## 2. What a Flutter frame does

A frame is scheduled when framework/platform work indicates visual output may need updating. A simplified frame contains:

1. **Transient callbacks/animation work:** frame-timed callbacks update animation state.
2. **Build:** dirty elements produce updated widget configurations and reconcile children.
3. **Layout:** render objects calculate sizes and positions under constraints.
4. **Compositing bits/layer preparation:** the framework determines compositing needs and builds/updates the layer tree as required.
5. **Paint:** render objects record drawing commands for dirty regions/objects.
6. **Semantics:** accessibility data is updated when required.
7. **Scene submission/raster/presentation:** the engine/platform turns the scene into the displayed frame.

The exact scheduling and phase internals evolve. Build, layout, paint, semantics, and raster are distinct kinds of work; “rebuild” does not mean “the entire screen was laid out and rasterized again.”

### Frame budget is a diagnostic lens, not a single stopwatch

At 60 Hz, a display refresh interval is about 16.7 ms; at 120 Hz it is about 8.3 ms. These are useful order-of-magnitude budgets, not a guarantee that all framework, GPU, platform, and app work shares one simple timer. Investigate UI-thread and raster-thread frame timings separately in profile mode and on representative devices.

A synchronous CPU loop in the UI isolate can block event processing and frame production. Async I/O can yield while waiting, but CPU work in its continuation still consumes frame time unless chunked or moved to a suitable worker.

## 3. Frame scheduling APIs and lifecycle boundaries

Flutter exposes scheduler/frame hooks for specialized use:

- `WidgetsBinding.instance.addPostFrameCallback` runs a one-shot callback after a frame's persistent callbacks have completed. Registering it does not itself guarantee a new frame will be scheduled.
- `SchedulerBinding.scheduleFrameCallback` is for work associated with the beginning of a scheduled frame.
- Persistent frame callbacks run on every frame and are low-level; they are not a substitute for ordinary widget lifecycle or animation APIs.
- `SchedulerBinding.endOfFrame` provides a Future associated with frame completion on supported SDK versions; check exact behavior for the SDK in use.

Do not use a post-frame callback to hide a state-ownership bug or repeatedly schedule work from `build`. If work depends on a widget being mounted or laid out, identify that lifecycle requirement and prevent duplicate scheduling/disposed-context use.

A microtask or `Future.delayed(Duration.zero)` is not a reliable synonym for “after layout” or “after paint.” Use the framework API that matches the actual frame boundary and test the intended behavior.

## 4. Reconciliation: configuration compared with existing identity

When a parent builds a new child widget configuration, Flutter attempts to update an existing element at the corresponding location rather than blindly destroying and recreating everything. A useful public-level compatibility rule is:

```text
same runtime type AND same key → existing element can generally update
otherwise → old element is replaced by a new element
```

The framework exposes `Widget.canUpdate` for this compatibility check. Child-list reconciliation also considers child positions and keys; exact matching algorithms are implementation details. Stable keys let Flutter associate a child with its logical identity when list positions change.

For a compatible `StatefulWidget` update, the element retains its `State` object, updates its widget configuration, calls `didUpdateWidget`, and rebuilds as needed. If identity is replaced, the old state is eventually disposed and new state is created. A widget object itself is not the persistent state container.

### Example: identity must follow the item, not its old slot

A list without stable item keys can reuse a stateful element by position after insertion or reordering. The row's transient state (animation, expansion, text input) can then appear attached to a different data item.

```dart
ListView.builder(
  itemCount: tasks.length,
  itemBuilder: (context, index) {
    final task = tasks[index];
    return TaskRow(
      key: ValueKey(task.id),
      task: task,
    );
  },
)
```

For builder-based lists whose order can change, provide `findChildIndexCallback` when needed to map a keyed child to its new index; otherwise state association can be lost during reordering. See the existing [list performance guidance](../04-layout-rendering-and-performance.md#3-scrolling-and-slivers).

Keys solve identity/reconciliation questions; they are not general rebuild optimizers.

## 5. Local keys and `GlobalKey`

| Key kind | Identity scope | Typical use | Caution |
| --- | --- | --- | --- |
| `ValueKey<T>` | Sibling/child reconciliation using a stable value | Domain item ID in a list | The value must represent logical identity and have stable equality/hash |
| `ObjectKey` | A particular object instance | Identity is intentionally instance-based | Replacing the object instance changes identity even if fields match |
| `UniqueKey` | Always unique | Force a new identity intentionally | Recreating it on every build forces replacement and state loss |
| `GlobalKey` | Unique across the widget tree | Accessing a specific descendant state/form or supported reparenting | Must be globally unique; reparenting/state lookup has constraints and cost |

### Key decisions

- Use the narrowest key that expresses the required identity.
- Prefer stable domain IDs over list indices when items can insert, remove, or reorder.
- Index keys are only reliable when position itself is the identity or the collection is static in the relevant way.
- Do not create a `UniqueKey` in `build` unless replacement is the intended behavior.
- Avoid `GlobalKey` as a default state-management tool; lift state or pass values/callbacks when that is clearer.
- Keys are compared as part of identity; mutable key values can invalidate assumptions.

The framework's `GlobalKey` reparenting mechanism can preserve a subtree's state when moving it under supported conditions, but it is not a free portal. A global key cannot be duplicated, and reparenting can trigger inherited-dependency/build work. Verify exact constraints in the SDK docs when relying on it.

## 6. Build invalidation and inherited dependencies

`setState` synchronously runs the provided mutation callback, then marks the associated state element as needing build. It does not immediately execute `build` or draw pixels. Framework mechanisms such as `markNeedsBuild` are lower-level counterparts; applications should generally use the public state/provider APIs rather than manually manipulating elements.

When a widget calls `dependOnInheritedWidgetOfExactType` (directly or via APIs such as `Theme.of` or `MediaQuery.of`), the element registers a dependency. If that inherited value changes, dependent elements are notified and can rebuild. A non-listening lookup does not register the same rebuild dependency; use it only when you intentionally do not need automatic updates.

`InheritedModel` can allow dependents to subscribe to aspects, narrowing notifications to specific pieces. Provider/state packages often build on inherited mechanisms but add their own selection/lifecycle APIs; their rebuild semantics depend on how they are used.

### Important consequences

- A build may execute many times. It must describe UI, not start duplicate network requests or mutate shared state.
- Rebuilding a parent does not guarantee every child does expensive work; compatible widgets/elements may be updated and const widgets can be reused.
- `const` can reduce repeated widget allocation/configuration and communicate immutable inputs, but it does not stop an ancestor from rebuilding or guarantee no framework work below it.
- A child can rebuild because of its own state or inherited dependency even when its parent did not rebuild.
- A large widget tree is not automatically a performance defect. Measure build/layout/paint/raster costs before introducing selectors, caches, or extra abstractions.

## 7. Build, layout, paint, compositing, and semantics invalidation

The following is an explanatory mapping, not a complete internal implementation contract:

| Change | Likely work to inspect |
| --- | --- |
| Widget/state configuration changed | Build/reconciliation, and possibly downstream work |
| Constraints, child size, or layout-affecting property changed | Layout/relayout; painting may follow if geometry changes |
| Paint-only property changed | Paint/repaint; layout may be avoided if size/constraints are unchanged |
| Layer/compositing requirement changed | Compositing/layer updates and possibly raster cost |
| Accessible label/role/action changed | Semantics update, which may be independent of visible pixel changes |

Render objects expose invalidation mechanisms such as needing layout or paint, and custom render code must call the correct one when its inputs change. In ordinary widget code, prefer existing widgets and avoid manipulating render internals unless a custom render object solves a demonstrated need.

`RepaintBoundary` can isolate repaint work in some cases but adds layers/memory/compositing cost and does not prevent build or layout. Profile before using it as a blanket optimization.

## 8. Lifecycle as identity evolves

A common compatible `State` lifecycle is:

```text
createState → initState → didChangeDependencies → build ...
                                      ↑ inherited dependency changes
parent supplies compatible widget → didUpdateWidget → build
removed temporarily → deactivate → maybe reinsert
permanently removed → dispose
```

Exact call frequency/order should be checked in Flutter's lifecycle documentation. The important ownership consequences are:

- Initialize resources owned by the `State` in `initState`.
- Use `didChangeDependencies` for work whose inputs come from inherited dependencies.
- Compare old/new widget configuration in `didUpdateWidget` when a subscription/controller depends on it.
- Release owned resources in `dispose`.
- After an async gap, verify the state/context is still mounted before UI work.
- `deactivate` is not necessarily final destruction; global-key reparenting can involve temporary deactivation/reinsertion.

## 9. Semantics and the accessible tree

The semantics tree is a representation used by assistive technologies; it is related to but distinct from the render and widget trees. Widgets contribute labels, roles, actions, and flags, and the framework may merge/exclude semantics according to composition and platform needs. A visual rebuild does not necessarily mean all semantics are rebuilt, and semantic changes can matter even if pixels look unchanged.

When debugging:

- inspect the Semantics debugger/Accessibility Inspector in Flutter DevTools;
- write widget tests using `SemanticsTester` or finders/expectations that check semantic labels/actions;
- verify that merged controls expose an understandable name and action;
- check text scaling, focus order, and touch/keyboard interaction separately from visual appearance.

Avoid inserting `Semantics` overrides blindly; overriding labels/actions can hide useful descendant semantics. See the [accessibility deep dive](../11-platform-integration-and-accessibility.md) for broader design and testing guidance.

## 10. Debugging a frame or reconciliation issue

Use the narrowest tool that exposes the failing stage:

1. **Flutter Inspector / DevTools:** inspect widget/element ancestry, constraints, render objects, and semantics.
2. **`debugDumpApp()` / `debugDumpRenderTree()`:** inspect framework tree structure in debug sessions; output is large and implementation details vary.
3. **Performance view / timeline / frame chart:** determine whether UI-thread or raster-thread work is over budget in profile mode.
4. **Rebuild diagnostics:** use available debug flags/tools to identify unexpectedly frequent builds, then verify what actually costs time.
5. **Minimal reproduction:** remove unrelated state, async work, and custom layout until the identity/invalidation issue is isolated.
6. **Widget test:** assert that state remains with the correct keyed item after insertion/reorder, or that inherited changes reach dependent widgets.

Do not infer a performance problem from a high rebuild count alone. A build may be cheap; expensive layout, image decode, shader/raster work, synchronous JSON parsing, or large allocations may be the real bottleneck.

### Investigation flow

```text
Symptom
  ↓ reproduce on a representative target
Which stage is slow/wrong?
  ├─ identity/state → inspect keys, parent/child positions, lifecycle
  ├─ build → inspect synchronous work and dependency fan-out
  ├─ layout → inspect constraints, intrinsics, nested scroll/flex
  ├─ paint/compositing → inspect clips, opacity, layers, repaint boundaries
  ├─ semantics → inspect labels, merging, accessibility actions
  └─ raster/platform → inspect timeline, images, shaders, device behavior
  ↓ change one measured cause and compare again
```

## 11. Common reconciliation and frame misconceptions

1. “Every widget has a render object.” Many widgets only compose/configure other widgets.
2. “A new widget object means its state is lost.” Compatible type/key at the same reconciliation location usually allows element/state reuse.
3. “Keys stop rebuilds.” Keys express identity; they do not generally suppress builds.
4. “`setState` draws immediately.” It marks work for a later scheduled frame.
5. “`const` prevents a subtree from rebuilding.” It can reduce configuration creation/reuse immutable widgets, but does not block ancestor build or all descendant work.
6. “Build always causes layout, paint, and raster for the whole screen.” Invalidation is staged and can be narrower.
7. “A post-frame callback means a new frame will always be scheduled.” Registration alone does not necessarily request one.
8. “A `GlobalKey` is a free way to access any state.” It imposes uniqueness/lifecycle/reparenting costs and often hides ownership.
9. “More `RepaintBoundary`s always improve performance.” They can add layers and memory without addressing the actual bottleneck.
10. “High rebuild count proves jank.” Profile the frame stages and measure work.
11. “Render/layer/dirty-list internals are stable API.” Some are explanatory implementation details; verify against the SDK version when debugging internals.

## 12. Interview questions and model answers

### Q1. What is the difference between a widget and an element?

**Answer:** A widget is immutable desired configuration. An element is the persistent mounted instance at a tree location that reconciles widget updates and connects configuration to `State`/context. Recreating a widget does not necessarily recreate its element or state; compatibility and identity determine updates.

### Q2. How does Flutter decide whether to preserve state?

**Answer:** At a reconciliation location, compatible runtime type and key generally allow an existing element to update; otherwise it is replaced. For multi-child lists, stable keys let the framework associate logical items through reorder/insert/remove. I use keys for identity, not as a performance switch.

### Q3. What does `setState` do?

**Answer:** It runs a synchronous mutation callback and marks the associated element for rebuilding in a scheduled frame. It does not immediately paint. Later work may include build/reconciliation and whichever layout, paint, compositing, or semantics stages are invalidated.

### Q4. Does `const` prevent rebuilds?

**Answer:** No. Const widgets are canonical immutable configurations and can reduce repeated object creation/reuse work, but an ancestor may still rebuild and other state/dependency changes can trigger work. I use const for immutable inputs and profile actual costs.

### Q5. Why can a list row show another item's state after reorder?

**Answer:** Without stable keys, state may be matched by position/type and remain with the old slot rather than the logical item. I supply a stable item key and, for reorderable builder lists, map keys to new indexes where required. I test insertion/reordering with stateful rows.

### Q6. How would you investigate a frame jank issue?

**Answer:** Reproduce in profile mode on representative hardware, inspect UI and raster timelines, identify whether build/layout/paint/compositing/raster or synchronous app work is responsible, change one cause, and compare traces. I do not optimize rebuild counts without evidence.

### Q7. Is the Flutter pipeline's exact dirty-list algorithm part of the public contract?

**Answer:** No. The public model of widgets/elements/render objects and lifecycle APIs is useful, but exact traversal, reconciliation optimizations, and engine scheduling are implementation details. I check the framework source for the exact Flutter version when those details matter.

## 13. Exercises

1. Build a stateful reorderable list without keys, observe state movement, then add stable keys and a builder index callback where appropriate.
2. Draw the widget, element, render, layer, and semantics trees for a small screen. Identify widgets that do not create render objects.
3. Create an inherited value provider and test which dependent subtree rebuilds when one aspect changes.
4. Schedule one post-frame callback and one microtask; observe ordering in a minimal app and explain why neither is a substitute for the other.
5. Use DevTools to profile a deliberately expensive build/layout/paint case; record UI and raster costs before/after a targeted fix.
6. Write a widget test that changes an inherited dependency and verifies dependent UI updates, while a non-dependent sibling remains semantically correct.
7. Inspect a `GlobalKey` use in an app. Identify whether state ownership could be clearer with lifted state or callbacks.
8. Add semantic assertions for a custom-rendered/control subtree and verify its accessibility label/action.

## Readiness checklist

- [ ] Explain widget, element, render, layer, and semantics roles.
- [ ] Describe a frame at a conceptual level without claiming every stage always runs.
- [ ] Explain type/key/location matching and local/global key trade-offs.
- [ ] Distinguish `setState`, build invalidation, layout, paint, and raster work.
- [ ] Explain inherited dependency registration and rebuild effects.
- [ ] Use scheduler callbacks for the correct lifecycle boundary.
- [ ] Debug identity, constraints, accessibility, and jank with targeted tools.
- [ ] Label unstable implementation details and verify SDK-specific behavior.

## References

- [Flutter architectural overview](https://docs.flutter.dev/resources/architectural-overview)
- [Flutter Inside Flutter](https://docs.flutter.dev/resources/inside-flutter)
- [Flutter performance best practices](https://docs.flutter.dev/perf/best-practices)
- [Flutter `Widget.canUpdate` API](https://api.flutter.dev/flutter/widgets/Widget/canUpdate.html)
- [Flutter `State` lifecycle API](https://api.flutter.dev/flutter/widgets/State-class.html)
- [Flutter `SchedulerBinding` API](https://api.flutter.dev/flutter/scheduler/SchedulerBinding-mixin.html)
- [Flutter `WidgetsBinding.addPostFrameCallback` API](https://api.flutter.dev/flutter/widgets/WidgetsBinding/addPostFrameCallback.html)
- [Flutter DevTools Performance view](https://docs.flutter.dev/tools/devtools/performance)
- [Flutter Semantics API](https://api.flutter.dev/flutter/semantics/SemanticsNode-class.html)

## Related material

- [Flutter fundamentals and widget system](../03-flutter-fundamentals-and-widget-system.md)
- [Layout, rendering, and performance](../04-layout-rendering-and-performance.md)
- [Platform integration and accessibility](../11-platform-integration-and-accessibility.md)
- [Dart async and concurrency lab](dart-async-and-concurrency-lab.md)
- [Expansion roadmap](../plan.md)
