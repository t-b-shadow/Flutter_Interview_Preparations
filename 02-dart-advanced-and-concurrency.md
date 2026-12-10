# 02 — Advanced Dart and Concurrency

> **Goal:** Understand the Dart features and execution model that matter when designing robust application code: generics, Dart 3 language features, asynchronous control flow, streams, isolates, and developer tooling.

Examples assume a modern null-safe Dart SDK. Records, patterns, and class modifiers require Dart 3 or later. Check `environment.sdk` in `pubspec.yaml` before adopting syntax in a codebase.

## Why this matters

Senior interviews often move beyond syntax to ask how code behaves under concurrency, how asynchronous failures are propagated, how a state model can be made exhaustive, and how to keep APIs reusable without sacrificing type safety. These concepts are also essential when building responsive Flutter applications and reliable data flows.

Prerequisite: [Dart fundamentals](01-dart-fundamentals.md).

## 1. Generics and type safety

Generics let code work with a family of types while preserving compile-time checking.

```dart
class ApiResult<T> {
  const ApiResult.success(this.value) : error = null;
  const ApiResult.failure(this.error) : value = null;

  final T? value;
  final Object? error;
}

final ApiResult<String> result = ApiResult<String>.success('ready');
```

That example is compact, but it permits ambiguous states (`value` and `error` could both be null or both be set). A sealed result model later in this chapter expresses the invariant more clearly.

### Generic methods and constraints

```dart
T firstOr<T>(Iterable<T> values, T fallback) {
  return values.isEmpty ? fallback : values.first;
}

abstract interface class Identified {
  String get id;
}

T findById<T extends Identified>(Iterable<T> values, String id) {
  return values.firstWhere((value) => value.id == id);
}
```

A bound such as `T extends Identified` grants the function access to the members guaranteed by the bound. Generics preserve useful type information instead of forcing callers to cast from `Object` or `dynamic`.

### Variance: the practical view

Dart generic types are covariant in their type parameters. In practical terms, a `List<Cat>` can be used where a `List<Animal>` is expected, but writing a `Dog` into that reference would violate the original list's type. The runtime checks prevent invalid writes; prefer read-only abstractions or APIs that do not accept broader mutable collections if variance creates a confusing contract.

```dart
class Animal {}
class Cat extends Animal {}
class Dog extends Animal {}

void addAnimal(List<Animal> animals) {
  animals.add(Dog());
}

void example() {
  final cats = <Cat>[Cat()];
  // addAnimal(cats); // A runtime type check prevents inserting a Dog.
}
```

Interview takeaway: do not promise that a mutable collection of a subtype is interchangeable with a mutable collection of its supertype for arbitrary writes.

## 2. Records and patterns (Dart 3+)

Records are anonymous, immutable product types. They are useful for small groups of values returned together without introducing a named class.

```dart
(String, int) parseNameAndAge(String input) {
  final parts = input.split(':');
  return (parts.first, int.parse(parts.last));
}

final (name, age) = parseNameAndAge('Mina:32');
```

Named record fields can make results more readable:

```dart
({String name, int age}) profileSummary() => (name: 'Mina', age: 32);

final summary = profileSummary();
print(summary.name);
```

Use a named class when the data has domain meaning, behavior, validation, documentation, or a stable public API. Records are not a replacement for every model.

### Pattern matching

Patterns can test and destructure values. They are especially useful for handling a closed set of states.

```dart
sealed class LoadState<T> {
  const LoadState();
}

class Loading<T> extends LoadState<T> {
  const Loading();
}

class Loaded<T> extends LoadState<T> {
  const Loaded(this.value);
  final T value;
}

class Failed<T> extends LoadState<T> {
  const Failed(this.message);
  final String message;
}

String labelFor(LoadState<String> state) => switch (state) {
      Loading() => 'Loading',
      Loaded(value: final value) => 'Loaded: $value',
      Failed(message: final message) => 'Failed: $message',
    };
```

The `switch` is exhaustive because the base class is sealed in the same library and all known subtypes are covered. Adding another subtype can reveal missing handling at compile time. Keep variants meaningful and avoid creating excessive one-off type hierarchies.

