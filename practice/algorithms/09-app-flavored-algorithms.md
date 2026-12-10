# Problem Set 09 — App-Flavored Algorithms

> **Tags:** LRU cache, stable page merge, debounce, throttle, retry/backoff, async race suppression  
> **Recommended time:** 90–120 minutes for all five exercises.  
> **Production reminder:** A correct algorithm still needs lifecycle, privacy, retry-safety, and ownership policies. These samples define small contracts; they do not replace an app's repository, query cache, transport cancellation, or observability design.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project; timer tests should use fake time (for example, a fake-async test harness) rather than real sleeps.

## Problem 1 — LRU cache with a fixed capacity

**Difficulty:** Medium  
**Pattern:** Hash map + recency ordering

### Prompt

Implement a least-recently-used cache with positive fixed capacity. `get(key)` returns a value and marks it most recently used; a missing key returns `null`. `put(key, value)` inserts or updates and evicts the least recently used entry when over capacity. Values are non-null; keys obey stable `==`/`hashCode` while stored.

### Hints

1. A map provides lookup, but you also need a way to order entries by recency.
2. On access/update, remove and reinsert the entry at the newest end.
3. The oldest entry is the first map key; evict it when capacity is exceeded.

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:collection';

class LruCache<K, V extends Object> {
  LruCache(this.capacity) : _entries = LinkedHashMap<K, V>() {
    if (capacity <= 0) {
      throw ArgumentError.value(capacity, 'capacity', 'Must be positive');
    }
  }

  final int capacity;
  final LinkedHashMap<K, V> _entries;

  int get length => _entries.length;

  V? get(K key) {
    if (!_entries.containsKey(key)) return null;
    final value = _entries.remove(key)!;
    _entries[key] = value;
    return value;
  }

  void put(K key, V value) {
    _entries.remove(key);
    _entries[key] = value;
    if (_entries.length > capacity) {
      _entries.remove(_entries.keys.first);
    }
  }
}
```

The `LinkedHashMap` iteration order is used here as least-recently-used to most-recently-used. Removing then reinserting a key marks it newest. This is an in-memory single-isolate example; it is not a concurrent cache, TTL cache, disk cache, or query-cache policy.

**Baseline:** Keep a list of entries and linearly search/move them on every access: lookup/update/eviction can cost `O(n)`.

**Correctness invariant:** Map keys appear from least recently used to most recently used. A successful `get` and every `put` move the key to the newest position. If capacity is exceeded, removing the first key evicts exactly the least-recently-used entry.

**Complexity:** Expected `O(1)` lookup/update/eviction with hash-map operations; worst-case hash behavior is not guaranteed constant time. Storage is `O(capacity)`.

**Tests:**

```dart
final cache = LruCache<String, int>(2);
cache.put('a', 1);
cache.put('b', 2);
expect(cache.get('a'), 1); // a becomes most recent
cache.put('c', 3); // evicts b
expect(cache.get('b'), isNull);
expect(cache.get('a'), 1);
cache.put('a', 10); // update and promote
expect(cache.get('a'), 10);
expect(cache.length, 2);
```

**Follow-ups:** Add `remove`, `clear`, or resize. Add TTL and explain how expiration is checked/cleaned. Replace `LinkedHashMap` with a map plus doubly linked list for explicit node operations or APIs not supported by insertion ordering. Discuss cache isolation by account/query key and memory limits for large values.

</details>

## Problem 2 — Merge paginated feed pages with stable deduplication

**Difficulty:** Medium  
**Pattern:** Hash map + order-preserving merge

### Prompt

Pages arrive in cursor order and can overlap at page boundaries. Merge them into one list, retaining the first occurrence of each stable item ID and preserving first-seen order. Do not mutate input pages. The same item ID may appear with a changed payload; this contract deliberately keeps the first payload.

### Hints

1. A nested duplicate scan can preserve order but repeats work.
2. Track IDs that have already been emitted.
3. An insertion-ordered map can store identity and payload together.

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:collection';

class FeedItem {
  const FeedItem({required this.id, required this.title});
  final String id;
  final String title;
}

List<FeedItem> mergeFeedPages(Iterable<Iterable<FeedItem>> pages) {
  final firstById = LinkedHashMap<String, FeedItem>();
  for (final page in pages) {
    for (final item in page) {
      firstById.putIfAbsent(item.id, () => item);
    }
  }
  return List<FeedItem>.unmodifiable(firstById.values);
}
```

