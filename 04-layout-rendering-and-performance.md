# 04 — Layout, Rendering, and Performance

> **Goal:** Reason about Flutter layout and frame production, build robust responsive/scrolling interfaces, and diagnose performance problems with measurements.

## Why this matters

A Flutter UI can be functionally correct yet overflow, clip, stutter, consume excessive memory, or behave poorly on large screens and with assistive technology. Senior developers should diagnose the responsible stage instead of applying random rebuild or repaint tricks.

## 1. The layout contract: constraints down, sizes up, parent sets position

Flutter's box layout model is commonly summarized as:

1. Constraints flow down from parent to child.
2. A child chooses a size that satisfies those constraints.
3. The parent positions the child.

A `BoxConstraints` describes minimum and maximum width and height. Many confusing layout errors happen when a child wants an unbounded size, but its parent provides no finite constraint in that axis.

```dart
Center(
  child: Container(
    constraints: const BoxConstraints(maxWidth: 480),
    padding: const EdgeInsets.all(24),
    child: const Text('Content remains readable on a wide display.'),
  ),
)
```

`Center` loosens constraints for its child within the available bounds; `Container` then applies its constraints, padding, decoration, and child composition. Always inspect the actual parent constraints rather than assuming a widget has a particular screen size.

### Common constraints pitfalls

- `Expanded` and `Flexible` need a `Flex` parent (`Row`, `Column`, or `Flex`) and a bounded main-axis allocation.
- A `Column` inside a vertical scroll view is unbounded vertically; an `Expanded` child there usually has no finite remaining height to claim.
- A `Row` can overflow horizontally when children demand more width than available. Use wrapping, flexible children, scrolling, or a responsive arrangement based on intent.
- Intrinsic sizing can require extra layout work; use it only when the requirement justifies it.

A typical fix for a long column is not automatically “wrap it in `Expanded`.” Choose among a scroll view, sliver-based layout, bounded content, or a different composition according to the UX.

## 2. Common layout building blocks

- `Row`/`Column`/`Flex`: linear arrangement along a main axis.
- `Wrap`: lays children into multiple runs when they no longer fit.
- `Stack`: overlays children; use positioning and clipping deliberately.
- `Align`/`Center`: position a child within available space.
- `Expanded`/`Flexible`: distribute the remaining bounded space in a flex layout.
- `LayoutBuilder`: choose a layout based on constraints at this point in the tree.
- `MediaQuery`: inspect window-level properties such as size, insets, text scaling, and display features.

Use `LayoutBuilder` when a component responds to the space its parent actually offers. Use `MediaQuery` when a decision genuinely depends on window properties. Neither should be used to encode hard-coded device-name checks.

## 3. Scrolling and slivers

For a small, known list, a regular `Column` may be sufficient. For long or potentially unbounded content, use a lazily built scrolling widget:

```dart
ListView.builder(
  itemCount: products.length,
  itemBuilder: (context, index) {
    final product = products[index];
    return ListTile(
      key: ValueKey(product.id),
      title: Text(product.name),
    );
  },
)
```

Builder-based lists create visible children as needed, rather than eagerly constructing every row at once. Keep row construction inexpensive and provide stable keys when row state must follow an item through changes. If the order of children in a builder-based list can change, also provide `findChildIndexCallback` to map each keyed child to its new index; otherwise existing child state may not be associated with the reordered item.

Slivers are the composable scrolling primitives behind many scroll views. They allow headers, grids, lists, and effects to participate in one coordinated scrollable (for example, `CustomScrollView` with `SliverAppBar`, `SliverList`, and `SliverGrid`). Prefer a single coordinated scroll view over nested scrollables when the UX is one continuous document. Nested scrolling can be intentional, but it needs explicit scroll coordination and deserves careful testing.

For large lists, consider item extent hints when row geometry is known, pagination/windowing in the data layer, and avoiding expensive per-item layout or image decoding. Do not use `shrinkWrap: true` as a universal repair; it can require measuring many children and undermine lazy layout.

## 4. From build to pixels

A simplified frame pipeline includes:

1. **Build:** dirty elements produce updated widget configurations.
2. **Layout:** render objects determine sizes and positions from constraints.
3. **Paint:** render objects record drawing commands.
4. **Compositing:** layers are assembled for engine rendering.
5. **Semantics:** accessibility information is updated as needed.
6. **Rasterization/presentation:** the engine and platform produce the visible frame.

