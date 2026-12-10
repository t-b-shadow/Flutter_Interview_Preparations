# Deep Dive — Flutter Layout and Rendering Lab

> **Goal:** Trace real constraints, choose the right scrolling model, understand sliver/rendering boundaries, and use painting, hit testing, clipping, compositing, and profiling intentionally.

> **Stability note:** Box constraints, render-object APIs, and widget contracts are public. Exact render-pass counts, layer decisions, intrinsic-layout cost, and engine raster behavior can change by SDK/device. Treat performance numbers as measured observations, not timeless guarantees.

> **Prerequisites:** [Flutter fundamentals](../03-flutter-fundamentals-and-widget-system.md), [Layout/rendering/performance](../04-layout-rendering-and-performance.md), and [Flutter frame/reconciliation](flutter-frame-and-reconciliation.md).

## 1. Constraint tracing: solve the actual chain

Flutter's box layout contract is: constraints go down, sizes come up, parents position children. A `BoxConstraints` is a min/max range for width and height; `tight` means min equals max, and an unbounded maximum means the child has no finite upper limit on that axis.

### Worked trace

Assume a 360 logical-pixel-wide viewport with 16 pixels of horizontal page padding, followed by a row containing a 72-pixel avatar and a text column:

```text
Viewport gives page:       maxWidth = 360
Padding removes 16 + 16:   child maxWidth = 328
Row receives:              maxWidth = 328
Avatar consumes:            72
Remaining for Expanded:     256
Text column receives:      tight width = 256
```

If the text is not in a flexible child, it may request its natural width and overflow the row. If the row is inside a horizontally unbounded scrollable, the flex algorithm may not have a finite remaining width to distribute. The right fix depends on the UX: wrap text, constrain it, allow horizontal scrolling, or change the composition.

### Make constraints observable

`LayoutBuilder` reports constraints at its position in the tree. It is useful for responsive component decisions and minimal layout investigations:

```dart
LayoutBuilder(
  builder: (context, constraints) {
    debugPrint('Available: ${constraints.minWidth}..${constraints.maxWidth}');
    final wide = constraints.maxWidth >= 640;
    return wide ? const WideContent() : const CompactContent();
  },
)
```

Do not leave noisy constraint logging in hot production paths. `LayoutBuilder` itself participates in build/layout decisions; use it at a meaningful adaptive boundary, not around every leaf.

### Constraint debugging checklist

1. Identify the first ancestor with finite constraints in the problematic axis.
2. Write down each wrapper's effect: padding subtracts space; constraints tighten/loosen; scrollables often loosen the scroll axis.
3. Check whether a flex child needs a bounded main-axis extent.
4. Check whether the child has a natural/intrinsic size or is allowed to expand.
5. Confirm whether the intended behavior is overflow, wrap, scroll, clip, or adapt.

## 2. Flex inside scrollables: choose the UX, not a magic wrapper

A vertical scroll view generally gives its child unbounded vertical room so content can determine its scroll extent. A `Column` inside it therefore cannot divide a finite remaining height among `Expanded` children.

```dart
SingleChildScrollView(
  child: Column(
    children: [
      const Header(),
      // Expanded(child: Footer()), // No finite remaining height here.
    ],
  ),
)
```

Choose a composition based on content size and desired behavior:

| Requirement                                                    | Possible composition                                                | Caution                                                                       |
| -------------------------------------------------------------- | ------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| Small form/content that may exceed the screen                  | `SingleChildScrollView` + `Column`                                  | Eagerly builds the column's children; not ideal for a huge list               |
| Long continuous page with header/list/footer                   | `CustomScrollView` + slivers                                        | Prefer sliver-native children for large repeated content                      |
| Short content should fill viewport; long content should scroll | `SliverFillRemaining(hasScrollBody: false)` in a `CustomScrollView` | Define how a footer behaves when content is long                              |
| Fixed screen region plus independently scrolling body          | Bounded `Column` with `Expanded(ListView...)`                       | Ensure the `Column` itself has bounded height                                 |
| Nested independent scroll areas                                | Nested scrollables with explicit coordination                       | Gestures, physics, scroll position, and accessibility need deliberate testing |

