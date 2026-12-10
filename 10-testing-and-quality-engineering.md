# 10 — Testing and Quality Engineering

> **Goal:** Build confidence in Dart/Flutter changes through a balanced test strategy, useful test seams, reliable CI checks, and fast feedback.

## 1. Testing is risk management

Tests are valuable when they protect important behavior, reveal regressions quickly, and remain understandable. Aim for confidence across layers rather than a target percentage alone. A high line-coverage number does not prove important user behavior is correct.

A useful testing pyramid is a guideline: many focused unit tests, a meaningful number of widget tests, and a smaller set of end-to-end integration tests. The right balance depends on failure cost, architecture, platform behavior, and feedback time.

## 2. Test types

| Test type   | What it exercises                                                 | Typical use                                                                              |
| ----------- | ----------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| Unit        | A function/class boundary without rendering the full app          | Domain rules, mapping, reducers/controllers, validation.                                 |
| Widget      | Flutter widgets with a test binding and controlled dependencies   | Rendering, accessibility semantics, user interaction, state transitions.                 |
| Integration | A compiled app flow on an emulator/device (and sometimes browser) | Critical multi-screen workflows, plugin/platform integration.                            |
| Golden      | Rendered output compared with a baseline image                    | Stable visual components/design regressions; requires controlled rendering and review.   |
| Contract    | Agreement between a client/adapter and an API/schema              | Serialization and integration compatibility.                                             |
| Performance | Timing/memory/frame behavior under a repeatable workload          | Regressions in critical hot paths; avoid brittle thresholds without stable environments. |

No test type replaces all others. Unit tests are fast but cannot prove platform gestures or native plugin behavior. Integration tests cover more real behavior but are slower and need resilient setup.

## 3. Unit tests and test seams

Test public behavior with deterministic inputs and controlled dependencies. A fake is a small working implementation; a mock records/verifies interactions. Prefer fakes when they make behavior clear. Use interaction verification when the interaction itself is important (for example, a payment operation must not be submitted twice).

```dart
class FakeCatalogRepository implements CatalogRepository {
  FakeCatalogRepository(this.items);
  final List<CatalogItem> items;

  @override
  Future<List<CatalogItem>> loadCatalog() async => items;
}
```

Inject clocks, repositories, ID generators, and network boundaries when deterministic behavior matters. Avoid excessive mocking of internal call sequences; tests coupled to implementation details break during safe refactoring.

Test edge conditions: empty values, invalid input, error paths, boundaries, cancellation, ordering, and repeated calls. For asynchronous tests, await work or use the framework's async test helpers; do not hide race conditions with arbitrary sleeps.

## 4. Widget tests

Widget tests use `WidgetTester` to pump a widget tree, interact with it, and assert visible/semantic behavior.

```dart
testWidgets('shows catalog items', (tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: CatalogPage(
        controller: CatalogController(FakeCatalogRepository([
          const CatalogItem(id: 'p-1', name: 'Notebook'),
        ])),
      ),
    ),
  );

  expect(find.text('Notebook'), findsOneWidget);
});
```

Use finders and semantics that reflect user-visible behavior. Test loading, success, empty, failure, retry, and interaction states where relevant. Provide deterministic dependencies; do not make tests depend on live network services.

`pump()` advances a frame; `pumpAndSettle()` waits for scheduled frames to settle and can hang or fail with perpetual animations/timers. Use a bounded pump duration or explicitly control animations for those cases. `tester.runAsync` is not a general cure for async test design; understand how the test binding controls time and scheduling.

Widget tests are not a perfect simulation of every platform screen reader, text input method, or system UI. Combine automated semantics checks with manual/device validation for accessibility-critical interactions.

## 5. Integration and end-to-end tests

Integration tests validate important end-user flows across multiple app components. Keep the suite focused on high-value paths such as sign-in, purchase, or offline recovery. Use controlled test accounts and backend environments; never use production user data. Make setup/cleanup explicit and ensure test data is isolated.

