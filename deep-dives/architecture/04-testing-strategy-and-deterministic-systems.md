# Deep Dive — Testing Strategy and Deterministic Systems

> **Goal:** Spend test effort where it reduces real product risk, make asynchronous behavior reproducible, and use the right test layer to prove the right claim.
>
> **Stability note:** Flutter test APIs and plugin behavior can vary by SDK/package version. The principles are stable; verify `flutter_test`, `integration_test`, fake-clock, golden, and accessibility helper APIs against the project's pinned dependencies.

**Prerequisites:** [Testing and quality engineering](../../10-testing-and-quality-engineering.md), [architecture and feature evolution](01-architecture-styles-and-evolution.md), [async/concurrency lab](../dart-async-and-concurrency-lab.md), and [platform channel lab](../networking/05-platform-channel-and-plugin-integration.md).

## 1. A test is evidence for a specific claim

Before writing a test, state what it should prove. Examples:

- “An old search response cannot replace the latest query result.”
- “An offline edit is persisted with an outbox record in one transaction.”
- “The accessible button exposes a localized label and activation action.”
- “The Android plugin implementation is registered and returns a native result.”

Then choose the smallest test layer that can establish that claim. No test type proves everything: a mock cannot prove the real server contract; a widget test cannot prove native permission UI; a golden cannot prove keyboard behavior; an integration test is often too slow for every state branch.

Test strategy is risk management, not maximizing test count or line coverage. Consider impact, change frequency, uncertainty, detectability, and feedback cost.

## 2. Select the test layer deliberately

| Test layer | Good evidence for | Not sufficient by itself for |
|---|---|---|
| Pure unit | Domain rules, parsers, reducers, mapping, state transitions, retry policy | Widget layout, Flutter engine, real native/network behavior |
| Widget | UI state, interaction, layout under constraints, semantics exposed by widgets | Full screen-reader behavior, actual OS permission prompt, backend truth |
| Integration/device | App wiring, navigation, plugins, platform registration, critical end-to-end paths | Exhaustive combinations and fast feedback for every branch |
| Golden | Stable visual output at a controlled size/theme/text scale | Interaction, semantics, platform behavior, dynamic content correctness |
| Contract/schema | Compatibility between client adapter and API/schema | Production availability, server runtime behavior, end-to-end network quality |
| Performance | Targeted frame/memory/startup behavior under repeatable conditions | Universal performance across devices/OS versions |
| Manual exploratory/accessibility | Real assistive technology, platform behavior, usability issues | Repeatable regression protection by itself |

The “test pyramid” is a useful feedback-cost heuristic, not a law. A Flutter product with a complex plugin may need more device tests; a data-heavy app may need strong repository/contract tests. Keep the critical integration suite small enough to maintain and run it at an appropriate gate.

## 3. Test doubles: stub, fake, mock, spy

| Double | What it does | Example use |
|---|---|---|
| Stub | Returns predetermined values | A repository returns an empty result |
| Fake | Implements a working simplified behavior | In-memory store with save/read semantics |
| Mock | Records/verifies interactions against expectations | Ensure a payment submit is not issued twice |
| Spy | Wraps/records a real or fake collaborator while allowing behavior | Record metrics/event calls while preserving a controlled implementation |

Terminology varies by team and library. Choose the simplest double that communicates intent. Fakes often keep tests behavior-oriented; mocks are useful when the interaction itself is a contract, not for asserting every private call order.

```dart
class FakeClock implements Clock {
  FakeClock(this.value);
  DateTime value;

  @override
  DateTime now() => value;
}
```

A fake should model the behavior the feature depends on. It should not become a second production database/server with unverified semantics. Keep contract tests against the real adapter boundary where compatibility matters.

## 4. Design for determinism: control all sources of time and randomness

Sources of nondeterminism include wall-clock time, timers, random jitter, network ordering, disk state, global singletons, animation, device locale, and background callbacks. Make the relevant dependency injectable:

- `Clock` or time source for expiry, debounce, retry, and scheduling logic;
- random source for jitter/backoff and generated IDs;
- fake transport/repository for success/failure/delay/order;
- storage adapter and unique test database/namespace;
- explicit locale, text scale, viewport, theme, and platform behavior;
- controllable animation/time in widget tests.

Use fake time instead of `Future.delayed` sleeps. `fake_async` or package-specific fake clocks can advance timers synchronously; Flutter widget tests also control frame time with `pump`/`pump(Duration)`. Avoid mixing independent fake clocks unintentionally.

A deterministic test should be repeatable on a clean machine and should not require internet, a developer account, or a particular execution order.

## 5. Test asynchronous races by controlling completion order

Do not try to “make the race happen” with arbitrary delays. Make the ordering explicit with `Completer`s or a fake scheduler.

Conceptual latest-query-wins scenario:

```dart
final requestA = Completer<List<String>>();
final requestB = Completer<List<String>>();
final repository = SequencedSearchFake([requestA.future, requestB.future]);
final controller = SearchController(repository);

final futureA = controller.search('fl');
final futureB = controller.search('flutter');

requestB.complete(['Flutter']);
await futureB;
requestA.complete(['Flower']);
await futureA;

expect(controller.state.results, ['Flutter']);
```

This snippet assumes test-specific `SequencedSearchFake` and `SearchController`; it illustrates deliberate completion order, not a standalone test file. Also test the obsolete request failing after the current request succeeds, cancellation/disposal during flight, refresh vs. pagination overlap, and duplicate submission. Assert observable state, not private request counters unless those counters are part of the public contract.

Every async test should await launched work or explicitly observe expected completion. Unawaited futures can outlive test teardown and cause misleading later failures.

## 6. Unit and repository tests

### Unit tests

Focus on domain and state behavior: parsing, validation, reducers, error mapping, retry decisions, conflict policy, and use-case orchestration. Prefer table-driven tests for similar input/output classes and targeted edge cases for invariants.

### Repository/data tests

Use a fake transport and a real or controlled local adapter depending on the claim. Test cache policy and error behavior such as:

- local data returned immediately and remote refresh updates storage;
- cached data remains available when refresh fails, if product policy requires;
- mutation invalidates the correct query/account scope;
- malformed DTO rejected or mapped to expected recoverable state;
- repeated operation ID is idempotent;
- account switch cannot write stale results to the active account;
- transaction/cursor/outbox invariants hold.

A fake database is useful for business flow but does not prove SQL constraints, transaction isolation, index use, or migrations; include adapter-level tests for those.

## 7. Widget tests: verify user-visible behavior

Widget tests should render a feature with controlled dependencies and exercise visible interactions. Cover loading, success, empty, error, retry, disabled, and accessibility states where relevant.

```dart
testWidgets('shows retry after a load failure', (tester) async {
  final repository = ControlledCatalogRepository();
  await tester.pumpWidget(
    MaterialApp(home: CatalogPage(repository: repository)),
  );

  repository.completeWithError(const CatalogUnavailable());
  await tester.pump();

  expect(find.text('Could not load catalog'), findsOneWidget);
  expect(find.text('Retry'), findsOneWidget);
});
```

This is a behavioral sketch; exact constructor and test double belong to the app. `pump` advances a frame; `pump(Duration)` advances controlled time. `pumpAndSettle` is not suitable for repeating animation, indeterminate loading, or recurring timers; pump a bounded duration and assert a known state.

Assert semantics as part of the UI contract for meaningful controls: localized label, role/state, enabled/selected/checked value, and available action. Widget semantics checks complement manual screen-reader testing; they do not prove announcement quality on every target OS.

## 8. Integration, plugin, and end-to-end tests

Integration tests compile/run the app on a device/emulator/browser and exercise real wiring. Use them for high-value flows: sign-in, purchase confirmation, deep link, offline recovery, file pick/upload, permission behavior, or native plugin registration.

Make setup deterministic:

- isolated test account and backend environment;
- seeded/unique test data and cleanup strategy;
- explicit locale, permissions, and app state;
- bounded waits for observable conditions rather than sleeps;
- logs/screenshots/traces captured on failure;
- no production credentials/data.