`IntrinsicHeight`, `shrinkWrap`, and nested scroll views are not universal repairs. Intrinsic measurement can require extra layout work; shrink-wrapped lists may measure more content and reduce laziness. Use them when their sizing contract is needed, then profile realistic content.

## 3. Slivers: one coordinated scrolling document

A sliver participates in a viewport's scroll protocol; it is not just a box with a scrollable wrapper. A `CustomScrollView` combines headers, lists, grids, and fill/spacing slivers under a shared scroll position.

```dart
CustomScrollView(
  slivers: [
    const SliverAppBar(
      pinned: true,
      title: Text('Catalog'),
    ),
    SliverToBoxAdapter(
      child: CatalogSummary(count: products.length),
    ),
    SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => ProductTile(
          key: ValueKey(products[index].id),
          product: products[index],
        ),
        childCount: products.length,
      ),
    ),
    const SliverToBoxAdapter(child: SizedBox(height: 24)),
  ],
)
```

For repeated/lazy content, prefer `SliverList`/`SliverGrid` over creating one `SliverToBoxAdapter` per row. Use `SliverChildBuilderDelegate` options such as keep-alive, repaint boundaries, and semantic indexes only when their semantics/performance trade-offs fit the content; defaults are not a reason to toggle them blindly.

### Box-to-sliver and sliver-to-box boundaries

- `SliverToBoxAdapter` adapts one box child into the scroll view. It is appropriate for a small one-off header/banner.
- `SliverList` and `SliverGrid` lazily manage repeated children.
- `SliverPadding` applies padding in the sliver protocol.
- A box `ListView` already owns a viewport; nesting it inside another viewport can create independent scroll positions and unbounded constraints.

A sliver receives viewport/scroll constraints and reports geometry (scroll extent, paint extent, layout extent, etc.). These types are useful when implementing custom slivers, but exact fields and pipeline behavior should be read from the SDK version's API/source.

### Stable child identity

When a builder list reorders keyed items, supply `findChildIndexCallback` when the delegate needs to locate a child's new index. Ensure IDs are stable and unique within the list. Duplicate keys make identity ambiguous; index keys are usually wrong for insert/reorderable data.

## 4. Intrinsic measurement and dry layout

Intrinsic dimensions answer questions like “how large would this child like to be under a hypothetical constraint?” They are useful for specific alignment/adaptive cases, but may trigger additional layout computations. In deeply nested or repeated trees, intrinsic passes can become disproportionately expensive.

Before using `IntrinsicWidth`/`IntrinsicHeight`:

- Can a flex, `Wrap`, `LayoutBuilder`, explicit constraint, or custom layout express the requirement directly?
- Does the feature need content-based sizing, or would a max width/min height be clearer?
- Is this path repeated in every list row?
- Has the cost been profiled with representative data?

Custom render objects may implement dry-layout/intrinsic methods to participate in parent measurement. Incorrect or missing layout contracts can cause assertions or parent mismeasurement; consult the `RenderBox` contract for the targeted Flutter SDK.

## 5. Custom painting: draw efficiently and describe interaction

`CustomPainter` is appropriate for custom visuals such as charts, gauges, or decorative geometry when standard widgets are insufficient. It paints into a canvas; it does not automatically provide focus, hit testing for domain targets, or accessibility semantics.

```dart
import 'dart:math' as math;
import 'package:flutter/material.dart';

class ProgressArcPainter extends CustomPainter {
  const ProgressArcPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = math.min(size.width, size.height).toDouble() * 0.08;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect.deflate(strokeWidth / 2),
      -math.pi / 2,
      (2 * math.pi * progress.clamp(0.0, 1.0)).toDouble(),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant ProgressArcPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class ProgressArc extends StatelessWidget {
  const ProgressArc({super.key, required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: ProgressArcPainter(progress: progress, color: color),
        child: const SizedBox(width: 48, height: 48),
      );
}
```

