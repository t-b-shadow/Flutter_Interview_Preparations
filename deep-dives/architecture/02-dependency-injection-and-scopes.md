# Deep Dive — Dependency Injection, Scopes, and Composition Roots

> **Goal:** Make dependencies explicit, choose an appropriate DI mechanism, assign each resource a correct lifetime, and build test seams without turning dependency registration into hidden global state.
>
> **Stability note:** Constructor injection is a Dart design technique. Provider, Riverpod, GetIt, and other container APIs change independently; snippets that show package shapes are conceptual unless explicitly marked otherwise. Check the versions pinned by the app before copying framework-specific APIs.

**Prerequisites:** [Architecture styles and feature evolution](01-architecture-styles-and-evolution.md), [architecture foundations](../../09-architecture-and-modularization.md), and [state-management comparison](../state-management/06-state-management-comparison-lab.md).

## 1. Dependency injection is about ownership and visibility

Dependency injection (DI) means a component receives the collaborators it uses instead of constructing or locating concrete dependencies itself. The goal is not to maximize interfaces. Good DI makes dependency requirements visible, construction centralized, lifetimes intentional, and tests controllable.

```text
composition root selects implementations
             |
             v
FeatureController(repository, clock)
             |
             v
Repository(api, database)
```

Dart already supports DI through constructors and function parameters; a package is optional. A dependency boundary is worthwhile when it protects policy, enables substitution/testing, controls lifecycle, or isolates an external framework. Avoid wrapping every class in an interface when no consumer-owned contract or test/change seam exists.

## 2. Constructor injection: the explicit baseline

```dart
abstract interface class CatalogRepository {
  Future<List<CatalogItem>> loadCatalog();
}

abstract interface class Clock {
  DateTime now();
}

class CatalogController {
  CatalogController({required this.repository, required this.clock});

  final CatalogRepository repository;
  final Clock clock;

  Future<CatalogState> load() async {
    try {
      final items = await repository.loadCatalog();
      return items.isEmpty
          ? const CatalogEmpty()
          : CatalogLoaded(items, loadedAt: clock.now());
    } catch (error, stackTrace) {
      return CatalogFailed(error, stackTrace);
    }
  }
}
```

This is an API-shape example; `CatalogState` and its variants are omitted. The constructor documents required collaborators. A unit test can pass `FakeCatalogRepository` and `FakeClock` without a global registry or Flutter binding.

### Strengths

- Dependencies and required collaborators are visible at call sites.
- Object construction is ordinary Dart and has no container-specific lookup at use time.
- Tests can inject fakes directly.
- Ownership/disposal can be explicit when using factories or app/session scopes.

### Costs

- Large object graphs require a composition root or factory layer.
- Manual wiring can become repetitive in a large app.
- Passing a large `Dependencies` bag everywhere can hide which dependencies each class actually needs.

Constructor injection is a strong default. Add a container when the composition/lifetime complexity justifies it, not as a prerequisite to testability.

## 3. Provider-style lookup and state containers

Flutter's `InheritedWidget`-based patterns and provider libraries can make a dependency available to a subtree. This combines dependency scope with widget lifecycle and can also expose observable state. Keep the concepts distinct:

- a **dependency provider** constructs or exposes a collaborator;
- a **state provider/notifier** also owns or exposes changing application state;
- a **widget context lookup** is the access mechanism, not the dependency's business responsibility.

Conceptual Provider-style setup:

```dart
MultiProvider(
  providers: [
    Provider<ApiClient>(create: (_) => ApiClient(config)),
    ProxyProvider<ApiClient, CatalogRepository>(
      update: (_, api, __) => CatalogRepositoryImpl(api),
    ),
  ],
  child: const App(),
)
```

Exact constructors and update/disposal behavior are package/version-specific; check the selected Provider docs. The important questions are which subtree can read the object, who created it, whether it is recreated on dependency changes, and who disposes it.

