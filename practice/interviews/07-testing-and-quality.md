# Interview Collection 07 — Testing and Quality

> **Practice rule:** A test is evidence for a specific claim. Name the behavior and risk first, select the smallest test layer that can prove it, control nondeterministic inputs, and state what that test cannot prove. At senior level, connect test design to architecture, CI feedback, release risk, and team ownership.

## TEST-001 — What is a good testing strategy?

**Tags:** `testing` `strategy` `beginner`
**Expected depth:** 3 minutes
**Related:** [Testing and quality foundations](../../10-testing-and-quality-engineering.md), [deterministic systems lab](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do you decide what to test and at which level?

**Concise answer:** Start with the user or system risk and state the claim the test should establish. Choose the smallest reliable test layer that can prove it, then add integration/platform coverage where the smaller test cannot verify real wiring or external behavior. Balance defect impact, uncertainty, change frequency, feedback speed, and maintenance cost.

**Example:** A pricing rule can be tested as a pure unit; the visible discount label needs a widget test; the payment provider integration needs adapter/contract and selected device or sandbox coverage.

**Trade-off / misconception:** The test pyramid is a useful feedback-cost heuristic, not a universal ratio. Coverage percentage is a signal, not proof that important behavior is correct.

**Follow-up:** What risks would justify more device tests than a typical app?

## TEST-002 — Unit, widget, integration, golden, contract, and performance tests

**Tags:** `testing` `test-levels` `beginner`
**Expected depth:** 4 minutes
**Related:** [Test types](../../10-testing-and-quality-engineering.md), [test-layer selection](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** What does each major test type prove, and what does it not prove?

**Concise answer:** Unit tests exercise focused logic; widget tests cover rendered interaction and semantics in a controlled Flutter tree; integration/device tests validate app wiring and platform behavior; golden tests compare controlled visuals; contract tests verify boundary agreement; performance tests measure specific workloads. None proves every dimension alone.

**Example:** A widget test that taps “Upload” proves the UI action and state transition, not that the native picker works on every OS or that the backend accepts the upload.

**Trade-off / misconception:** Avoid calling all tests “unit tests” or assuming an integration test is automatically more valuable. Select by evidence needed, execution cost, and failure diagnosability.

**Follow-up:** Which test would you add for a plugin that works on Android but fails registration on iOS?

## TEST-003 — Stub, fake, mock, and spy

**Tags:** `testing` `test-doubles` `beginner`
**Expected depth:** 3 minutes
**Related:** [Test doubles](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [unit testing](../../10-testing-and-quality-engineering.md)

**Question:** Explain the differences among a stub, fake, mock, and spy.

**Concise answer:** A stub returns predetermined answers; a fake provides simplified working behavior; a mock records/verifies expected interactions; a spy wraps or observes behavior. Terminology varies, so explain what the double does and why it is appropriate.

**Example:** A fake in-memory cart repository can support add/remove/read behavior; a mock payment gateway can verify that one explicit submit action creates at most one charge request.

**Trade-off / misconception:** Mocks are not inherently bad, but verifying every internal call sequence makes tests brittle. A fake does not reproduce production database or server guarantees unless its behavior is specifically validated.

**Follow-up:** When is interaction verification more important than state/output verification?

## TEST-004 — Fake versus mock for a repository

**Tags:** `testing` `architecture` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Testing strategy lab](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [architecture question collection](05-architecture-and-modularization.md)

**Question:** Would you use a fake or mock repository to test a feature controller?

**Concise answer:** Prefer a small fake when the controller's behavior depends on realistic repository semantics and observable results. Use a mock when a specific interaction is contractual, such as “do not submit a duplicate payment.” Keep separate adapter tests to prove real HTTP/database behavior.

**Example:** A fake repository can return controlled success, empty, or failure results while preserving call history; a focused interaction test can assert one submit call for one user action.

**Trade-off / misconception:** An elaborate fake that reimplements caching, transactions, and synchronization becomes a second unverified production system. Keep test doubles simpler than the behavior they control.

**Follow-up:** How do you prevent a fake from diverging from the production adapter contract?

## TEST-005 — Design test seams without over-abstraction

**Tags:** `testing` `design` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Determinism and injected dependencies](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [dependency injection](../../deep-dives/architecture/02-dependency-injection-and-scopes.md)

**Question:** How do you make code testable without adding an interface for every class?

**Concise answer:** Identify nondeterministic or external boundaries that affect important behavior—time, IDs, network, storage, randomness, platform APIs—and inject only the capability needed. Keep pure logic as ordinary functions/classes. Add an abstraction when it creates a real substitution, ownership, policy, or lifecycle seam.

**Example:** Inject a `Clock` for expiry/retry policy and a repository for data access; do not wrap a pure string concatenation in an interface solely to mock it.

**Trade-off / misconception:** Testability is not measured by interface count. Excessive indirection can obscure behavior and make simple features harder to change.

**Follow-up:** Which dependencies would you inject to test retry-with-jitter deterministically?

## TEST-006 — Deterministically test an asynchronous race

**Tags:** `testing` `async` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Async race testing](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [Dart async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** How would you test that an old search response cannot overwrite a newer response?

**Concise answer:** Use controlled `Completer`s or a sequenced fake to decide exactly when each request finishes. Start request A then B, complete B first and A last, then assert the public state still contains B's result. Also test obsolete failure and disposal/session changes.

**Example:** Two controlled futures represent queries `"fl"` and `"flutter"`. Complete the second with `['Flutter']`; complete the first later with `['Flower']`; verify `['Flutter']` remains visible.

**Trade-off / misconception:** Arbitrary sleeps make races probabilistic and slow. A test should control the schedule, not hope the scheduler produces a particular order.

**Follow-up:** What additional assertion proves the stale request did not trigger a user-visible error?

## TEST-007 — Control time, timers, and randomness

**Tags:** `testing` `determinism` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Control time and randomness](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do you test debounce, expiry, or retry backoff without waiting in real time?

**Concise answer:** Inject a clock/scheduler/random source or use the framework/package's supported fake-time facilities. Advance controlled time deliberately and assert state transitions. Keep one coherent time model per test and avoid real network or wall-clock dependencies.

**Example:** Advance a fake scheduler by 299 ms and verify a 300 ms debounce has not fired; advance 1 ms and assert exactly one request starts.

**Trade-off / misconception:** `Future.delayed` in a test is not deterministic time control. Fake-time APIs are library-specific, so verify their behavior and avoid mixing independent fake clocks accidentally.

**Follow-up:** How would you make a jittered retry test reproducible while retaining production randomness?

## TEST-008 — Await work and clean up async resources

**Tags:** `testing` `async` `lifecycle` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Async tests and cleanup](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** Why do unawaited futures and leaked subscriptions make tests unreliable?

**Concise answer:** Work that outlives a test can mutate shared state after teardown, emit uncaught errors, or influence later tests. Await launched work or explicitly observe it, close subscriptions/controllers/resources, and test disposal behavior when lifecycle is part of the contract.

**Example:** A widget test removes a route while a request is pending, disposes the controller, then completes the controlled request and verifies it does not publish or throw an unhandled error.

**Trade-off / misconception:** A teardown that suppresses all asynchronous errors can hide lifecycle bugs. Cleanup should make ownership explicit, not silence unexpected behavior.

**Follow-up:** What should happen when a request finishes after its `State` object is disposed?

## TEST-009 — Widget tests and the test binding

**Tags:** `flutter-testing` `widget-tests` `beginner`
**Expected depth:** 4 minutes
**Related:** [Widget tests](../../10-testing-and-quality-engineering.md), [widget test strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** What does a Flutter widget test exercise, and how do you keep it focused?

**Concise answer:** It builds a widget tree in a controlled test binding, pumps frames, simulates interactions, and checks visible or semantic behavior. Inject controlled dependencies, provide required app-level context (theme/router/localization as needed), and assert outcomes that users or assistive technology can observe.

**Example:** Pump a page with a fake repository, complete it with an error, pump the next frame, tap Retry, and assert a loading indicator followed by the recovered result.

**Trade-off / misconception:** A widget test does not emulate every OS system UI, screen reader, native plugin, or real network. Keep setup minimal enough that failures point to the feature under test.

**Follow-up:** How would you distinguish an issue in test setup from a production widget defect?

## TEST-010 — `pump`, `pumpAndSettle`, and animations

**Tags:** `flutter-testing` `animations` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Widget-test timing](../../10-testing-and-quality-engineering.md), [deterministic widget tests](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** When can `pumpAndSettle` hang or produce misleading tests?

**Concise answer:** It waits for scheduled frames to settle, so repeating animations, indeterminate progress indicators, or recurring timers may never settle. Use explicit `pump` calls or bounded durations and control animation/time when the expected state is known.

**Example:** Pump an animated loading widget for a bounded duration, assert its semantics/state, then trigger completion and pump the expected transition rather than waiting for all frames to stop.

**Trade-off / misconception:** Replacing every `pumpAndSettle` with a fixed long delay is not a robust solution. Synchronize against a known event/state or controlled clock.

**Follow-up:** How do you test an animation's final state and a mid-animation interaction?

## TEST-011 — Loading, empty, failure, retry, and success states

**Tags:** `flutter-testing` `state` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Widget testing](../../10-testing-and-quality-engineering.md), [state management/server-state questions](03-state-management-and-server-state.md)

**Question:** Which states should a remote-data widget test cover?

**Concise answer:** Cover the behaviorally distinct states required by the product: initial/loading, success, empty, failure, retry, refresh with existing data, and relevant disabled/accessibility behavior. Use a controlled dependency so transitions and error handling are deterministic.

**Example:** A catalog remains visible during refresh; on refresh failure, cached items remain and a non-blocking retry message appears. This is a different contract from initial load failure with no data.

**Trade-off / misconception:** Testing each enum value does not guarantee the transitions are correct. Include state transition sequences and preserve accessibility semantics for feedback/actions.

**Follow-up:** How would you test empty results separately from a failed request?

## TEST-012 — Test accessibility semantics

**Tags:** `testing` `accessibility` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Widget tests and semantics](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [platform and accessibility](../../11-platform-integration-and-accessibility.md)

**Question:** What accessibility behavior can automated Flutter tests verify?

**Concise answer:** Widget semantics tests can verify meaningful labels, roles/actions, and state such as enabled, selected, or checked, including localized text and text-scale-sensitive layout where configured. They complement—not replace—manual assistive-technology and device testing.

**Example:** Verify that an icon-only favorite control exposes a localized “Add to favorites” label and the correct toggled state, not merely that an icon widget exists.

**Trade-off / misconception:** A passing semantics tree test does not prove real screen-reader announcement order, touch target usability, or platform-specific behavior on every device.

**Follow-up:** Which accessibility-critical interaction would you validate manually on a device?

## TEST-013 — Golden tests: when and how

**Tags:** `testing` `golden` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Golden tests](../../10-testing-and-quality-engineering.md), [test-layer limits](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** What are golden tests good for, and how do you reduce brittle diffs?

**Concise answer:** Golden tests catch visual regressions in stable UI under a controlled size, theme, text scale, locale, font, and rendering environment. Keep them focused, review image changes intentionally, and use behavioral/widget assertions for interaction and semantics.

**Example:** A design-system button golden can cover default, disabled, and high-contrast variants at explicit viewport and text scale.

**Trade-off / misconception:** A golden is not an automatic approval of a changed image. Pixel output can vary with fonts, engine/OS, device-pixel ratio, and rendering environment; broad page goldens can be noisy and hard to diagnose.

**Follow-up:** How would you decide whether a baseline change is an intended redesign or an accidental regression?

## TEST-014 — Integration and end-to-end coverage

**Tags:** `testing` `integration` `senior`
**Expected depth:** 4 minutes
**Related:** [Integration tests](../../10-testing-and-quality-engineering.md), [testing strategy lab](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** Which flows deserve integration/device tests?

**Concise answer:** Use a focused suite for critical user journeys and risks that unit/widget tests cannot prove: app wiring, navigation, native plugin registration/behavior, platform permissions, backend integration, and process/lifecycle behavior. Keep setup isolated and diagnostics useful.

**Example:** Sign-in through a deep link, purchase confirmation, file selection/upload, or offline recovery may warrant device coverage because multiple real boundaries interact.

**Trade-off / misconception:** End-to-end tests are not a replacement for fast unit/widget tests. Broad UI scripts are slower and can fail ambiguously; minimize the suite while covering high-impact paths.

**Follow-up:** How would you make the suite resilient to backend test-data changes?

## TEST-015 — Test platform plugins and channels

**Tags:** `testing` `platform` `advanced`
**Expected depth:** 4 minutes
**Related:** [Platform channel tests](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md), [integration testing](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do you test a Flutter feature that depends on a native plugin?

**Concise answer:** Test feature behavior against an injected platform-facing abstraction or plugin fake at the unit/widget layer; test channel serialization/adapter behavior at the boundary; use selected device tests for registration, permissions, lifecycle, and actual OS integration.

**Example:** A unit test can verify the app handles `PermissionDenied`; an integration test can verify the Android/iOS plugin registers and the permission-denied path is surfaced correctly on a target device.

**Trade-off / misconception:** Mocking a Dart method channel does not prove the native implementation is registered or behaves correctly on every platform.

**Follow-up:** How would you validate behavior when a platform returns a value shape the Dart wrapper did not expect?

## TEST-016 — Repository and database test layers

**Tags:** `testing` `persistence` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Repository/data tests](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [persistence and synchronization](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** What does a repository test with an in-memory fake database prove, and what does it not prove?

**Concise answer:** It can prove feature coordination, mapping, cache policy, and expected state outcomes under the fake's behavior. It does not prove SQL constraints, actual transaction isolation, migrations, index plans, or production database package semantics; add adapter tests using the real storage technology for those claims.

**Example:** Test that a local edit and outbox command are requested together with a fake; separately verify the real DB transaction rolls back both when one write fails.

**Trade-off / misconception:** An in-memory implementation may have very different query, concurrency, and transaction semantics from the production database.

**Follow-up:** Which migration fixtures would you keep in the repository and why?

## TEST-017 — Contract and serialization tests

**Tags:** `testing` `api-contracts` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Contract tests](../../10-testing-and-quality-engineering.md), [serialization evolution](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** How do you test a client/server contract without making every test call a live backend?

**Concise answer:** Use representative versioned fixtures and adapter tests for request/response mapping, required/optional fields, unknown values, and failure classification. Where available, validate schemas or consumer/provider contracts in CI; reserve controlled integration tests for real deployment behavior.

**Example:** Fixtures cover an older payload missing an additive field, a new unknown enum, malformed required ID, and a successful response. A controlled server test can additionally assert path, method, headers, and serialized body.

**Trade-off / misconception:** A fixture can become stale if no process ties it to the server schema. A live production API test is not a safe substitute for deterministic contract checks.

**Follow-up:** How can backend and mobile teams coordinate a breaking schema change?

## TEST-018 — Test migration and backward compatibility

**Tags:** `testing` `migration` `senior`
**Expected depth:** 4 minutes
**Related:** [Persistence migration testing](../../deep-dives/networking/06-persistence-and-sync-lab.md), [contract evolution](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** How do you test local schema migrations for app versions already in the field?

**Concise answer:** Keep representative prior-version database fixtures or faithful schema/data setups, migrate them with production migration code, and assert schema plus domain data invariants. Include interrupted/restart behavior and supported upgrade paths, not only fresh installation.

**Example:** Open a fixture from schema version N, run migrations to N+2, then assert account-scoped rows, indexes, sync cursor, and outbox operations are preserved correctly.

**Trade-off / misconception:** Testing only “database opens” misses silent data loss or invalid backfills. A migration test should validate meaningful values and constraints.

**Follow-up:** How do you handle users who skip multiple releases if migrations were previously only tested sequentially?

## TEST-019 — Flaky test diagnosis

**Tags:** `testing` `reliability` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Flaky test prevention](../../10-testing-and-quality-engineering.md), [deterministic systems](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** A test passes locally but fails intermittently in CI. How do you investigate?

**Concise answer:** Preserve failure artifacts and identify uncontrolled time, ordering, shared state/data, network, random input, animation, resource leakage, environment differences, or async work after teardown. Reproduce with a deterministic harness, isolate the root cause, and improve diagnostics before changing assertions.

**Example:** Replace a guessed `Future.delayed` with a fake clock or wait for an observable condition; allocate unique test data and reset global state; capture logs/screenshots when failure occurs.

**Trade-off / misconception:** Increasing retries or sleeps can hide the cause and waste CI capacity. Quarantine only with an owner, impact assessment, and time-bounded repair plan.

**Follow-up:** What evidence would tell you a failure is an environment issue rather than a product race?

## TEST-020 — Test data isolation and test order

**Tags:** `testing` `test-isolation` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Flaky test prevention](../../10-testing-and-quality-engineering.md), [test determinism](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** Why should tests pass independently and in any order?

**Concise answer:** Shared mutable globals, databases, accounts, or filesystem state create hidden dependencies and make parallelism/order changes unsafe. Give each test an isolated container, namespace, test database/account, and cleanup path; avoid leaking app/session singletons between cases.

**Example:** Use a unique account and temporary database per integration test, then delete them in teardown even after failure.

**Trade-off / misconception:** Running the suite serially can conceal isolation bugs and reduce feedback speed. Prefer fixing ownership and cleanup over relying on a fixed order.

**Follow-up:** What state must be reset when using a global service locator or provider container?

## TEST-021 — Test coverage and mutation testing

**Tags:** `testing` `metrics` `advanced`
**Expected depth:** 4 minutes
**Related:** [Testing is risk management](../../10-testing-and-quality-engineering.md), [quality metrics](../../deep-dives/architecture/05-code-quality-review-and-ci.md)

**Question:** What does code coverage tell you, and what does it not tell you?

**Concise answer:** Coverage indicates which code ran under the test suite, not whether assertions would detect incorrect behavior. Inspect critical branches and invariants; mutation testing can assess whether tests fail when selected code behavior is deliberately altered, where tooling and cost are appropriate.

**Example:** A test may execute the discount calculation but assert only that output is non-null; coverage is high while a wrong discount rate still passes.

**Trade-off / misconception:** Do not optimize a team solely against a coverage percentage or mutation score. Use metrics to find risk and weak assertions, balanced against maintainability and delivery cost.

**Follow-up:** How would you prioritize improving tests in a large legacy area with low coverage?

## TEST-022 — Performance and benchmark tests

**Tags:** `testing` `performance` `senior`
**Expected depth:** 4 minutes
**Related:** [Performance testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [layout and performance](../../04-layout-rendering-and-performance.md)

**Question:** How do you test that a Flutter performance optimization actually helped?

**Concise answer:** Profile first to identify the bottleneck, define a representative workload and target devices/build mode, measure relevant signals (frame timing, startup, memory, CPU, allocations), and compare before/after under controlled conditions. Keep a performance regression test only if it is stable and actionable.

**Example:** Use a repeatable large-list scenario on representative devices to compare frame misses and memory after changing image caching or item construction.

**Trade-off / misconception:** Microbenchmarks in a unit-test runner may not predict device rendering or release-mode performance. Avoid brittle thresholds on noisy shared CI hardware without calibration.

**Follow-up:** What would you profile if scrolling is smooth initially but degrades after several minutes?

## TEST-023 — CI quality gates and fast feedback

**Tags:** `quality` `ci` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Quality gates and CI](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [testing foundations](../../10-testing-and-quality-engineering.md)

**Question:** What should run locally, on every pull request, and before release?

**Concise answer:** Put fast deterministic checks—format, analysis, focused unit/widget tests, generated-code freshness—early. Run required affected-package/platform builds and selected integration tests at PR gates. Reserve broader device matrices, security/dependency review, performance baselines, and signed-artifact verification for suitable scheduled/release gates. Make owners and artifacts explicit.

**Example:** A monorepo PR runs changed packages and direct dependents; a nightly job covers broader platform/device integration; a protected release job verifies signing and artifact provenance.

**Trade-off / misconception:** Running every expensive test on every keystroke slows feedback; running too little lets risk reach release. Select gates from defect cost and confidence needs.

**Follow-up:** How do you ensure selective CI does not miss a dependent app after a shared package change?

## TEST-024 — Analyzer and lint policy

**Tags:** `quality` `static-analysis` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Analyzer and lint strategy](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [quality engineering](../../10-testing-and-quality-engineering.md)

**Question:** How do you establish lints in a mature Flutter codebase?

**Concise answer:** Pin toolchain expectations, start from a supported recommended baseline, add rules that prevent observed defects or encode clear team conventions, and make severity/ownership intentional. Establish a baseline and prevent new debt while migrating incrementally; keep suppressions narrow and justified.

**Example:** Introduce a rule that catches unawaited futures, fail CI for new violations, and fix legacy areas feature by feature rather than combining a massive lint cleanup with unrelated behavior changes.

**Trade-off / misconception:** Enabling many rules without ownership creates ignored warnings and PR noise. Broad exclusions or blanket ignores remove signal instead of resolving the migration problem.

**Follow-up:** How do you decide whether an analyzer warning should block a release or only a pull request?

## TEST-025 — Review code for risk and correctness

**Tags:** `quality` `code-review` `senior`
**Expected depth:** 4 minutes
**Related:** [Code review checklist](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [senior engineering](../../16-senior-engineering-and-leadership.md)

**Question:** What do you focus on in a senior code review?

**Concise answer:** Review requirements and behavior first, then failure/race/lifecycle paths, data/security boundaries, accessibility/platform assumptions, dependency direction, tests, and operational impact. Let formatters settle style. Make comments actionable, distinguish blockers from suggestions, and preserve respectful ownership with the author.

**Example:** Ask whether a request can publish after logout and how that case is tested; explain the account-isolation risk and suggest a generation check or session-scoped cancellation.

**Trade-off / misconception:** A reviewer is not a gatekeeper for personal taste and cannot transfer implementation ownership. Large unrelated diffs reduce review quality and should be split where practical.

**Follow-up:** How do you respond when a review comment conflicts with delivery time or an existing team convention?

## TEST-026 — Safe refactoring and characterization tests

**Tags:** `testing` `refactoring` `senior`
**Expected depth:** 4 minutes
**Related:** [Safe refactoring strategy](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do you refactor a poorly tested legacy feature without changing behavior accidentally?

**Concise answer:** Identify externally observable behavior and risks, add characterization/regression tests around the current contract, make one structural change at a time, run focused then broader checks, and compare behavior/metrics. Use staged migrations or flags when risk justifies them; remove old paths only after callers are verified.

**Example:** Capture current parser behavior with representative fixtures before moving JSON handling behind an adapter, then add malformed-input tests and migrate call sites incrementally.

**Trade-off / misconception:** “It compiles” does not prove lifecycle, ordering, caching, or native behavior stayed the same. Tests should protect desired behavior, not preserve known bugs without a conscious decision.

**Follow-up:** How do you distinguish a regression test from a test that locks in an accidental implementation detail?

## TEST-027 — Test resource ownership and disposal

**Tags:** `testing` `lifecycle` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Testing scopes and disposal](../../deep-dives/architecture/02-dependency-injection-and-scopes.md), [async cleanup](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do you verify controllers, streams, and session resources are disposed at the right time?

**Concise answer:** Test lifecycle transitions with observable fakes/spies: route pop, app/session change, logout, or test teardown. Assert subscriptions stop, resources close once under their owner, and late completions cannot mutate a new scope.

**Example:** Create a session-scoped stream fake that records cancellation; switch accounts; assert the old subscription is canceled and a late event from the old session is ignored.

**Trade-off / misconception:** A test that only verifies a `dispose()` method was called may miss a retained listener or post-disposal state update. Assert externally relevant cleanup effects too.

**Follow-up:** Which layer should own disposal if a resource is shared by several routes?

## TEST-028 — Security and privacy tests

**Tags:** `testing` `security` `senior`
**Expected depth:** 4 minutes
**Related:** [Security and privacy](../../12-security-and-privacy.md), [quality review checklist](../../deep-dives/architecture/05-code-quality-review-and-ci.md)

**Question:** How can tests prevent secrets or personal data from leaking through network logging?

**Concise answer:** Test redaction at the logging boundary using representative authorization headers, query parameters, and sensitive body fields. Also review retention/access controls and ensure production logging defaults do not capture arbitrary payloads. Tests complement security review and platform/runtime controls.

**Example:** Pass a request containing a bearer token and email address through the telemetry formatter; assert the token and PII are absent while endpoint template, status category, duration, and correlation ID remain.

**Trade-off / misconception:** A unit test for redaction cannot prove every downstream telemetry vendor or crash-reporting SDK is configured safely. Verify actual pipeline configuration and access policies.

**Follow-up:** How would you test that a logout removes sensitive account-scoped cache data?

## TEST-029 — Handle flaky tests in CI

**Tags:** `quality` `ci` `reliability` `senior`
**Expected depth:** 4 minutes
**Related:** [Quality gates](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [flaky-test prevention](../../10-testing-and-quality-engineering.md)

**Question:** Would you quarantine or retry a flaky test to keep the pipeline moving?

**Concise answer:** First capture evidence and identify the root cause. A temporary quarantine or bounded retry can be a risk-managed mitigation if it has an owner, expiry/repair plan, and visibility; it must not silently become normal. Prioritize based on user risk and lost team feedback.

**Example:** Quarantine a device test failing due to a confirmed shared-runner issue while adding a tracking item and preserving a smaller deterministic regression test; keep the release-critical platform coverage elsewhere.

**Trade-off / misconception:** Infinite retries conceal instability and waste capacity. A flaky test still represents uncertain evidence even when a later attempt passes.

**Follow-up:** What information should be included in the flake report so the owning team can act?

## TEST-030 — Measure and improve the quality system

**Tags:** `quality` `metrics` `staff-adjacent`
**Expected depth:** 5 minutes
**Related:** [Quality metrics](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [observability and operations](../../14-observability-debugging-and-operations.md)

**Question:** How would you tell whether a team's testing and CI system is improving?

**Concise answer:** Measure a balanced set: feedback time, queue time, flaky/failure rates, escaped defects and severity, recovery time, change failure/rollback signals, and engineer friction. Segment by suite and platform, investigate causes, and avoid targets that encourage gaming or suppress useful tests.

**Example:** If PR time increases while escaped defects do not improve, split fast deterministic checks from slower matrix jobs and analyze whether duplicate work, flaky devices, or setup dominates. Track whether the change improves diagnosis without reducing critical coverage.

**Trade-off / misconception:** More tests, higher coverage, or faster CI alone is not necessarily better. Optimize for trustworthy risk reduction and sustainable delivery.

**Follow-up:** Which metric could create harmful incentives if used as an individual performance target?

## TEST-031 — Design a test strategy for a critical feature

**Tags:** `testing` `case-study` `senior`
**Expected depth:** 6 minutes
**Related:** [Testing strategy lab](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [quality and CI](../../deep-dives/architecture/05-code-quality-review-and-ci.md)

**Question:** You are delivering a purchase flow with offline cart edits, payment, and several target platforms. Propose a proportionate test strategy.

**Concise answer:** Clarify failure cost, supported platforms, backend/payment contracts, offline semantics, and release constraints. Unit-test pricing/validation/idempotency decisions; repository/adapter-test persistence and request contracts; widget-test states, retry, semantics, and duplicate-submit prevention; integration-test selected end-to-end/sandbox flows and plugin/platform behavior; add security, migration, and release checks proportionate to risk.

**Example:** Force a timeout after payment submission and verify the stable operation ID prevents duplicate charge; verify the local cart/outbox transaction; test accessible error/recovery UI; run a small device matrix for the payment callback/deep link.

**Trade-off / misconception:** One giant end-to-end suite is slow and hard to diagnose; pure unit tests cannot prove payment callback or native wiring. Define ownership, data isolation, gates, and failure artifacts.

**Follow-up:** Which test failures block a release, and which can be mitigated with a feature flag or rollout restriction?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record evidence such as a tested race, migration fixture, accessibility check, CI improvement, or mock-interview feedback.

| ID | Score | Evidence / next action |
|---|---:|---|
| TEST-001–008 |  |  |
| TEST-009–016 |  |  |
| TEST-017–024 |  |  |
| TEST-025–031 |  |  |