The sample paints an arc, but its use of a full `Rect` with `drawArc` may visually need a square/centered size policy for an actual product. Avoid allocations or expensive path construction inside high-frequency paint if they can be safely prepared/cached from immutable inputs. `shouldRepaint` should compare every input that affects painting; returning false incorrectly can leave stale visuals.

For interactive custom drawings, implement hit testing and semantics (for example through `CustomPainter.hitTest` and `semanticsBuilder`/`shouldRebuildSemantics`) or overlay accessible gesture/semantic widgets. A painted chart with unlabeled touch targets is not an accessible chart.

## 6. When a custom `RenderObject` is justified

A custom render object is appropriate when layout/paint/hit-testing behavior cannot be expressed cleanly with existing render widgets and profiling or product requirements justify owning the lower-level contract. Examples include specialized multi-child layout, custom baseline/overflow behavior, or a highly optimized render primitive used broadly.

Before implementing one, answer:

- What are the incoming constraint invariants and resulting size?
- How are child constraints derived, and does the parent need the child's size (`parentUsesSize`)?
- What triggers `markNeedsLayout`, `markNeedsPaint`, compositing-bit, or semantics updates?
- How do hit tests transform positions and respect paint order/clips?
- How do intrinsic/dry layout and baseline queries behave, if supported?
- Who owns child parent data and resource disposal?
- Can a composition of `LayoutBuilder`, `CustomMultiChildLayout`, `CustomPainter`, or existing widgets satisfy the need more safely?

A minimal implementation outline (pseudocode, not a compiling class) looks like:

```text
RenderBox.performLayout:
  derive child constraints from incoming constraints
  lay out child(ren) with parentUsesSize when their size is read
  compute this render box's size and constrain it to incoming constraints

RenderBox.paint:
  paint children in intended z-order with offsets
  paint own decoration/content

RenderBox.hitTest:
  test children in inverse paint order with transformed positions
  test own hit region according to behavior contract

property setter:
  if layout-affecting value changed → markNeedsLayout
  else if only visual value changed → markNeedsPaint
  if semantic output changed → markNeedsSemanticsUpdate
```

Use the SDK's `RenderBox` and parent-data documentation to implement the actual class. Avoid copying framework internals across Flutter versions without understanding the public override contracts.

## 7. Hit testing, clipping, and transforms

Rendering and interaction are connected but distinct:

- Paint order determines visual overlap; hit testing typically considers frontmost hit-testable children first.
- A widget can paint outside its layout bounds in some compositions, but hit testing/clipping behavior may not match intuition.
- `ClipRect`, `ClipRRect`, and related widgets constrain visible output according to their contract; clipping may require additional work/layers depending on situation.
- Transforms affect paint position and can affect hit-test coordinate conversion; custom render objects must transform positions correctly.
- Gesture recognizers participate in the gesture arena; the deepest detector is not guaranteed to win every gesture.
- `IgnorePointer` removes a subtree from hit testing; `AbsorbPointer` participates by preventing events reaching descendants behind/within it according to its behavior.

Do not use `HitTestBehavior.opaque` as a generic fix without understanding the desired target area and gesture competition. For accessible controls, prefer semantic Material/Cupertino controls or add equivalent labels/actions/focus behavior.

## 8. Clipping, opacity, layers, and compositing

Clipping, opacity, shadows, filters, transforms, and `RepaintBoundary` may affect layer/compositing/raster work. They are not uniformly expensive: cost depends on the scene, platform, implementation, and whether an offscreen layer or shader is needed.

- **Clip:** limits visible output; clip behavior and anti-aliasing choice can change work and edge quality.
- **Opacity:** some opacity operations can be applied without an offscreen buffer; others require compositing. Prefer an animation/widget designed for the use case and profile.
- **Transform:** can avoid relayout for visual transforms, but large transformed content still has paint/raster and hit-test consequences.
- **RepaintBoundary:** isolates repaint recording in suitable cases, but adds layer/memory/compositing overhead and does not prevent build/layout.
- **Image/filter effects:** can be raster-intensive and may need caching or simpler alternatives.