The exact scheduling and work are more nuanced, and Flutter can optimize or skip work that did not change. The useful distinction is that a build does not necessarily imply layout, paint, and raster work for the entire screen.

### Rebuild, relayout, and repaint are different

- A rebuild creates new widget configurations for dirty elements.
- A layout pass recalculates geometry where constraints or layout-affecting inputs changed.
- A paint pass records visual output where painted properties changed.
- Raster work converts layers/drawing commands into pixels.

A rebuild can be cheap; a repaint or expensive layout can be costly. Measure the actual bottleneck before optimizing a particular stage.

## 5. Rendering and compositing considerations

Widgets such as `Opacity`, clipping, transforms, shadows, and effects can introduce additional work or layers, depending on their use and implementation. Avoid assuming every instance is expensive or free. Profile realistic screens on representative devices.

`RepaintBoundary` creates a separate layer boundary that can isolate repaint work in appropriate cases. It is not a generic speed switch: additional layers use resources and can increase memory/compositing costs. Use it when profiling demonstrates a repaint-isolation benefit.

Custom painting can be efficient when drawing many primitives, but invalidate only when inputs change and avoid unnecessary allocations in hot paths. Semantics and hit testing may need to be supplied for custom-drawn interactive content.

## 6. Frame budgets and jank

At 60 Hz, a display refresh interval is about 16.7 ms; at 120 Hz it is about 8.3 ms. These are approximate total frame intervals, not a guaranteed budget available entirely to Dart code. Platform, engine, GPU, and scheduling work also matter. If required work misses a presentation deadline, users may see a dropped or delayed frame.

A common first distinction:

- **UI-thread/build-side issue:** Dart work, build/layout, synchronous parsing, or expensive callbacks may be delaying frame production.
- **Raster/GPU-side issue:** drawing, shaders, layers, image effects, or GPU work may be bottlenecking rendering.

Use Flutter DevTools' performance tools and profile mode on realistic hardware. Debug mode has instrumentation and runtime characteristics that make it unsuitable for final performance conclusions. Reproduce the issue, record a baseline, isolate a suspected cause, change one thing, and compare again.

## 7. A disciplined performance workflow

1. **Reproduce:** record device, OS, Flutter mode/version, route, data size, and steps.
2. **Define the symptom:** jank, slow first frame, input latency, memory growth, battery use, or a specific slow operation.
3. **Measure:** use DevTools performance timeline, CPU profiler, memory tools, and platform tools as appropriate.
4. **Classify:** identify whether work is build/layout/paint/raster, synchronous CPU, image decode, I/O, or memory pressure.
5. **Form a hypothesis:** predict which measurement should change if the fix works.
6. **Change one cause at a time:** avoid optimizing unrelated code.
7. **Re-measure:** compare on the same representative workload and include correctness/regression checks.
8. **Prevent regressions:** add a benchmark, performance test, or monitoring threshold when practical.

Avoid “premature micro-optimization.” Start with user-visible symptoms and the most expensive measured path.

## 8. Rebuild efficiency

Flutter's declarative model expects rebuilding. Rebuilding a small widget subtree is often correct and inexpensive. Useful practices include:

- Keep state close to the widgets that depend on it.
- Split large widgets into meaningful subcomponents when it improves ownership and readability.
- Use `const` widgets where constructors and values permit, enabling reuse and reducing some widget allocation/reconciliation work.
- Avoid expensive synchronous computations, parsing, or I/O inside `build`.
- Cache derived work only when its cost and invalidation rules are understood.
- Avoid rebuilding a large subtree for a small unrelated state change when profiling or design shows a problem.

Extracting a widget is not inherently faster than a helper method in every circumstance; the benefit comes from framework boundaries, const reuse, state/dependency structure, or reducing work—not the extraction ritual alone.

## 9. Images and memory

Decoded images can use far more memory than their compressed file size. Consider physical pixel dimensions, device pixel ratio, cache behavior, simultaneous images, and lifecycle. Use thumbnails or decode sizing appropriate for the displayed size when supported by the image pipeline; avoid loading full-resolution assets for tiny thumbnails without a need.

For image-heavy screens:

- Set dimensions/constraints to avoid layout shifts.
- Provide loading and error UI.
- Use caching deliberately and understand cache invalidation.
- Profile memory and image cache behavior under navigation/scrolling.
- Avoid retaining large byte arrays or decoded images longer than required.

## 10. Animation and smoothness

Animations update values over frames. Prefer implicit widgets for straightforward value changes. Explicit controllers are useful for sequencing, repeating, user-controlled progress, or coordinating multiple animations; dispose controllers and use appropriate ticker ownership.

