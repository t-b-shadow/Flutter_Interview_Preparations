# Interview Collection 01 — Dart Language and Concurrency

> **Practice rule:** Answer the prompt in 1–3 minutes before reading the answer. For senior rounds, explain an example, a trade-off, a failure mode, and how you would test it.

## DART-001 — `final`, `const`, and immutability

**Tags:** `dart` `types` `beginner`
**Expected depth:** 1–2 minute definition + small example
**Related:** [Dart fundamentals](../../01-dart-fundamentals.md)

**Question:** What is the difference between `final` and `const`? Does either make a collection deeply immutable?

**Concise answer:** Both prevent rebinding the variable. `const` requires a compile-time constant value; `final` is assigned once at runtime. Neither makes an arbitrary referenced object deeply immutable: a `final List` can still have its elements changed.

**Example:** `final values = <int>[1]; values.add(2);` is legal; assigning a different list to `values` is not. A `const` list cannot be mutated.

**Trade-off / misconception:** `const` can canonicalize compile-time constants and document fixed configuration, but it is not a general immutability architecture. Use immutable value types/unmodifiable APIs when callers must not mutate shared state.

**Follow-up:** How do you expose a list from a model without allowing callers to mutate your internal collection?

## DART-002 — Sound null safety and `!`

**Tags:** `dart` `null-safety` `beginner`
**Expected depth:** 2 minutes, include a failure case
**Related:** [Dart fundamentals](../../01-dart-fundamentals.md)

**Question:** What does sound null safety guarantee, and what does a `!` assertion do?

**Concise answer:** Nullability is represented in static types, so sound code must prove or handle a nullable value before using it as non-null. `!` asserts the value is non-null at runtime; if it is null, it throws. Frequent assertions move uncertainty to runtime rather than solving it.

**Example:** `String? name; final display = name ?? 'Guest';` handles null; `name!` is valid only if an invariant guarantees it was initialized.

**Trade-off / misconception:** Null safety does not validate external JSON or native/platform values automatically. Validate untrusted boundaries and model absence explicitly.

**Follow-up:** When is `late` justified, and what runtime failure does it defer?

## DART-003 — Static type, runtime type, and `dynamic`

**Tags:** `dart` `types` `intermediate`
**Expected depth:** 2–3 minutes with a boundary example
**Related:** [Dart fundamentals](../../01-dart-fundamentals.md), [serialization lab](../../deep-dives/networking/04-serialization-and-contract-evolution.md)

**Question:** Why is `dynamic` risky at an API boundary, and how do `Object?` and runtime checks help?

**Concise answer:** `dynamic` permits operations without static checking, deferring many errors to runtime. I keep decoded/untrusted values at the boundary, inspect them using `Object?` type checks, and map them into typed DTO/domain values before the rest of the app uses them.

**Example:** Check `final id = json['id']; if (id is! String) throw FormatException(...);` then construct a typed model.

**Trade-off / misconception:** Dynamic is sometimes required by interop/decoding APIs, but that does not justify passing dynamic maps through UI and domain layers. `Object?` is safer when the code must inspect unknown values.

**Follow-up:** Would you reject unknown JSON fields? What about an unknown enum value?

## DART-004 — Equality and hash codes

**Tags:** `dart` `collections` `intermediate`
**Expected depth:** 2 minutes plus collection example
**Related:** [Dart fundamentals](../../01-dart-fundamentals.md), [Dart API/type-system lab](../../deep-dives/dart-api-design-and-type-system-lab.md)

**Question:** If a Dart class overrides `==`, what must be true about `hashCode`?

**Concise answer:** Objects equal under `==` must have equal hash codes. Equality should be stable while an object is used as a `Map` key or `Set` member; mutating fields used in equality/hash can break lookup behavior.

**Example:** Two `UserId('u-1')` value objects should compare equal and have the same hash; a mutable ID field should not be used as a hash key while changing.

**Trade-off / misconception:** Identity equality is often correct for mutable entities; value equality is useful for immutable values/state. Do not implement deep equality blindly for huge graphs without considering cost.

**Follow-up:** What bug can occur if `==` is overridden but `hashCode` is left as identity-based?

## DART-005 — Generics and type safety