Measure UI and raster stages independently. Removing a layer can reduce memory yet increase repaint work; adding one can isolate repainting while increasing compositing cost.

## 9. Profiling lab: distinguish causes before changing code

### Reproducible procedure

1. Pick a real symptom and record target device, OS, refresh rate, Flutter version, build mode, route, and data size.
2. Reproduce in profile mode after warm-up; avoid drawing conclusions from debug-mode timings.
3. Record a DevTools Performance trace during the actual interaction (scroll, animation, navigation, or input).
4. Inspect UI-thread and raster-thread frame timings, timeline events, and frame chart.
5. Classify likely work: synchronous Dart/build/layout, image decode, paint/compositing/raster, platform channel, memory/GC, or I/O wait.
6. Form one hypothesis and predict the measurement that should improve.
7. Change one cause, repeat under the same workload, and verify correctness/accessibility.
8. Add a benchmark/performance test or monitoring signal if regression risk is significant.

### Interpret common signals

| Observation                                         | Investigate                                                                                         |
| --------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| UI thread frames slow; raster comparatively healthy | Synchronous computation, build/layout, parsing, expensive callbacks, excessive allocations          |
| Raster thread frames slow                           | Large clips/layers/effects, image size/decode, shader/raster workload, overdraw-like composition    |
| Both vary with scroll position                      | Large/complex rows, images, nested viewports, cache/memory pressure                                 |
| Jank only on first animation                        | Shader compilation/warm-up or first-time resource work; verify with current engine/tooling guidance |
| Frame time acceptable but interaction feels delayed | Input queueing, async sequencing, platform work, focus/gesture behavior, state update latency       |

These are hypotheses, not one-to-one diagnoses. Use traces and targeted experiments rather than relying on a single visual symptom.

## 10. Tests for layout and rendering behavior

- **Widget tests:** constrain `MediaQuery`/viewport size; assert wrapping, overflow-free layout, scroll behavior, key/state identity, and semantics.
- **Golden tests:** useful for stable visual contracts; control fonts, locale, text scale, device pixel ratio, and animation time to avoid brittle images.
- **Performance tests:** measure a defined workload in profile-like conditions where available; avoid timing thresholds that vary unpredictably on shared CI hardware.
- **Custom painter tests:** test pure geometry calculations separately; widget-test semantics/hit targets; use golden tests only for the visual contract.
- **Render object tests:** assert constraints/sizes, parent-data rules, hit-test coordinates, intrinsic/dry layout where implemented, and invalidation after property changes.

A golden test does not prove accessibility or performance. A performance benchmark does not prove the rendered content is correct.

## 11. Common layout/rendering mistakes

1. Adding `Expanded` to an unbounded scroll axis without changing the layout model.
2. Using nested scrollables or `shrinkWrap` as a first-line fix for one continuous page.
3. Using intrinsic measurement in every repeated row without profiling.
4. Creating one adapter/sliver per list item instead of a lazy sliver delegate.
5. Assuming a `CustomPainter` is automatically interactive or accessible.
6. Returning false from `shouldRepaint` while a paint input changed.
7. Implementing custom hit tests without coordinate transforms, clipping, or paint order.
8. Adding `RepaintBoundary`, clipping, or opacity wrappers by folklore.
9. Treating debug rebuild counts as frame-time proof.
10. Assuming UI and raster costs are interchangeable or can be inferred from one screenshot.
11. Porting private render implementation details without checking the target SDK.

## 12. Interview questions and model answers

### Q1. How do you debug an unbounded flex error?

**Answer:** Trace constraints from the nearest bounded ancestor to the flex. A scrollable often gives unbounded space along its scroll axis, so `Expanded` has no finite remainder. I decide whether content should scroll, fill a bounded region, or use slivers; I do not add another `Expanded` without changing the constraint model.

### Q2. When do you use slivers?

**Answer:** When multiple headers, lists, grids, or other scroll effects should participate in one viewport/scroll position, especially for lazy large content. A one-off box can use `SliverToBoxAdapter`; repeated large content should usually use sliver delegates. Nested scrollables are appropriate only when their independent behavior is intentional.

