# Senior Flutter Developer Interview Preparation — Plan

## Goal

Build a structured, example-driven interview-preparation library for Flutter and Dart roles, progressing from foundational knowledge to senior-level engineering judgment. The material should prepare for multinational-company interviews, including coding, architecture, debugging, collaboration, and system-design discussions.

This plan is the roadmap only. Content will be written in separate Markdown files in later steps, reviewed in manageable sections rather than generated all at once.

## Intended audience and assumptions

- A candidate targeting Senior Flutter Developer positions.
- The reader may need to refresh beginner topics, so explanations start simply and build toward trade-offs and production concerns.
- Examples use Dart and Flutter conventions and should be self-contained where practical.
- Topics and APIs can change between Flutter releases. Version-sensitive claims should be identified and checked against current official documentation when each section is written.

## Proposed document structure

```text
Flutter/
├── plan.md
├── README.md
├── 00-interview-roadmap.md
├── 01-dart-fundamentals.md
├── 02-dart-advanced-and-concurrency.md
├── 03-flutter-fundamentals-and-widget-system.md
├── 04-layout-rendering-and-performance.md
├── 05-state-management-and-data-flow.md
├── 06-navigation-and-deep-linking.md
├── 07-networking-serialization-and-caching.md
├── 08-persistence-and-offline-first.md
├── 09-architecture-and-modularization.md
├── 10-testing-and-quality-engineering.md
├── 11-platform-integration-and-accessibility.md
├── 12-security-and-privacy.md
├── 13-build-release-and-devops.md
├── 14-observability-debugging-and-operations.md
├── 15-scalability-and-system-design.md
├── 16-senior-engineering-and-leadership.md
├── 17-coding-exercises-and-solutions.md
├── 18-interview-question-bank.md
└── references.md
```

Files may be split further if a topic becomes too large; keep filenames numbered so the recommended study order remains obvious.

**Scope clarification:** The 16 core technical/leadership topics and practice chapters now exist as first-pass summaries. They are not an exhaustive Flutter reference or a complete senior interview-preparation library yet. A finite guide cannot list every Flutter API, package, or company-specific question; the goal of the expansion below is a deep, example-rich curriculum across the recurring interview competencies. The checked items in the progress tracker mean the first-pass chapters were drafted and reviewed, not that every deep-dive below is complete.

## Learning and delivery phases

### Phase 1 — Orientation and study strategy

**Files:** `README.md`, `00-interview-roadmap.md`

- Explain how to use the guide and track progress.
- Provide a staged study sequence, self-assessment checklist, and sample 4–8 week schedule.
- Describe common interview formats: screening, language/framework deep dive, live coding, take-home exercise, architecture/system design, behavioral, and hiring-manager discussions.
- Clarify expectations at junior, mid-level, senior, and staff-adjacent levels.

### Phase 2 — Dart foundations through advanced language features

**Files:** `01-dart-fundamentals.md`, `02-dart-advanced-and-concurrency.md`

- Types, null safety, variables, collections, control flow, functions, classes, constructors, inheritance, interfaces, mixins, extensions, generics, enums, records, and patterns.
- Error handling, immutability, equality, `copyWith`, and API design.
- Futures, streams, isolates, event loop, microtasks, cancellation, backpressure, and concurrency boundaries.
- Package organization, analysis options, formatting, and effective use of the Dart toolchain.
- Include runnable snippets, common pitfalls, interview questions, and concise model answers.

### Phase 3 — Flutter fundamentals and rendering

**Files:** `03-flutter-fundamentals-and-widget-system.md`, `04-layout-rendering-and-performance.md`

- Project anatomy, `main`, `runApp`, widget tree, element tree, render tree, widget lifecycle, keys, and inherited data.
- Stateless/stateful widgets, build behavior, context, constraints, layout, painting, compositing, and scrolling.
- Forms, gestures, animations, themes, localization, adaptive/responsive UI, and accessibility fundamentals.
- Performance profiling, rebuild minimization, list efficiency, image handling, raster/UI work, jank diagnosis, and memory considerations.
- Clearly distinguish conceptual explanation from implementation examples.