**Tags:** `dart` `generics` `intermediate`
**Expected depth:** 2–3 minutes with API example
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [Dart API/type-system lab](../../deep-dives/dart-api-design-and-type-system-lab.md)

**Question:** Why use a generic repository/result type instead of `Object` or `dynamic` everywhere?

**Concise answer:** Generics preserve type relationships through reusable APIs, letting the compiler check inputs and outputs while avoiding casts at call sites. A `Result<T, E>` can represent a typed success/failure for different operations without erasing the value type.

**Example:** `Future<List<T>> load<T>(Decoder<T> decode)` keeps the decoded element type visible to callers.

**Trade-off / misconception:** Generics do not validate wire data at runtime. A type parameter should express a real reusable relationship; excessive abstraction or unbounded generic frameworks can make APIs harder to read.

**Follow-up:** When would a sealed result hierarchy be clearer than returning nullable data?

## DART-006 — Sealed classes, enums, and exhaustive handling

**Tags:** `dart` `api-design` `intermediate`
**Expected depth:** 2–3 minutes with state modeling example
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [Dart API/type-system lab](../../deep-dives/dart-api-design-and-type-system-lab.md)

**Question:** When would you model states with a sealed hierarchy instead of a collection of booleans?

**Concise answer:** A sealed hierarchy expresses mutually exclusive variants and their required data, and pattern matching can make handling exhaustive. For example, `Loading`, `Loaded(data)`, and `Failed(error)` prevent impossible combinations such as `isLoading && hasError` unless explicitly modeled.

**Example:** `switch (state) { Loading() => ..., Loaded(:final data) => ..., Failed(:final error) => ... }`.

**Trade-off / misconception:** An enum is enough when variants have no distinct associated data. A sealed type is not automatically a state-management framework; lifecycle, effects, and async ordering still need design.

**Follow-up:** How would you represent stale data while a refresh is in progress?

## DART-007 — Records and patterns

**Tags:** `dart` `language-features` `intermediate`
**Expected depth:** 2 minutes plus use-case comparison
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md)

**Question:** What problem do records and patterns solve, and when would you prefer a named class?

**Concise answer:** Records provide lightweight structural grouping of a fixed set of typed values; patterns destructure/match values and can make branching concise. I use them for local multi-value returns or destructuring, and a named class when the value needs behavior, documentation, identity, validation, or a stable public API.

**Example:** `(String, int) parseHeader(String input)` can return a pair; a public domain concept like `Money` deserves a named type with currency invariants.

**Trade-off / misconception:** A record is not automatically more maintainable than a class. Positional fields can reduce readability when the value crosses many boundaries.

**Follow-up:** How do you make a pattern match exhaustive when a new variant is added?

## DART-008 — `Future` versus `Stream`

**Tags:** `dart` `async` `intermediate`
**Expected depth:** 2 minutes, discuss ownership
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** When do you use a `Future`, and when do you use a `Stream`?

**Concise answer:** A future represents one eventual value or error; a stream represents zero or more asynchronous events followed by completion/error. I use a future for a one-shot request and a stream for ongoing updates such as a database watch or sensor.

**Example:** `Future<User> fetchUser()` vs. `Stream<List<Message>> watchMessages()`.

**Trade-off / misconception:** A stream adds subscription ownership, cancellation, error, buffering, and broadcast/replay decisions. A stream is not automatically “more reactive” or cancellable at the underlying network source.

**Follow-up:** Does a broadcast stream replay events to a late subscriber?

## DART-009 — Sequential versus concurrent futures

**Tags:** `dart` `async` `intermediate`
**Expected depth:** 2–3 minutes with failure semantics
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md)

**Question:** How do you run two independent I/O operations concurrently, and what does `Future.wait` not guarantee?

**Concise answer:** Start both futures before awaiting their combined results, for example with `Future.wait`. This allows I/O to overlap. I still define partial-failure behavior and cleanup; starting concurrently does not automatically cancel the other operation if one fails.

**Example:** `final results = await Future.wait([loadProfile(), loadPreferences()]);`.

**Trade-off / misconception:** Do not parallelize dependent operations. Concurrency may increase load and must respect rate limits, ordering, and shared mutable state.

