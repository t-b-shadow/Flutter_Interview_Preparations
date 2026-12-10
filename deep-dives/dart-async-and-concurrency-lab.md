# Deep Dive — Dart Async and Concurrency Lab

> **Goal:** Reason precisely about asynchronous ordering, failures, subscriptions, cancellation, backpressure, and isolate boundaries. `async`/`await` is syntax for asynchronous control flow; it does not by itself create parallel CPU work or cancel operations.

> **Prerequisites:** [Advanced Dart and concurrency](../02-dart-advanced-and-concurrency.md), [State-management comparison lab](state-management/06-state-management-comparison-lab.md), and [App-flavored algorithms](../practice/algorithms/09-app-flavored-algorithms.md).

## 1. Three different kinds of work

| Work | Typical Dart mechanism | What it does not imply |
| --- | --- | --- |
| Asynchronous I/O | `Future`, `Stream`, platform/network client | Does not move CPU work off the current isolate |
| Concurrent async operations | Start multiple futures before awaiting | Does not guarantee parallel CPU execution or cancel siblings on failure |
| CPU parallelism | Isolates on supported platforms | Does not share mutable heap state or make transfer/setup free |

A `Future<T>` represents one eventual value or error. A `Stream<T>` represents a sequence of values/errors and possibly completion. Neither type automatically specifies cancellation of the underlying operation; that belongs to the producer/client contract.

## 2. Event loop, event queue, and microtask queue

Each isolate has its own event loop. Synchronous code runs to completion before queued work runs. Microtasks are processed before the next event, and event callbacks provide opportunities for other queued work. Repeatedly scheduling microtasks can starve event processing.

```dart
import 'dart:async';

void main() {
  print('A: synchronous start');
  scheduleMicrotask(() => print('C: microtask'));
  Future<void>(() => print('D: event-queued future'));
  print('B: synchronous end');
}
```

For this simple example, output is:

```text
A: synchronous start
B: synchronous end
C: microtask
D: event-queued future
```

The useful distinction is **when a callback becomes eligible**, not a promise that a particular callback runs after a Flutter frame. Frame scheduling is a Flutter scheduler concern, not equivalent to “next microtask” or “next event.” Avoid depending on incidental ordering across unrelated timers, platform callbacks, and frame callbacks.

### `Future.microtask`, `Future(...)`, and `scheduleMicrotask`

- `scheduleMicrotask` schedules a callback in the current isolate's microtask queue.
- `Future.microtask` creates a future whose computation is scheduled as a microtask.
- `Future(() { ... })` schedules its computation as an event-queue task.
- `Future.value(value)` is already completed; registering continuations still follows Future scheduling semantics rather than synchronously invoking arbitrary listeners inline.

Use these mechanisms to satisfy a specific scheduling contract or integrate with an API—not as a generic substitute for understanding lifecycle/frame boundaries.

## 3. `await` sequencing, concurrency, and joining

These two functions have different request timing:

```dart
Future<Dashboard> sequential(Repository repository) async {
  final account = await repository.loadAccount();
  final feed = await repository.loadFeed();
  return Dashboard(account: account, feed: feed);
}

Future<Dashboard> concurrent(Repository repository) async {
  final accountFuture = repository.loadAccount();
  final feedFuture = repository.loadFeed();
  final account = await accountFuture;
  final feed = await feedFuture;
  return Dashboard(account: account, feed: feed);
}
```

The first waits for account before starting the feed. The second starts both before awaiting and is appropriate only if they are independent. It may reduce wall-clock latency, but it does not use multiple CPU cores merely because both futures are pending.

### `Future.wait`, `Future.any`, and sibling work

`Future.wait` joins a set of futures; its returned values follow input order, not completion order. Its error options affect when an error is exposed, but it does not cancel the remaining operations. `Future.any` completes with the first successful completion or error, but losing futures keep running unless their producers support cancellation.