### Phase 4 — App state, navigation, and data

**Files:** `05-state-management-and-data-flow.md`, `06-navigation-and-deep-linking.md`, `07-networking-serialization-and-caching.md`, `08-persistence-and-offline-first.md`

- State ownership, ephemeral vs. application state, unidirectional data flow, and state-management trade-offs (including built-in approaches and widely used packages).
- Navigation stacks, declarative routing, nested navigation, deep links, authentication redirects, and restoration.
- HTTP clients, REST patterns, serialization, error mapping, retries, timeouts, pagination, caching, and API boundaries.
- Local storage choices, database trade-offs, migrations, secure storage, offline-first synchronization, conflict handling, and connectivity limitations.
- Include examples of loading/success/empty/error states and testable data flows.

### Phase 5 — Architecture and quality engineering

**Files:** `09-architecture-and-modularization.md`, `10-testing-and-quality-engineering.md`

- Layering, feature-first organization, dependency inversion, repositories, use cases, dependency injection, and modularization.
- Compare architectural options and explain when not to add abstraction.
- Unit, widget, integration, golden, and contract testing; fakes vs. mocks; testability and flaky-test reduction.
- Static analysis, code review, linting, CI quality gates, and practical test strategy.
- Add representative architecture diagrams and a small cohesive feature example that links domain, data, and UI responsibilities.

### Phase 6 — Platform, security, and delivery

**Files:** `11-platform-integration-and-accessibility.md`, `12-security-and-privacy.md`, `13-build-release-and-devops.md`, `14-observability-debugging-and-operations.md`

- Platform channels, plugins, permissions, lifecycle, background work, and iOS/Android integration boundaries.
- Accessibility semantics, screen readers, text scaling, contrast, localization, and inclusive interaction.
- Threat modeling for mobile apps, secrets and tokens, transport/storage protections, authentication/session handling, privacy, and safe logging.
- Flavors/environments, signing, build modes, versioning, app-store releases, CI/CD, rollout strategies, and rollback planning.
- Crash reporting, structured logging, metrics, tracing where applicable, production debugging, incident response, and user-impact analysis.
- Keep security advice defensive and focused on building and operating the candidate's own applications.

### Phase 7 — Senior-level system design and engineering leadership

**Files:** `15-scalability-and-system-design.md`, `16-senior-engineering-and-leadership.md`

- Mobile system-design framework: clarify requirements, define constraints, model data and flows, draw component boundaries, identify failure modes, and justify trade-offs.
- Design case studies such as an offline-capable feed, chat, media upload, or authenticated commerce flow.
- Scalability, reliability, observability, API evolution, feature flags, backward compatibility, and performance budgets.
- Technical leadership, mentoring, estimation, prioritization, cross-functional work, disagreements, incident ownership, and communicating trade-offs.
- Behavioral questions should use adaptable STAR-style answer outlines, not fabricated personal achievements.

### Phase 8 — Practice and interview simulation

**Files:** `17-coding-exercises-and-solutions.md`, `18-interview-question-bank.md`

- Progressive Dart/Flutter coding problems with requirements, edge cases, solution walkthroughs, complexity where relevant, and tests.
- Debugging and refactoring scenarios that resemble real app work.
- Question bank grouped by topic and difficulty, with concise answers, deeper follow-up prompts, and practical examples.
- Mock interview sets combining technical, architecture, and behavioral questions.
- Include a final readiness checklist and a method for revising weak areas.

### Phase 9 — References and maintenance

**File:** `references.md`

- Link to official Flutter and Dart documentation, API references, package documentation, and relevant platform guidance.
- Prefer primary sources and mark third-party recommendations as such.
- Track the date checked for version-sensitive references.
- Revisit links and examples when Flutter/Dart releases make guidance stale.

## Comprehensive expansion roadmap

The existing chapters remain the 16-topic foundation. Expand them into detailed study material through the following tracks; do not replace the foundation with a single oversized document. Add smaller, linked Markdown chapters and mark a track complete only after its examples, comparisons, exercises, and interview questions are present.

### Track A — State management, including server state

State management is currently too high-level for a senior interview guide. Add a dedicated series under `deep-dives/state-management/`:

