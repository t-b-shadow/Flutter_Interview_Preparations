# 09 — Architecture and Modularization

> **Goal:** Structure a Flutter application so feature behavior is understandable, testable, and changeable without adding layers that do not solve a real problem.

## 1. Architecture is a set of boundaries and decisions

Architecture is not a directory tree or a named pattern. It describes responsibilities, dependencies, ownership, and how parts of a system can change. A good design makes likely changes local, keeps important policies explicit, and lets the team test behavior at an appropriate boundary.

Start with product constraints: team size, feature count, release cadence, platform differences, domain complexity, testing needs, and likely change. A small, stable utility app does not need the same modularity as a multi-team consumer product.

## 2. Dependency direction

A common arrangement separates presentation, domain policy, and data/integration concerns:

```mermaid
flowchart LR
    UI[Presentation] --> Feature[Feature or application logic]
    Feature --> Contract[Repository contract]
    Data[Data implementation] --> Contract
    Data --> External[HTTP, database, platform]
```

The important property is that high-level policy should not be tightly coupled to low-level storage or transport details. A feature can depend on a repository contract; a data implementation adapts HTTP/database APIs to that contract. This is an application of dependency inversion, not a requirement to create a separate package for every box.

## 3. Layer responsibilities

### Presentation

Widgets render state and convert user interaction into intent. A controller/view model/BLoC coordinates presentation state and calls feature operations. Presentation should not parse raw HTTP JSON or own database transactions.

### Domain/application logic

Contains meaningful product rules and use cases. A use case is justified when it names or composes domain behavior, coordinates dependencies, or is reused. A pass-through class that merely calls one repository method can add ceremony without value.

### Data/integration

Repositories coordinate data sources and implement app-facing contracts. Data sources handle specific systems such as an API client or local database. DTO mapping, cache policy, retries, and storage details usually belong near this boundary.

### Platform/external systems

Flutter plugins, platform channels, networking packages, and persistence engines are external dependencies. Hide them behind a boundary when doing so protects meaningful policy or creates a useful test seam; do not wrap every third-party method automatically.

## 4. Feature-first organization

A feature-first structure groups code by the capability that changes together:

```text
lib/
  app/
    app.dart
    router.dart
  core/
    result.dart
    logging.dart
  features/
    catalog/
      presentation/
      application/
      domain/
      data/
    account/
      presentation/
      application/
      domain/
      data/
```

This is a possible organization, not a mandated tree. A small codebase may keep fewer layers; a larger one may split packages by feature or platform. Avoid vague `common/` or `utils/` folders that become unowned dumping grounds. Shared code should have clear ownership and stable semantics.

## 5. Cohesive example: catalog feature

The dependency flow for displaying catalog items could be:

```text
CatalogPage -> CatalogController -> CatalogRepository (contract)
                                      ^
                                      |
                        DefaultCatalogRepository
                         /                 \
                   CatalogApi         CatalogStore
```

A minimal contract might be:

```dart
abstract interface class CatalogRepository {
  Future<List<CatalogItem>> loadCatalog();
}

class CatalogItem {
  const CatalogItem({required this.id, required this.name});
  final String id;
  final String name;
}
```

The data implementation can decide cache/network ordering and map DTOs to the feature-facing model:

```dart
class DefaultCatalogRepository implements CatalogRepository {
  DefaultCatalogRepository(this.api, this.store);

  final CatalogApi api;
  final CatalogStore store;

  @override
  Future<List<CatalogItem>> loadCatalog() async {
    final records = await api.fetchCatalog();
    final items = records.map((record) => record.toDomain()).toList();
    await store.replaceCatalog(items);
    return items;
  }
}
```

The controller owns presentation state and calls the contract. UI code does not need to know whether `CatalogApi` uses HTTP or `CatalogStore` uses a database. In a real offline-first feature, the repository might stream local records and synchronize in the background; that policy should be explicit.

