# Deep Dive — Flutter Architecture Styles and Feature Evolution

> **Goal:** Compare common architecture vocabulary accurately, map the ideas to Flutter code, and choose boundaries based on change, risk, and team ownership rather than pattern popularity.
>
> **Key distinction:** MVC, MVVM, layered/clean architecture, feature-first organization, and domain-driven design are not all competing alternatives on one axis. Some describe presentation responsibilities, some describe dependency direction/layers, some describe directory/module organization, and DDD describes how to model complex domains and boundaries. A system can combine them.

**Prerequisites:** [Architecture and modularization](../../09-architecture-and-modularization.md), [state management and data flow](../../05-state-management-and-data-flow.md), and [testing and quality engineering](../../10-testing-and-quality-engineering.md).

## 1. Architecture is about change and ownership

An architecture is useful when it helps answer:

- Where does a behavior belong, and who owns it?
- Which changes should remain local to a feature?
- Which dependencies may point where?
- How does data enter, transform, persist, and reach UI?
- Which failures are represented and recovered from?
- What can be tested quickly without a device/network/database?
- Who owns a public module boundary and its compatibility?

A folder tree is not architecture by itself. An app can have `data/domain/presentation` folders while every layer imports every other layer, or use few folders with excellent explicit boundaries. Architecture should make important paths easier to trace and likely changes safer.

## 2. Separate the axes before comparing patterns

| Term | Main concern | Example Flutter mapping |
|---|---|---|
| MVC | Separation of model/data, view, and controller responsibilities | Widget as view, a controller coordinating actions/state, model/repository for data; exact mapping varies |
| MVVM | View binds/renders state exposed by a view model; user intent flows to that model | Widget + ChangeNotifier/Notifier/Cubit view model/controller + repository |
| Layered architecture | Group responsibilities by technical/policy layer | Presentation, application/domain, data/integration |
| Clean architecture | Dependency rule: source dependencies point toward stable policy, external details are adapters | Domain/application contracts do not depend on Flutter UI, database or HTTP packages |
| Feature-first | Organize primarily by product capability/change ownership | `features/catalog/...`, `features/account/...` |
| Domain-driven design (DDD) | Model complex business rules and explicit domain boundaries/contexts | Value objects, entities/aggregates, domain services/events where they carry real rules |

These ideas compose. For example: a feature-first app can use MVVM in presentation and clean dependency direction in its data boundary, while applying DDD only to a genuinely complex bounded context. Do not say “we use Clean Architecture” as though it uniquely specifies state management, folders, dependency injection, or module count.

## 3. MVC and MVVM in Flutter

### MVC

MVC is a family of related patterns with many variants. In Flutter, widgets naturally combine declarative view description with some event handling. A controller can own presentation logic and call application/data dependencies; model can mean domain data, state, or data access depending on the team. Because “model” is overloaded, state the concrete responsibilities rather than arguing from the label.

**Useful when:** the team already understands its MVC variant, controllers have clear scope, and the feature remains easy to test.

**Failure modes:** fat controllers, view widgets performing persistence/networking, or a vague model layer that means everything.

### MVVM

A ViewModel exposes view-facing state and operations; the view renders that state and sends user intents. In Flutter, `ChangeNotifier`, `ValueNotifier`, Riverpod notifiers, Cubit/BLoC, or other state holders can implement a similar role. The package does not define MVVM by itself; the responsibility boundary does.

```text
Widget/View --user intent--> ViewModel/Controller --> Repository contract
     ^                               |
     +--------- observable state ----+
```

**Useful when:** screens have asynchronous states, derived presentation state, and UI logic worth separating from rendering.

**Failure modes:** a view model becomes a second widget tree, exposes UI framework details to domain code, duplicates server cache policy, or becomes a pass-through wrapper with no ownership.

For an interview, explain the public state shape (loading/data/empty/error), action methods, lifecycle, cancellation, and tests; do not stop at saying “MVVM is testable.”

## 4. Layered and clean architecture

