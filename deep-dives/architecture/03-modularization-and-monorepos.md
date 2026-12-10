# Deep Dive — Flutter Modularization and Monorepos

> **Goal:** Establish package/module boundaries that encode ownership and dependency direction, then build/test/version those modules efficiently without making ordinary feature work painful.
>
> **Stability note:** Dart workspace support, package-manager behavior, monorepo tooling, build caching, and generator APIs evolve. Check the Dart SDK constraint and pinned tool versions; examples here focus on durable boundary concepts rather than one mandatory monorepo tool.

**Prerequisites:** [Architecture styles and feature evolution](01-architecture-styles-and-evolution.md), [DI and composition roots](02-dependency-injection-and-scopes.md), and [architecture foundations](../../09-architecture-and-modularization.md).

## 1. A folder is not a module boundary

A directory creates organization. A Dart package creates a stronger boundary through its own `pubspec.yaml`, dependency declaration, public library surface, analysis/tests, and potential independent versioning. Even a package boundary only helps if consumers use the public API and dependencies remain controlled.

Before extracting code, state the benefit:

- enforce feature ownership or prevent accidental imports;
- let teams work/test/release with less coordination;
- reuse a stable capability across applications;
- isolate platform-specific or generated-code tooling;
- reduce build/test scope with measurable feedback improvements.

If the only reason is “the folder is large,” first improve feature-first organization and ownership. Packages add dependency solving, build configuration, API compatibility, versioning, CI orchestration, and navigation overhead.

## 2. Choose boundaries by cohesion and ownership

Prefer modules that contain behavior and data that change together. Avoid splitting every technical layer into global packages:

```text
Fragile-by-default technical split:
  all_widgets/  all_repositories/  all_models/  all_api_clients/

Possible feature-oriented modules:
  app_shell
  catalog_feature
  checkout_feature
  account_feature
  design_system
  platform_adapters
```

The second structure is not universally correct either. A small app may keep all of it in one package with feature directories. Extract a module when there is a consumer/owner and a stable contract.

### A module boundary should answer

- Who owns the module and reviews its public API?
- Which use cases does it expose, and which implementation details remain private?
- What dependencies may it import?
- Does it own state/resources, or receive them from app composition?
- Which tests and generated outputs belong to it?
- How are changes versioned, released, and rolled back?

A package with no clear owner and a broad export barrel may become a new shared dumping ground instead of reducing coupling.

## 3. Dependency graph: keep it acyclic and intentional

```mermaid
flowchart TD
    App[Application composition] --> Catalog[Catalog feature]
    App --> Checkout[Checkout feature]
    Catalog --> Design[Design system]
    Checkout --> Design
    Catalog --> Contracts[Stable shared contracts]
    Checkout --> Contracts
    Catalog --> Platform[Platform adapters]
    Checkout --> Platform
```

This is an illustrative graph. An application or feature composition layer can connect implementations to contracts. Avoid direct feature-to-feature private imports and cycles:

```text
Catalog -> Checkout -> Catalog   (cycle: no clear owner/direction)
```

When two features need to coordinate, options include:

- move shared stable concepts to a deliberately owned contract/module;
- orchestrate the workflow in a higher-level app/application layer;
- communicate through an explicit event or navigation contract if that matches the product;
- merge modules if the supposed features always change and release together.

Do not create a generic `common` package just to break a cycle. That often moves the dependency problem rather than solving ownership.

## 4. Public API design in Dart packages

Dart libraries expose declarations through `lib/` imports. A common convention is to keep implementation under `lib/src/` and expose selected public APIs through a package entry point:

```text
packages/catalog_feature/
  lib/
    catalog_feature.dart      # supported public API
    src/
      catalog_page.dart       # implementation detail unless exported
      catalog_repository.dart
      internal/
  test/
  pubspec.yaml
```

```dart
// lib/catalog_feature.dart
export 'src/catalog_route.dart' show CatalogRoute;
export 'src/catalog_configuration.dart' show CatalogConfiguration;
```

`lib/src` is a convention, not a security boundary; consumers can still create fragile imports. Use analyzer/lint rules, dependency checks, code review, or API tests to discourage imports into another package's `src`. Export the smallest surface consumers need. Public API changes deserve semantic review because every dependent package may be affected.

Do not expose internal DTOs, database entities, generated implementation classes, or state-management package types unless they are intentionally part of the contract. Consider whether a package should expose a route/widget, a domain-facing contract, a configuration object, or a composition function.

## 5. Monorepo versus multiple repositories