A mock method channel proves the Dart wrapper's mapping, not that native plugin registration, OS UI, hardware, or lifecycle works. Use native/device integration for claims at that boundary, and a representative OS/device matrix for platform-specific risks.

## 9. Contract tests and schema evolution

Contract tests validate assumptions at API boundaries: status/error shape, payload parsing, unknown fields/enums, pagination tokens, idempotency, and schema compatibility. They can use recorded sanitized fixtures, generated schemas, consumer-driven contracts, or controlled integration environments.

- Keep fixtures representative and sanitized; never commit production secrets or personal data.
- Version fixtures and document which server/app contract they represent.
- Test unknown additive values as well as missing/invalid required fields.
- Do not make every unit test call a live server; separate deterministic policy tests from integration/contract checks.
- Treat server mocks as useful but potentially stale; periodically verify against an authoritative schema or staging contract.

## 10. Golden and accessibility tests

Golden tests are best for stable visual components with controlled viewport, pixel ratio, theme, locale, text scale, and fonts. A changed golden may indicate a bug or an intentional design change; review diffs rather than blindly accepting snapshots. Avoid giant whole-screen goldens when a smaller semantic component gives better diagnosis.

Accessibility testing combines:

1. widget-level semantics/guideline checks;
2. large text, narrow width, RTL/localization and focus tests;
3. manual screen-reader/keyboard/pointer usage on representative devices;
4. feedback from users with relevant accessibility needs where possible.

Automated guideline tools detect some issues; they do not certify that announcements, focus order, or workflow are usable.

## 11. Performance tests and budgets

Performance tests are useful for regressions in critical paths—startup, scrolling, large parsing, image-heavy screens, or animation. They need a controlled device/build mode and repeatable workload. Avoid universal millisecond assertions on shared CI hardware unless the environment is stable and the threshold has a clear product reason.

Use DevTools/profile traces and representative device testing to identify whether UI, raster, memory, startup, or I/O is the bottleneck. Store baselines and alert on meaningful trends rather than treating a single noisy run as truth. Make budget ownership explicit: who investigates and what is the release threshold?

## 12. Flaky-test diagnosis playbook

When a test flakes:

1. Collect failure logs, test order, device/SDK, artifacts, and retry history.
2. Determine whether it is time, animation, network, shared state/data, lifecycle, scheduling, or environment variance.
3. Reproduce by controlling that dimension (fake clock, deterministic response ordering, isolated database, fixed viewport).
4. Remove arbitrary sleeps and unawaited work; wait for an explicit observable condition with a timeout.
5. Verify teardown: cancel streams/timers, dispose controllers, clear global registrations, close clients/databases.
6. Run in isolation and in suite/parallel mode to find order dependence.
7. Add a regression test for the underlying condition; use quarantine/retry only with owner and expiry plan.

Retries can mask a real race or environment defect. A flaky test reduces trust in the entire suite, so make ownership and remediation visible.

## 13. CI strategy: fast signal plus broad confidence

A practical pipeline layers checks:

- format/analyze and fast unit tests on every change;
- affected-package/widget/contract checks on pull requests;
- integration/native platform jobs for high-risk flows and supported targets;
- generated-code freshness, dependency/security checks, and required builds;
- performance/accessibility/broader matrices on scheduled or release gates where cost warrants.

Required checks should be stable, maintainable, and actionable. Use test sharding/caching only when outputs remain reproducible and dependencies are complete. Record flaky rate, duration, failure cause, and suite ownership; do not rely on coverage percentage as a proxy for confidence.

## 14. Interview questions with model answers

### Q1. How do you decide what to test at unit, widget, and integration levels?

**Answer:** I choose the smallest layer that proves the risk. Domain/mapping/state logic belongs in fast unit tests; user-visible rendering and interaction in widget tests; native registration, OS lifecycle, and critical end-to-end wiring need device integration. Contract/performance tests cover specific boundary and nonfunctional claims.

### Q2. What is the difference between a fake and a mock?