- `00-state-modeling-and-ownership.md` — ephemeral/widget state vs. feature/client state vs. server-owned remote state vs. persisted/offline state; ownership, lifetime, unidirectional flow, state machines, effects, selectors, and rebuild boundaries.
- `01-built-in-state-and-provider.md` — `setState`, `ValueNotifier`/`ValueListenable`, `InheritedWidget`, `ChangeNotifier`, Provider patterns, disposal, selectors, testability, and migration boundaries.
- `02-riverpod.md` — provider families/scoping, synchronous and async notifiers, dependency composition, invalidation, overrides, lifecycle, testing, and trade-offs. Check current Riverpod APIs before writing examples.
- `03-bloc-and-cubit.md` — events vs. direct commands, state transitions, event transformers/concurrency, effects, observers, testing, and when BLoC/Cubit structure helps or becomes ceremony.
- [x] `04-other-state-approaches.md` — Redux/reducer, MobX, GetX, and other approaches only to the extent they appear in target roles; compare principles, ecosystem, testability, and maintenance rather than claiming one is universally best.
- `05-server-state-and-query-caching.md` — explicitly distinguish server state from client/UI state. Cover query identity/keys, cache lifetime, freshness and stale-while-revalidate, request deduplication, invalidation, refetch triggers, optimistic updates and rollback, pagination/infinite queries, cancellation, race handling, retries, error states, account isolation, and offline interactions. Compare repository-managed approaches and available Flutter/Dart libraries only after verifying their current maturity.
- [x] `06-state-management-comparison-lab.md` — implement the same feature (for example, debounced search with loading/data/error and refresh) using selected approaches, with side-by-side code, test strategy, and a decision matrix.
- [x] `07-forms-and-validation.md` — form state, field-level and cross-field validation, async validation, submission, accessibility, server errors, and built-in vs. package-based strategies.

Every comparison must state the problem being solved, show a small comparable example, identify lifecycle/error/test concerns, and explain when the alternative is preferable. Do not confuse a state-management library with server cache policy or durable local persistence.

### Track B — Algorithms and data structures for coding interviews

Add `deep-dives/algorithms-and-data-structures.md` plus a substantial problem-and-solution collection in `practice/algorithms/`. Cover both how to solve problems and how to communicate complexity in Dart.

- Complexity analysis: time/space, amortized cost, common collection-operation costs, and when Big-O hides meaningful allocation or constant-factor costs.
- Data structures: `List`, `Set`, `Map`/hash tables, stack, queue/deque, linked list concepts, heap/priority queue, tree, trie, and graph; implement a structure only when the exercise calls for it.
- Core patterns: sorting, binary search, two pointers, sliding window, prefix sums, frequency maps, intervals, monotonic stack/queue, BFS/DFS, topological ordering, recursion/backtracking, greedy choice, dynamic programming, and divide-and-conquer.
- Interview implementation details: integer/string edge cases, stable ordering, equality/hash semantics, mutation vs. copying, null safety, iterative vs. recursive depth, and input constraints.
- Practical app-flavored problems: LRU cache, deduplicate/paginate feed entries, merge sorted pages, debounce/throttle, bounded retry/backoff, event aggregation, and stale-request suppression.
- For each pattern: recognition clues, naive solution, improved strategy, Dart implementation, correctness argument, complexity, edge cases, and tests.

Organize exercises by difficulty and pattern, not as unexplained answer dumps. Include hints separately from complete solutions so the reader can practice honestly.

### Track C — Deeper Dart and Flutter internals

Add focused chapters where the first-pass material only introduces a concept:

- [x] Dart API design and type-system lab: generic constraints/variance, sealed hierarchies, class modifiers, records/patterns, extension types where appropriate, equality, immutability, and public package API evolution.
- [x] Dart async lab: event/microtask ordering, error zones, stream subscription ownership, cancellation semantics, backpressure, isolate message/sendability limits, and concurrency tests.
- [x] Flutter frame and reconciliation internals: dirty elements, widget/element matching, local/global keys, inherited dependencies, build/layout/paint invalidation, frame scheduling, semantics, and debugging from framework diagnostics. Label implementation details that are not stable API guarantees.
- [x] Layout/rendering lab: constraint tracing, flex and scroll interactions, slivers, intrinsic measurement, custom `RenderObject`/`CustomPainter` use cases, hit testing, clipping/compositing, and performance profiling.
- [x] Gesture/input and accessibility deep dive: gesture arena, pointer/keyboard/focus behavior, semantics composition, text scaling, localization, and test workflows.
- [x] Animation lab: implicit vs. explicit animation, ticker lifecycle, animation composition, transitions, physics, reduced motion, and profiling.

Use diagrams and minimal reproductions to explain internals. Clearly separate public API contracts from explanatory implementation models.

### Track D — Networking, platform, and integration patterns

Deepen the existing networking/platform chapters with concrete implementation strategy and comparison material:

- [x] REST/HTTP request lifecycle, typed transport/domain errors, interceptors/middleware, token refresh coordination, cancellation, retry safety/idempotency, pagination, uploads/downloads, and contract/version evolution.
- [x] Realtime choices: WebSocket, server-sent/event streams where applicable, polling, push notifications, reconnect/backoff, ordering, deduplication, and presence/typing trade-offs.
- [x] GraphQL and gRPC: schema/client/tooling, caching and pagination considerations, code generation, error models, streaming/platform constraints, and when REST is the simpler choice.
- [x] Serialization/code generation: manual parsing vs. generated models, unknown fields/enums, schema evolution, generated-code workflow, and test fixtures.
- [x] Platform integration labs: method/event channels, generated bindings, plugin lifecycle, permissions, background execution limits, file/media access, notifications, and native debugging.
- [x] Persistence and sync lab: database selection, transactions/indexes, migrations, outbox, reconciliation/conflicts, account switching, cache invalidation, and deterministic offline tests.

Use current packages only as examples and document package/version assumptions; keep protocol concepts separate from vendor-specific SDKs.

### Track E — Architecture and quality deep dives

Add comparison tables and case studies to the existing architecture/testing foundations:

- [x] MVC, MVVM, layered/clean architecture, feature-first, and domain-driven approaches: vocabulary, dependency direction, practical Flutter mapping, strengths, costs, and anti-patterns.
- [x] Dependency injection: constructor injection, providers/containers/service locators, scope/lifetime, test overrides, and composition roots.
- [x] Modularization/monorepos: package boundaries, dependency graphs, generated code, build/test ownership, API stability, and migration strategy.
- [x] Testing strategy lab: unit/widget/integration/golden/contract/performance tests, fake/mock/stub distinctions, deterministic time/network, async races, plugin testing, accessibility checks, and flaky-test diagnosis.
- [x] Code quality: lint/analyzer strategy, review checklists, refactoring safely, technical debt records, static analysis/CI gates, and test pyramid trade-offs.
- [x] Example case studies: a feature built first simply, then evolved as requirements/teams grow, showing what changed and why.

### Track F — Mobile production and company-level engineering

Expand platform, security, release, operations, and leadership with practical scenarios:

- [x] App lifecycle/process death, multi-window/responsive devices, platform-specific design decisions, and compatibility matrices.
- [x] Security/privacy case studies: authentication/session expiry, secure storage boundaries, deep-link validation, redaction, dependency review, threat modeling, privacy lifecycle, and incident response; remain defensive and version-aware.
- [x] Build/release labs: flavors, signing, CI secret boundaries, artifact provenance, staged rollout, feature flags, API compatibility, release health, and mitigation when a binary rollback is unavailable.
- [x] Observability exercises: event/metric schemas, privacy-safe dashboards, alert thresholds, crash grouping, performance baselines, and incident runbooks.
- [x] Senior practices: RFC/ADR examples, estimation under uncertainty, scope cuts, cross-team dependency management, mentoring, feedback, conflict, incident leadership, and truthful STAR story worksheets.

### Track G — Expanded question bank, interview sets, and capstone

Extend the existing question bank into tagged collections rather than one unsearchable list:

- Separate Dart, Flutter internals, state management (including server state), algorithms, architecture, networking/data, testing, platform/accessibility, security, release/operations, system design, and behavioral banks.
- Tag each question by difficulty, expected answer depth, related chapter, and common follow-up. Include concise answer, expanded answer outline, example, trade-off, and misconception to avoid.
- Build timed rounds for screen, live coding/algorithms, Flutter deep dive, architecture, debugging/code review, system design, and behavioral/leadership interviews.
- Add a capstone app in `practice/capstone/` and corresponding guide: define requirements, milestones, data/state architecture, accessible UI, tests, offline/error behavior, CI/release plan, threat/privacy review, observability, and senior design review. Keep implementation scope incremental so it can be completed over multiple prompts.
- Provide a mastery matrix that records evidence (implemented, tested, explained, defended trade-offs), not only a checkbox for reading.

### Suggested expansion order

1. Expand state management first, including the explicit server-state chapter and a same-feature comparison lab.
2. Add algorithms/data structures and a progressively difficult Dart practice set.
3. Deepen Flutter internals, layout/rendering, and testing with reproducible examples.
4. Add networking/realtime/platform and architecture comparison case studies.
5. Add production/security/leadership labs and the capstone.
6. Expand question banks and mock rounds as each deep-dive track is completed.
7. Re-check SDK/package versions, runnable examples, internal links, and the readiness matrix continuously.

## Content depth standard for expansion chapters

In addition to the existing standard format, each deep-dive should include, when relevant:

- a **concept map** and a **smallest runnable example**;
- a production-oriented example with loading, success, empty, error, retry, and lifecycle behavior;
- a **comparison/difference table** with selection criteria and costs;
- a worked strategy/algorithm, correctness reasoning, complexity, and edge cases;
- tests or a reproducible validation plan;
- common wrong answers, debugging approach, and senior-level follow-ups;
- a version/package assumptions note and authoritative references.

Do not pad chapters with lists of API names. Depth means an engineer can implement, test, explain, compare, and defend the approach.

## Standard format for each topic document

Each topic file should use a consistent structure:

1. **Why it matters in interviews and production**
2. **Prerequisites and key vocabulary**
3. **Concepts, from beginner to advanced**
4. **Small Dart/Flutter examples**
5. **Production example or scenario**
6. **Trade-offs and decision criteria**
7. **Common mistakes and debugging clues**
8. **Interview questions with model answers**
9. **Follow-up questions a senior candidate should anticipate**
10. **Exercises and suggested answers or hints**
11. **Summary checklist**
12. **References**

Not every section needs equal length. Avoid repeating material; cross-link to the primary explanation instead.

## Quality standards

- Explain the reasoning behind recommendations, not just definitions.
- Use examples that compile conceptually and label pseudocode when it is not directly runnable.
- Prefer current idiomatic Dart/Flutter APIs; mention alternatives only to explain trade-offs or legacy code.
- Avoid presenting one state-management or architecture style as universally correct.
- Include error paths, loading states, accessibility, testing, and maintainability in production examples.
- Distinguish guarantees from conventions, and note platform/version-specific behavior.
- Keep answers interview-ready: start with a direct answer, then expand with an example and trade-off.
- Use diagrams sparingly where they make flows or boundaries easier to understand.
- Ensure links are useful and avoid unsupported claims about company-specific interview processes.

## Suggested creation order and review checkpoints

1. Create `README.md` and `00-interview-roadmap.md`; confirm the learning path is practical.
2. Write and review the Dart documents before using Dart concepts in Flutter examples.
3. Write Flutter fundamentals and performance, then state/navigation/data topics.
4. Add architecture and testing material, checking that examples connect across files.
5. Add platform, security, delivery, and operations topics.
6. Add senior design and leadership material.
7. Finish with practice exercises, question bank, references, and cross-links.
8. Run consistency checks on filenames, links, terminology, and code snippets as the library grows.

## Progress tracker

