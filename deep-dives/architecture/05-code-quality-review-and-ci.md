# Deep Dive — Code Quality, Review, and CI Engineering

> **Goal:** Build a maintainable quality system that catches important defects early, gives fast actionable feedback, and helps teams change Flutter code safely without turning process into ceremony.
>
> **Stability note:** Analyzer rules, Flutter lints, SDK commands, CI runners, and dependency/security scanners evolve. Pin Flutter/Dart and tool versions, review rule changes deliberately, and verify exact commands in the project's SDK environment.

**Prerequisites:** [Testing strategy and deterministic systems](04-testing-strategy-and-deterministic-systems.md), [modularization and monorepos](03-modularization-and-monorepos.md), [build/release foundations](../../13-build-release-and-devops.md), and [senior engineering](../../16-senior-engineering-and-leadership.md).

## 1. Quality is a system, not a single tool

Code quality combines executable checks, design constraints, review, documentation, operational feedback, and team ownership. A formatter cannot identify a flawed data flow; a reviewer cannot reliably catch every nullability issue; tests cannot prove a release artifact is signed correctly.

A useful quality strategy answers:

- Which defects are expensive and how can we detect them early?
- Which checks are deterministic and fast enough to run on every change?
- Which platform/security/build checks need specialized runners or protected environments?
- Who owns failures and how does a contributor diagnose them?
- How do we avoid test/lint rules becoming stale or bypassed?

Quality gates should reduce expected cost of defects while maintaining a workable delivery loop. More checks are not automatically better if nobody owns or trusts them.

## 2. Analyzer and lint strategy

Dart's analyzer catches type/API errors and supports lints; Flutter lint packages provide a baseline. A project should pin SDK/dependency constraints and make analysis behavior reproducible across local development and CI.

An illustrative `analysis_options.yaml`:

```yaml
include: package:flutter_lints/flutter.yaml

analyzer:
  exclude:
    - lib/**/*.g.dart
    - lib/**/*.freezed.dart

linter:
  rules:
    avoid_print: true
    cancel_subscriptions: true
    close_sinks: true
    unawaited_futures: true
```

This is an example, not a universal recommended rule set. Some rules are already included by the chosen lint bundle; duplicate or conflicting configuration may be unnecessary. Confirm rule names/support against the pinned analyzer/lints. Exclude only generated files that are reproducible and checked; excluding broad source areas hides real defects.

### Good rule policy

- Start from the current Flutter/Dart recommended lint baseline for the pinned toolchain.
- Add rules that prevent observed defects or align with explicit team conventions.
- Make severities intentional; warnings that are ignored for years stop providing signal.
- Suppress narrowly with a reason where appropriate; avoid blanket ignores or disabling a rule repository-wide to unblock one file.
- Review lints and analyzer upgrades as code changes; run them locally and in CI.
- Prefer automatic formatting for style so reviews focus on behavior.
- Add custom linting only when a repeatable architectural constraint cannot be expressed more simply and a team owns the rule.

When adopting stricter rules in a legacy app, establish a baseline, prevent new violations, and migrate incrementally. A large “fix all lints” diff can hide behavior changes and make blame/review difficult.

## 3. Quality gates by feedback stage

| Stage | Typical checks | Why here |
|---|---|---|
| Local editor/pre-commit | Format, quick analysis, focused tests | Immediate feedback while the author has context |
| Pull request required | Format check, analyze, unit/widget tests, generated-code freshness, affected-package checks | Fast, repeatable protection before merge |
| Pull request/platform matrix | Required target builds, selected integration/plugin/accessibility checks | Catch platform-specific failures without running every slow job locally |
| Scheduled/release | Broader device matrix, dependency/security review, performance baselines, signed artifact verification | Higher cost checks tied to release risk and drift |
| Production feedback | Crash/performance/error signals, rollback/flag health | Detect behavior tests cannot fully simulate |

A project may combine stages differently. Make each gate's owner, required status, expected duration, failure artifacts, and retry policy clear. A red CI job without a useful log or owner is process debt.

## 4. Example CI pipeline

A portable sequence for a Flutter application might be:

```text
1. Checkout exact revision; install pinned Flutter/Dart and native toolchains.
2. Resolve dependencies from committed constraints/lockfile policy.
3. Verify formatting; analyze each affected package/app.
4. Regenerate or check generated artifacts; fail on stale output.
5. Run focused unit/widget/contract tests, then broader required tests.
6. Build supported target platforms/configurations.
7. Run selected integration/native tests on controlled runners/devices.
8. Scan dependencies/configuration according to organization policy.
9. Publish test/build artifacts and diagnostics.
10. Keep signing/release secrets only in protected, approved release jobs.
```

