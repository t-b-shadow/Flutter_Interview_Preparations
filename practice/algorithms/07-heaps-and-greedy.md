# Problem Set 07 — Heaps and Greedy Algorithms

> **Tags:** binary heap, top-k, exchange argument, interval scheduling, reachability  
> **Recommended time:** 60–90 minutes for all four problems.  
> **Key distinction:** A heap is a data structure for repeatedly selecting a priority. A greedy algorithm is a strategy that needs a correctness proof; a priority queue alone does not prove the choices are optimal.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project.

## Problem 1 — Implement a binary min-heap

**Difficulty:** Medium  
**Pattern:** Array-backed complete binary tree

### Prompt

Implement an integer min-heap with `add`, `minimum`, and `removeMinimum`. `minimum` and `removeMinimum` throw `StateError` when empty. Duplicates are allowed.

### Hints

1. Store a complete binary tree in a list: for index `i`, parent is `(i - 1) ~/ 2`, children are `2 * i + 1` and `2 * i + 2`.
2. Insert at the end and sift upward while the heap property is violated.
3. To remove the minimum, replace the root with the last item and sift downward.

<details>
<summary>Solution and reasoning</summary>

```dart
class IntMinHeap {
  final _items = <int>[];

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;

  int get minimum {
    if (_items.isEmpty) throw StateError('Heap is empty');
    return _items.first;
  }

  void add(int value) {
    _items.add(value);
    _siftUp(_items.length - 1);
  }

  int removeMinimum() {
    if (_items.isEmpty) throw StateError('Heap is empty');
    final result = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      _siftDown(0);
    }
    return result;
  }

  void _siftUp(int child) {
    while (child > 0) {
      final parent = (child - 1) ~/ 2;
      if (_items[parent] <= _items[child]) return;
      _swap(parent, child);
      child = parent;
    }
  }

  void _siftDown(int parent) {
    while (true) {
      final left = 2 * parent + 1;
      if (left >= _items.length) return;
      final right = left + 1;
      var smallerChild = left;
      if (right < _items.length && _items[right] < _items[left]) {
        smallerChild = right;
      }
      if (_items[parent] <= _items[smallerChild]) return;
      _swap(parent, smallerChild);
      parent = smallerChild;
    }
  }

  void _swap(int first, int second) {
    final value = _items[first];
    _items[first] = _items[second];
    _items[second] = value;
  }
}
```

**Invariant:** The list represents a complete binary tree, and each parent value is no greater than either child. It does not need to be fully sorted; only the root is guaranteed to be the minimum.

**Correctness:** Adding at the end preserves completeness. Sifting up restores parent ordering along the inserted node's path; all other parent-child relations remain unchanged. Removing the root and moving the last item to index zero preserves completeness. Sifting down swaps it with the smaller child until the local heap property holds, restoring the invariant everywhere.

**Complexity:** `minimum` is `O(1)`. `add` and `removeMinimum` are `O(log n)` because each sift traverses at most the tree height. Storage is `O(n)`.

**Tests:**

```dart
final heap = IntMinHeap();
expect(heap.isEmpty, isTrue);
expect(() => heap.minimum, throwsStateError);
expect(() => heap.removeMinimum(), throwsStateError);
heap.add(5);
heap.add(1);
heap.add(3);
heap.add(1);
expect(heap.minimum, 1);
final removed = <int>[];
while (!heap.isEmpty) {
  removed.add(heap.removeMinimum());
}
expect(removed, [1, 1, 3, 5]);
```

In production, prefer a maintained priority-queue implementation unless custom heap behavior is necessary.

**Follow-ups:** Implement a max-heap via reversed comparison. Build a heap from `n` values in `O(n)` using bottom-up heapify and prove why it is linear rather than `O(n log n)`. Add `replaceMinimum` or arbitrary deletion and analyze its cost.

</details>

## Problem 2 — Kth largest value using a size-k min-heap

**Difficulty:** Medium  
**Pattern:** Top-k selection

### Prompt

Return the kth largest element of a non-empty integer list. Duplicates count as separate elements: for `[5, 5, 1]`, the second largest is `5`. Require `1 <= k <= values.length`. Input may be in any order and must not be mutated.

