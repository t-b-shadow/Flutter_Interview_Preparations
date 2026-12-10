# Problem Set 04 — Binary Search

> **Tags:** sorted search, lower/upper bound, rotated arrays, monotonic predicates  
> **Recommended time:** 50–70 minutes for all four problems.  
> **Key requirement:** Identify the monotonic property and preserve a precise search invariant. “Use binary search” is not justified merely because an input is large.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project.

## Problem 1 — Exact search in an ascending list

**Difficulty:** Easy  
**Pattern:** Binary search on sorted data

### Prompt

Given an ascending integer list and a target, return any index containing the target, or `-1` if it is absent. Duplicates may exist. Do not mutate the list.

### Clarify

- The input is sorted in nondecreasing order.
- Any matching duplicate index is valid.
- Empty input is valid.

### Hints

1. Compare the target with the middle value.
2. Discard the half that cannot contain the target.
3. Choose inclusive or half-open bounds and keep the loop condition consistent with them.

<details>
<summary>Solution and reasoning</summary>

```dart
int binarySearchIndex(List<int> sorted, int target) {
  var low = 0;
  var high = sorted.length; // half-open range [low, high)

  while (low < high) {
    final middle = low + (high - low) ~/ 2;
    final value = sorted[middle];
    if (value == target) return middle;
    if (value < target) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return -1;
}
```

**Baseline:** Linear scan in `O(n)` time and `O(1)` auxiliary space. It may be preferable if the data is unsorted and searched only once; sorting just to make one lookup can cost more and changes ordering semantics.

**Invariant:** If a target exists, an occurrence remains inside `[low, high)`. When `sorted[middle] < target`, every element through `middle` is too small, so set `low = middle + 1`. When the middle value is too large, it and every later value can be excluded, so set `high = middle`. The interval shrinks until it is empty or a match is found.

**Complexity:** `O(log n)` time and `O(1)` auxiliary space.

**Tests:**

```dart
expect(binarySearchIndex([1, 3, 5, 7], 5), 2);
expect(binarySearchIndex([1, 3, 5, 7], 6), -1);
expect(binarySearchIndex([], 1), -1);
expect(binarySearchIndex([4], 4), 0);
expect([0, 1, 2].contains(binarySearchIndex([2, 2, 2], 2)), isTrue);
```

For the duplicate case, do not assert which matching index is returned.

**Follow-ups:** Search descending input using a comparator. Return first/last duplicate index. Search a linked list—why does midpoint access remove binary search's usual advantage?

</details>

## Problem 2 — Lower bound, upper bound, and duplicate count

**Difficulty:** Medium  
**Pattern:** Boundary search

### Prompt

For an ascending integer list, implement:

- `lowerBound`: first index whose value is `>= target`;
- `upperBound`: first index whose value is `> target`;
- `countEqual`: number of occurrences of target.

Both bounds may equal `values.length`.

### Hints

1. A boolean “is this element before the boundary?” predicate is monotonic.
2. Use a half-open interval `[low, high)` and move one side even on equality.
3. The target's equal-value range is `[lowerBound, upperBound)`.

<details>
<summary>Solution and reasoning</summary>

```dart
int lowerBound(List<int> values, int target) {
  var low = 0;
  var high = values.length;
  while (low < high) {
    final middle = low + (high - low) ~/ 2;
    if (values[middle] < target) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

int upperBound(List<int> values, int target) {
  var low = 0;
  var high = values.length;
  while (low < high) {
    final middle = low + (high - low) ~/ 2;
    if (values[middle] <= target) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

int countEqual(List<int> values, int target) =>
    upperBound(values, target) - lowerBound(values, target);
```

**Baseline:** Scan all values and count matches: `O(n)` time. This is simplest for one query; boundary search is more useful for sorted data with many queries or when the insertion point itself matters.

**Correctness:** In `lowerBound`, the predicate `value < target` is true for a prefix and false afterward. In `upperBound`, `value <= target` has the same shape. Each loop preserves the boundary in `[low, high)` and reduces its length. The equal values, if any, occupy exactly the indices between the two returned boundaries.

**Complexity:** Each bound is `O(log n)` time and `O(1)` auxiliary space; `countEqual` is still `O(log n)` because it performs two searches.

**Tests:**

```dart
expect(lowerBound([1, 2, 2, 2, 5], 2), 1);
expect(upperBound([1, 2, 2, 2, 5], 2), 4);
expect(countEqual([1, 2, 2, 2, 5], 2), 3);
expect(lowerBound([1, 4, 7], 0), 0);
expect(upperBound([1, 4, 7], 8), 3);
expect(countEqual([], 2), 0);
```

**Follow-ups:** Find the first value greater than or equal to a threshold in a stream snapshot. Implement floor/ceil. Generalize to a monotonic predicate and prove the predicate is monotonic.

</details>

## Problem 3 — Search a rotated sorted array with distinct values

**Difficulty:** Medium  
**Pattern:** Binary search on a partially ordered array

### Prompt

An ascending list with distinct values has been rotated at an unknown pivot. Return the target index or `-1`. Example: `[4, 5, 6, 1, 2, 3]` is a rotation of `[1, 2, 3, 4, 5, 6]`.

### Clarify

- Values are distinct; duplicates change worst-case behavior.
- There is one rotation point, including the possibility of no rotation.
- Do not mutate input.

### Hints

1. At least one side of the midpoint is normally sorted.
2. Check whether the target lies within that sorted side's bounds.
3. Discard the other side; do not compare only against the pivot value.

<details>
<summary>Solution and reasoning</summary>