Before running operations concurrently, decide:

- Are they independent, or does one result determine the next request?
- What happens if one fails after another has succeeded?
- Must all tasks finish, or can remaining work be canceled?
- Are operations idempotent if retried?
- Does the UI need partial results?

If partial success matters, model each result separately rather than letting one aggregate future erase useful successes.

## 4. Errors, zones, and unawaited futures

An exception in an `async` function completes its returned future with an error. Catch around the `await` when the caller intends to handle it:

```dart
Future<User> loadUser(UserRepository repository, String id) async {
  try {
    return await repository.fetch(id);
  } on UserNotFoundException {
    throw const ProfileUnavailableException();
  }
}
```

Without the `await` inside the `try`, a returned future's later error is not caught by that synchronous `try` block:

```dart
Future<User> notCaughtByThisTry(UserRepository repository, String id) {
  try {
    return repository.fetch(id); // Future error occurs after this function returns.
  } on UserNotFoundException {
    throw const ProfileUnavailableException();
  }
}
```

### Zones

A `Zone` carries execution context for asynchronous callbacks. `runZonedGuarded` can observe uncaught asynchronous errors that reach its error handler and is useful for app-level reporting, instrumentation, or test infrastructure. It does not replace catching expected failures at domain boundaries, and it does not make ignored Future errors safe.

```dart
import 'dart:async';

void runWithAsyncErrorBoundary(void Function() startWork) {
  runZonedGuarded(
    startWork,
    (Object error, StackTrace stackTrace) {
      reportUnhandledAsyncError(error, stackTrace);
    },
  );
}
```

`reportUnhandledAsyncError` is an application-specific reporting boundary. Error-zone boundaries have propagation rules: errors do not behave like ordinary values crossing unrelated error zones. Keep zone usage narrow and test it with the same async shape used in production.

### Intentional unawaited work

Detached Futures can outlive the route/controller that started them. If a Future is intentionally not awaited:

- make the ownership and lifetime explicit;
- route errors to a deliberate handler;
- cancel/invalidate owned work when the owner ends;
- avoid capturing large objects or sensitive values unnecessarily.

Dart's `unawaited(future)` documents intentional non-awaiting but does not handle errors or cancel the Future.

## 5. Futures do not provide universal cancellation

Dart's core `Future` interface has no general `cancel()` method. A caller can stop awaiting or ignore a result, but the producer may continue network, file, timer, or CPU work.

Use the API that owns the work:

- `StreamSubscription.cancel()` for a subscription;
- an HTTP client's cancellation token/request handle when available;
- `Timer.cancel()` for a pending timer;
- a cooperative flag/token for code that checks cancellation periodically;
- generation/request IDs to prevent stale results from being applied.

These mechanisms solve different problems. Transport cancellation can reduce wasted work; a generation check protects correctness if cancellation is unsupported or arrives too late.

A conceptual cooperative token:

```dart
class CancellationToken {
  bool _isCancelled = false;
  bool get isCancelled => _isCancelled;

  void cancel() => _isCancelled = true;

  void throwIfCancelled() {
    if (_isCancelled) throw const OperationCancelled();
  }
}

class OperationCancelled implements Exception {
  const OperationCancelled();
}
```

A CPU loop can call `throwIfCancelled()` between chunks. A network adapter must translate the token into the client's own cancellation API if real transport cancellation is required. Merely checking the flag after `await` prevents applying the result but does not stop the request.

## 6. Stream types and subscription ownership

### Single-subscription versus broadcast

- **Single-subscription streams** model one listener/one consumption lifecycle. Listening more than once is an error unless the stream contract says otherwise.
- **Broadcast streams** allow multiple simultaneous listeners, but generally do not replay events to listeners that subscribe later. An event emitted with no active listener may be lost.

Do not convert a source to broadcast merely to silence a second-listener error. Ask whether there should be multiple consumers, replay, buffering, or a shared state/value abstraction instead.

