# Interview Collection 05 — Architecture and Modularization

> **Practice rule:** Explain architecture through a change, dependency, or failure path—not through folder names alone. A senior answer identifies who owns a rule and its lifetime, where dependencies point, how the design is tested, what complexity it adds, and how it can evolve safely.

## ARCH-001 — What is software architecture?

**Tags:** `architecture` `fundamentals` `beginner`
**Expected depth:** 3 minutes
**Related:** [Architecture foundations](../../09-architecture-and-modularization.md), [styles and feature evolution](../../deep-dives/architecture/01-architecture-styles-and-evolution.md)

**Question:** What does architecture mean in a Flutter application?

**Concise answer:** Architecture is the set of boundaries, responsibilities, dependency rules, ownership decisions, and important trade-offs that shape how the system changes and runs. A directory tree or named pattern by itself is not architecture.

**Example:** If checkout pricing rules can be tested without a widget, HTTP client, or database, and data-source changes stay behind a repository contract, those are meaningful boundaries regardless of whether the folders are named `domain`, `application`, or `logic`.

**Trade-off / misconception:** A diagram can document architecture but cannot prove that code follows it. Verify the actual import graph and a real user-action path.

**Follow-up:** How would you tell whether an architectural boundary is paying for itself?

## ARCH-002 — Compare MVC, MVVM, layered architecture, Clean Architecture, and feature-first

