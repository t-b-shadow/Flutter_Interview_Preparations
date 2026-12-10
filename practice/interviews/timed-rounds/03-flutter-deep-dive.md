# Timed Round 03 — Flutter Deep Dive: Catalog Screen Under Change

**Time:** 55 minutes

**Focus:** Widget/element/render concepts, lifecycle, identity, state ownership, layout, and performance diagnosis

**Goal:** Explain Flutter behavior accurately, reason through a changing feature, and choose measurable, maintainable fixes.

> **Candidate note:** Read only the candidate scenario and prompt before starting. Keep the debrief hidden until the timer ends. State assumptions, draw a small tree or data flow if useful, and distinguish what you know from what you would verify in DevTools or the codebase.

## Interviewer run sheet

|      Time | Activity                                                                 |
| --------: | ------------------------------------------------------------------------ |
|   0–5 min | Read scenario; clarify expected behavior and constraints                 |
|  5–15 min | Explain widget, element, and render responsibilities; describe an update |
| 15–25 min | Diagnose state, identity, lifecycle, and async behavior                  |
| 25–38 min | Investigate a reported scrolling/frame-time regression                   |
| 38–48 min | Propose a small design and test strategy                                 |
| 48–55 min | Follow-ups, trade-offs, and candidate self-review                        |

## Candidate scenario

You join a team working on a product catalog screen. It contains a search field, category filter chips, a product grid, pull-to-refresh, and a detail route. The screen is inside a tabbed application. Product data comes from a repository and can be refreshed while the user changes the query or category.

After a release, users report three problems:

- Returning to the catalog tab sometimes loses its scroll position and filter state.
- A slow earlier search occasionally replaces results from a newer query.
- Scrolling becomes visibly janky on lower-end Android devices after adding larger product images and a price/availability badge.

No implementation details are provided yet. Treat each symptom as a report to investigate, not proof of a particular cause.

## Candidate prompt

Talk through how you would investigate and improve this screen. Cover these areas in order:

1. **Flutter update model:** Explain the roles of widgets, elements, and render objects. What happens conceptually when a parent rebuilds with a new widget configuration?
2. **Identity and lifecycle:** Explain when state is retained or replaced. Discuss keys, list/grid child identity, tab preservation, and the lifecycle implications of starting asynchronous work.
3. **State and async correctness:** Propose ownership for query, selected category, loading/error/data, and scroll position. Explain how you prevent stale requests from overwriting newer results.
4. **Layout and performance:** Describe how you would locate the jank before optimizing. Discuss likely UI-thread and raster-thread costs and a prioritized investigation plan.
5. **Validation:** Propose focused tests and a safe rollout/measurement approach for the changes.

You may use pseudocode or describe a small widget tree. Do not assume that using `const`, adding a key, or selecting a particular state-management package automatically solves the symptoms.

## Clarifying questions worth asking

- Is the tab subtree disposed when inactive, or is it kept mounted? (Inspect the actual tab/navigation structure; do not assume.)
- Is the scroll position expected to survive tab switches only, route pushes, process death, or all of them? These are different requirements.
- Can multiple search requests be in flight? What are the repository's cancellation or request identity capabilities?
- Are item IDs stable and unique across category changes? Can products be reordered or removed?
- What does “janky” mean in the report: missed frame budget, slow first render, image decode stalls, memory pressure, or a specific interaction?
- Which Flutter/Dart version and device profile are in scope? Version-sensitive behavior should be checked rather than guessed.

A strong candidate asks the questions that affect the design, but does not stall on details that can be investigated.

## Hints (interviewer may reveal progressively)

1. A widget is an immutable configuration; the element tree holds mounted instances and relationships; render objects handle layout, painting, and hit testing where applicable.
2. Rebuild does not mean every render object is discarded. Reconciliation matches configurations to existing elements using runtime type and key at a given location, then updates or replaces as appropriate.
3. A key helps identity among siblings; it is not a general-purpose state-retention switch. Stable keys matter when stateful children move or collections change.
4. UI state and server-owned data have different lifetimes and invalidation rules. Choose owners based on who needs the state and how long it must survive.
5. “Latest request wins” can be implemented with cancellation where supported, a monotonically increasing request token, or another explicit concurrency policy. Handle errors and loading transitions too.
6. Profile first in profile mode on representative devices. Separate build/layout work on the UI thread from rasterization, image decode, memory, and shader-related costs.

## Follow-up prompts