Patterns include object, record, list, map, variable, wildcard, and logical patterns. Use them to make intent clearer; a long nested pattern can be harder to understand than a few ordinary statements.

## 3. Class modifiers and API boundaries (Dart 3+)

Dart class modifiers express which forms of extension an API permits. Exact rules depend on the modifier and library boundary, so consult the Dart language reference for the SDK in use.

- `abstract`: cannot be directly instantiated; commonly defines an API/base contract.
- `base`: restricts direct implementation/subtyping outside the library and controls the allowed subtype relationship.
- `interface`: allows implementing the API but prevents extending its implementation outside the library.
- `final`: prevents external subtyping.
- `sealed`: restricts direct subtypes to the same library and supports exhaustive switches.
- `mixin`: declares reusable mixin behavior; `mixin class` can be used as both a class and mixin where allowed.

Example of a closed domain state:

```dart
sealed class PaymentState {
  const PaymentState();
}

final class PaymentPending extends PaymentState {
  const PaymentPending(this.transactionId);
  final String transactionId;
}

final class PaymentComplete extends PaymentState {
  const PaymentComplete(this.receiptId);
  final String receiptId;
}

final class PaymentRejected extends PaymentState {
  const PaymentRejected(this.reason);
  final String reason;
}
```

Use modifiers deliberately. They make an API's extension policy visible, but overly restrictive public APIs can make downstream testing or integration harder.

## 4. Futures and asynchronous control flow

A `Future<T>` represents a value or error that will become available later. It does not necessarily mean a new thread is running. Most ordinary Dart asynchronous I/O is non-blocking within an isolate.

```dart
Future<User> loadUser(UserRepository repository, String id) async {
  final user = await repository.fetchById(id);
  return user;
}
```

`async` functions return a `Future`; `await` suspends that function until the future completes, allowing other work in the isolate to proceed. It does not block the entire application thread in the same way as synchronous waiting.

### Sequential versus concurrent work

```dart
Future<Dashboard> loadDashboard(Repository repository) async {
  final account = await repository.loadAccount();
  final alerts = await repository.loadAlerts();
  return Dashboard(account: account, alerts: alerts);
}
```

This is sequential: the second request begins after the first completes. If operations are independent, start both before awaiting:

```dart
Future<Dashboard> loadDashboard(Repository repository) async {
  final accountFuture = repository.loadAccount();
  final alertsFuture = repository.loadAlerts();

  final account = await accountFuture;
  final alerts = await alertsFuture;
  return Dashboard(account: account, alerts: alerts);
}
```

Both requests can make progress concurrently. This is not CPU parallelism. Think about failure and cancellation behavior too: `Future.wait` is useful for joining futures, but it does not automatically cancel underlying operations when one fails.

### Error handling

An exception thrown before an `await` or by an awaited future completes the returned future with an error.

```dart
Future<User> fetchUserSafely(UserRepository repository, String id) async {
  try {
    return await repository.fetchById(id);
  } on NotFoundException {
    throw const UserUnavailableException();
  }
}
```

Await inside the `try` so the asynchronous error is caught there. Catch specific errors at a boundary where you can take meaningful action; preserve useful stack traces and avoid exposing sensitive data in logs.

### Avoid unawaited work by accident

```dart
Future<void> saveAndRefresh() async {
  await save();
  await refresh();
}
```

If a future is intentionally not awaited, document why and ensure errors are handled. Detached futures can otherwise produce unhandled errors or outlive the object/screen that started them. Flutter lifecycle-safe cancellation and UI ownership are covered in later chapters.

## 5. Event loop, microtasks, and scheduling

Each Dart isolate has its own event loop. It processes queued work, including microtasks and events. Microtasks are generally processed before the next event, so continuously scheduling microtasks can starve event processing. The exact ordering can matter when reasoning about callbacks; prefer explicit async sequencing over clever scheduling tricks.

```dart
void main() {
  print('sync');
  Future<void>.microtask(() => print('microtask'));
  Future<void>(() => print('event'));
  print('sync end');
}
```

Typical ordering for this example is:

```text
sync
sync end
microtask
event
```

Do not use microtasks as a generic “run this later” tool without understanding their priority. In Flutter, frame scheduling is a separate framework concern; use the appropriate Flutter lifecycle/scheduler APIs rather than assuming a microtask means “after the next frame.”

