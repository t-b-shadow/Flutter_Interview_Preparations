# Interview Collection 02 — Flutter Framework and Internals

> **Practice rule:** Start with a clear mental model, then trace a concrete widget/feature. Separate public API contracts from explanatory framework/engine implementation details that can change by SDK.

## FLUTTER-001 — Widget, Element, and RenderObject

**Tags:** `flutter` `framework` `beginner`
**Expected depth:** 2 minutes
**Related:** [Flutter fundamentals](../../03-flutter-fundamentals-and-widget-system.md), [frames and reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** Explain the widget, element, and render-object roles.

**Concise answer:** A widget is an immutable configuration description; an element is the persistent instance that associates a widget with its location/state and participates in reconciliation; a render object handles lower-level layout, painting, hit testing, and semantics-related work. Not every widget creates a render object.

**Example:** A `Padding` widget configures an element/rendering relationship; a `StatefulElement` owns a `State` associated with a stateful widget configuration.

**Trade-off / misconception:** The widget tree is not the entire runtime rendering structure. “Every widget is drawn” is false; many widgets compose or configure other widgets.

**Follow-up:** Why can Flutter recreate widget objects frequently while preserving state?

## FLUTTER-002 — Reconciliation and element reuse

**Tags:** `flutter` `reconciliation` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Frames and reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** How does Flutter decide whether to update an existing element or replace it?

**Concise answer:** At a location, compatibility is generally based on widget runtime type and key; when compatible, Flutter can update the existing element with the new widget configuration. State preservation depends on element identity and lifecycle, not on a widget object's identity across builds.

**Example:** Rebuilding `Text('new')` at the same location updates compatible configuration; replacing a keyed stateful row with a different key can create a different state identity.

**Trade-off / misconception:** Keys are identity tools, not general performance switches. Exact internal reconciliation details are implementation models; rely on public key/widget contracts.

**Follow-up:** What can happen to row-local state when a list is reordered without stable keys?

## FLUTTER-003 — `setState` and rebuild scope

**Tags:** `flutter` `state` `beginner`
**Expected depth:** 2 minutes
**Related:** [Flutter fundamentals](../../03-flutter-fundamentals-and-widget-system.md)

**Question:** What does `setState` do? Does it immediately paint the screen?

**Concise answer:** It synchronously runs the state mutation callback and marks the associated element dirty so Flutter can rebuild it in a subsequent frame. It does not synchronously render pixels. Keep the mutation callback synchronous and only change state that affects the subtree.

**Example:** `setState(() => selected = true);` schedules a rebuild; expensive parsing/network work should not occur inside the callback.

**Trade-off / misconception:** A rebuild does not mean every descendant must relayout/repaint; later pipeline work depends on what changed and framework/render dependencies.

**Follow-up:** How would you reduce broad rebuild work without prematurely optimizing?

## FLUTTER-004 — `const` widgets and performance

**Tags:** `flutter` `performance` `beginner`
**Expected depth:** 2 minutes
**Related:** [Flutter fundamentals](../../03-flutter-fundamentals-and-widget-system.md), [layout/rendering](../../04-layout-rendering-and-performance.md)

**Question:** What benefit can `const` provide, and what does it not guarantee?

**Concise answer:** A const widget is a compile-time constant configuration and can be reused/canonicalized, avoiding unnecessary creation/updates for invariant subtrees. It does not prevent its ancestors from rebuilding, make dependent content static, or eliminate layout/paint/raster cost.

**Example:** A static icon/label can be `const`; a label driven by current account state cannot be constant.

**Trade-off / misconception:** `const` is a useful correctness/style optimization when values are invariant, not a substitute for profiling.

**Follow-up:** What would you inspect if a const-heavy screen still janks while scrolling?

## FLUTTER-005 — `BuildContext` and inherited dependencies

**Tags:** `flutter` `lifecycle` `intermediate`
**Expected depth:** 2–3 minutes
**Related:** [Flutter fundamentals](../../03-flutter-fundamentals-and-widget-system.md), [frames/reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** What is a `BuildContext`, and why does its location matter?

**Concise answer:** A context represents an element's location in the tree. Ancestor lookups resolve relative to that location, so a provider/theme inserted by a widget may not be visible through the same context above that insertion. A descendant context may be needed.

**Example:** Use a `Builder` or split out a child widget to obtain a context below a newly introduced `Scaffold`/provider.

**Trade-off / misconception:** A context is not a global app handle. After an async gap, check that a `State` is mounted before using its context, and avoid retaining contexts unnecessarily.

**Follow-up:** When can `didChangeDependencies` run, and why should it not start uncontrolled repeated work?

## FLUTTER-006 — StatefulWidget lifecycle

**Tags:** `flutter` `lifecycle` `intermediate`
**Expected depth:** 3 minutes with resource ownership example
**Related:** [Flutter fundamentals](../../03-flutter-fundamentals-and-widget-system.md)

**Question:** Describe the main `State` lifecycle callbacks and a common resource-ownership mistake.

**Concise answer:** `initState` initializes state-owned resources; `didChangeDependencies` responds to inherited dependency changes; `didUpdateWidget` handles new widget configuration with preserved state; `build` describes UI; `dispose` releases owned resources. Controllers/subscriptions must have a clear owner and be disposed/canceled.

**Example:** A `TextEditingController` created by a `State` is disposed in that state's `dispose`; if supplied by a parent, ownership may remain with the parent.

**Trade-off / misconception:** Do not create controllers/subscriptions in `build`. `dispose` is not a reliable final persistence callback for process death.

**Follow-up:** When must `didUpdateWidget` update an existing subscription after the widget's input changes?

## FLUTTER-007 — Local keys and list identity

**Tags:** `flutter` `keys` `intermediate`
**Expected depth:** 2–3 minutes with reorder scenario
**Related:** [Flutter fundamentals](../../03-flutter-fundamentals-and-widget-system.md), [frames/reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** When does a list row need a key?

**Concise answer:** When preserving the association between a child element/state and a logical item across insertion, removal, or reorder matters. Use a stable identity such as a domain ID, and ensure sibling keys are unique in the relevant parent scope.

**Example:** `ValueKey(item.id)` for stateful rows in a reordered catalog.

**Trade-off / misconception:** A key does not cache a widget or automatically improve scrolling performance. An index key can be wrong when item positions change.

**Follow-up:** How do sliver delegates use child keys when items move to new indices?

## FLUTTER-008 — `GlobalKey` trade-offs

**Tags:** `flutter` `keys` `advanced`
**Expected depth:** 3 minutes
**Related:** [Frames and reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** When is a `GlobalKey` appropriate, and why avoid using it everywhere?

**Concise answer:** It provides globally unique identity within the app tree and can support reparenting/state access patterns such as forms or moving a subtree. It has lifecycle/reparenting implications and should be used only when local keys or explicit state ownership cannot express the requirement.

**Example:** A `GlobalKey<FormState>` can access form validation from an owning flow; ordinary list identity should usually use local keys.

**Trade-off / misconception:** A GlobalKey is not a generic cross-widget communication mechanism. Avoid creating it inside `build` or using it to reach into arbitrary widget state.

**Follow-up:** What design alternative might replace using a GlobalKey to call a child method?

## FLUTTER-009 — `InheritedWidget` and dependency invalidation

**Tags:** `flutter` `framework` `advanced`
**Expected depth:** 3 minutes
**Related:** [Frames and reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md), [state management](../../05-state-management-and-data-flow.md)

**Question:** How does an inherited dependency affect a consumer when the provided value changes?

**Concise answer:** A dependent element that establishes an inherited dependency can be notified when the inherited value changes, causing the dependent subtree to rebuild according to the inherited widget's update policy. This enables ambient values such as theme/localization and underlies many dependency-exposure patterns.

**Example:** `Theme.of(context)` registers a dependency so a widget can rebuild when the relevant theme changes.

**Trade-off / misconception:** Not every ancestor lookup necessarily subscribes in the same way; distinguish dependency-establishing lookup from non-listening lookup APIs where available.

**Follow-up:** How can selectors reduce rebuild scope, and what cost do they add?

## FLUTTER-010 — Constraints go down, sizes come up

**Tags:** `flutter` `layout` `beginner`
**Expected depth:** 2 minutes plus diagnosis
**Related:** [Layout/rendering](../../04-layout-rendering-and-performance.md), [layout/rendering lab](../../deep-dives/flutter-layout-rendering-lab.md)

**Question:** Explain Flutter's box layout model.

**Concise answer:** Parents pass constraints down; children choose a size within those constraints and report it up; parents position children. A constraint gives min/max width and height; tight constraints fix a dimension, while unbounded max permits no finite upper bound on that axis.

**Example:** A `Container(width: 200)` cannot exceed a tighter parent constraint of 120 pixels.

**Trade-off / misconception:** Widgets do not choose arbitrary screen coordinates during normal box layout. Start debugging overflow by tracing actual constraints rather than adding wrappers at random.

**Follow-up:** What is the difference between a tight constraint and an unbounded maximum?

## FLUTTER-011 — Flex in an unbounded scroll axis

**Tags:** `flutter` `layout` `intermediate`
**Expected depth:** 3 minutes; state the intended UX first
**Related:** [Layout/rendering lab](../../deep-dives/flutter-layout-rendering-lab.md)

**Question:** Why can `Expanded` fail inside a vertical scrollable, and how do you choose a fix?

**Concise answer:** A vertical scrollable often gives its child unbounded height in the scroll direction; `Expanded` asks a flex parent to allocate a share of finite remaining main-axis space. The requirement may need a bounded viewport, content-driven layout, slivers, or a different scroll composition.

**Example:** For one coordinated document, use `CustomScrollView` with slivers; for a fixed viewport panel, constrain height intentionally.

**Trade-off / misconception:** `shrinkWrap`, nested scroll views, or `IntrinsicHeight` are not universal fixes and can add layout work or reduce laziness.

**Follow-up:** How would the solution differ if the screen must pin a footer while content scrolls?

## FLUTTER-012 — Build, layout, paint, compositing, raster

**Tags:** `flutter` `rendering` `advanced`
**Expected depth:** 3–4 minutes
**Related:** [Frames/reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md), [Layout/rendering](../../04-layout-rendering-and-performance.md)

**Question:** Distinguish build, layout, paint, compositing, and raster work.

**Concise answer:** Build updates widget configuration/elements; layout computes geometry from constraints; paint records drawing; compositing organizes layers; rasterization turns drawing into pixels on the engine/GPU path. A change can invalidate one or more stages; exact scheduling/implementation details vary.

**Example:** Changing text may affect build/layout/paint; a transform animation may avoid relayout in some compositions but still incur compositing/raster work.

**Trade-off / misconception:** “A rebuild redraws the whole screen” and “Transform is always free” are both oversimplifications. Profile the bottleneck stage.

**Follow-up:** Which DevTools evidence would distinguish UI-thread work from raster-thread pressure?

## FLUTTER-013 — Slivers versus box scrollables

**Tags:** `flutter` `scrolling` `advanced`
**Expected depth:** 3 minutes
**Related:** [Layout/rendering lab](../../deep-dives/flutter-layout-rendering-lab.md)

**Question:** When would you choose `CustomScrollView` and slivers over nested `ListView`s?

**Concise answer:** Use slivers when one viewport should coordinate multiple scroll-aware sections—app bars, grids, lists, headers, and lazy content—under a shared scroll position. Use simple box/list widgets when the composition is straightforward and independent nested scrolling is genuinely desired.

**Example:** A feed with a collapsing header, category chips, and paginated list can use `SliverAppBar`, `SliverToBoxAdapter`, and `SliverList`.

**Trade-off / misconception:** Slivers are not inherently faster for every screen; they expose a more composable viewport model and require understanding sliver constraints/geometry.

**Follow-up:** What problems can `shrinkWrap: true` introduce in a large nested list?

## FLUTTER-014 — LayoutBuilder, Intrinsic measurement, and cost

**Tags:** `flutter` `layout` `advanced`
**Expected depth:** 3 minutes with alternative
**Related:** [Layout/rendering lab](../../deep-dives/flutter-layout-rendering-lab.md)

**Question:** When is intrinsic sizing useful, and why profile it in repeated/nested trees?

**Concise answer:** Intrinsic measurement asks a child how it would size under hypothetical constraints and can support content-driven alignment, but may require extra measurement/layout work. Prefer direct constraints, flex/wrap, or adaptive composition when they express the requirement more cheaply.

**Example:** `LayoutBuilder` can choose a compact/wide component from available width instead of measuring every child intrinsically.

**Trade-off / misconception:** Intrinsic widgets are not categorically forbidden; their cost depends on tree/usage. Measure realistic screens before optimizing.

**Follow-up:** What would you use to find repeated layout work in a frame trace?

## FLUTTER-015 — Semantics tree

**Tags:** `flutter` `accessibility` `intermediate`
**Expected depth:** 3 minutes, include a control example
**Related:** [Gestures/input/accessibility lab](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md), [platform/accessibility](../../11-platform-integration-and-accessibility.md)

**Question:** How does the semantics tree differ from the widget tree?

**Concise answer:** The semantics tree is an accessibility-facing representation of meaningful labels, roles, values, states, and actions. It can merge or omit visual nodes; widget nesting alone does not guarantee useful screen-reader output.

**Example:** A custom icon action needs a localized accessible label, button role, and tap action—or should use a standard semantic button.

**Trade-off / misconception:** Adding a label to a visual does not necessarily provide the right action/state; inspect the final semantics and test assistive technology.

**Follow-up:** When might `MergeSemantics` or `ExcludeSemantics` make the experience worse?

## FLUTTER-016 — Keys and state preservation

**Tags:** `flutter` `state` `advanced`
**Expected depth:** 3 minutes
**Related:** [Frames/reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** What determines whether state is preserved when a parent rebuilds?

**Concise answer:** State is associated with an element identity. Reconciliation considers compatible widget type/key at a tree location; moving/reordering children or changing identity can cause state to be reused or replaced. Stable keys should match logical identity where positional identity is insufficient.

**Example:** A form row's text controller should remain associated with its record after sorting, not with the old list index.

**Trade-off / misconception:** Keys cannot preserve arbitrary state after removal from the tree or process death; durable/restorable state has separate ownership.

**Follow-up:** How does a GlobalKey reparenting use case differ from a local key in a list?

## FLUTTER-017 — Frame scheduling and post-frame work

**Tags:** `flutter` `frames` `advanced`
**Expected depth:** 3 minutes; discuss lifecycle
**Related:** [Frames/reconciliation](../../deep-dives/flutter-frame-and-reconciliation.md)

**Question:** When might you schedule work after a frame, and what should you avoid?

**Concise answer:** Post-frame callbacks are useful when a one-time action requires layout/paint to have completed, such as reading a size or showing a route effect after build. They should not become a recurring state-management mechanism; guard ownership/mounted state and avoid scheduling a new callback every build.

**Example:** Measure a render box after layout for a one-time overlay placement, then dispose/cancel associated work if feature ownership ends.

**Trade-off / misconception:** A post-frame callback does not make expensive work cheap or guarantee a callback after process termination; use it narrowly and test lifecycle behavior.

**Follow-up:** Why can calling `setState` during build cause problems, and what alternative fits the need?

## FLUTTER-018 — Diagnose jank from evidence

**Tags:** `flutter` `performance` `senior`
**Expected depth:** 4 minutes; outline investigation
**Related:** [Layout/rendering](../../04-layout-rendering-and-performance.md), [animation lab](../../deep-dives/flutter-animation-lab.md)

**Question:** A Flutter screen janks while scrolling. How do you investigate it?

**Concise answer:** Reproduce with realistic data on representative hardware in profile/release-like conditions, capture a performance trace, determine whether UI or raster work misses frame budgets, inspect build/layout/paint/images/memory/synchronous work, change one measured cause, and compare.

**Example:** If the UI thread is overloaded, inspect expensive row build/layout or synchronous parsing; if raster is overloaded, inspect effects, images, clipping, and layers.

**Trade-off / misconception:** `const`, `RepaintBoundary`, and cache flags are hypotheses/tools, not automatic fixes. Measure before and after.

**Follow-up:** How would you decide whether a performance regression is release-blocking when CI hardware is noisy?

## Self-score and practice log

Use the mastery levels in the [practice index](README.md). For each answer, capture a code/test artifact or mock feedback that demonstrates application, not just recall.

| ID | Score | Evidence / next action |
|---|---:|---|
| FLUTTER-001–006 |  |  |
| FLUTTER-007–012 |  |  |
| FLUTTER-013–018 |  |  |