1. A `StatefulWidget` is rebuilt with the same runtime type but a different constructor argument. Which state is reused, and how does the state learn about the new configuration?
2. A list of stateful rows is reordered. Why can row-local state appear attached to the wrong product, and how does a stable key help?
3. When is `GlobalKey` justified? What costs or design risks make it a poor default for list identity?
4. How would you preserve scroll offset across tab switches? How is that different from restoration after process death?
5. The search API has no cancellation support. Show a race-safe approach and explain how you handle disposal and errors.
6. A widget calls `setState` after an `await`. What lifecycle issue must be considered, and is checking `mounted` the complete solution to stale data?
7. What evidence would lead you to use `ListView.builder`/`GridView.builder`, `RepaintBoundary`, image resizing/caching, or a different layout? When might each fail to help?
8. How do `const` widgets and narrower state subscriptions help, and what do they not guarantee?
9. How would you test the stale-query race deterministically without relying on real network timing?
10. What would you monitor after rollout, and how would you distinguish a performance regression from a device/network cohort difference?

## Interviewer evaluation rubric

| Dimension              | 0                                                                         | 2                                                                     | 4                                                                                                                        |
| ---------------------- | ------------------------------------------------------------------------- | --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| Framework mental model | Conflates widgets, elements, and render objects                           | Gives mostly correct definitions but cannot connect them to an update | Explains configuration, reconciliation/identity, mounting, and rendering responsibilities accurately and compactly       |
| Identity and lifecycle | Treats keys as magic or ignores state lifetime                            | Identifies common key/lifecycle rules with gaps                       | Chooses identity and state lifetime from the requirement; explains local vs. global keys and async disposal concerns     |
| State and concurrency  | Allows stale responses or mixes all state into the view without ownership | Suggests a workable owner and basic race protection                   | Defines ownership, latest-result policy, loading/error semantics, cancellation/token trade-offs, and deterministic tests |
| Performance reasoning  | Optimizes by intuition or assumes rebuilds equal jank                     | Suggests profiling and one plausible improvement                      | Measures representative traces, separates UI/raster/image costs, prioritizes by evidence, and avoids speculative work    |
| Senior communication   | Unstructured or overconfident claims                                      | Understandable with limited trade-off analysis                        | Clarifies outcomes, labels assumptions, gives an investigation sequence, and communicates validation/rollout risks       |

Use intermediate scores (1 and 3). Score the observed evidence, not familiarity with package names.

## Suggested evaluation observations

Look for whether the candidate:

- Connects widget configuration updates to element reconciliation rather than saying “Flutter redraws everything.”
- Explains that state reuse depends on position plus compatible type/key matching, and that keys express identity among siblings.
- Separates view-local state, shared UI state, server state/cache, and restoration requirements instead of putting every value in one global store.
- Identifies request ordering as a correctness problem independent of whether the widget is still mounted.
- Starts performance work with profile-mode measurements and a repeatable interaction on a representative device.
- Names tests for user-visible behavior and race conditions, not just implementation details.
- Avoids promising that one package or optimization will fix an unmeasured problem.

## Debrief: one strong approach

### 1. Establish behavior and state lifetimes

First define what “preserve” means. If the requirement is only to keep the tab alive during navigation, retaining the tab subtree may be sufficient. If a route push should preserve offset, keep or restore scroll state according to the navigation structure. If state must survive process death, use an appropriate restoration/persistence mechanism and decide which values are safe and meaningful to restore. Do not persist transient loading flags or assume in-memory retention covers process death.

A practical ownership split could be:

- Search text and selected category: screen or feature state, shared only if other parts of the feature need them.
- Product results and refresh status: repository/server-state layer with an explicit cache and invalidation policy.
- Scroll offset: scroll/navigation restoration concern, not automatically part of the product repository.
- Detail-page state: owned by the detail route unless the product requirement says otherwise.

The specific package is secondary to the ownership, lifetime, and testability rules.

### 2. Explain identity and updates precisely

A widget is an immutable description/configuration. Elements are the mounted instances that connect configurations to the tree and manage lifecycle. Render objects perform layout, painting, compositing participation, and hit testing for render-object widgets. During an update, Flutter reconciles new widget configurations with existing elements at corresponding locations; compatible runtime type and key identity generally allow an existing element/state to be updated rather than replaced. A rebuild is not the same as rebuilding every render object from scratch.

For a changing collection, use stable product identity when child state must follow a product through insertions or reordering. For example:

```dart
ProductTile(
  key: ValueKey(product.id),
  product: product,
)
```