Illustrative local commands (run from the project root, using the project's pinned SDK):

```sh
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

Monorepos may run these per package or use an affected-dependency graph. Ensure shared configuration/schema changes trigger relevant consumers. A cache can improve speed but must not make the build succeed only on a warm runner; verify reproducibility from a clean checkout.

## 5. Review code for risk, not personal style

Review is a design and correctness check, not a substitute for automated formatting or a contest of preferences. Agree on style tooling and focus human attention on questions automation cannot settle.

### Practical review checklist

**Behavior and correctness**
- Is the requirement satisfied, including empty/error/cancel/retry and race cases?
- Are state transitions and source-of-truth rules clear?
- Are boundary values, nullability, ordering, and identity handled correctly?

**Lifecycle and concurrency**
- Who owns/disposes controllers, subscriptions, focus nodes, clients, and timers?
- Can async work complete after navigation/logout/disposal?
- Can duplicate requests or stale responses corrupt state?

**Architecture and maintainability**
- Are dependencies flowing in the intended direction?
- Does each abstraction have a purpose and clear owner?
- Is the change scoped to a feature or introducing unrelated churn?
- Is the code easy to trace from user intent to result?

**Security, privacy, accessibility, platform**
- Are tokens, personal data, URLs, and logs handled safely?
- Are permissions minimal and denial paths recoverable?
- Are labels, focus, text scaling, contrast, and localization considered?
- Are platform-specific assumptions and supported targets explicit?

**Verification and operations**
- Do tests prove important observable behavior at the right layer?
- Are generated artifacts, migrations, flags, or API changes coordinated?
- Can failures be observed, diagnosed, and mitigated after release?

Make comments actionable and kind: identify the risk, explain why it matters, and suggest a path. Distinguish blocking correctness/security issues from optional maintainability suggestions. The author owns the implementation; reviewers share responsibility for clarity, not blame.

## 6. Safe refactoring strategy

Refactoring changes structure without intentionally changing externally observable behavior. “It compiles” is not enough proof, especially around lifecycle, ordering, caching, and native behavior.

A safer sequence:

1. Define the behavior and invariant to preserve; add/identify a regression test.
2. Capture existing outputs/metrics if performance or operational behavior matters.
3. Make one structural change at a time (extract function, inject dependency, move module).
4. Run the smallest relevant tests/analyzer after each step, then broader required gates.
5. Review the diff for incidental formatting/generated/unrelated changes.
6. Compare behavior and measurements; retain a rollback path for risky migrations.
7. Delete old code only after callers/data paths are migrated and verified.

For risky changes, use incremental compatibility: adapter/shim, dual-read or shadow comparison where safe, feature flag, staged rollout, or reversible schema/API transition. Do not run two side-effecting implementations simultaneously without idempotency and a clear reconciliation plan.

## 7. Technical debt: record the risk and decision

Technical debt is not simply old code or a disliked style. It is a deliberate or accidental trade-off with future cost. Track a debt item when it can affect product risk, delivery predictability, reliability, security, or team throughput.

A useful debt record includes:

```text
Title / affected area:
Current constraint and evidence:
Risk if left as-is:
Options considered:
Smallest safe remediation:
Dependencies / migration steps:
Validation and rollback plan:
Owner and review date:
```

Prioritize using impact, likelihood, recurrence, and cost of delay—not an unexplained numeric “debt score.” Some debt should be paid as part of nearby feature work; other debt deserves a dedicated initiative. Revisit records when assumptions change and close items with evidence, not merely a refactor PR title.

## 8. Dependency and static security checks

Dependency health belongs in quality engineering:

- review direct and transitive dependencies, supported platforms, maintenance, licenses, and security advisories;
- use lockfile/constraint policy consistently for applications and packages;
- automate update PRs or scheduled audits with a human owner;
- prioritize exploitable/high-impact issues and test updates rather than blindly accepting all bumps;
- keep secrets and signing credentials out of untrusted PR jobs and logs;
- record exceptions with owner, expiry/review date, and mitigation.

A scanner finding needs triage: affected version, reachable code path, exploit conditions, available fix, and rollout risk. Do not suppress findings silently or treat a clean scan as proof of secure design.

## 9. Metrics that improve the system

Useful engineering signals may include:

- median/p95 CI duration and queue time;
- flake rate and rerun frequency by suite;
- escaped defects and time to detect/mitigate;
- change failure/rollback rate where definitions are agreed;
- analyzer/lint baseline trend;
- dependency update age and exception age;
- review turnaround and rework causes;
- percentage of release-critical flows covered by reliable checks.

Use metrics to find bottlenecks, not rank individuals. Define collection, time window, ownership, and action threshold. Coverage is a diagnostic input, not a score for engineer quality.

## 10. Common quality-process failures

- Adding rules without agreement or a migration strategy.
- Allowing generated-code exclusions to cover handwritten code.
- Running every slow check only after merge, or every expensive matrix for every local edit.
- Making CI non-deterministic through floating SDKs, live services, shared data, or hidden global tools.
- Retrying flaky jobs indefinitely rather than owning a fix.
- Duplicating formatting discussions that a formatter should settle.
- Blocking changes on subjective style preferences while overlooking races/security/accessibility.
- Creating debt tickets with no impact, owner, or revisit date.
- Treating static scanners/coverage as proof of quality or security.
- Refactoring broadly and changing behavior simultaneously without a safe rollout/test plan.

## 11. Interview questions with model answers

### Q1. How do you choose analyzer/lint rules for a team?

**Answer:** I begin with the pinned SDK's recommended baseline, add rules for conventions or defects we actually care about, and make severities actionable. For legacy violations I prevent new debt and migrate in focused batches. Formatting stays automatic; rule changes are versioned and reviewed.

### Q2. What should block a pull request?

**Answer:** Deterministic checks that protect correctness and maintainability: formatting, analysis, focused tests, generated-code freshness, and relevant builds. Slower platform/integration/security/performance checks are placed at PR, scheduled, or release stages based on risk. Every required check needs an owner and useful failure diagnostics.

### Q3. What do you look for in a senior code review?

**Answer:** Behavior and failure cases, async/resource lifecycle, data/security boundaries, architecture direction, accessibility/platform behavior, tests, migration/release risk, and observability. I avoid style-only debates handled by tools and make feedback specific and respectful.

### Q4. How do you refactor safely?

**Answer:** I define observable behavior/invariants, add tests or baselines, change structure in small steps, run focused then broader checks, inspect unrelated diff churn, and preserve rollback options. For schema/API migrations I use compatible stages rather than a big-bang switch.

### Q5. How do you prioritize technical debt?

**Answer:** I connect it to evidence—incident frequency, security/reliability risk, repeated delivery friction, or cost of upcoming changes. I record options, smallest safe fix, dependencies, owner, and revisit date. I avoid prioritizing debt only because it is aesthetically unpleasant.

### Q6. What do you do with a flaky CI test?

**Answer:** I collect logs/environment/order, isolate time/network/global state/lifecycle, reproduce deterministically, and fix the root cause. A retry/quarantine is temporary with an owner and expiry; I track flake rate so the team can see whether trust is improving.

## 12. Exercises

1. Propose an analyzer/lint baseline for a legacy Flutter app. Separate mandatory rules from gradual cleanup and generated-file exclusions.
2. Design a PR/release CI matrix for a package-based Android/iOS/web app. Identify fast gates, platform jobs, secrets boundaries, and clean-checkout verification.
3. Review a hypothetical PR adding a token-refresh interceptor. Apply the checklist to replay safety, concurrency, logs, and tests.
4. Write a technical-debt record for a flaky integration suite and define evidence/owner/revisit criteria.
5. Plan a safe refactor of a feature from global service locator to constructor injection while maintaining shipping behavior.
6. Choose three team-level quality metrics and state what action each should trigger; explain how to avoid using them to rank individuals.

## Readiness checklist

- [ ] I can explain why each analyzer/lint rule is enabled and how legacy violations are handled.
- [ ] I can design fast required gates plus broader risk-based CI checks.
- [ ] I review correctness, failure modes, lifecycle, security, accessibility, and rollout—not just formatting.
- [ ] I can refactor incrementally with behavior evidence and rollback options.
- [ ] I record technical debt with impact, options, owner, and revisit date.
- [ ] I can triage dependency/security findings rather than suppress or blindly accept them.
- [ ] I use quality metrics to improve systems, not score individuals.

## References

- [Dart analyzer](https://dart.dev/tools/analysis)
- [Dart linter rules](https://dart.dev/tools/linter-rules)
- [Flutter lints package](https://pub.dev/packages/flutter_lints)
- [Dart format](https://dart.dev/tools/dart-format)
- [Flutter testing](https://docs.flutter.dev/testing)
- [Flutter DevTools](https://docs.flutter.dev/tools/devtools)
- [OWASP Mobile Application Security](https://mas.owasp.org/)

## Related material

- [Architecture deep-dive series](README.md)
- [Testing strategy and deterministic systems](04-testing-strategy-and-deterministic-systems.md)
- [Modularization and monorepos](03-modularization-and-monorepos.md)
- [Build, release, and DevOps](../../13-build-release-and-devops.md)
- [Security and privacy](../../12-security-and-privacy.md)