### Own and cancel the subscription

```dart
import 'dart:async';

class PriceWatcher {
  StreamSubscription<Price>? _subscription;

  Future<void> start(Stream<Price> source) async {
    await _subscription?.cancel();
    _subscription = source.listen(
      _onPrice,
      onError: (Object error, StackTrace stackTrace) {
        reportPriceStreamError(error, stackTrace);
      },
      onDone: _onDone,
    );
  }

  void _onPrice(Price price) {
    // Update the owning feature through its state boundary.
  }

  void _onDone() {}

  Future<void> dispose() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }
}
```

`Price`, `reportPriceStreamError`, and the state update are application-specific. `dispose` awaits cancellation completion so cleanup errors/async teardown can be observed. If `start` can be called concurrently, serialize or version those calls so an older cancellation/start sequence cannot replace a newer subscription.

### `await for`, `listen`, and transformations

- `await for` is clear when one async function owns consumption and can end the loop to stop listening.
- `listen` returns a `StreamSubscription`, exposing pause/resume/cancel and explicit callbacks.
- `map`/`where` are synchronous transformations; `asyncMap` maps values through asynchronous work. Check whether ordering/serialization matches the producer/consumer contract before adding concurrent async processing.

A subscription's pause/resume affects the subscription. Whether that slows the source depends on the source/controller honoring pause signals; some sources buffer, and broadcast streams have per-subscription buffering behavior.

## 7. Backpressure and event overload

Backpressure is the problem of a producer emitting faster than a consumer can process. A Dart `Stream` type alone does not guarantee a bounded queue or producer cooperation.

Choose a policy based on the meaning of events:

| Policy | Example | Risk/trade-off |
| --- | --- | --- |
| Pause an aware producer | File/recording source that can stop safely | Producer may not honor pause; platform buffers can still grow |
| Buffer losslessly | Audit events that must all be processed | Memory grows if consumer remains slower |
| Drop oldest/newest | High-rate telemetry where some samples may be discarded | Lost events must be acceptable and documented |
| Keep latest/coalesce | Search text, resize/layout updates, current sensor value | Invalid for events where every transition matters |
| Sample/window | Analytics or visualizations | Adds latency and changes semantics |
| Bound queue and fail/slow producer | Work pipeline with explicit capacity | Requires a backpressure/error protocol |

`StreamController` can receive pause/resume callbacks in suitable designs, but a controller may buffer events while a subscription is paused. Do not call that a bounded queue unless you enforce a bound. For every high-volume stream, state the max backlog, drop/coalesce behavior, and what happens when the consumer errors or cancels.

## 8. Isolates: parallelism, messages, and lifecycle

An isolate has its own memory and event loop. On supported native runtimes, isolates can run CPU work in parallel and communicate by messages; they do not share arbitrary mutable objects. Web targets have different execution capabilities, so do not assume native isolate behavior across every Flutter platform.

Use an isolate when profiling shows CPU-bound work blocks the UI isolate and the work/data transfer justify the setup overhead. Ordinary asynchronous I/O generally does not need an isolate.

```dart
import 'dart:isolate';

int sumSquares(int count) {
  var total = 0;
  for (var value = 0; value < count; value++) {
    total += value * value;
  }
  return total;
}

Future<int> calculateOffMainIsolate(int count) =>
    Isolate.run(() => sumSquares(count));
```

The captured `count` and returned `int` are simple message data. Real closures may capture more state than expected; closure/sendability rules differ across isolate APIs and platforms. Prefer a small, auditable input and output shape and verify current API constraints.

### Isolate design checklist

- Is the work actually CPU-bound and measured to be expensive?
- Is input serialization/copying cheaper than blocking the UI isolate?
- Can the operation be chunked/cooperatively canceled, or must the worker be terminated?
- What is the worker lifetime: one-shot `Isolate.run` or long-lived request/response worker?
- How are errors and stack traces returned to the caller?
- Are inputs/results sendable on every target platform?
- Does the code touch Flutter UI, `BuildContext`, or platform plugins that have isolate-specific constraints?
- What happens if the owning route/account is disposed before the worker replies?