Use `IntMinHeap` from Problem 1.

### Hints

1. Sorting descending solves it in `O(n log n)`.
2. Keep only the `k` largest values seen so far in a min-heap.
3. The heap root is the smallest among those retained values.

<details>
<summary>Solution and reasoning</summary>

```dart
int kthLargest(List<int> values, int k) {
  if (k < 1 || k > values.length) {
    throw ArgumentError.value(k, 'k', 'Must be between 1 and values.length');
  }

  final largest = IntMinHeap();
  for (final value in values) {
    if (largest.length < k) {
      largest.add(value);
    } else if (value > largest.minimum) {
      largest.removeMinimum();
      largest.add(value);
    }
  }
  return largest.minimum;
}
```

**Invariant:** After processing each prefix, the heap contains the largest `min(k, prefixLength)` values from that prefix, including duplicate occurrences. Once it has size `k`, its minimum is the kth largest among all values seen so far.

**Correctness:** If the heap is not full, every processed value belongs to the retained top-k prefix. Once full, any new value no greater than the root cannot be among the largest `k` because at least `k` retained values are already at least as large. A greater value replaces the smallest retained value, preserving exactly the top-k multiset. At the end, the smallest retained value is rank `k` in descending order.

**Complexity:** `O(n log k)` time and `O(k)` auxiliary space. Sorting a copy is `O(n log n)` time and `O(n)` storage; it may be simpler or faster for small inputs or when sorted output is also needed.

**Tests:**

```dart
expect(kthLargest([3, 2, 1, 5, 6, 4], 2), 5);
expect(kthLargest([5, 5, 1], 2), 5);
expect(kthLargest([-4, -1, -7], 3), -7);
expect(() => kthLargest([], 1), throwsArgumentError);
expect(() => kthLargest([1, 2], 0), throwsArgumentError);
```

**Follow-ups:** Return the top `k` values sorted. Find kth smallest. For repeated queries on an unchanged collection, compare preprocessing/indexing strategies. For a single kth query, randomized quickselect has expected linear time but worse worst-case behavior and different mutation/implementation trade-offs.

</details>

## Problem 3 — Select the maximum number of non-overlapping activities

**Difficulty:** Medium  
**Pattern:** Greedy interval scheduling / exchange argument

### Prompt

Given activities with start/end times and unique IDs, choose a maximum-size subset with no overlap. Activities are half-open intervals `[start, end)`, require `start < end`, and an activity beginning exactly when another ends is compatible. Return any maximum-size valid selection; do not mutate input.

### Hints

1. Sorting by start time is tempting, but which choice leaves the most time for later activities?
2. Consider selecting the compatible activity with the earliest finish.
3. Prove the choice by replacing the first activity in an optimal solution.

<details>
<summary>Solution and reasoning</summary>

```dart
class Activity {
  const Activity({required this.id, required this.start, required this.end});

  final String id;
  final int start;
  final int end;
}

List<Activity> selectMaximumActivities(List<Activity> activities) {
  for (final activity in activities) {
    if (activity.start >= activity.end) {
      throw ArgumentError('Activities must have start < end');
    }
  }

  final ordered = List<Activity>.of(activities)
    ..sort((a, b) {
      final byEnd = a.end.compareTo(b.end);
      if (byEnd != 0) return byEnd;
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return a.id.compareTo(b.id);
    });

  final selected = <Activity>[];
  int? lastEnd;
  for (final activity in ordered) {
    if (lastEnd == null || activity.start >= lastEnd) {
      selected.add(activity);
      lastEnd = activity.end;
    }
  }
  return selected;
}
```

**Baseline:** Try every subset and check pairwise compatibility. There are `2^n` subsets before compatibility-check costs.

**Greedy proof (exchange argument):** Let `g` be the compatible activity with earliest finish. In any optimal schedule, let `a` be its first activity. Since `g` finishes no later than `a`, replacing `a` with `g` cannot conflict with any later activity in that optimal schedule. Thus an optimal solution exists that starts with `g`. Apply the same argument to the activities beginning after `g` ends. The greedy choice is therefore optimal at each step.