**Good fit:** Flutter apps where subtree scope/lifecycle aligns with dependency lifetime and the team already uses the provider mechanism.

**Risks:** calling context lookups deep in domain code, accidental rebuilds/recreation, scopes that are too broad, or using a UI state package as an invisible service locator.

Riverpod-style containers/providers can provide explicit dependencies, lifecycle management, and test overrides outside widget context. That can be useful for asynchronous/stateful dependencies; providers add their own lifecycle, invalidation, and override semantics. Do not assume every provider is an app-lifetime singleton—read the selected provider's lifecycle model.

## 4. Service locators and containers

A service locator is queried at the use site, often through a global registry:

```dart
// Conceptual example; APIs depend on the chosen locator package.
final repository = locator<CatalogRepository>();
```

This hides requirements: the class signature no longer reveals the repository dependency, and tests may need global registration/reset discipline. A DI container instead may construct an object graph from registrations; if feature code reaches into the container directly, it has also become a service locator at that call site.

| Mechanism             | Dependencies visible in class API?  | Best place for lookup                                                  | Main trade-off                                               |
| --------------------- | ----------------------------------- | ---------------------------------------------------------------------- | ------------------------------------------------------------ |
| Constructor injection | Yes                                 | Composition root/factory                                               | Explicit wiring; can be verbose                              |
| Provider/tree scope   | Usually via context/ref in consumer | Widget/feature composition boundary                                    | Scope follows subtree; framework/lifecycle coupling          |
| DI container          | Depends on usage                    | Composition root                                                       | Central graph and lifecycle support; registration complexity |
| Service locator       | No, not at constructor              | Avoid in domain/feature internals; confine to legacy/composition edges | Convenient migration but hidden coupling/global test state   |

A service locator can be pragmatic in a legacy app or at a composition edge. Contain it: resolve dependencies at the boundary, pass them into ordinary constructors, avoid lookups from domain entities/use cases, and make test reset/overrides explicit. Do not claim that installing a DI package automatically makes dependencies decoupled.

## 5. Composition roots and environment configuration

The composition root selects concrete implementations for an application environment and connects the object graph. Common locations are `main`, an app bootstrapper, a feature route factory, or a session-scoped provider. Keep it separate from business logic.

```dart
class AppDependencies {
  const AppDependencies({required this.catalogController});
  final CatalogController catalogController;
}

AppDependencies buildDependencies(AppConfig config) {
  final transport = HttpTransport(baseUrl: config.apiBaseUrl);
  final api = CatalogApiClient(transport);
  final repository = CatalogRepositoryImpl(api);
  final clock = SystemClock();
  final controller = CatalogController(repository: repository, clock: clock);
  return AppDependencies(catalogController: controller);
}

void main() {
  final config = AppConfig.fromEnvironment();
  final dependencies = buildDependencies(config);
  runApp(App(dependencies: dependencies));
}
```

A real project needs disposal and ownership for clients, databases, streams, and session resources. The factory above illustrates wiring, not a universal startup structure. Inject configuration rather than reading compile-time environment variables throughout features. Keep secrets out of client configuration; app binaries cannot protect embedded secrets.

## 6. Lifetimes and scope: the most important DI decision

| Lifetime                      | Examples                                                | Typical owner / risks                                                        |
| ----------------------------- | ------------------------------------------------------- | ---------------------------------------------------------------------------- |
| Process/app                   | immutable configuration, shared HTTP client, app logger | App composition root; dispose when app graph is closed/test ends             |
| Authenticated session/account | account repository/cache, websocket, sync worker        | Session scope; close/clear on logout or account switch                       |
| Feature/route                 | screen controller, form draft, temporary subscription   | Route/feature owner; dispose when feature ends unless retained intentionally |
| Operation/request             | transaction, upload handle, temporary parser/context    | Operation; never leak across calls                                           |

The _owner_ creates and disposes. Consumers borrow the dependency; they should not dispose shared app/session resources unless ownership was transferred explicitly.

