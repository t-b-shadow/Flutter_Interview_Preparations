# Architecture and Quality Deep Dives

This series expands the architecture and testing foundations with decision frameworks, realistic evolution case studies, and team-scale practices. The goal is not to adopt the most elaborate diagram; it is to choose boundaries that reduce change risk and keep feedback reliable.

## Recommended order

1. [Architecture styles and feature evolution](01-architecture-styles-and-evolution.md) — MVC/MVVM, layered/clean architecture, feature-first organization, DDD, dependency direction, and an evolving Flutter feature case study.
2. [Dependency injection, scopes, and composition roots](02-dependency-injection-and-scopes.md) — constructor injection, provider/container/service locator comparison, lifetime ownership, and testing overrides.
3. [Flutter modularization and monorepos](03-modularization-and-monorepos.md) — package boundaries, dependency graphs, generated code, build/test ownership, API stability, and migration strategy.
4. [Testing strategy and deterministic systems lab](04-testing-strategy-and-deterministic-systems.md) — test-layer selection, fake/mock/stub use, async races, plugin contracts, accessibility, performance, and flaky test diagnosis.
5. [Code quality, review, and CI engineering](05-code-quality-review-and-ci.md) — analyzer/lint strategy, review checklists, safe refactoring, technical-debt records, CI gates, and feedback trade-offs.

## How to use this series

For each design, identify the problem it solves, follow one user action through the code, state who owns every resource/state transition, and explain how it is tested. Prefer the smallest structure that supports current product and team constraints; evolve it with evidence rather than predicting every future requirement. For interview practice, use the [tagged testing and quality question collection](../../practice/interviews/07-testing-and-quality.md).