**Complexity:** Sorting `O(n log n)`, scan `O(n)`, and sorted copy/result storage `O(n)`.

**Tests:**

```dart
final chosen = selectMaximumActivities([
  const Activity(id: 'a', start: 1, end: 4),
  const Activity(id: 'b', start: 3, end: 5),
  const Activity(id: 'c', start: 0, end: 6),
  const Activity(id: 'd', start: 5, end: 7),
  const Activity(id: 'e', start: 8, end: 9),
  const Activity(id: 'f', start: 5, end: 9),
]);
expect(chosen.map((activity) => activity.id).toList(), ['a', 'd', 'e']);
expect(selectMaximumActivities([]), isEmpty);
```

The exact chosen IDs can vary among equally optimal schedules if tie rules change; verify pairwise non-overlap and optimal count when the prompt accepts any maximum solution.

**Follow-ups:** Maximize total value instead of count—earliest-finish greedy is no longer sufficient; weighted interval scheduling uses dynamic programming. Add setup/cleanup buffers between activities. Explain why sorting by earliest start can be suboptimal.

</details>

## Problem 4 — Can you reach the final index?

**Difficulty:** Medium  
**Pattern:** Greedy farthest-reachable frontier

### Prompt

Each nonnegative integer gives the maximum forward jump length from that index. Return whether index `values.length - 1` is reachable from index zero. Empty input is false; a one-element list is true. Assume `index + jumpLength` does not overflow.

### Hints

1. Track the furthest index reachable from any position seen so far.
2. If the scan reaches an index beyond that frontier, it cannot be visited.
3. Return as soon as the frontier reaches the final index.

<details>
<summary>Solution and reasoning</summary>

```dart
bool canReachLastIndex(List<int> maximumJumps) {
  if (maximumJumps.isEmpty) return false;
  if (maximumJumps.any((jump) => jump < 0)) {
    throw ArgumentError('Jump lengths must be nonnegative');
  }

  var farthestReachable = 0;
  for (var index = 0; index <= farthestReachable; index++) {
    final reachFromHere = index + maximumJumps[index];
    if (reachFromHere > farthestReachable) {
      farthestReachable = reachFromHere;
    }
    if (farthestReachable >= maximumJumps.length - 1) return true;
  }
  return maximumJumps.length == 1;
}
```

**Baseline:** Model every position as a graph vertex and run reachability traversal, which can require `O(n²)` edges in the worst case. The one-dimensional order allows a compact frontier.

**Correctness:** Initially index zero is reachable. As each reachable index is scanned, every position from that index through its maximum jump is reachable under the rule that any jump length from zero through the maximum is allowed. Thus `farthestReachable` is the rightmost reachable index. If the scan stops before reaching the last index, no path can cross the gap beyond the frontier.

**Complexity:** `O(n)` time and `O(1)` auxiliary space.

**Tests:**

```dart
expect(canReachLastIndex([2, 3, 1, 1, 4]), isTrue);
expect(canReachLastIndex([3, 2, 1, 0, 4]), isFalse);
expect(canReachLastIndex([0]), isTrue);
expect(canReachLastIndex([]), isFalse);
expect(canReachLastIndex([1, 0, 1]), isFalse);
expect(canReachLastIndex([0, 1]), isFalse);
```

**Follow-ups:** Return the minimum number of jumps. The farthest frontier still helps, but you must track BFS-like layers/number of jumps. Return an actual path. Explain what changes if jumps are allowed only to a fixed subset of distances.

</details>

## Greedy decision checklist

Before committing to a greedy algorithm, ask:

- [ ] What exact local choice is being made?
- [ ] Can I prove an optimal solution exists that makes this choice (exchange argument)?
- [ ] Does the remaining subproblem have the same structure after the choice?
- [ ] What assumptions (ordering, positivity, compatibility, available moves) make the proof work?
- [ ] Is a counterexample possible when weights/values/objectives change?
- [ ] Am I confusing a heap-based selection mechanism with a proof of global optimality?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Two pointers and sorting problem set](02-two-pointers-and-sorting.md)
- [Trees and graphs problem set](06-trees-and-graphs.md)
- [Practice collection index](README.md)