**Answer:** A fake is a simplified working implementation; a mock records/verifies expected interactions. I prefer a fake when behavior is clearer and use a mock when the interaction itself is essential, such as preventing a duplicate payment submission. I avoid overspecifying internal call order.

### Q3. How do you test asynchronous races without sleeps?

**Answer:** I control completion order using `Completer`s or a fake scheduler/clock, start operations in a known sequence, complete them out of order, and assert observable state. I also test late errors, cancellation, and disposal.

### Q4. What does a widget test prove about accessibility?

**Answer:** It can verify Flutter's exposed semantics and interaction state for a controlled widget tree. It cannot prove all native screen-reader announcements, focus behavior, or usability, so I combine automated checks with manual target-platform testing.

### Q5. How do you handle a flaky integration test?

**Answer:** I inspect artifacts/environment/test order, isolate time/network/data/lifecycle, replace guessed sleeps with condition-based waits, and ensure teardown. I reproduce deterministically and fix the root cause. Quarantine/retry is temporary, tracked, and owned—not a permanent quality policy.

### Q6. How do you balance test coverage and feedback time?

**Answer:** I prioritize risk and fast local feedback: many focused unit tests, meaningful widget/contract coverage, and a smaller set of high-value device flows. I measure suite duration/flakiness and move appropriate checks to parallel or scheduled/release gates without losing required protection.

### Q7. What does 100% line coverage mean?

**Answer:** Only that lines ran, not that assertions checked meaningful behavior or edge cases. I use coverage to discover untested paths, then focus on behavioral scenarios, invariants, failure modes, and change risk.

## 15. Exercises

1. Test a latest-query-wins controller with two `Completer`s, including the old request failing after the new one succeeds.
2. Create a test-layer map for sign-in, permission request, purchase, offline edit, and custom semantics; explain what each layer can prove.
3. Replace a real timer/sleep-based retry test with an injected clock and deterministic random source.
4. Investigate a hypothetical flaky widget test that only fails in parallel. List evidence to capture and isolation steps.
5. Add an API fixture for an unknown enum and a missing required field; document why the two should behave differently.
6. Write a CI quality gate proposal that balances speed, platform coverage, generated code, integration tests, and flaky-test ownership.

## Readiness checklist

- [ ] I match every test to a specific claim and choose the smallest layer that proves it.
- [ ] I distinguish stubs, fakes, mocks, and spies and select them intentionally.
- [ ] I control time, randomness, data, network ordering, and global state when behavior depends on them.
- [ ] I can deterministically test out-of-order completions, cancellation, and disposal.
- [ ] I know what widget tests can and cannot prove about semantics/plugins/platforms.
- [ ] I use golden and performance tests with controlled environments and reviewed thresholds.
- [ ] I can diagnose flakes with evidence rather than masking them with sleeps/retries.
- [ ] CI provides fast feedback, broad platform confidence, and clear test ownership.

## References

- [Flutter testing overview](https://docs.flutter.dev/testing)
- [Flutter unit and widget testing](https://docs.flutter.dev/testing/overview)
- [Flutter integration testing](https://docs.flutter.dev/testing/integration-tests)
- [Flutter testing plugins](https://docs.flutter.dev/testing/plugins-in-tests)
- [Flutter accessibility testing](https://docs.flutter.dev/ui/accessibility/accessibility-testing)
- [Dart `fake_async` package](https://pub.dev/packages/fake_async)
- [Flutter test API](https://api.flutter.dev/flutter/flutter_test/flutter_test-library.html)

## Related material

- [Architecture deep-dive series](README.md)
- [Testing and quality engineering foundations](../../10-testing-and-quality-engineering.md)
- [Dependency injection and scopes](02-dependency-injection-and-scopes.md)
- [Platform channel and plugin integration](../networking/05-platform-channel-and-plugin-integration.md)
- [Gesture/input/accessibility lab](../flutter-gestures-input-and-accessibility-lab.md)
- [Persistence and synchronization lab](../networking/06-persistence-and-sync-lab.md)