**Tags:** `architecture` `patterns` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Architecture styles comparison](../../deep-dives/architecture/01-architecture-styles-and-evolution.md#2-separate-the-axes-before-comparing-patterns)

**Question:** Are MVC, MVVM, layered architecture, Clean Architecture, and feature-first organization competing alternatives?

**Concise answer:** They address different axes. MVC/MVVM describe presentation responsibilities; layered/Clean Architecture describe responsibility or dependency direction; feature-first describes organization around product capabilities; DDD describes modeling complex domains and boundaries. They can be combined.

**Example:** A Flutter app can organize by feature, use a view model or BLoC in presentation, keep application policies independent of plugins, and use DDD selectively for a complex payments domain.

**Trade-off / misconception:** Saying “we use Clean Architecture” does not explain state management, package count, folder structure, or whether dependencies point the right way. Describe concrete responsibilities and constraints.

**Follow-up:** Which of these ideas would you apply first in a small, low-complexity app—and why?

## ARCH-003 — Explain dependency inversion in a feature

**Tags:** `architecture` `dependency-inversion` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Dependency direction](../../09-architecture-and-modularization.md#2-dependency-direction), [styles deep dive](../../deep-dives/architecture/01-architecture-styles-and-evolution.md#4-layered-and-clean-architecture)

**Question:** How can a Flutter feature depend on a repository contract without importing its HTTP implementation?

**Concise answer:** Place a contract at the policy boundary that needs the capability. The high-level feature depends on that abstraction; a lower-level data adapter implements it. A composition root injects the concrete adapter at runtime. Source-code dependency points toward stable policy even though runtime calls reach the implementation.

**Example:** `CatalogController` receives `CatalogRepository`; `HttpCatalogRepository` implements it using `ApiClient`; the application setup constructs and injects `HttpCatalogRepository`.

**Trade-off / misconception:** An interface for every class is not dependency inversion. The contract is useful when it protects policy, allows a meaningful alternative, or creates a test/change seam.

**Follow-up:** Who should own the repository contract: the adapter or the feature using it?

## ARCH-004 — Layered versus feature-first organization

**Tags:** `architecture` `organization` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Feature-first organization](../../09-architecture-and-modularization.md#4-feature-first-organization), [modularization deep dive](../../deep-dives/architecture/03-modularization-and-monorepos.md)

**Question:** Compare organizing code by technical layer with organizing it by feature.

**Concise answer:** Layer-first organization makes technical roles easy to find initially but can scatter one capability across large folders. Feature-first organization co-locates code that changes together and clarifies product ownership. Features can still have internal presentation/application/data layers when those boundaries solve real problems.

**Example:** `features/catalog/{presentation,data,domain}` keeps catalog changes local, while `features/account/...` can evolve separately. A very small app may use fewer folders without losing the conceptual boundaries.

**Trade-off / misconception:** Feature-first folders do not automatically mean isolated modules; features may still import each other's internals freely. Enforce boundaries proportionally to team and codebase size.

**Follow-up:** What evidence would make you split a feature directory into a Dart package?

## ARCH-005 — When is a use case or interactor useful?

**Tags:** `architecture` `application-logic` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Layer responsibilities](../../09-architecture-and-modularization.md#3-layer-responsibilities), [architecture styles](../../deep-dives/architecture/01-architecture-styles-and-evolution.md#4-layered-and-clean-architecture)

**Question:** Should every repository method have a corresponding use-case class?

**Concise answer:** No. A use case is useful when it names meaningful product behavior, coordinates dependencies, enforces a rule, or is reused. A one-line pass-through that adds no policy or ownership may be needless ceremony.

**Example:** `PlaceOrder` may validate cart state, reserve inventory, submit payment, and produce a result that the UI can represent. `LoadCatalog` that only forwards one call may not need a separate class if the controller/repository boundary is already clear.

**Trade-off / misconception:** “More layers means more testable” is not a reliable rule. Evaluate whether a layer isolates a real reason to change or makes a flow harder to trace.

**Follow-up:** How would you keep a multi-step use case deterministic and testable?

## ARCH-006 — Repository versus data source

**Tags:** `architecture` `data-layer` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Data/integration responsibilities](../../09-architecture-and-modularization.md#3-layer-responsibilities), [persistence and synchronization lab](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** What responsibility belongs to a repository, and what belongs to a data source?

**Concise answer:** A repository exposes a feature-oriented data capability and coordinates sources or policies such as cache/network choice, mapping, and synchronization. A data source adapts one concrete mechanism such as an HTTP endpoint, database, or platform API. The exact split should remain understandable rather than mechanical.

**Example:** `OrdersRepository.watchOrders()` could combine a local database stream with remote refresh; `OrdersApi` knows endpoint/request DTO details and `OrdersDao` knows database queries.

**Trade-off / misconception:** A repository is not automatically a generic CRUD wrapper, and adding a data-source interface for every method can create indirection without isolation value.

**Follow-up:** Where would you put a transactional outbox policy, and why?

## ARCH-007 — Domain model, DTO, and persistence model

**Tags:** `architecture` `data-modeling` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Serialization and contract evolution](../../deep-dives/networking/04-serialization-and-contract-evolution.md), [architecture foundation example](../../09-architecture-and-modularization.md#5-cohesive-example-catalog-feature)

**Question:** Should an API DTO, database record, and domain object always be separate types?

**Concise answer:** Separate representations when their meaning, invariants, ownership, or change cadence differ. Map at the relevant boundary. Reuse a type when it is genuinely the same stable concept and coupling it to serialization/storage does not harm the design.

**Example:** An API returns `price_minor_units` as an integer and an optional display label; the domain may expose a validated `Money` value object, while persistence adds a sync version. Mappers make those transformations explicit.

**Trade-off / misconception:** Copying every field into three identical classes is not automatically clean architecture. But exposing generated JSON models directly to a complex domain can couple core rules to backend schema changes.

**Follow-up:** How should unknown enum values or fields be handled at the boundary?

## ARCH-008 — Where should business rules live?

**Tags:** `architecture` `domain` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Architecture styles and DDD](../../deep-dives/architecture/01-architecture-styles-and-evolution.md#6-domain-driven-design-use-only-where-complexity-warrants-it)

**Question:** How do you decide whether a rule belongs in a widget, controller, use case, or domain model?

**Concise answer:** Put a rule with the owner and lifetime of the policy it protects. Presentation-only formatting and interaction belong near UI; orchestration belongs in application logic; durable business invariants belong in domain policy. Avoid putting important rules only in widgets where another entry point can bypass them.

**Example:** Showing a price with localized currency formatting is presentation. Preventing a transition from `Paid` back to `Pending` is a business invariant that should not rely on one screen checking first.

**Trade-off / misconception:** “Domain” should not become a dumping ground for every helper. It earns a distinct model when the business rules and language justify it.

**Follow-up:** How would you keep a server-enforced rule and a local domain validation consistent?

## ARCH-009 — What is a bounded context, and when does DDD help?

**Tags:** `architecture` `ddd` `advanced`
**Expected depth:** 4 minutes
**Related:** [DDD and architecture axes](../../deep-dives/architecture/01-architecture-styles-and-evolution.md#6-domain-driven-design-use-only-where-complexity-warrants-it)

**Question:** How would you explain bounded contexts to a mobile team, and when would you use the idea?

**Concise answer:** A bounded context is an explicit boundary within which a domain model and its language have a consistent meaning. DDD is valuable when business rules, terminology, and model interactions are complex; it is usually excessive for simple data-display features.

**Example:** “Customer” in a CRM profile may include contact preferences, while “Customer” in a payment flow may be an identity reference with payment-specific constraints. Sharing one huge model can obscure each context's rules.

**Trade-off / misconception:** Bounded contexts do not require one Flutter package or microservice each. They are modeling and ownership boundaries; deployment boundaries are separate decisions.

**Follow-up:** How can two contexts share data without importing each other's internal entities?

## ARCH-010 — When should you introduce an abstraction?

**Tags:** `architecture` `trade-offs` `senior`
**Expected depth:** 4 minutes
**Related:** [Architecture foundations](../../09-architecture-and-modularization.md), [code quality and review](../../deep-dives/architecture/05-code-quality-review-and-ci.md)

**Question:** How do you balance dependency boundaries against YAGNI and overengineering?

**Concise answer:** Add an abstraction when it protects a meaningful policy, isolates volatile/external detail, creates a valuable test seam, or supports independent ownership. Consider the cost in indirection, concepts, wiring, and maintenance; start with the smallest design that handles known requirements.

**Example:** A `Clock` interface is valuable when time affects business behavior and tests need deterministic time. Wrapping `String.toUpperCase()` behind `TextFormatter` solely to mock it is probably not.

**Trade-off / misconception:** “We might need another implementation someday” is weak evidence by itself. Conversely, avoid coupling core product policy directly to unstable plugin APIs just to reduce today's line count.

**Follow-up:** What signals would justify extracting a boundary after the feature ships?

## ARCH-011 — Constructor injection and explicit dependencies

**Tags:** `di` `dart` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Dependency injection deep dive](../../deep-dives/architecture/02-dependency-injection-and-scopes.md#2-constructor-injection-the-explicit-baseline)

**Question:** Why is constructor injection a strong baseline in Dart?

**Concise answer:** It makes required collaborators visible, supports immutable dependencies, and allows tests to pass fakes without a global container or Flutter context. It is ordinary Dart and keeps object use separate from object construction.

**Example:** `OrderController({required OrderRepository repository, required Clock clock})` documents what the controller needs and lets a test inject a deterministic fake clock.

**Trade-off / misconception:** Constructor injection does not mean every object needs an interface. Large object graphs still need organized composition, and a huge dependency-bag parameter can hide actual dependencies.

**Follow-up:** When would a container improve on manual constructor wiring?

## ARCH-012 — Compare constructor injection, provider lookup, and service locators

**Tags:** `di` `trade-offs` `intermediate`
**Expected depth:** 4 minutes
**Related:** [DI mechanisms](../../deep-dives/architecture/02-dependency-injection-and-scopes.md#3-provider-style-lookup-and-state-containers)

**Question:** Compare constructor injection, scoped provider lookup, and a service locator.

**Concise answer:** Constructor injection makes dependencies explicit at construction. Provider-style lookup scopes access to a subtree and can align with widget/state lifetimes. A service locator resolves dependencies globally or by registry key, which can simplify wiring but makes requirements less visible and tests more sensitive to global setup.

**Example:** A page may read a feature controller from a route scope; the controller itself can still receive its repository through its constructor. This separates UI access mechanics from business dependency ownership.

**Trade-off / misconception:** These are not mutually exclusive at every layer. Do not confuse a state-management provider with proof that all business dependencies should be looked up globally.

**Follow-up:** How would you detect and prevent hidden service-locator dependencies in a code review?

## ARCH-013 — Composition roots and environment setup

**Tags:** `di` `composition-root` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Composition roots](../../deep-dives/architecture/02-dependency-injection-and-scopes.md#5-composition-roots-and-environment-configuration)

**Question:** What is a composition root, and what belongs there?

**Concise answer:** It is the relatively small boundary where the application selects and wires concrete implementations, configuration, and lifetimes. Feature logic should receive dependencies rather than know how production or test implementations are selected.

**Example:** App startup can create the HTTP client, database, repositories, and router, then expose feature factories. Tests can build the same feature with fake repositories and a test clock.

**Trade-off / misconception:** A single enormous `AppDependencies` object can become a hidden service locator. Keep registration organized by capability and expose only what each feature needs.

**Follow-up:** How do flavors or test environments change the composition root without leaking environment checks into domain logic?

## ARCH-014 — Scope, lifetime, and disposal

**Tags:** `di` `lifecycle` `senior`
**Expected depth:** 5 minutes
**Related:** [Scopes and lifetimes](../../deep-dives/architecture/02-dependency-injection-and-scopes.md#6-lifetimes-and-scope-the-most-important-di-decision)

**Question:** How do you select a dependency's lifetime and ensure it is disposed safely?

**Concise answer:** Match lifetime to ownership: app-wide configuration/client, authenticated-session resources, feature/route controllers, and short-lived operation objects have different scopes. Define who creates and disposes each resource, especially for streams, subscriptions, controllers, and database handles.

**Example:** On logout, dispose session-scoped repositories/controllers and clear account-scoped caches; do not destroy the process-wide logger or app configuration.

**Trade-off / misconception:** A singleton is not automatically a safe app-wide dependency. Long-lived objects can retain user data, stale references, listeners, or account-specific state after logout.

**Follow-up:** What happens if a child-scoped object is accidentally retained by a longer-lived singleton?

## ARCH-015 — Feature-to-feature dependencies

**Tags:** `modularization` `boundaries` `advanced`
**Expected depth:** 4 minutes
**Related:** [Modularization and package boundaries](../../deep-dives/architecture/03-modularization-and-monorepos.md#3-dependency-graph-keep-it-acyclic-and-intentional)

**Question:** How should one feature use another feature's capability without coupling to its internals?

**Concise answer:** Prefer a narrow public capability or app-level orchestration boundary over importing another feature's private widgets, data sources, or implementation classes. Depending on the product, this may be a public API, shared domain contract, event, or route-level coordination.

**Example:** Checkout needs a selected delivery address. It can depend on a stable `AddressSummary` contract or receive the selection from app-level navigation, rather than reaching into the address feature's database DAO.

**Trade-off / misconception:** Splitting features does not mean prohibiting all collaboration. The goal is explicit, low-coupling contracts—not duplicated behavior or a generic event bus for every interaction.

**Follow-up:** What are the costs of an event bus compared with a direct interface?

## ARCH-016 — Shared code, `core`, and `common` modules

**Tags:** `modularization` `ownership` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Shared packages and ownership](../../deep-dives/architecture/03-modularization-and-monorepos.md#2-choose-boundaries-by-cohesion-and-ownership)

**Question:** What should go into shared code, and how do you avoid a `common` dumping ground?

**Concise answer:** Share code when it has stable semantics, clear ownership, and multiple consumers with compatible needs. Keep feature-specific behavior near its feature. Name shared modules by capability and define who reviews changes and compatibility.

**Example:** A well-owned design-system package can expose buttons and tokens; a general `utils` package containing payment rules, date parsing, and unrelated extensions has no coherent contract.

**Trade-off / misconception:** Deduplicating every similar-looking line can create a shared abstraction whose requirements conflict across consumers. Some duplication is cheaper than premature coupling.

**Follow-up:** How would you decide whether a shared component belongs in a design system or a feature package?

## ARCH-017 — When is a Dart package boundary worthwhile?

**Tags:** `modularization` `packages` `senior`
**Expected depth:** 5 minutes
**Related:** [Package boundaries](../../deep-dives/architecture/03-modularization-and-monorepos.md#1-a-folder-is-not-a-module-boundary)

**Question:** What benefits and costs come with splitting a Flutter app into packages?

**Concise answer:** Packages can enforce API boundaries, enable independent ownership, improve reuse, and support selective tooling. They add dependency management, public API/versioning work, generated-code/build coordination, and sometimes slower local workflows. Split when the boundary solves an evidenced problem.

**Example:** A stable design system shared by several apps or a platform-independent domain package with separate consumers may justify a package. A tiny feature used only inside one app may remain a directory.

**Trade-off / misconception:** More packages do not automatically mean better modularity. A package with a broad public surface and cycles is modular in syntax only.

**Follow-up:** What metrics or team pain would you use to justify package extraction?

## ARCH-018 — API design and package compatibility

**Tags:** `modularization` `api-design` `advanced`
**Expected depth:** 4 minutes
**Related:** [Package API design](../../deep-dives/architecture/03-modularization-and-monorepos.md#4-public-api-design-in-dart-packages), [API compatibility](../../deep-dives/architecture/03-modularization-and-monorepos.md#8-api-stability-and-versioning)

**Question:** How do you evolve a shared package without breaking multiple app teams?

**Concise answer:** Keep the public API narrow, document ownership and supported behavior, prefer additive evolution when possible, identify breaking changes explicitly, and coordinate migration/testing with consumers. Avoid exposing internal implementation types as public contracts.

**Example:** A design-system package can expose a stable `PrimaryButton` configuration while keeping its internal theme adapter private. A breaking rename can be deprecated and migrated over a release window if the ecosystem permits.

**Trade-off / misconception:** A package used only inside one monorepo may not require semantic versioning for every commit, but it still needs compatibility and ownership discipline.

**Follow-up:** How would you handle two consuming teams that need incompatible variants of a shared API?

## ARCH-019 — Detect and resolve circular dependencies

**Tags:** `architecture` `modularization` `advanced`
**Expected depth:** 4 minutes
**Related:** [Dependency graph and cycles](../../deep-dives/architecture/03-modularization-and-monorepos.md#3-dependency-graph-keep-it-acyclic-and-intentional)

**Question:** Why are dependency cycles harmful, and what would you do about one?

**Concise answer:** Cycles obscure ownership, make changes ripple in both directions, complicate package/build boundaries, and can prevent independent testing. Trace the dependency graph, identify the policy or contract creating the cycle, then move orchestration to a higher-level owner or introduce a narrow stable contract/event where justified.

**Example:** If `checkout` imports `profile` while `profile` imports checkout's payment model, place the shared identity/payment boundary at an appropriately owned contract or let the app orchestrate both features without either importing the other's internals.

**Trade-off / misconception:** Moving both types to `core` merely hides the cycle and can create a new dumping ground. The new ownership must make domain sense.

**Follow-up:** What automated checks can keep an acyclic package graph from regressing?

## ARCH-020 — Choose a testing seam and fake, stub, or mock

**Tags:** `testing` `architecture` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Testing strategy lab](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [dependency injection and test overrides](../../deep-dives/architecture/02-dependency-injection-and-scopes.md#8-testing-and-overrides)

**Question:** How do architecture boundaries influence test doubles, and when would you use a fake instead of a mock?

**Concise answer:** Inject the external capability at a useful boundary. A stub supplies a response, a fake has a working simplified behavior, and a mock verifies interactions. Prefer the least complex double that tests observable behavior; use interaction verification when the interaction itself is contractual.

**Example:** A fake in-memory `OrderRepository` can test controller state transitions and retries; an HTTP adapter contract test can use a controlled server to verify method, path, headers, serialization, and error mapping.

**Trade-off / misconception:** Mocking every method call tightly couples tests to implementation. A fake does not prove a real database transaction or network contract behaves correctly.

**Follow-up:** What would you test at unit, widget, integration, and adapter-contract layers for checkout?

## ARCH-021 — Test the architecture's actual boundaries

**Tags:** `testing` `quality` `senior`
**Expected depth:** 4 minutes
**Related:** [Testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [architecture and quality](../../10-testing-and-quality-engineering.md)

**Question:** How would you know whether the architecture is testable rather than merely claiming it is?

**Concise answer:** Demonstrate critical behavior can be tested at the appropriate level with controlled dependencies, deterministic time/IDs, and meaningful assertions. Also test integration contracts where external semantics matter and keep a smaller number of end-to-end tests for high-value flows.

**Example:** Test a checkout use case with a fake payment gateway for business outcomes, test the payment adapter against a contract/test server, and use an integration test for the app's key purchase flow.

**Trade-off / misconception:** A high unit-test count does not guarantee correct seams or user behavior. Excessively abstract tests can validate mocks while missing broken wiring.

**Follow-up:** How do you test dependency registration and ensure production wiring matches test wiring?

## ARCH-022 — Error boundaries and failure ownership

**Tags:** `architecture` `reliability` `senior`
**Expected depth:** 4 minutes
**Related:** [Architecture foundations](../../09-architecture-and-modularization.md), [HTTP lifecycle and resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** Where should exceptions and failures be translated into application-level outcomes?

**Concise answer:** Translate failures where the system has enough context to give them stable meaning. Adapters interpret transport/storage errors; repositories or application services map them to feature-relevant outcomes; presentation chooses user feedback. Preserve diagnostic context for observability without exposing sensitive internals.

**Example:** A socket timeout can become `CatalogUnavailable` for the feature while the logging layer records a sanitized cause and correlation ID. The UI can show cached data with a retry action rather than raw exception text.

**Trade-off / misconception:** Catching every exception and returning `null` hides distinctions and can make recovery impossible. Also avoid leaking raw backend or plugin messages to users.

**Follow-up:** How would you distinguish “not found,” “not authorized,” offline, and unexpected programming errors?

## ARCH-023 — Modular monolith versus microservices

**Tags:** `architecture` `system-design` `advanced`
**Expected depth:** 4 minutes
**Related:** [Architecture styles](../../deep-dives/architecture/01-architecture-styles-and-evolution.md), [modularization and monorepos](../../deep-dives/architecture/03-modularization-and-monorepos.md)

**Question:** What is the difference between modularizing a Flutter client and adopting microservices?

**Concise answer:** Client-side modularization structures source ownership, APIs, and build/test boundaries within the app. Microservices are independently deployed backend services with network and operational boundaries. One does not require the other.

**Example:** A mobile app can have well-separated feature packages while calling a single backend API; it can also call multiple backend services without making each endpoint a Flutter package.

**Trade-off / misconception:** Do not transfer server-side deployment terminology directly to client modules. A Dart package is not an independently deployed service.

**Follow-up:** What new failure modes arise when a user action requires multiple remote services?

## ARCH-024 — Monorepo trade-offs and tooling ownership

**Tags:** `monorepo` `tooling` `advanced`
**Expected depth:** 5 minutes
**Related:** [Flutter modularization and monorepos](../../deep-dives/architecture/03-modularization-and-monorepos.md)

**Question:** What engineering capabilities must a multi-package Flutter monorepo provide?

**Concise answer:** It needs clear package ownership and APIs, dependency-graph validation, reproducible code generation, affected-package test/build selection, consistent SDK/tool versions, fast developer feedback, and a policy for shared changes/releases.

**Example:** A change to a shared networking package should identify dependent apps/packages, run relevant analysis/tests, and report ownership reviewers; unrelated feature changes should not require every expensive integration test on every local edit.

**Trade-off / misconception:** A monorepo is not automatically simpler or harder than multiple repositories. Tooling and team workflows determine whether shared changes become safer or more coupled.

**Follow-up:** How would you keep CI reliable while reducing redundant work?

## ARCH-025 — Generated code and source-of-truth decisions

**Tags:** `architecture` `tooling` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Modularization and generated code](../../deep-dives/architecture/03-modularization-and-monorepos.md#7-build-test-and-generated-code-ownership), [serialization evolution](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** How should generated code fit into a modular Flutter architecture?

**Concise answer:** Treat schemas/annotations/configuration as the source of truth, generated output as derived artifacts according to repository policy, and generation as a reproducible build step. Assign ownership for generators, versions, outputs, and cross-package dependencies.

**Example:** A model package owns its serialization annotations and generation command; CI verifies generated files are current or generates them in a clean build, according to whether outputs are committed.

**Trade-off / misconception:** Generated code is not inherently bad, but opaque generation, inconsistent tool versions, or generated imports crossing unintended boundaries can make builds fragile.

**Follow-up:** What should a clean-checkout CI job prove about generated artifacts?

## ARCH-026 — Evolve a legacy feature without a rewrite

**Tags:** `architecture` `migration` `senior`
**Expected depth:** 5 minutes
**Related:** [Feature evolution case study](../../deep-dives/architecture/01-architecture-styles-and-evolution.md), [safe refactoring and migration](../../deep-dives/architecture/05-code-quality-review-and-ci.md)

**Question:** You inherit a screen that mixes widgets, HTTP, parsing, and business rules. How do you improve it safely?

**Concise answer:** Start by mapping behavior and risk, add tests around critical current behavior, choose one boundary that reduces the next likely change, extract incrementally behind a stable seam, and compare behavior during rollout. Avoid a large rewrite unless evidence shows incremental evolution cannot meet constraints.

**Example:** First move response parsing into an API adapter and cover it with fixture/contract tests; then move a business decision into a testable feature operation; finally simplify the widget to render explicit states.

**Trade-off / misconception:** “Rewrite it in Clean Architecture” does not define migration order, behavior parity, rollback, or staffing cost. Preserve working behavior while improving the highest-risk seam.

**Follow-up:** How would you prioritize this work against new product features and production bugs?

## ARCH-027 — Architecture decision records and trade-off communication

**Tags:** `architecture` `communication` `senior`
**Expected depth:** 4 minutes
**Related:** [Code quality, review, and CI](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [senior engineering lab](../../deep-dives/production/05-senior-engineering-practice-lab.md)

**Question:** What should a useful architecture decision record contain?

**Concise answer:** Capture the context and constraints, decision, considered alternatives, consequences and risks, migration/operational implications, ownership, and conditions that would trigger reconsideration. Keep it concise enough to remain current and discoverable.

**Example:** Record why a feature remains inside the app rather than becoming a package: current single-team ownership, no independent reuse need, package overhead, and measurable signals that would justify extraction later.

**Trade-off / misconception:** An ADR is not an approval ceremony or a substitute for implementation evidence. Record meaningful decisions, not every naming choice, and update or supersede obsolete decisions.

**Follow-up:** How would you handle a decision that was reasonable at the time but no longer fits?

## ARCH-028 — Architecture review for a growing product

**Tags:** `architecture` `case-study` `staff-adjacent`
**Expected depth:** 6 minutes
**Related:** [Architecture deep-dive series](../../deep-dives/architecture/README.md), [mobile system design](../../15-scalability-and-system-design.md)

**Question:** A Flutter app has several teams, repeated features, slow CI, and shared code that frequently breaks consumers. How would you investigate and propose improvements?

**Concise answer:** Establish user/team and delivery impact before prescribing a pattern. Map ownership and dependency graph, measure build/test bottlenecks, identify change hotspots and breakages, then prioritize narrow improvements—API ownership, dependency rules, affected tests, migration support, or package extraction—against the cost and risk.

**Example:** If shared UI changes frequently break apps, review the public API and compatibility policy, add consumer-level contract/golden coverage where useful, assign package ownership, and stage a migration rather than freezing all change.

**Trade-off / misconception:** Do not solve every symptom by splitting more packages. Slow CI may be caused by redundant tests, code generation, or environment instability rather than poor source boundaries.

**Follow-up:** What baseline and success metrics would you agree on with the teams?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record evidence such as a design review, dependency graph, tested boundary, migration, or mock feedback.

| ID           | Score | Evidence / next action |
| ------------ | ----: | ---------------------- |
| ARCH-001–007 |       |                        |
| ARCH-008–014 |       |                        |
| ARCH-015–021 |       |                        |
| ARCH-022–028 |       |                        |