**Follow-up:** What would you change if one result is optional but the other is required?

## DART-010 — Event loop and microtasks

**Tags:** `dart` `async` `advanced`
**Expected depth:** 3 minutes; explain ordering and starvation risk
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** What is the difference between the microtask queue and event queue in Dart?

**Concise answer:** A Dart isolate runs an event loop. Microtasks are processed before the next event task, so continuously scheduling microtasks can starve event processing. I use the distinction when reasoning about ordering but prefer explicit async sequencing over depending on subtle scheduling.

**Example:** A completed future continuation and a timer callback can execute in different queue turns; write a small test to verify the ordering you rely on.

**Trade-off / misconception:** `async` does not move synchronous CPU work to another thread. Queue ordering is not a substitute for synchronization across isolates.

**Follow-up:** How would you avoid writing a brittle test that asserts incidental scheduling order?

## DART-011 — Isolates and CPU-bound work

**Tags:** `dart` `concurrency` `advanced`
**Expected depth:** 3 minutes; include cost/limitations
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** When would you use an isolate in a Flutter app?

**Concise answer:** When profiling shows substantial CPU-bound work blocking the UI isolate, such as a large parse or transformation, and moving the work is worth isolate startup/message-transfer costs. Isolates have separate memory and communicate by messages; they are not shared-memory threads.

**Example:** Profile a large JSON parse; only move it if it causes frame misses, then measure end-to-end latency and transfer overhead.

**Trade-off / misconception:** `compute`/isolate use is not a generic performance switch. Closures/messages have sendability constraints that vary with API/platform, and isolates may cost more for small tasks.

**Follow-up:** What data-transfer and lifecycle constraints would you test?

## DART-012 — Stream subscriptions and cancellation

**Tags:** `dart` `streams` `advanced`
**Expected depth:** 3 minutes; show ownership
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** What must a component decide when it subscribes to a stream?

**Concise answer:** Who owns the subscription, how errors/completion are handled, when it is canceled, whether events can be buffered/replayed, and whether canceling the subscription stops the underlying producer. A widget/controller should cancel subscriptions it owns during disposal.

**Example:** Store the `StreamSubscription`, cancel it in `dispose`, and guard any asynchronous callback that can finish after disposal.

**Trade-off / misconception:** Canceling a listener may only detach the consumer; it may not cancel shared upstream work. Understand single-subscription vs broadcast semantics.

**Follow-up:** How do you test that disposal prevents a late event from updating state?

## DART-013 — Error zones and async failures

**Tags:** `dart` `errors` `advanced`
**Expected depth:** 3 minutes; distinguish local handling from zones
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** What problem do zones solve, and should they replace local error handling?

**Concise answer:** Zones provide an execution context for intercepting certain uncaught asynchronous errors and other contextual behavior. They can support top-level reporting, but expected operation failures should be handled locally and translated into domain/application outcomes. Zones are not a substitute for awaiting futures or defining ownership.

**Example:** Catch a typed network failure in the repository to produce a feature result; use top-level error reporting for unexpected uncaught failures.

**Trade-off / misconception:** A zone does not automatically catch every error from every isolate or native boundary. Understand zone boundaries and test the exact async path.

**Follow-up:** Why is `runZonedGuarded` not a complete crash-reporting strategy by itself?

## DART-014 — API design and extension points

**Tags:** `dart` `api-design` `senior`
**Expected depth:** 3–4 minutes; discuss future evolution
**Related:** [Dart API/type-system lab](../../deep-dives/dart-api-design-and-type-system-lab.md), [Advanced Dart](../../02-dart-advanced-and-concurrency.md)

**Question:** How do you design a Dart API that can evolve without overengineering it?

**Concise answer:** I expose the smallest stable contract needed by consumers, use precise types/nullability, document ownership/errors, and keep implementation details private. I avoid speculative extension points, but preserve compatibility deliberately when the API has external consumers.

**Example:** A repository contract should describe feature-level operations, not expose a raw HTTP client or arbitrary JSON maps.

**Trade-off / misconception:** More abstraction is not automatically more extensible. Each public type/method creates compatibility and documentation obligations.

**Follow-up:** How would you deprecate a public method while supporting existing consumers?