### Scope traps

- A singleton repository that captures a user token at construction can retain the wrong account after switching.
- A route-scoped controller may be recreated on navigation and lose a draft unexpectedly.
- A global database/HTTP client may be appropriate, but user-specific mutable state inside it needs explicit session boundaries.
- A provider recreated whenever a parent rebuilds can restart an expensive resource if creation/update semantics are misunderstood.
- An in-flight async initialization can complete after its scope is closed; use cancellation/session-generation checks.

Make account/session scopes explicit. On logout, stop workers/subscriptions, invalidate session-scoped dependencies, and prevent late results from mutating the next session.

## 7. Disposal, async construction, and circular graphs

Resources with `dispose`, `close`, or subscriptions need one clear owner. A DI framework can assist with disposal, but verify its ordering and whether dependent objects are closed before the resources they use.

Async setup (database open, secure session restore, config fetch) should be an explicit bootstrap state, not hidden in constructors. Decide what the UI does while setup is pending and how partial initialization failure is recovered. Avoid sync-over-async patterns or blocking the UI thread.

Circular dependencies usually reveal unclear ownership or responsibilities:

```text
FeatureA -> FeatureB -> FeatureA
```

Do not fix this by making both globally accessible. Extract a stable shared contract, move orchestration to a higher-level owner, publish events through an explicit mediator when justified, or merge the responsibilities if they are not truly independent.

## 8. Testing and overrides

DI makes dependencies controllable; it does not require every test to mock everything.

- **Unit test:** instantiate the class directly with a fake clock/repository.
- **Widget test:** provide a fake at the feature root or override the relevant provider.
- **Integration test:** use test environment implementations for backend/storage where appropriate; retain at least one path exercising real adapters.
- **Scope test:** assert session resources are disposed/recreated on account switch and route resources are not leaked.

Keep test overrides close to the test. Avoid mutating a global locator without reset in `tearDown`; test order then becomes a hidden dependency. With provider/container packages, use their supported override/container APIs and ensure each test gets isolated state. Test disposal and async completion races, not only successful lookup.

## 9. Migrate incrementally from a locator

A low-risk migration path:

1. Add a constructor parameter to one component while retaining legacy registrations at the outer edge.
2. Resolve from the locator only in a route factory/composition root.
3. Pass concrete dependency down through constructors/providers.
4. Add a direct unit test using a fake; remove global test setup for that path.
5. Repeat by feature; measure whether dependency flow becomes clearer.
6. Remove the locator registration after all callers migrate, or document the remaining boundary use.

Avoid a repository-wide rewrite solely to satisfy a pattern preference. Preserve behavior and validate each feature as its wiring changes.

## 10. Decision framework

1. Is the object stateless/pure and cheap? It may not need DI.
2. Does a consumer need a stable contract or test seam? Inject an interface/function or concrete collaborator as appropriate.
3. Does lifetime follow a widget subtree/session? A provider/tree scope can be a natural owner.
4. Is the object graph large enough that registration/disposal automation helps? Consider a container, while keeping lookups at composition boundaries.
5. Do call sites need hidden global lookup? Usually no; prefer explicit constructor injection.
6. Does the scope change with authentication/account/route? Model that boundary explicitly and test cleanup.
7. Can a test replace time/network/storage without global mutable state? If not, improve ownership/wiring.

Choose the mechanism that the team can debug and keep consistent. Multiple mechanisms can coexist during migration, but overlapping ownership and scope conventions must be documented.

## 11. Common mistakes

- Calling any provider or state manager “DI” without describing construction/lifetime.
- Registering everything as a singleton to simplify setup.
- Injecting a 30-field global dependency bag rather than only actual collaborators.
- Hiding every dependency behind locator calls inside business code.
- Recreating controllers/clients in widget `build` or on unrelated rebuilds.
- Disposing a shared object from a consumer that does not own it.
- Letting a session-scoped service survive account changes.
- Creating duplicate interfaces for every class without a contract/test/change reason.
- Relying on global locator reset while parallel tests execute.
- Making constructors perform slow async initialization or side effects.