```dart
int searchRotatedDistinct(List<int> values, int target) {
  var low = 0;
  var high = values.length - 1;

  while (low <= high) {
    final middle = low + (high - low) ~/ 2;
    final middleValue = values[middle];
    if (middleValue == target) return middle;

    if (values[low] <= middleValue) {
      // [low, middle] is sorted.
      if (values[low] <= target && target < middleValue) {
        high = middle - 1;
      } else {
        low = middle + 1;
      }
    } else {
      // [middle, high] is sorted.
      if (middleValue < target && target <= values[high]) {
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
  }
  return -1;
}
```

**Baseline:** Linear scan: `O(n)` time and `O(1)` space.

**Correctness:** At each iteration, the remaining target position is within `[low, high]`. Because values are distinct, at least one side around `middle` is sorted. If the target lies within that side's inclusive/exclusive value bounds, discard the other side; otherwise discard the sorted side. Each iteration removes at least one candidate.

**Complexity:** `O(log n)` time and `O(1)` auxiliary space for distinct values.

**Tests:**

```dart
expect(searchRotatedDistinct([4, 5, 6, 1, 2, 3], 2), 4);
expect(searchRotatedDistinct([4, 5, 6, 1, 2, 3], 5), 1);
expect(searchRotatedDistinct([1, 2, 3, 4], 3), 2);
expect(searchRotatedDistinct([1], 0), -1);
expect(searchRotatedDistinct([], 2), -1);
```

**Follow-ups:** Allow duplicates. When the two endpoint/middle values are equal, it may be impossible to determine which half is sorted; discarding one ambiguous endpoint can make worst-case complexity `O(n)`. Explain rather than claim logarithmic worst case.

</details>

## Problem 4 — Minimum ship capacity within a deadline

**Difficulty:** Medium–Advanced  
**Pattern:** Binary search on a monotonic answer + greedy feasibility check

### Prompt

Packages have positive integer weights and must be shipped in original order. A ship can carry a contiguous sequence each day, with total weight at most its capacity. Given `days >= 1`, find the minimum integer capacity that ships all packages within the given number of days.

Assume the list is non-empty and the sum fits in the supported integer range.

### Hints

1. What are the smallest and largest possible capacities?
2. For a trial capacity, greedily load the current day until the next package would exceed it.
3. If capacity `c` works, does a larger capacity also work? If a capacity fails, what can be ruled out?

<details>
<summary>Solution and reasoning</summary>

```dart
int minimumShipCapacity(List<int> weights, int days) {
  if (weights.isEmpty) {
    throw ArgumentError.value(weights, 'weights', 'Must not be empty');
  }
  if (days <= 0) throw ArgumentError.value(days, 'days', 'Must be positive');
  if (weights.any((weight) => weight <= 0)) {
    throw ArgumentError.value(weights, 'weights', 'Weights must be positive');
  }

  var low = weights.reduce((a, b) => a > b ? a : b);
  var high = weights.fold<int>(0, (sum, weight) => sum + weight);

  bool canShipAt(int capacity) {
    var daysUsed = 1;
    var load = 0;
    for (final weight in weights) {
      if (load + weight > capacity) {
        daysUsed++;
        load = 0;
      }
      load += weight;
      if (daysUsed > days) return false;
    }
    return true;
  }

  while (low < high) {
    final middle = low + (high - low) ~/ 2;
    if (canShipAt(middle)) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  return low;
}
```

**Baseline:** Try every capacity from maximum package weight through total weight and run the feasibility check. That costs `O(n * sum(weights))` in the worst case, which is too large when weights are large.

**Correctness:** Capacity `max(weights)` is the smallest possible lower bound because every package must fit; total weight is always feasible in one day and is an upper bound. Feasibility is monotonic: if a capacity works, any larger capacity can follow the same daily assignments. Binary search therefore finds the first feasible capacity. For each capacity, greedily filling each day maximizes how much of the ordered prefix is shipped that day and minimizes the number of days required.

**Complexity:** Each feasibility check is `O(n)`. Binary search uses `O(log(sum(weights) - max(weights) + 1))` checks, giving `O(n log(sum(weights)))` time and `O(1)` auxiliary space.

**Tests:**

```dart
expect(minimumShipCapacity([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 5), 15);
expect(minimumShipCapacity([3, 2, 2, 4, 1, 4], 3), 6);
expect(minimumShipCapacity([1, 2, 3, 1, 1], 4), 3);
expect(minimumShipCapacity([7], 1), 7);
expect(minimumShipCapacity([1, 1, 1], 3), 1);
```

**Follow-ups:** Return the actual day partition, not just capacity. How would additional constraints such as a maximum number of packages per day change feasibility? Give another monotonic-answer problem and state its feasibility predicate.

</details>

## Binary-search debugging checklist

- [ ] Is the input sorted, or have I proved the predicate is monotonic?
- [ ] Did I choose inclusive `[low, high]` or half-open `[low, high)` bounds consistently?
- [ ] Does every iteration strictly shrink the interval?
- [ ] Is the boundary condition correct for duplicates and insertion points?
- [ ] Can the midpoint or sum bounds overflow under the stated input constraints?
- [ ] For answer search, are lower/upper bounds valid and does feasibility have a proof?
- [ ] Do duplicate values weaken the expected complexity?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Arrays and hash maps problem set](01-arrays-and-hash-maps.md)
- [Two pointers and sorting problem set](02-two-pointers-and-sorting.md)
- [Sliding windows and prefix sums problem set](03-sliding-window-and-prefix-sums.md)
- [Practice collection index](README.md)