Keys are compared in the relevant sibling reconciliation context. A `ValueKey` is usually a clearer collection identity than a `GlobalKey`. Use a `GlobalKey` only for a specific cross-tree identity/access need; avoid using it as a routine list key or as a substitute for state ownership.

### 3. Make request ordering explicit

If the desired policy is “latest query wins,” maintain a request generation/token and only publish a result if it is still current. This works even if the transport cannot cancel a request. A cancellation-capable client can save work, but cancellation and stale-result rejection solve related, not identical, concerns. Handle failures using the same generation check so an old failure cannot replace a newer success, and make loading state correspond to the active request.

Illustrative pseudocode (adapt to the chosen state-management API):

```dart
int _generation = 0;

Future<void> search(String query) async {
  final request = ++_generation;
  emit(state.copyWith(isLoading: true, query: query, clearError: true));

  try {
    final products = await repository.search(query);
    if (request != _generation) return;
    emit(state.copyWith(isLoading: false, products: products));
  } catch (error, stackTrace) {
    if (request != _generation) return;
    emit(state.copyWith(
      isLoading: false,
      error: mapError(error),
    ));
    report(error, stackTrace);
  }
}
```

The pseudocode omits application-specific state APIs. If this controller can outlive the screen, define whether in-flight work continues; if it is screen-scoped, cancel/ignore work on disposal according to repository capabilities. A `mounted` check prevents updating a disposed `State`, but it does not by itself enforce latest-query ordering.

### 4. Measure before optimizing

Reproduce the same scroll and image-loading path in profile mode on a representative lower-end device. Use Flutter DevTools' Performance view and, where useful, timeline/frame information to determine whether work is expensive on the UI thread, raster thread, or both. Check memory and image decode behavior as well as build/layout/paint costs. Compare traces before and after one focused change.

Potential evidence-driven actions include:

- Use lazy builder-based collections when the data set is large and eager construction is actually contributing to cost.
- Constrain image dimensions and request appropriately sized assets; verify cache/decode behavior and memory impact.
- Reduce expensive repeated work in build/layout/paint paths, and scope state notifications so unrelated tiles do not update needlessly.
- Consider repaint isolation only when paint invalidation measurements show a useful boundary; a `RepaintBoundary` can add layers/memory and does not reduce build/layout work by itself.
- Avoid broad `Intrinsic*` layout work or expensive synchronous computation in hot paths when traces identify it as a cause.

`const` can reduce unnecessary widget configuration allocation/reconciliation opportunities, but it does not make expensive layout, image decoding, or rasterization free. Do not infer a cause from a rebuild counter alone; correlate it with frame timings and the visible jank.

### 5. Validate behavior and rollout

Useful tests include:

- Widget tests that switch tabs, change filters, scroll, and verify the required retention behavior.
- A controlled fake repository with completers: start query A, start query B, complete B, then A; assert B remains visible. Also test active-request failure and retry behavior.
- Tests for keyed rows when items reorder, if row-local state is part of the intended behavior.
- A performance scenario or benchmark for the costly interaction when the team has an established, stable harness; avoid brittle wall-clock assertions in ordinary unit tests.

Roll out behind the normal release controls if available. Compare frame/jank indicators and crash/memory signals by app version and device cohort, verify the query race with product-level telemetry only if it can be collected without logging sensitive search text, and define a rollback/mitigation threshold before exposure.

## Common weak answers to correct

- “Every `build` call recreates the screen.” Rebuild is a configuration process; element reconciliation and render-object update/retention matter.
- “Add a key to preserve the whole screen.” Keys help identity matching; they do not replace explicit state-lifetime design.
- “Use a `GlobalKey` everywhere so Flutter knows which item is which.” Stable local keys are generally preferable for sibling collection identity.
- “Check `mounted` and the request race is fixed.” Mounted guards lifecycle safety, not ordering of multiple live requests.
- “Add `const` and a repaint boundary.” These may help specific measured work, but they are not universal performance fixes.
- “The provider/BLoC/Riverpod choice will solve it.” State-management APIs do not remove the need to define ownership, invalidation, and concurrency policy.

## Debrief checklist

- Did I clarify the exact preservation and performance requirements?
- Did I distinguish widget configuration, element identity/lifecycle, and render work?
- Did I explain key scope and avoid treating keys as a persistence feature?
- Did I define state owners and prevent stale async results independently of disposal?
- Did I propose a measured performance investigation before changing code?
- Did I include deterministic tests, representative-device validation, and rollout signals?
- Which assumption did I initially make that I would now verify in the code or trace?

Record one specific follow-up topic to revisit, such as element reconciliation, restoration, async request policy, or DevTools frame analysis.