## 12. Interview questions with model answers

### Q1. What is dependency injection, and do you need a package?

**Answer:** DI means a component receives its dependencies instead of constructing or looking them up internally. Dart constructors are enough for many apps. A package/container is useful when graph/lifecycle complexity warrants it, but I keep lookups near composition and preserve explicit dependencies.

### Q2. Constructor injection or service locator?

**Answer:** Constructor injection is my default because dependencies are visible and easy to replace. A locator can help at legacy/composition edges, but use-site lookup hides coupling and adds global test/lifetime risk. I would contain it and pass resolved objects onward.

### Q3. How do you choose a dependency lifetime?

**Answer:** I match lifetime to ownership: app resources at app scope, account-specific resources at session scope, screen state at feature/route scope, and temporary work at operation scope. I define who disposes it and test logout/navigation/recreation behavior.

### Q4. Can a repository be a singleton?

**Answer:** Sometimes, if it is stateless or safely uses current session context. A repository that captures mutable user credentials or account cache at construction is dangerous as a process singleton. I separate shared transport from session-scoped identity/data and handle account switching explicitly.

### Q5. How do you test dependencies registered in providers/containers?

**Answer:** I isolate the container/provider scope per test, use documented overrides or fakes, and verify observable behavior. I also test disposal and scope recreation. For pure classes, I instantiate directly rather than booting the entire DI graph.

### Q6. What does a composition root do?

**Answer:** It selects concrete implementations/configuration, builds the graph, and assigns ownership/lifetimes near application or feature boundaries. Business logic should depend on abstractions/inputs, not reach back into the composition root.

### Q7. How would you migrate a large app off a service locator?

**Answer:** Incrementally, one feature at a time: resolve at the boundary, inject through constructors/providers, add local tests, and remove registrations when callers migrate. I preserve behavior and avoid a risky big-bang rewrite.

## 13. Exercises

1. Take one controller that reads dependencies from a global locator. Refactor it to constructor injection and write a fake-based unit test.
2. Draw an app/session/feature/request lifetime map for HTTP client, current account, database, repository, route controller, and upload operation.
3. Design account switch behavior for an app-scoped repository and identify which dependencies must be session-scoped.
4. Compare direct constructors, Flutter Provider, Riverpod overrides, and a service locator for a widget test and a pure Dart unit test.
5. Find a circular dependency and decide whether to extract a contract, move orchestration, or merge modules.
6. Write a composition root for dev/staging/prod configuration without allowing secrets into the client bundle.

## Readiness checklist

- [ ] I can explain DI without equating it to a particular package.
- [ ] I default to explicit dependencies and can describe when containers/providers help.
- [ ] I can select app/session/feature/operation scopes and identify the disposer.
- [ ] I can prevent account-scoped state from leaking across logout/switch.
- [ ] I can test with isolated fakes/overrides and cover disposal/race behavior.
- [ ] I keep service-locator use at controlled composition/legacy boundaries.
- [ ] I can migrate dependency wiring incrementally without a big-bang rewrite.

## References

- [Flutter app architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations)
- [Flutter state management](https://docs.flutter.dev/data-and-backend/state-mgmt)
- [Provider package](https://pub.dev/packages/provider)
- [Riverpod documentation](https://riverpod.dev/)
- [GetIt package](https://pub.dev/packages/get_it)

## Related material

- [Architecture deep-dive series](README.md)
- [Architecture styles and feature evolution](01-architecture-styles-and-evolution.md)
- [Architecture and modularization foundations](../../09-architecture-and-modularization.md)
- [State-management comparison lab](../state-management/06-state-management-comparison-lab.md)
- [Testing and quality engineering](../../10-testing-and-quality-engineering.md)