**Baseline:** For each incoming item, scan the accumulated output for the same ID: `O(N²)` worst-case work.

**Correctness:** Pages and items are visited in their defined order. The map inserts an ID only at its first occurrence, so each ID contributes one value and insertion order matches first-seen order. `putIfAbsent` preserves the first payload by contract.

**Complexity:** Expected `O(N)` time and `O(U)` space for `N` total items and `U` unique IDs, subject to hash behavior.

**Tests:**

```dart
final merged = mergeFeedPages([
  [const FeedItem(id: 'a', title: 'A'), const FeedItem(id: 'b', title: 'B')],
  [const FeedItem(id: 'b', title: 'stale B'), const FeedItem(id: 'c', title: 'C')],
]);
expect(merged.map((item) => item.id).toList(), ['a', 'b', 'c']);
expect(merged[1].title, 'B'); // first payload wins
expect(mergeFeedPages([]), isEmpty);
```

**Follow-ups:** Latest payload wins while preserving first-seen position. Merge server sort order when updates can change ranking. Support page replacement/invalidation instead of append-only cursor pages. Add account/locale/filter context to query identity so results from different scopes cannot mix.

</details>

## Problem 3 — Debounce versus throttle

**Difficulty:** Medium  
**Pattern:** Timer lifecycle / event-rate control

### Prompt

Implement two small utilities:

- a **trailing debounce** runs only after calls stop for a duration;
- a **leading throttle** runs immediately on the first call, then ignores calls until an interval elapses.

Both must support cancellation/disposal. This contract does not provide a trailing call for throttle.

### Hints

1. Debounce replaces the pending timer on every call.
2. Throttle sets its gate before invoking the callback, then opens the gate after a timer.
3. Neither utility cancels an async request that its callback already started.

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:async';

class Debouncer {
  Debouncer(this.delay) {
    if (delay < Duration.zero) throw ArgumentError.value(delay, 'delay');
  }

  final Duration delay;
  Timer? _timer;
  bool _disposed = false;

  void run(void Function() action) {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      if (!_disposed) action();
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    cancel();
  }
}

class LeadingThrottle {
  LeadingThrottle(this.interval) {
    if (interval <= Duration.zero) {
      throw ArgumentError.value(interval, 'interval', 'Must be positive');
    }
  }

  final Duration interval;
  Timer? _timer;
  bool _ready = true;
  bool _disposed = false;