This example omits concrete DTOs and UI for focus. Keep models at boundaries only when they communicate a useful distinction; duplicating identical model classes across every layer is not automatically clean architecture.

## 6. Dependency injection and composition root

Dependency injection means a component receives the collaborators it needs instead of constructing concrete dependencies internally. The composition root is where concrete implementations are assembled (often near app startup or feature scope).

```dart
void main() {
  final api = CatalogApiClient(/* transport/config */);
  final store = CatalogDatabase(/* database */);
  final repository = DefaultCatalogRepository(api, store);
  final controller = CatalogController(repository);
  runApp(App(catalogController: controller));
}
```

In a real app, lifecycle/scoping needs may call for a DI container or provider framework. Constructor injection is explicit and easy to test. A service locator can be pragmatic for controlled composition but hides dependencies at call sites and can make tests/order of initialization harder. Avoid global mutable singletons for user/session-specific state.

Define scopes deliberately: app lifetime, authenticated-session lifetime, route lifetime, or operation lifetime. Dispose resources at the scope that owns them.

## 7. Modularity and package boundaries

A module/package boundary is valuable when it enforces ownership, reduces accidental coupling, enables independent development/testing, or supports reuse. It costs build complexity, versioning, dependency coordination, API maintenance, and sometimes slower iteration.

Good module boundaries tend to align with cohesive product capabilities and stable contracts, not arbitrary technical layers alone. Keep dependency direction acyclic. Avoid modules that expose their entire internals or require consumers to import another feature's private UI implementation.

Before splitting a package, ask: what change becomes easier, who owns the public API, how will dependencies be enforced, and what is the migration/build cost?

## 8. Avoiding over-architecture

Warning signs include:

- interfaces with exactly one implementation and no likely change/testing benefit,
- pass-through use cases for every method,
- multiple identical model representations without meaningful mapping,
- a generic framework built for hypothetical future requirements,
- global service access that hides dependencies,
- circular feature dependencies or a giant shared module,
- abstractions that make a simple data flow impossible to trace.

Architecture should reduce total cognitive load. Add a boundary when it improves change isolation, testability, or policy clarity; remove one when it has no meaningful job.

## 9. Interview questions

### Q1. What architecture would you use for a new Flutter app?

**Answer:** I would first ask about product/domain complexity, team ownership, offline and platform needs, expected scale, and delivery constraints. I would start with clear feature boundaries and testable data/UI seams, then add layers or package boundaries where they make changes safer. I would not choose a diagram or pattern before understanding the problem.

### Q2. Why use a repository?

**Answer:** A repository provides a feature-facing data contract and can coordinate sources or policies such as cache/network behavior. It also gives tests a stable seam. It is not useful as a wrapper that only renames every database call without adding ownership or abstraction value.

### Q3. Where should dependency injection happen?

**Answer:** Concrete implementations should be composed near the application boundary and passed to consumers with clear lifetimes. Constructor injection is a straightforward default. A container can help at scale, but I still make scopes and ownership visible and avoid hidden global access.

### Q4. When would you split a feature into a package?

**Answer:** When the boundary has a real owner and reduces coupling or enables independent work, reuse, or enforcement. I compare that benefit with API/versioning/build overhead and keep the dependency graph acyclic.

## 10. Exercises and checklist

1. Diagram one feature from user action through UI, application logic, repository, API/local source, and back to state.
2. Identify which abstractions improve change isolation and which are pass-through ceremony.
3. Propose module boundaries for a multi-team app and show allowed dependency directions.
4. [ ] Name the owner of each state/resource. [ ] Keep external details at integration boundaries. [ ] Define composition/lifetimes. [ ] Avoid cycles. [ ] Explain why each abstraction exists.

## Related material

- [State management and data flow](05-state-management-and-data-flow.md)
- [Networking, serialization, and caching](07-networking-serialization-and-caching.md)
- [Testing and quality engineering](10-testing-and-quality-engineering.md)