## 6. Streams

A `Stream<T>` represents a sequence of asynchronous events. Streams can be single-subscription or broadcast; choose based on the producer/consumer contract, not as a convenience.

```dart
Stream<int> countUpTo(int limit) async* {
  for (var value = 1; value <= limit; value++) {
    yield value;
  }
}

Future<void> printCount() async {
  await for (final value in countUpTo(3)) {
    print(value);
  }
}
```

### Stream lifecycle

A stream can emit data, then complete or emit an error. A subscription should be canceled when it is no longer needed, especially when it owns resources or listens for a long time.

```dart
import 'dart:async';

StreamSubscription<int>? subscription;

Future<void> startListening(Stream<int> source) async {
  subscription = source.listen(
    print,
    onError: (Object error, StackTrace stackTrace) {
      // Handle/report the error at this boundary.
    },
    onDone: () => print('complete'),
  );
}

Future<void> stopListening() async {
  await subscription?.cancel();
  subscription = null;
}
```

- `await for` is concise when one async function owns the iteration.
- `listen` gives explicit access to the subscription and event callbacks.
- Transformations such as `map`, `where`, and `asyncMap` compose streams.
- A broadcast stream can have multiple listeners, but events may not be replayed to late listeners.
- `pause`/`resume` and stream buffering behavior matter for high-volume sources.

### Backpressure and cancellation

A fast producer and slow consumer can create a backlog. Consider whether the source supports pausing/canceling, whether intermediate events may be coalesced, and whether a bounded queue or sampling policy is needed. Dart streams do not make every producer automatically backpressure-aware.

Cancellation often signals that a consumer no longer needs work, but it does not universally cancel the underlying operation. Design ownership and cancellation semantics explicitly, particularly for network requests and subscriptions.

## 7. Isolates and CPU-bound work

Dart isolates have separate memory and communicate by messages. They do not share mutable heap state, which avoids many shared-memory data races. On supported native platforms, isolates can run in parallel on different cores; web behavior and capabilities differ by target.

Use an isolate for significant CPU-bound work that would otherwise block the UI isolate, such as parsing a very large document or performing an expensive computation. Do not move ordinary asynchronous network I/O to an isolate just because it is asynchronous already.

For a simple one-shot computation on supported SDK/platform combinations, `Isolate.run` is a convenient API:

```dart
import 'dart:isolate';

int sumRange(int end) {
  var sum = 0;
  for (var value = 0; value < end; value++) {
    sum += value;
  }
  return sum;
}

Future<int> calculateOffMainIsolate(int end) {
  return Isolate.run(() => sumRange(end));
}
```

Closures sent to isolates have sendability/capture constraints. Prefer simple top-level or static functions and transferable data. Creating an isolate has overhead, so profile before offloading small work. For long-lived workers or explicit lifecycle needs, lower-level isolate APIs may be appropriate.

## 8. Zones and async context

A `Zone` provides an execution context for asynchronous callbacks and can intercept some asynchronous errors and operations. It underlies mechanisms such as `runZonedGuarded`. Zones can be useful for framework-level error boundaries, tracing, or test infrastructure, but are not a replacement for normal error handling at API boundaries. Use them only when their propagation semantics are understood.

## 9. Packages and toolchain

Common commands in a Dart/Flutter repository include:

For a Dart package, common commands include:

```sh
dart format .
dart analyze
dart test
```

For a Flutter package, common commands include:

```sh
flutter analyze
flutter test
```

Run the commands appropriate to the repository and SDK.

- `pubspec.yaml` describes dependencies, package metadata, and SDK constraints.
- `pubspec.lock` records resolved dependency versions for applications; package repositories often treat lockfiles differently.
- Prefer compatible, maintained dependencies and commit lockfiles where the app's workflow expects them.
- Use `dart pub outdated` to inspect dependency update opportunities, but review breaking changes before upgrading.
- Generated code should have a documented source of truth and regeneration command.
- Keep analysis/lint rules consistent with the team and CI.

## 10. Common pitfalls