Failures should provide artifacts (logs, screenshots, traces) to diagnose the issue. Tests should not rely on fixed long sleeps; wait for observable conditions with timeouts. Test on representative platforms and OS versions because plugins and lifecycle behavior differ.

## 6. Golden tests

Golden tests compare rendered images. They are useful for visual components with stable expected appearance, but can be sensitive to fonts, pixel ratio, OS/engine version, localization, and rendering environment. Keep golden scope focused, control dimensions/themes/text scale, and review baseline updates intentionally. A golden diff is evidence to inspect, not an automatic instruction to accept a new image.

## 7. Contract and serialization tests

For an API adapter, test known payload examples, missing/nullable fields, unexpected enum values, malformed data, and backward/forward compatibility assumptions. If backend schemas are available, generated clients or consumer-driven contract tests can catch drift. Do not make every unit test call a live server.

## 8. Flaky test prevention

Common causes include uncontrolled time, network, global state, animation, shared test data, order dependence, and asynchronous work that outlives the test.

- Inject controllable clocks/timers where time is part of behavior.
- Reset or isolate global state and use unique test data.
- Wait for conditions rather than sleeping for guessed durations.
- Dispose subscriptions/controllers and close resources.
- Avoid relying on unspecified iteration/order behavior.
- Capture diagnostics on failure and quarantine only with ownership and a plan; do not normalize permanent flakiness.

Retries may reduce transient CI noise but can conceal unstable tests. Find the root cause before relying on retries.

## 9. Static analysis, review, and CI

A practical quality pipeline may include formatting, static analysis/lints, unit and widget tests, targeted integration tests, generated-code checks, dependency/security checks, and build validation for required platforms. Make feedback fast and failure messages actionable.

Code review should focus on correctness, data/security boundaries, lifecycle/resource ownership, accessibility, test coverage, failure behavior, and maintainability. It is not a substitute for automated checks and should not become a style-only bottleneck.

Treat quality gates as team agreements: define what blocks merge, how flaky tests are handled, and who owns platform/build failures. Avoid adding a check that no team can maintain.

## 10. Interview questions

### Q1. What do you test at each layer?

**Answer:** I test domain/state transitions with unit tests, UI rendering and interaction with widget tests, and a smaller set of critical real workflows with integration tests. Serialization and external contracts get boundary tests. I choose tests based on risk and feedback speed, not a fixed percentage.

### Q2. When do you use mocks versus fakes?

**Answer:** A fake is useful when a simple in-memory implementation gives realistic behavior. A mock is useful when verifying a significant interaction. I avoid asserting every internal call because it couples tests to implementation details and makes refactoring brittle.

### Q3. Why can `pumpAndSettle` be unreliable?

**Answer:** It waits for scheduled frames to stop, but repeating animations or timers may never settle. I use controlled animations, explicit pumps, or bounded waits based on expected user-visible behavior.

### Q4. How do you address flaky tests?

**Answer:** I identify nondeterministic dependencies such as time, network, shared data, animations, or unawaited work, then make them controllable and ensure cleanup. I use retries only as a temporary mitigation with an owner and plan, not as a substitute for diagnosis.

## 11. Exercises and checklist

1. Create unit tests for catalog loading success, empty state, and repository failure.
2. Add widget tests for loading-to-success and retry behavior using a fake repository.
3. Write a serialization contract test for an optional field and an unknown enum value.
4. Identify a flaky test that uses a sleep and replace it with deterministic time or condition-based waiting.
5. [ ] Use the smallest useful test layer. [ ] Cover important failure paths. [ ] Control time/network/data. [ ] Dispose resources. [ ] Keep CI feedback actionable.

## Related material

- [Architecture and modularization](09-architecture-and-modularization.md)
- [State management and data flow](05-state-management-and-data-flow.md)
- [Build, release, and DevOps](13-build-release-and-devops.md)