### Q3. What is an intrinsic layout pass?

**Answer:** It asks a child for a preferred dimension under hypothetical constraints. It can require additional measurement work, so I use it for genuine content-based sizing needs and avoid it indiscriminately in repeated rows. I profile before claiming a specific cost for a particular tree.

### Q4. When is `CustomPainter` enough, and when do you need a custom render object?

**Answer:** A painter is enough for custom visuals when normal widget layout and interaction are suitable. A custom render object is justified when layout, child positioning, hit testing, or invalidation needs lower-level behavior that existing widgets cannot express cleanly. I account for semantics, intrinsic/dry layout, lifecycle, and maintenance cost before building one.

### Q5. Why can a `RepaintBoundary` hurt?

**Answer:** It can isolate repaint recording, but adds layer and memory/compositing costs. It does not prevent build or layout. I add one only when a trace shows repaint isolation helps the measured workload.

### Q6. How do you distinguish a UI-thread from raster bottleneck?

**Answer:** Profile the same interaction and inspect frame timings/timeline in DevTools. UI-side cost points to synchronous Dart/build/layout or allocation; raster-side cost points to drawing, layers, images, shaders, or GPU work. I validate the hypothesis with one controlled change and remeasure.

## 13. Exercises

1. Draw exact constraints for a padded `Row` with fixed, flexible, and intrinsic children at narrow and wide widths.
2. Build a short form that fills the viewport when content is small but scrolls naturally when text scale grows; compare a box composition with slivers.
3. Replace nested `ListView`s representing one document with a `CustomScrollView` containing header, list, and footer slivers.
4. Profile a screen with repeated `IntrinsicHeight`; replace it with an explicit constraint/layout if measurements justify it.
5. Implement a non-interactive `CustomPainter`, then add semantics and an actionable control without making the painted region inaccessible.
6. Build a minimal custom render object only if a standard layout widget cannot meet the requirement; test its constraints, size, hit testing, and invalidation.
7. Compare clip behaviors and opacity strategies in profile mode with a realistic animation and device.
8. Write a short diagnosis report containing baseline trace, hypothesis, single change, after trace, and regression test.

## Readiness checklist

- [ ] Trace constraints numerically through padding, flex, and scroll boundaries.
- [ ] Choose box widgets vs. slivers based on content/laziness/scroll coordination.
- [ ] Explain intrinsic measurement costs without overclaiming fixed complexity.
- [ ] Distinguish `CustomPainter` visual work from layout/hit-test/semantics ownership.
- [ ] State the `RenderBox` layout, paint, hit-test, and invalidation contracts before implementing one.
- [ ] Explain clipping, opacity, transforms, layers, and repaint boundaries as measured trade-offs.
- [ ] Profile UI and raster work separately in profile mode.
- [ ] Test layout, state identity, semantics, and performance as separate contracts.

## References

- [Flutter: Understanding constraints](https://docs.flutter.dev/ui/layout/constraints)
- [Flutter: Slivers and scrolling](https://docs.flutter.dev/ui/layout/scrolling)
- [Flutter `CustomPainter` API](https://api.flutter.dev/flutter/rendering/CustomPainter-class.html)
- [Flutter `RenderBox` API](https://api.flutter.dev/flutter/rendering/RenderBox-class.html)
- [Flutter `SliverConstraints` API](https://api.flutter.dev/flutter/rendering/SliverConstraints-class.html)
- [Flutter `SliverGeometry` API](https://api.flutter.dev/flutter/rendering/SliverGeometry-class.html)
- [Flutter performance best practices](https://docs.flutter.dev/perf/best-practices)
- [Flutter DevTools Performance view](https://docs.flutter.dev/tools/devtools/performance)

## Related material

- [Layout, rendering, and performance](../04-layout-rendering-and-performance.md)
- [Flutter frames and widget reconciliation](flutter-frame-and-reconciliation.md)
- [Platform integration and accessibility](../11-platform-integration-and-accessibility.md)
- [Expansion roadmap](../plan.md)