- Assuming `async` means parallel CPU execution.
- Awaiting independent futures sequentially and adding avoidable latency.
- Starting a future without owning its errors or lifecycle.
- Forgetting to cancel a long-lived stream subscription.
- Treating a broadcast stream as a replaying event bus.
- Moving I/O to an isolate without a reason, or sending untransferable state to one.
- Overusing records where a named domain model would communicate intent better.
- Using `dynamic` where a generic type or sealed result would retain safety.
- Assuming microtasks run after a Flutter frame.
- Ignoring SDK constraints when adopting Dart 3 syntax.

## 11. Interview questions and model answers

### Q1. What is the difference between a `Future` and a `Stream`?

**Answer:** A future represents one eventual result or error. A stream represents zero or more asynchronous events and then may complete or fail. I choose a future for one-shot work such as loading a record, and a stream for ongoing updates such as a sensor or database change feed. I also consider subscription ownership, cancellation, and buffering.

### Q2. Does `async` make code run on another thread?

**Answer:** No. `async` and `await` provide asynchronous control flow. A future may represent I/O that progresses without blocking the isolate, but synchronous CPU-heavy work still occupies that isolate. For substantial CPU work I would profile and consider an isolate, accounting for startup and message-transfer overhead.

### Q3. How do you run independent asynchronous operations efficiently?

**Answer:** Start both operations before awaiting either, then join their results. That allows their I/O to overlap. I still need to define partial-failure behavior and whether one operation should be canceled if the other fails; starting futures together does not guarantee cancellation.

### Q4. What is an isolate and why does it help Flutter responsiveness?

**Answer:** An isolate has its own memory and event loop and communicates through messages. A CPU-intensive synchronous task on the UI isolate can delay frames; moving suitable work to another isolate can keep the UI isolate responsive. It is not free, so I profile and use it for sufficiently expensive work with sendable inputs and results.

### Q5. What should you consider when listening to a stream?

**Answer:** Whether it is single-subscription or broadcast, who owns the subscription, how errors and completion are handled, and when cancellation occurs. For fast producers, I also consider buffering and whether the source can respond to pause or cancellation.

### Q6. When would you use a sealed class instead of an enum?

**Answer:** An enum is ideal for a finite set of simple values. A sealed hierarchy is useful when each alternative has different associated data or behavior while still allowing exhaustive handling. For example, loading, success-with-data, and failure-with-error are clearer as distinct variants than as several booleans that can contradict one another.

### Q7. What problem do generics solve?

**Answer:** They let reusable code preserve type information and catch invalid use at compile time. A `Repository<User>` can return users without forcing callers to cast from `dynamic`. Bounds can express the capabilities a generic algorithm requires.

## 12. Exercises

1. Implement a generic `Result<T, E>` using sealed variants. Make invalid combinations impossible and write an exhaustive formatter.
2. Given three independent repository calls, run them concurrently and explain what should happen if one fails.
3. Convert a callback-based event source into a stream. Define how the stream closes and how resources are cleaned up.
4. Write an async stream that emits progress and a final result. Explain how the consumer cancels it.
5. Identify a CPU-heavy operation in an example app. Propose a benchmark/profile experiment before and after using an isolate; do not assume offloading is beneficial without measurement.
6. Use a record for a temporary return value, then decide whether a named class is more appropriate for a public API.

## 13. Summary checklist

- [ ] Use generics to preserve type safety and express constraints.
- [ ] Know when records, patterns, sealed types, and class modifiers improve an API.
- [ ] Explain `Future`, `async`/`await`, and concurrent versus parallel execution.
- [ ] Handle asynchronous errors and intentionally manage unawaited work.
- [ ] Own and cancel stream subscriptions; reason about event delivery and buffering.
- [ ] Explain isolate memory boundaries, message passing, and overhead.
- [ ] Understand why microtasks are not a substitute for frame scheduling.
- [ ] Use the repository's SDK constraints, formatter, analyzer, and test commands.

## Related material

- [Dart fundamentals](01-dart-fundamentals.md)
- [Interview roadmap](00-interview-roadmap.md)
- Flutter-specific asynchronous UI lifecycle and state patterns are discussed in [Flutter fundamentals](03-flutter-fundamentals-and-widget-system.md) and [state management](05-state-management-and-data-flow.md), with testing guidance in [testing and quality engineering](10-testing-and-quality-engineering.md).
- [Official references](references.md)