An isolate protects against shared mutable heap races, but you can still have logical races in message ordering and stale-result application.

## 9. Deterministic concurrency testing

Avoid arbitrary sleeps. Make time and completion controllable:

- Use `Completer<T>` to decide the order futures complete.
- Inject a clock/scheduler or use fake time for timers/debounce/backoff.
- Use a controllable `StreamController` to assert data/error/done/cancel behavior.
- Test disposal while work is pending and prove no late state update occurs.
- Test current and stale errors, not only successful results.
- Keep isolate integration tests separate from unit tests; assert results/errors, not wall-clock speed.

Example ordering test shape:

```dart
final first = Completer<String>();
final second = Completer<String>();
final applied = <String>[];

final firstTask = latestRequest.run(
  () => first.future,
  onCurrentValue: applied.add,
  onCurrentError: (error, stackTrace) => failures.add(error),
);
final secondTask = latestRequest.run(
  () => second.future,
  onCurrentValue: applied.add,
  onCurrentError: (error, stackTrace) => failures.add(error),
);

second.complete('new');
await secondTask;
first.complete('old');
await firstTask;
expect(applied, ['new']);
```

`LatestRequest`, `failures`, and test matcher imports come from a feature/test fixture. The important strategy is controlling completion order with completers, not waiting for a guessed duration.

### Stream lifecycle test ideas

- Assert a single-subscription source rejects a second listener where that behavior is part of the contract.
- Verify cancellation prevents subsequent values from reaching the consumer and await cancel completion.
- Verify errors are handled or propagated as intended and completion cleanup runs.
- Pause a subscription and test the producer's actual buffering/pause behavior instead of assuming backpressure.
- Close controllers in test teardown to prevent leaks and hanging tests.

## 10. Common async/concurrency mistakes

1. Assuming `async` means parallel CPU execution.
2. Awaiting independent operations sequentially and adding avoidable latency.
3. Starting parallel work without defining partial-failure or sibling-cancellation behavior.
4. Assuming `Future.wait`/`Future.any` cancels losing operations.
5. Forgetting an intentionally detached Future can fail or outlive its owner; `unawaited` is documentation, not error handling.
6. Treating `Future` as universally cancelable.
7. Assuming broadcast streams replay earlier events or buffer without limit.
8. Pausing a stream and assuming the producer stopped rather than buffered.
9. Ignoring subscription cancellation completion and teardown errors.
10. Moving small/I/O work to an isolate without measuring transfer/startup costs.
11. Capturing large or non-sendable state in an isolate closure.
12. Using real sleeps in tests, producing flaky ordering/race coverage.
13. Assuming a microtask means “after build/frame.”
14. Catching async errors outside the `await` that completes with the error.

## 11. Interview questions and model answers

### Q1. Does `await` block the UI isolate?

**Answer:** It suspends the current async function until the Future completes; it does not synchronously block the isolate while asynchronous I/O is pending. CPU-heavy synchronous code before or after the await still blocks that isolate. For measured CPU bottlenecks, consider chunking or an isolate.

### Q2. What is the difference between concurrency and parallelism?

**Answer:** Concurrency is multiple operations making progress over overlapping time, often through async I/O on one isolate. Parallelism means work executes simultaneously on separate execution resources, such as isolates on supported native targets. Starting two Futures does not itself guarantee parallel CPU execution.

### Q3. Does canceling a stream subscription cancel the network request?

**Answer:** It cancels that subscription and notifies the stream source, but whether underlying work stops depends on the producer. The source must honor cancellation or connect it to a client-specific cancellation API. I still guard late results at the state owner.

### Q4. How would you handle a fast stream and slow consumer?