## DART-015 — `Future.wait` and cancellation semantics

**Tags:** `dart` `async` `reliability` `senior`
**Expected depth:** 3 minutes; discuss partial failure
**Related:** [Advanced Dart](../../02-dart-advanced-and-concurrency.md), [HTTP resilience lab](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** If one future in a group fails, are the other operations canceled?

**Concise answer:** Not generally. A future represents completion, not a universal cancellation handle. I need an explicit cancellation mechanism at the underlying operation or a design that tolerates remaining work, handles late results, and closes resources.

**Example:** For parallel dashboard reads, decide whether partial results remain useful. For a screen-scoped network request, use the client’s cancellation facility if supported and still suppress stale completions.

**Trade-off / misconception:** `eagerError`/wait behavior is not the same as canceling sibling operations. Exact API semantics should be checked for the Dart version/client.

**Follow-up:** How do you prevent a late sibling result from mutating state after the screen is gone?

## DART-016 — Choosing a collection and complexity

**Tags:** `dart` `collections` `intermediate`
**Expected depth:** 2–3 minutes; include complexity and semantics
**Related:** [Algorithms and data structures](../../deep-dives/algorithms-and-data-structures.md), [algorithm practice](../algorithms/README.md)

**Question:** When would you use a `List`, `Set`, or `Map` for membership/deduplication?

**Concise answer:** A list preserves ordered elements and supports indexed access; a set models unique membership; a map associates keys with values. If repeated membership checks dominate, a set/map usually avoids scanning the whole list, subject to hashing/equality semantics and allocation cost.

**Example:** Deduplicate feed records by stable ID with a `Set<String>` while preserving output order in a separate `List<Item>`.

**Trade-off / misconception:** Big-O is not the whole story: small collections, allocation, hash quality, equality cost, and required order matter. Ensure custom key equality/hash are correct.

**Follow-up:** What happens if a key's hash-relevant fields mutate after insertion?

## DART-017 — Records/sealed types in public APIs

**Tags:** `dart` `api-design` `advanced`
**Expected depth:** 3 minutes; compare compatibility
**Related:** [Dart API/type-system lab](../../deep-dives/dart-api-design-and-type-system-lab.md)

**Question:** What do you consider before exposing a record or sealed hierarchy in a package API?

**Concise answer:** Records are concise but positional/named shape changes affect consumers. A sealed hierarchy can enable exhaustive handling but adding a subtype may require consumers to update. I choose based on meaning, expected evolution, supported SDK, documentation, and versioning policy.

**Example:** A private local helper can return a record; a public result with meaningful variants and associated data may deserve named sealed classes.

**Trade-off / misconception:** Exhaustiveness is valuable but can make additive API changes source-breaking for exhaustive switches. Plan deprecation/versioning for real consumers.

**Follow-up:** How would you add a new failure case without silently breaking downstream packages?

## DART-018 — Explain an async race and how you test it

**Tags:** `dart` `concurrency` `testing` `senior`
**Expected depth:** 3–4 minutes; include deterministic test strategy
**Related:** [Testing strategy lab](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** Two requests can complete out of order. How do you prevent stale state and test the behavior?

**Concise answer:** Define the desired policy (often latest request wins), associate work with a request generation/query key, and apply only results still owned by current state. Cancel obsolete work where possible, but do not depend on cancellation for correctness. Test with `Completer`s that explicitly complete the newer request first and the older one afterward.

**Example:** Start query A then B; complete B with current data, then complete A; assert visible state remains B. Also make A fail late and ensure it does not replace current success with a stale error.

**Trade-off / misconception:** A loading boolean or “cancel old request” alone may not handle unsupported cancellation, shared requests, or late callbacks. Ownership and result validation remain necessary.

**Follow-up:** What changes when the request is shared by multiple screens or backed by a query cache?

## Self-score and practice log

For each question, record one score: **0** unable to answer; **1** correct with notes; **2** clear answer plus example; **3** handles trade-offs/follow-ups and validation. Add date, related code/test artifact, and the specific gap to revisit.

| ID | Score | Evidence / next action |
|---|---:|---|
| DART-001–006 |  |  |
| DART-007–012 |  |  |
| DART-013–018 |  |  |