Avoid doing expensive synchronous work in per-frame callbacks. For complex transitions, profile UI and raster work separately, respect reduced-motion preferences where appropriate, and test on devices with different refresh rates and performance capabilities.

## 11. Responsive layout and text scaling

Responsive design is about fitting the content to available space and interaction mode—not detecting a brand of phone. Consider:

- minimum and maximum readable content width,
- narrow, wide, and split-screen layouts,
- orientation and resizable windows,
- safe areas, system insets, and display cutouts,
- dynamic text scale and localization expansion,
- keyboard and focus behavior,
- pointer/keyboard interaction on desktop and web.

Test edge cases such as large text, long translated strings, and narrow windows. Avoid fixed heights for text-heavy content unless clipping behavior is intentional.

## 12. Interview questions and model answers

### Q1. Explain Flutter's layout rule.

**Answer:** Constraints go down from parent to child, children choose a size within those constraints, and parents position children. When a layout fails, I inspect the constraints at the relevant boundary, especially unbounded axes and flex widgets that need finite space.

### Q2. What causes an unbounded height error with `Expanded`?

**Answer:** `Expanded` asks a flex parent to allocate remaining main-axis space. In a vertical scroll view the column often receives unbounded vertical constraints, so there is no finite remaining height to distribute. I would decide whether the content should scroll, be constrained, or use slivers instead of adding `Expanded` blindly.

### Q3. What is the difference between a rebuild and a repaint?

**Answer:** A rebuild updates widget configurations; layout determines geometry; painting records drawing commands; rasterization produces pixels. These stages are related but not identical. I use profiling to determine which stage is actually expensive rather than treating every rebuild as a frame drop.

### Q4. How would you investigate scrolling jank?

**Answer:** Reproduce it in profile mode on representative hardware, record a performance trace while scrolling realistic data, and inspect whether the UI or raster side misses frame deadlines. Then investigate likely contributors such as expensive row builds/layout, synchronous work, image decoding, effects, or memory pressure. I change one measured cause and compare the trace again.

### Q5. When would you use `RepaintBoundary`?

**Answer:** When profiling shows a frequently changing region causes unrelated content to repaint and a boundary can isolate that work. I would also check layer and memory costs; I would not add boundaries everywhere as a generic optimization.

### Q6. Why can `shrinkWrap` hurt list performance?

**Answer:** A shrink-wrapped scrollable may need to determine its extent by measuring more children, which can work against lazy construction. I use it when the bounded/nested layout genuinely requires it, but first consider one coordinated scroll view or a sliver composition.

### Q7. How do you choose between `MediaQuery` and `LayoutBuilder`?

**Answer:** `LayoutBuilder` exposes constraints offered at that point in the tree, so it is useful for a component's local layout. `MediaQuery` describes window-level properties such as size, insets, and text scaling. I use the narrowest source that reflects the actual requirement.

## 13. Exercises

1. Build a responsive card layout that changes column count based on available width. Test small, medium, and wide constraints.
2. Diagnose an `Expanded` inside a scrollable layout. Write down the constraint chain and choose a composition that matches the intended scrolling behavior.
3. Replace an eagerly created long list with a builder/sliver solution. Confirm row identity is stable and measure scrolling with realistic data.
4. Profile an animation or scrolling page in profile mode. Capture a baseline and identify whether the UI or raster side is the likely bottleneck.
5. Add a `RepaintBoundary` only after forming a hypothesis. Compare before/after traces and explain the result.
6. Test a text-heavy screen with large text scale and long localized labels. Fix layout without clipping essential content.

## 14. Summary checklist

- [ ] Apply the constraints-down, sizes-up, parent-positions model.
- [ ] Identify common flex and unbounded-constraint pitfalls.
- [ ] Choose lazy lists/slivers for large or coordinated scrolling content.
- [ ] Distinguish build, layout, paint, compositing, semantics, and raster work.
- [ ] Profile in profile mode with representative devices and workloads.
- [ ] Optimize measured bottlenecks, not assumed causes.
- [ ] Consider image decode size, cache behavior, and memory pressure.
- [ ] Test responsive behavior, text scaling, and platform input modes.

## Related material

- [Flutter fundamentals and widget system](03-flutter-fundamentals-and-widget-system.md)
- [Interview roadmap](00-interview-roadmap.md)
- [State management and data flow](05-state-management-and-data-flow.md)