| Approach | Strengths | Costs / when it fits |
|---|---|---|
| Single package with feature directories | Simplest tooling and refactors; strong whole-app IDE support | Boundaries are mostly conventions; parallel team ownership can become difficult |
| Monorepo with local packages | Atomic cross-package changes, shared CI/tooling, consistent dependency versions | Workspace orchestration, selective CI/cache, coordinated commits/releases, repository scale |
| Multiple repositories | Strong ownership and release independence; clear published version contracts | Cross-repo changes are slower; dependency update/release coordination and duplicated tooling |

Choose based on team/release topology, change coupling, access control, package consumers, and CI/tooling capacity. A monorepo is not a substitute for API design; multiple repositories do not guarantee independence if every release requires synchronized changes.

Dart's workspace capabilities and third-party orchestration tools can help manage local packages. Select the tool based on Dart/Flutter SDK support, dependency resolution, scripts, versioning, CI integration, and team familiarity. Pin versions and document how to bootstrap, analyze, test, and run code generation from a clean checkout.

## 6. Local dependencies and version policy

A package can depend on another local package through a path dependency (example):

```yaml
dependencies:
  design_system:
    path: ../design_system
```

Monorepo layouts may use Dart workspaces or tools that manage path links; the exact workspace syntax and supported SDK range are version-sensitive. Avoid hand-maintaining incompatible package versions or relying on developer-specific global state.

Choose a release policy:

- **Lockstep:** all internal packages use one coordinated version/release. Simpler when changes are tightly coupled; less independent.
- **Independent versions:** each stable package releases separately. Better for external reuse/independent ownership; more API/versioning/automation work.
- **Internal path/workspace only:** no public package release yet. Still needs compatibility discipline if separate teams consume it.

For any policy, maintain a dependency graph, review breaking API changes, keep lockfiles/tool versions intentional, and document compatibility between app, Flutter/Dart SDK, plugins, and generated artifacts.

## 7. Build, test, and generated-code ownership

Assign ownership explicitly:

- Each package has a clear analyzer/test command and supported SDK/platform constraints.
- Shared lint/analysis config is centralized only where consistency benefits outweigh coupling; packages can add stricter local rules.
- Generated code has one source of truth, pinned generator, documented command, and CI stale-output validation.
- Native/plugin packages declare platform implementation support and run targeted native validation.
- Test data, fixtures, and contract tests live near the API/schema they protect or are explicitly shared.

A CI strategy can have two layers:

1. **Fast required checks:** formatting/analyze/unit tests for changed packages plus direct dependents (or a safe broader set if dependency selection is unreliable).
2. **Broader confidence checks:** full app builds, integration tests, cross-platform/native jobs, code generation, dependency/security checks on PRs/nightly/release gates as risk dictates.

Selective CI is only safe when the dependency graph is complete. If a shared package changes, downstream dependents must be included. Cache keys should include SDK/toolchain, lockfile, generator configuration, and relevant sources; a cache is a performance optimization, never the source of correctness.

Generated outputs can be package-local or owned by a schema package. Avoid two packages generating the same API independently with different versions/settings. Document which team accepts generator upgrades and downstream breakage.

## 8. API stability and versioning

A package's public API is a contract. Before changing it, identify consumers and distinguish:

- additive compatible exports or optional parameters;
- behavior changes that compile but alter semantics;
- source-breaking rename/removal/type changes;
- platform/build compatibility changes;
- generated API/schema evolution.

Use deprecation windows when packages are independently consumed. In a monorepo, a single atomic change can update producer and consumers together, but does not erase the need to test behavior or support already shipped app binaries/backend compatibility.

Avoid exposing broad classes that force all consumers to know internal state models. A narrow facade or feature route can provide a more stable boundary. Add API tests or analyzer checks for important exports; documentation and ownership matter too.

## 9. Incremental migration from a monolith

A safe extraction is a refactor, not just moving files:

1. Identify a cohesive feature with a real owner/consumer boundary.
2. Draw current imports and find cycles, private cross-feature access, and shared mutable state.
3. Define the intended public API and dependency direction before moving implementation.
4. Move code without changing behavior; preserve tests and run them at the new package boundary.
5. Replace internal imports with public exports or injected contracts.
6. Add package-level analysis, tests, and CI ownership; verify generated files and platform builds.
7. Update consumers incrementally and remove old paths only after no callers remain.
8. Measure build/test/refactor/team benefits; stop extracting if coordination cost increases.

Avoid a large rewrite where new package boundaries and business behavior change simultaneously. Small steps make regressions local and support rollback.

## 10. Common modularization failures