A common dependency direction is:

```mermaid
flowchart TD
    UI[Presentation widgets] --> App[Feature application logic]
    App --> Port[Repository or service contract]
    Adapter[Data and platform adapters] --> Port
    Adapter --> External[HTTP database plugins]
```

The dependency inversion principle means high-level policy should not be forced to import low-level implementation details. The repository contract can be owned by the feature/application boundary while an HTTP/database adapter implements it. Runtime calls still flow from feature logic to the adapter through an injected contract; source-code dependency points inward.

Layers help when they isolate real policy or change. They are costly when every method has a one-line use case, every class has an interface despite no useful seam, or identical models are copied through several layers without meaningful mapping.

### What belongs where?

- **Presentation:** widget composition, focus/interaction, display state, formatting decisions that are genuinely presentation-specific.
- **Application/feature logic:** orchestration of a user intent, feature-level state transitions, coordinating repository calls and effects.
- **Domain:** business invariants and language that must not depend on Flutter or persistence implementation.
- **Data/integration:** HTTP/DB/channel details, DTO parsing, cache policy, local/remote coordination, adaptation to contracts.
- **Composition root:** creation and lifetime wiring of concrete dependencies.

Not every app needs a distinct domain package or a use-case class for every repository call. A layer is justified by a boundary with useful ownership, independent rule, change isolation, or testing value.

## 5. Feature-first organization and modularity

Feature-first grouping puts code that changes together near each other. A small monolith can organize by feature without making every feature a package:

```text
lib/
  app/
    app.dart
    router.dart
    composition.dart
  features/
    catalog/
      presentation/
      application/
      domain/
      data/
    checkout/
      presentation/
      application/
      domain/
      data/
  shared/
    design_system/
    observability/
```

This combines two axes: feature ownership first, then responsibility within each feature. Keep `shared/` small and owned; an unbounded `common`, `core`, or `utils` folder often becomes a dependency dumping ground.

Feature folders do not automatically enforce boundaries. If a feature imports another feature's private files, teams still have a monolith with informal rules. Package/module extraction is a separate decision with build, API, versioning, and dependency costs; see the later modularization lab.

## 6. Domain-driven design: use only where complexity warrants it

DDD is not synonymous with “put every class in a `domain` directory.” Its value is shared domain language, explicit bounded contexts, and models that enforce meaningful business invariants.

- **Entity:** identity persists across state changes.
- **Value object:** defined by values and usually immutable (e.g. `Money`, `EmailAddress`).
- **Aggregate:** consistency boundary for changes that must uphold invariants together.
- **Repository (domain concept):** access to aggregate/domain objects; in Flutter app code this term is also used more broadly for data coordination, so clarify ownership.
- **Domain service/event:** behavior/event that does not naturally belong to one entity or communicates a domain fact.
- **Bounded context:** a boundary where a model and language are consistent; a “customer” model in billing may differ from one in support.

DDD is useful in domains with meaningful rules, multiple workflows, complex state transitions, or independently evolving business contexts. It is often overkill for static content screens or simple CRUD with little domain behavior. Do not create aggregates that mirror each database table or domain events for ordinary UI callbacks.

## 7. Case study: catalog screen, then growing product

### Stage 0 — One-screen prototype

For a throwaway prototype with one catalog screen, no offline support, and one developer, a direct but testable implementation may be appropriate:

```text
CatalogPage -> CatalogApi -> HTTP client
```

The page can own loading/error state if that keeps the flow small. Test the API mapping and widget states. Avoid manufacturing six layers before requirements justify them.

### Stage 1 — Add cache, refresh, and multiple screens

Now catalog data appears in search, details, and checkout; cache/freshness and error behavior must be consistent. Add a feature-owned repository and presentation controller:

```text
CatalogPage / SearchPage / ProductDetailsPage
                    |
            CatalogController(s)
                    |
          CatalogRepository (contract)
                    ^
       DefaultCatalogRepository
          /                    \
   CatalogApi             CatalogLocalStore
```