- [x] Inspect workspace and create this roadmap.
- [x] Create the guide index and interview roadmap.
- [x] Complete Dart foundations and advanced Dart.
- [x] Complete Flutter fundamentals and performance.
- [x] Complete state, navigation, networking, and persistence.
- [x] Complete architecture and testing.
- [x] Complete platform, accessibility, security, delivery, and operations.
- [x] Complete system design and senior engineering topics.
- [x] Complete coding exercises and question bank.
- [x] Create references and verify official sources.
- [x] Review the first-pass guide for accuracy, coverage, and cross-links.
- [x] Complete the state-management deep-dive track, including library comparisons.
- [x] Add state modeling/ownership deep dive.
- [x] Add built-in Flutter state and Provider deep dive.
- [x] Add Riverpod deep dive.
- [x] Add BLoC/Cubit deep dive.
- [x] Add server-state/query-caching deep dive.
- [x] Add Redux/MobX/GetX state approaches deep dive.
- [x] Add state-management comparison lab.
- [x] Add forms and validation deep dive.
- [x] Complete the algorithms/data-structures track and progressively difficult Dart problem solutions.
- [x] Create the algorithms fundamentals chapter and practice collection index.
- [x] Add the first arrays-and-hash-maps problem set.
- [x] Add the two-pointers-and-sorting problem set.
- [x] Add the sliding-windows-and-prefix-sums problem set.
- [x] Add the binary-search problem set.
- [x] Add the stacks-and-deques problem set.
- [x] Add the trees-and-graphs problem set.
- [x] Add the heaps-and-greedy problem set.
- [x] Add the backtracking-and-dynamic-programming problem set.
- [x] Add the app-flavored algorithms problem set.
- [x] Add the Dart API design and type-system lab.
- [x] Add the Dart async and concurrency lab.
- [x] Add Flutter frame and reconciliation internals deep dive.
- [x] Add Flutter layout and rendering lab.
- [x] Add Flutter gestures, input, and accessibility lab.
- [x] Add Flutter animation lab.
- [x] Complete Track C: deepen Dart/Flutter internals, rendering, animation, accessibility, and testing with reproducible labs.
- [x] Add networking/realtime/platform and architecture comparison case studies.
- [x] Add HTTP lifecycle and resilience deep dive, including coordinated token refresh and deterministic failure testing.
- [x] Add realtime communication and synchronization deep dive, including reconnect recovery and event deduplication.
- [x] Add REST, GraphQL, and gRPC protocol comparison deep dive.
- [x] Add serialization and contract evolution deep dive, including unknown-value policy and codegen workflow.
- [x] Add platform channel and plugin integration lab, including lifecycle, permissions, background limits, and native testing.
- [x] Add persistence and synchronization lab, including transactional outbox, conflict policy, migrations, and deterministic tests.
- [x] Add architecture style comparison and an evolving Flutter feature case study.
- [x] Add dependency injection, scope/lifetime, composition-root, and testing-override deep dive.
- [x] Add modularization and monorepo deep dive covering package boundaries, CI ownership, and migration strategy.
- [x] Add testing strategy and deterministic systems lab, including async races, plugin/accessibility boundaries, and flake diagnosis.
- [x] Add code quality, review, refactoring, technical-debt, and CI engineering deep dive.
- [x] Add mobile lifecycle, process-death recovery, adaptive/multi-window design, and platform compatibility lab.
- [x] Add defensive mobile security and privacy case studies for sessions, deep links, telemetry, dependencies, data lifecycle, and incidents.
- [x] Add build/release/rollout lab for flavors, signing, provenance, staged exposure, compatibility, and rollback mitigation.
- [x] Add observability and incident operations lab for telemetry, alerting, crash/performance signals, and runbooks.
- [x] Add senior engineering practice lab for decision records, estimation, collaboration, mentoring, incident leadership, and truthful behavioral stories.
- [x] Complete the local capstone client slices and final cross-topic interview/release review package; production and device verification remain external.
- [x] Expand topic-tagged question banks and timed interview rounds.
- [x] Start Track G with a tagged interview collection index and Dart language/concurrency question bank.
- [x] Add a tagged Flutter framework and internals question collection.
- [x] Add a tagged state-management and server-state question collection.
- [x] Add a tagged algorithms and coding patterns question collection.
- [x] Add a tagged architecture and modularization question collection.
- [x] Add a tagged networking and data question collection.
- [x] Add a tagged testing and quality question collection.
- [x] Add a tagged platform and accessibility question collection.
- [x] Add a tagged security and privacy question collection.
- [x] Add a tagged release and operations question collection.
- [x] Add a tagged mobile system-design question collection.
- [x] Add a tagged behavioral and leadership question collection.
- [x] Create the timed-round index and common practice rubric.
- [x] Add the technical-screen round.
- [x] Add the first Dart live-coding round.
- [x] Add the Flutter deep-dive round.
- [x] Add the debugging/code-review round.
- [x] Add the architecture/system-design round.
- [x] Add the production-incident round.
- [x] Add the behavioral/leadership round.
- [x] Complete all seven timed rounds and add integrated mock loops with weak-area remediation.
- [x] Start the FieldOps capstone with a product brief, architecture/milestones, Android/iOS scaffold, and tested first UI slice.
- [x] Add the FieldOps repository boundary, demo implementation, and loading/empty/error/retry states with widget tests.
- [x] Add the FieldOps SQLite cache, account-scoped repository, and v1-to-v6 schema migration with persistence tests.
- [x] Implement local checklist definitions/answers, accessible checklist UI, account-scoped persistence, and coalesced pending operations.
- [x] Implement atomically persisted note drafts, coalesced outbox operations, and stable operation IDs.
- [x] Add a tested sync-coordinator boundary for ordered delivery, typed outcomes, and stable idempotency-key forwarding.
- [x] Persist sync attempts/outcomes in the account-scoped SQLite store and expose note and checklist sync states.
- [x] Add an optional manual sync action and an HTTPS transport adapter with local-server contract tests.
- [x] Persist bounded exponential retry deadlines and schedule foreground retries without claiming OS background guarantees.
- [x] Add an account-scoped expiring SQLite worker lease, interrupted-send recovery, and tests against overlapping coordinators.
- [x] Add explicit checklist conflict choices, authoritative server-value reconciliation, and protection against stale in-flight outcomes.
- [x] Exercise idempotency replay and sync conflict payloads against a local HTTP test service.
- [x] Implement the Milestone 5 client slice: account-scoped photo storage/metadata, attachment UI, resumable upload coordinator, and local contract tests (SQLite schema v9).
- [x] Implement the Milestone 6 client slice: demo session/account switching, scoped service disposal, strict deep links, lifecycle privacy masking, and accessibility/text-scale tests.
- [x] Implement the Milestone 7 client foundations: GitHub Actions quality/build workflow, CI execution of local contract/security tests, and allowlisted privacy-safe sync/upload diagnostics with a no-op default.
- [x] Complete the Milestone 8 release/compatibility/rollback guide, final senior system-design and code-review exercises, Android unsigned release-build verification, and database downgrade-safety regression test.
- [x] Run hosted CI successfully after aligning Dart formatting with the Flutter-bundled Dart SDK.
- [ ] Rerun hosted CI with the new Go/PostgreSQL integration-test job included.
- [x] Add a local PostgreSQL schema/seed and Go API for account-scoped work-order reads and idempotent note/checklist operations, with database-backed integration tests.
- [x] Add local username/password authentication with bcrypt hashes, opaque expiring/revocable sessions, and Flutter secure token storage; keep external identity-provider integration as production work.
- [x] Add cache-first remote work-order refresh with transactional SQLite merge that preserves pending drafts/outbox/answers and locally edited unassigned work orders.
- [x] Add authenticated resumable attachment upload using local filesystem blobs, PostgreSQL metadata/checksums, server-side size/type/signature validation, and client resume support.
- [x] Integrate authenticated Flutter refresh/sync/upload flows while retaining offline demo mode when no API URL is configured.
- [ ] Replace local learning authentication with a selected production identity provider and deploy uploads to managed object storage with retention, backup, malware-scanning, and access policies.
- [ ] Define production encrypted-storage/key lifecycle and OS background-work policy; add translated localization resources.
- [ ] Validate auth, plugins, uploads, deep links, permissions, and lifecycle on physical Android/iOS devices; configure production TLS/signing, store operations, and telemetry.
- [ ] Complete final SDK/package/reference review after production and device decisions are settled.