**Answer:** First identify whether every event is lossless. Then choose producer pause, bounded buffering, dropping, coalescing, sampling, or backpressure protocol. I define memory bounds and event-loss semantics and test the actual source; a Stream type alone does not ensure bounded backpressure.

### Q5. When do you use a Zone?

**Answer:** At infrastructure boundaries for uncaught async error reporting, tracing, or test context where propagation semantics are understood. I still catch expected errors where they can be mapped meaningfully and avoid using a zone as a blanket substitute for local ownership/error handling.

### Q6. When do you move work to an isolate?

**Answer:** When profiling identifies CPU-bound work that blocks the UI isolate and the cost of worker startup/data transfer is justified. I keep messages small/sendable, define worker lifecycle and stale-result behavior, and validate target-platform support.

### Q7. How do you test a race condition deterministically?

**Answer:** Use completers or controllable fakes to force the exact completion order, and assert both state and error behavior. For timers, inject fake time. Avoid depending on sleep duration or scheduler luck.

## 12. Exercises

1. Predict the output of examples mixing synchronous prints, `scheduleMicrotask`, `Future.microtask`, `Future(...)`, and `Timer.run`; run them on the declared Dart SDK and explain the ordering.
2. Refactor a sequential dashboard loader to start independent requests concurrently. Test partial failure and verify no assumption that sibling work is canceled.
3. Write a stream owner with `start`, replacement, `pause`, `resume`, `cancel`, and disposal. Test overlapping start calls and cleanup failures.
4. Build a producer-consumer experiment with a slow subscriber. Measure backlog behavior when paused, then implement a bounded or coalescing policy.
5. Add cancellation to a real network request abstraction and a generation guard in its UI owner. Verify both resource cancellation and stale-response protection.
6. Move a measured CPU-heavy pure function into `Isolate.run`; compare duration and memory for small/large inputs across supported targets.
7. Create a long-lived isolate worker protocol with request IDs, responses, error serialization, shutdown, and stale message rejection.
8. Add a `runZonedGuarded` test around an uncaught asynchronous error and compare it with a locally awaited/caught error.
9. Replace timing-based tests with completers/fake time and document which ordering guarantees are contractual.

## Readiness checklist

- [ ] Explain event versus microtask scheduling without equating either to a Flutter frame.
- [ ] Distinguish sequential awaits, concurrent Futures, and isolate parallelism.
- [ ] Describe how aggregate Future errors behave and why sibling operations are not inherently canceled.
- [ ] Own and await cleanup of long-lived stream subscriptions.
- [ ] Explain single-subscription versus broadcast/replay semantics.
- [ ] State a backpressure/buffering/drop policy for high-volume streams.
- [ ] Distinguish canceling interest, canceling a subscription, canceling transport, and ignoring stale results.
- [ ] Describe isolate message/lifecycle/transfer constraints and profile before offloading.
- [ ] Test async ordering with completers, controllable streams, and fake time.

## References

- [Dart concurrency](https://dart.dev/language/concurrency)
- [Dart asynchronous programming](https://dart.dev/libraries/async/async-await)
- [Dart `Future` API](https://api.dart.dev/dart-async/Future-class.html)
- [Dart `Stream` API](https://api.dart.dev/dart-async/Stream-class.html)
- [Dart `StreamSubscription` API](https://api.dart.dev/dart-async/StreamSubscription-class.html)
- [Dart Zones API](https://api.dart.dev/dart-async/Zone-class.html)
- [Dart `Isolate.run` API](https://api.dart.dev/dart-isolate/Isolate/run.html)

## Related material

- [Advanced Dart and concurrency](../02-dart-advanced-and-concurrency.md)
- [State-management comparison lab](state-management/06-state-management-comparison-lab.md)
- [App-flavored algorithms](../practice/algorithms/09-app-flavored-algorithms.md)
- [Expansion roadmap](../plan.md)