The controller owns view state; repository coordinates cache/network policy; DTO mapping stays at the data boundary. Add tests for stale-while-refresh, failure with cached data, and invalidation after mutations. Do not let each screen create its own unrelated cache policy.

### Stage 2 — Offline browsing and saved changes

Offline saved items and user-created lists now need durable local state and sync. Introduce a local-first data model/outbox only for the data that needs it. Define account scope, idempotency, migrations, conflicts, and cleanup. Keep ephemeral search text in the screen; do not persist every state value just because a database now exists.

### Stage 3 — Multiple teams and release ownership

Several teams change catalog, checkout, and account independently. First establish feature ownership, import rules, stable contracts, and CI checks. Extract a package only if independent ownership/build/test boundaries justify the cost. Define who owns shared design system, generated APIs, and cross-feature contracts. Avoid creating a package per technical layer if all changes still require coordinated releases.

### What changed, and why?

| New requirement/evidence | Boundary introduced or strengthened | Avoided overreaction |
|---|---|---|
| Multiple screens need same data/freshness | Feature repository/cache policy | One global data framework for every feature |
| Offline user-authored changes | Local transaction + outbox and explicit sync state | Persisting all transient presentation state |
| Domain rules grow (pricing/eligibility) | Named domain value/invariant/use case where behavior exists | Empty domain classes for simple DTOs |
| Teams/releases need independent ownership | Enforced feature API/package boundary if beneficial | Splitting before ownership/build benefits are clear |

## 8. Decision framework: choose the least costly sufficient design

Ask these questions in order:

1. **What changes together?** Group that code by feature/capability.
2. **Which rules are product/domain policy?** Keep them independent of widget, HTTP, and database frameworks when they are important enough to protect.
3. **What state/lifecycle is owned?** UI-local, feature, server/cache, durable offline, session, or platform resource?
4. **What boundary needs a test seam?** Inject clocks, repositories, IDs, and platform/network adapters where behavior requires deterministic control.
5. **What dependency direction prevents expensive coupling?** Add an interface only when the consumer should own a contract or the seam has a real replacement/test/policy purpose.
6. **Do teams need an enforced module boundary?** First make imports and ownership clear; extract packages with evidence and migration plan.
7. **Can a new engineer trace one request/action end to end?** If not, remove layers or improve naming/observability.

Record significant decisions in a short ADR/RFC when alternatives have meaningful long-term costs. Include context, options, decision, consequences, owner, and conditions that would trigger revisiting it.

## 9. Anti-patterns and senior-level trade-offs

- **Architecture by folder template:** matching names without enforcing responsibility or direction.
- **Pattern absolutism:** “all apps need clean architecture” or “repositories are always pointless.”
- **Pass-through ceremony:** use cases/controllers/interfaces that add no policy, lifecycle, ownership, or test value.
- **Anemic domain plus giant service:** domain types contain no invariants while one god-service owns every workflow.
- **Global service locator:** dependencies and account/session scope become invisible; initialization order leaks into features.
- **Feature dependency cycles:** features import one another's internals and cannot evolve independently.
- **Premature package extraction:** build/release coordination increases without meaningful ownership gains.
- **Shared module dumping ground:** every feature depends on broad utilities, creating hidden coupling.
- **Duplicated source of truth:** server cache, local DB, and controller state all mutate independently without reconciliation rules.

A senior answer should state the constraint, the boundary chosen, what it costs, how behavior is tested, and what evidence would make the design change.

## 10. Interview questions with model answers

### Q1. Are MVC, MVVM, Clean Architecture, and feature-first alternatives?

**Answer:** They describe different concerns. MVC/MVVM organize presentation responsibilities, layered/clean architecture describe responsibilities and dependency direction, and feature-first is code organization. DDD models complex domain language/boundaries. I can combine them—for example, feature-first modules with MVVM-style presentation and inward dependency direction.

### Q2. What architecture would you choose for a new Flutter app?