- One package per class or technical layer, creating needless version/dependency overhead.
- A `core`/`common` package that every feature imports and no team owns.
- Cycles hidden by service locators or broad event buses.
- Exporting every file, turning internals into permanent API.
- Apps importing another feature's `lib/src` files.
- Package extraction without tests, CI ownership, or independent change rationale.
- Selective CI that misses transitive dependents after a shared package change.
- Generated code produced by different tool versions across developer machines.
- Monorepo build caching that hides missing dependencies or stale outputs.
- Treating independent repositories as independent when contracts/release windows are still synchronized.

## 11. Interview questions with model answers

### Q1. When should a Flutter feature become a separate Dart package?

**Answer:** When a package enforces a meaningful ownership/API boundary, enables independent development/testing/reuse, or improves build feedback enough to justify dependency and versioning costs. I first make a cohesive feature boundary in one package, then extract based on evidence rather than file count.

### Q2. How do you prevent feature packages from depending on each other cyclically?

**Answer:** I define an allowed dependency DAG and keep cross-feature orchestration in a higher-level owner or a deliberately stable contract. If two features always change together, I reconsider whether they are actually separate. I do not hide cycles behind a global locator or generic shared package.

### Q3. What is the difference between feature-first folders and package modularization?

**Answer:** Feature-first folders group code by capability and improve discoverability. Packages add dependency solving, public API boundaries, independent analysis/tests and potentially versioning, but require more tooling/ownership. A feature folder does not enforce imports; a package can help enforce them when designed well.

### Q4. How do you keep monorepo CI fast without missing regressions?

**Answer:** Maintain an accurate dependency graph, run fast checks on changed packages and their dependents, and keep broader app/platform integration jobs at appropriate PR/release/nightly gates. Caches accelerate but never replace clean reproducible checks. I measure feedback time and false negatives.

### Q5. How do you handle generated code in a monorepo?

**Answer:** Each schema/source has an explicit owner, pinned generator/runtime, documented command, and CI stale-output check. Generated APIs have a single source of truth; downstream packages consume the generated contract rather than regenerating incompatible copies.

### Q6. Monorepo or multiple repositories?

**Answer:** I look at change coupling, team/release ownership, access control, external consumers, CI scale, and atomic cross-package changes. A monorepo simplifies coordinated edits but needs dependency-aware CI/tooling; multiple repos improve release separation but add cross-repo coordination.

### Q7. How would you extract a package from a mature app safely?

**Answer:** I choose a cohesive capability, map imports and consumers, define a narrow API, move behavior without redesigning it simultaneously, keep tests, add CI/build ownership, then migrate consumers incrementally. I measure the outcome and stop if the boundary adds more coordination than it removes.

## 12. Exercises

1. Draw the package dependency graph for an app with account, checkout, catalog, design system, and platform adapters. Remove cycles and justify each edge.
2. Identify a candidate package in a monolith. Define owner, public exports, private implementation, tests, generation, and release policy.
3. Design a CI change-selection algorithm that runs tests for changed packages and all reverse dependencies. Explain how deletions/renames and shared config changes are handled.
4. Compare lockstep and independent package versions for an app with three teams and an internal plugin.
5. Create an API compatibility checklist for a public feature package and propose a deprecation policy.
6. Plan a two-step extraction of a feature that currently imports another feature's `lib/src` implementation.

## Readiness checklist

- [ ] I can explain when a directory is enough and when a package boundary adds value.
- [ ] I design cohesive modules around ownership and stable contracts.
- [ ] I can draw and enforce an acyclic dependency graph.
- [ ] I understand Dart public libraries, `lib/src` conventions, and API stability trade-offs.
- [ ] I can compare single-package, monorepo, and multi-repository strategies.
- [ ] I can assign build/test/codegen ownership and design safe dependency-aware CI.
- [ ] I can migrate a monolith incrementally and measure whether modularization helped.

## References

- [Dart package layout conventions](https://dart.dev/tools/pub/package-layout)
- [Dart workspaces](https://dart.dev/tools/pub/workspaces)
- [Flutter package and plugin development](https://docs.flutter.dev/packages-and-plugins/developing-packages)
- [Melos package](https://pub.dev/packages/melos)
- [Semantic Versioning](https://semver.org/)

## Related material

- [Architecture deep-dive series](README.md)
- [Architecture styles and feature evolution](01-architecture-styles-and-evolution.md)
- [Dependency injection and scopes](02-dependency-injection-and-scopes.md)
- [Architecture and modularization foundations](../../09-architecture-and-modularization.md)
- [Build, release, and DevOps](../../13-build-release-and-devops.md)
- [Testing and quality engineering](../../10-testing-and-quality-engineering.md)
