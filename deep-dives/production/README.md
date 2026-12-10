# Mobile Production and Company-Level Deep Dives

This series turns the core production/release/operations/leadership chapters into scenario-based engineering material. The guidance is platform- and version-sensitive; use current Android/iOS policies, Flutter/Dart constraints, and organization requirements when implementing it.

## Recommended order

1. [Lifecycle, process death, and platform compatibility](01-lifecycle-process-death-and-compatibility.md) — app lifecycle, state recovery, restoration vs. persistence, multiple windows/responsive devices, platform-specific behavior, and a compatibility matrix.
2. [Mobile security and privacy case studies](02-security-and-privacy-case-studies.md) — auth/session expiry, secure storage boundaries, deep-link validation, redaction, threat modeling, privacy lifecycle, dependency review, and incident response.
3. [Build, release, and rollout lab](03-build-release-and-rollout-lab.md) — flavors, signing, CI secret boundaries, artifact provenance, staged rollout, feature flags, API compatibility, release health, and mitigations when binary rollback is limited.
4. [Observability and incident operations lab](04-observability-and-incident-operations.md) — event/metric schemas, privacy-safe dashboards, alert thresholds, crash grouping, performance baselines, and incident runbooks.
5. [Senior engineering practice lab](05-senior-engineering-practice-lab.md) — RFC/ADR examples, estimation under uncertainty, scope cuts, cross-team dependencies, mentoring, conflict, incident leadership, and truthful STAR worksheets.

## How to use this series

Start from a real product scenario, state constraints and failure modes, draw ownership/data flows, compare plausible designs, then define how you will test and operate the result. Platform behavior changes across OS releases; record tested versions and revisit the matrix instead of treating one device as universal evidence. For release and incident interview practice, see the [tagged release and operations question collection](../../practice/interviews/10-release-and-operations.md).