**Answer:** I first clarify product/domain complexity, team ownership, offline/platform needs, release cadence, and risk. I start with clear feature grouping and testable boundaries, then add domain or package layers where a real rule, policy, or team boundary exists. I explain what I intentionally keep simple and how the design can evolve.

### Q3. When is a repository abstraction worth it?

**Answer:** When it owns a meaningful data policy—combining local/remote sources, cache freshness, DTO mapping—or gives a feature a stable contract and useful test seam. If it merely forwards every call with no ownership or change isolation, I may keep the code simpler.

### Q4. How would you introduce Clean Architecture into an existing app?

**Answer:** I would not rewrite the entire app first. I would choose a feature with meaningful change/risk, identify its external dependencies and domain rules, introduce the smallest inward-facing seam, add behavior tests, and migrate incrementally. I would measure whether changes became easier and avoid copying every model/layer without a need.

### Q5. What does DDD add to a Flutter product?

**Answer:** It helps when business language, invariants, workflows, or bounded contexts are complex enough that generic CRUD models cause mistakes. I use value objects/entities/aggregates to express real rules, not to make every DTO look sophisticated. For simple CRUD, a lighter feature model is usually clearer.

### Q6. When do you split a feature into a package?

**Answer:** When a stable owner and enforced boundary enable independent development, reuse, test/build ownership, or reduce accidental dependency. I account for API/version maintenance, generated code, CI/build cost, and migration. A feature directory may be sufficient if independent package delivery is not valuable.

### Q7. How do you know an architecture is over-engineered?

**Answer:** If an engineer cannot trace a user action, if every abstraction is pass-through, or if hypothetical flexibility costs more than likely change isolation, the design may be overbuilt. I review the concrete problems each boundary solves and simplify layers that have no current value.

## 11. Exercises

1. Pick a small existing feature. Draw user intent → state holder → data boundary → external source → rendered state. Mark dependency direction and resource owners.
2. Implement a tiny one-screen feature directly, then add a repository only after introducing a second consumer or cache policy. Compare complexity and tests.
3. Classify a design proposal's claims as presentation pattern, dependency/layer pattern, directory organization, or domain-modeling method.
4. Model a domain value with an invariant (e.g. money or booking interval) and contrast it with a simple API DTO. Explain why one deserves a domain type.
5. Propose a package boundary for two teams. Write allowed imports, public API, ownership, and what happens to generated code/tests.
6. Write a one-page ADR for a choice between simple feature-first architecture and layered/clean architecture for an offline-capable feature.

## Readiness checklist

- [ ] I can separate presentation patterns, layer/dependency rules, directory organization, and domain modeling.
- [ ] I can trace dependency direction and distinguish runtime call flow from source imports.
- [ ] I can map MVC/MVVM concepts to Flutter without claiming a specific state package defines the architecture.
- [ ] I use domain modeling only for meaningful invariants and business complexity.
- [ ] I can explain a feature's evolution from prototype to offline-capable/team-owned capability.
- [ ] I can identify pass-through ceremony, cycles, hidden global dependencies, and premature package splits.
- [ ] I justify an architecture with constraints, trade-offs, tests, and conditions for revisiting it.

## References

- [Flutter app architecture guide](https://docs.flutter.dev/app-architecture)
- [Flutter app architecture case study](https://docs.flutter.dev/app-architecture/case-study)
- [Flutter data layer](https://docs.flutter.dev/app-architecture/case-study/data-layer)
- [Flutter UI layer](https://docs.flutter.dev/app-architecture/case-study/ui-layer)
- [Flutter architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations)
- [Domain-Driven Design reference](https://www.domainlanguage.com/ddd/reference/)

## Related material

- [Architecture and modularization foundations](../../09-architecture-and-modularization.md)
- [Architecture deep-dive series](README.md)
- [State-management comparison lab](../state-management/06-state-management-comparison-lab.md)
- [Persistence and synchronization lab](../networking/06-persistence-and-sync-lab.md)
- [Testing and quality engineering](../../10-testing-and-quality-engineering.md)