  void run(void Function() action) {
    if (_disposed || !_ready) return;
    _ready = false;
    _timer = Timer(interval, () {
      _timer = null;
      if (!_disposed) _ready = true;
    });
    action();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
```

**Behavior comparison:** Debounce waits for a quiet period, useful for search input. Leading throttle emits now and suppresses bursts, useful for repeated taps or scroll events where immediate response is desired. Other throttle contracts may emit the latest trailing value; document which one you implement.

**Correctness/lifecycle:** Every debounce call cancels the previous scheduled callback and installs exactly one new timer. Throttle marks itself unavailable before running user code, preventing a synchronous reentrant call from running again. Disposal prevents future callbacks and releases timers.

**Complexity:** Each call is `O(1)` plus cancellation/scheduling overhead; each utility retains `O(1)` timer state.

**Tests:** Use fake time to assert: multiple debounced calls invoke only the last action after the full quiet interval; cancel/dispose prevents it; throttle's first action is immediate; calls during the interval are ignored; a call after the interval runs again; disposal prevents future actions. Avoid sleeping in wall-clock tests.

**Production caveats:** Timer callbacks run on the owning isolate's event loop and may be delayed under load. Exceptions thrown by an action follow the current Zone/error policy. If the action starts async work, give that work its own cancellation and stale-result policy. Do not use a UI debounce as a correctness or rate-limit boundary; enforce critical limits server-side too.

**Follow-ups:** Implement leading+trailing debounce. Implement a throttle that retains and emits the latest suppressed value. Inject a scheduler/clock to make semantics deterministic and testable.

</details>

## Problem 4 — Bounded retry with exponential backoff and jitter

**Difficulty:** Medium–Advanced  
**Pattern:** Retry policy / bounded exponential schedule

### Prompt

Retry an async operation up to `maxAttempts`, including the initial attempt. Retry only errors accepted by `isRetryable`. Wait with capped exponential backoff and full jitter. Inject wait and randomness so tests are deterministic.

### Hints

1. A retry count must have a finite upper bound.
2. Non-retryable errors and the final failed attempt should preserve the original stack trace.
3. Jitter should be bounded by the current exponential cap; cap growth before it can overflow.

<details>
<summary>Solution and reasoning</summary>

```dart
Future<T> retryWithBackoff<T>({
  required Future<T> Function() operation,
  required bool Function(Object error) isRetryable,
  required Future<void> Function(Duration delay) wait,
  required double Function() randomUnit,
  int maxAttempts = 4,
  Duration baseDelay = const Duration(milliseconds: 200),
  Duration maxDelay = const Duration(seconds: 5),
}) async {
  if (maxAttempts < 1) {
    throw ArgumentError.value(maxAttempts, 'maxAttempts', 'Must be at least 1');
  }
  if (baseDelay <= Duration.zero || maxDelay < baseDelay) {
    throw ArgumentError('Require 0 < baseDelay <= maxDelay');
  }

  var cap = baseDelay;
  for (var attempt = 1; ; attempt++) {
    try {
      return await operation();
    } catch (error, stackTrace) {
      if (attempt >= maxAttempts || !isRetryable(error)) {
        Error.throwWithStackTrace(error, stackTrace);
      }

      final random = randomUnit();
      if (random < 0 || random >= 1) {
        throw ArgumentError.value(random, 'randomUnit', 'Must be in [0, 1)');
      }
      final delay = Duration(
        microseconds: (cap.inMicroseconds * random).floor(),
      );
      await wait(delay);

      if (cap.inMicroseconds >= maxDelay.inMicroseconds ~/ 2) {
        cap = maxDelay;
      } else {
        // This branch proves doubling remains below maxDelay.
        cap = Duration(microseconds: cap.inMicroseconds * 2);
      }
    }
  }
}
```

Full jitter samples a delay between zero and the current cap; different retry strategies use different jitter distributions. Here the cap doubles after each retry but never exceeds `maxDelay`. `maxAttempts` counts the initial attempt.

**Baseline:** Immediate unbounded retries can keep a failing service under load indefinitely and synchronize many clients into a retry storm.

**Correctness/safety:** The operation runs at most `maxAttempts` times. Only retryable errors cause another attempt, and every retry is preceded by a bounded delay. The terminal error is rethrown with its original stack trace.

**Complexity:** At most `maxAttempts` operation calls and `maxAttempts - 1` waits. Runtime is the sum of operation durations and selected delays. State is `O(1)`.

**Tests:** Inject a fake `wait` that records durations and a deterministic `randomUnit`, such as `0.5`. Verify retry call count, cap progression, no wait after final failure, immediate propagation of non-retryable failure, and original exception/stack behavior. Do not sleep in unit tests.

**Production caveats:** Retry safety depends on operation semantics. A timed-out create/payment request may have succeeded remotely; retry only with an idempotency key or server guarantee. Respect `Retry-After` and cancellation/deadlines when supported. Do not retry validation/auth errors blindly, and do not log secrets or raw payloads. Coordinate retries across layers to avoid multiplicative attempts.

**Follow-ups:** Add an overall deadline/cancellation token. Honor server-provided retry delay. Add circuit breaking or retry budgets and explain how each differs from per-request retry.

</details>

## Problem 5 — Apply only the latest async result

**Difficulty:** Medium  
**Pattern:** Generation token / stale-response suppression

### Prompt

A search or filter can start overlapping requests. Ensure only the latest operation may update state. Suppress stale errors as well as stale successes. Invalidate outstanding operations on clear/dispose. The repository may not support cancellation.

### Hints

1. Increment an integer generation for each new operation.
2. Capture the generation before awaiting.
3. Check it immediately before applying a result or error; transport cancellation is a separate optimization.

<details>
<summary>Solution and reasoning</summary>

```dart
class LatestRequest<T extends Object> {
  int _generation = 0;
  bool _disposed = false;

  Future<void> run(
    Future<T> Function() operation, {
    required void Function(T value) onCurrentValue,
    required void Function(Object error, StackTrace stackTrace) onCurrentError,
  }) async {
    if (_disposed) return;
    final requestId = ++_generation;

    late final T value;
    try {
      value = await operation();
    } catch (error, stackTrace) {
      if (!_isCurrent(requestId)) return;
      onCurrentError(error, stackTrace);
      return;
    }

    if (!_isCurrent(requestId)) return;
    onCurrentValue(value);
  }

  void invalidate() => _generation++;

  bool _isCurrent(int requestId) =>
      !_disposed && requestId == _generation;

  void dispose() {
    _disposed = true;
    invalidate();
  }
}
```

The synchronous `onCurrentValue` callback runs immediately after the generation check, before this method returns to its caller. If applying the result itself crosses another async boundary, carry the request ID further and check again at the actual state mutation boundary.

**Baseline:** Let every completion update state; fast older requests can overwrite newer intent. Canceling old work where possible saves resources but does not alone guarantee that late callbacks cannot arrive.

**Correctness invariant:** Only the operation whose captured ID equals the owner's latest generation can invoke either current-result callback. Starting a newer operation or calling `invalidate` changes the generation; disposal also makes every ID non-current.

**Complexity:** `O(1)` state and checks per operation, excluding the operation's own work. This does not stop the underlying future/network request; it only prevents stale state application.

**Tests:** Use `Completer<String>` values. Start request A, then B; complete B first and assert B applies, then complete A and assert state remains B. Repeat with A failing after B starts and assert stale error is ignored. Call `invalidate` or dispose before completion and assert neither callback runs. Verify a current error reaches `onCurrentError`.

**Production caveats:** The owner must live at the correct feature/account scope. Invalidate on query change, sign-out, account switch, and disposal when those events make results inappropriate. Pair with transport cancellation when useful, but keep the generation guard. For shared remote data, define cache keys/freshness separately rather than turning this helper into an accidental query cache.

**Follow-ups:** Allow concurrent independent requests by key (a generation per key). Implement a first-request-wins policy. Explain why a single global generation would incorrectly suppress independent feature requests.

</details>

## App-algorithm review checklist

- [ ] Is cache ordering/eviction correct for update and access?
- [ ] Does pagination define stable ID, ordering, first/latest payload, and account/query scope?
- [ ] Are debounce and throttle semantics named (leading/trailing) and disposed?
- [ ] Is retry bounded, jittered, cancellation-aware, and safe for the operation's idempotency contract?
- [ ] Are stale successes and failures both suppressed at the state-application boundary?
- [ ] Are fake time, deterministic randomness, and controllable futures used in tests?
- [ ] Are memory bounds, privacy, and observability part of the design?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Arrays and hash maps problem set](01-arrays-and-hash-maps.md)
- [Stacks and deques problem set](05-stacks-and-deques.md)
- [Server state and query caching](../../deep-dives/state-management/05-server-state-and-query-caching.md)
- [Advanced Dart concurrency](../../02-dart-advanced-and-concurrency.md)
- [Practice collection index](README.md)
