# Problem Set 02 — Two Pointers and Sorting

> **Tags:** sorted arrays, two pointers, merge, intervals, duplicate handling, sorting  
> **Recommended time:** 50–70 minutes for all four problems.  
> **Rule:** For every pointer move, explain why the discarded candidates cannot be part of the answer.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project.

## Problem 1 — Pair sum in a sorted array

**Difficulty:** Easy  
**Pattern:** Converging two pointers

### Prompt

Given a nondecreasing list of integers and a target, return the two distinct zero-based indices whose values sum to the target. Return `null` if no pair exists. Do not mutate the list. Any valid pair is acceptable.

### Clarify

- Is the list already sorted? **Yes, ascending and including duplicates.**
- Are the indices one-based or zero-based? **Zero-based.**
- May the same element be reused? **No; require `left < right`.**

### Hints

1. A hash map also works, but does not use the sorted precondition.
2. Start at both ends. If the sum is too small, which side can move toward a larger value?
3. State why moving the other pointer in that case cannot fix the sum.

<details>
<summary>Solution and reasoning</summary>

```dart
List<int>? sortedPairSumIndices(List<int> sorted, int target) {
  var left = 0;
  var right = sorted.length - 1;

  while (left < right) {
    final sum = sorted[left] + sorted[right];
    if (sum == target) return [left, right];
    if (sum < target) {
      left++;
    } else {
      right--;
    }
  }
  return null;
}
```

**Baseline:** Check all index pairs: `O(n²)` time, `O(1)` auxiliary space.

**Correctness invariant:** All still-possible solutions are contained between `left` and `right`. If the current sum is too small, keeping `left` and moving `right` left can only keep or reduce the sum because the input is sorted; none of those pairs can reach the target, so discard `left`. If the sum is too large, keeping `right` and moving `left` right can only keep or increase it; discard `right`. A match uses distinct indices because the loop condition is `left < right`.

**Complexity:** `O(n)` time and `O(1)` auxiliary space, excluding the returned two-element list.

**Tests:**

```dart
expect(sortedPairSumIndices([1, 2, 4, 6, 9], 10), [0, 4]);
expect(sortedPairSumIndices([1, 2, 4, 6, 9], 8), [1, 3]);
expect(sortedPairSumIndices([3, 3], 6), [0, 1]);
expect(sortedPairSumIndices([4], 8), isNull);
expect(sortedPairSumIndices([], 0), isNull);
expect(sortedPairSumIndices([-5, -2, 0, 3], -2), [0, 3]);
```

If any pair is acceptable, a robust test checks that indices are distinct, in range, and sum to target rather than requiring one exact pair.

**Follow-ups:** Return values instead of indices. Return all unique value pairs. What changes if the input is unsorted and original indices matter? Discuss sorting a copy plus carrying original indices versus expected-`O(n)` hash lookup.

</details>

## Problem 2 — Merge two sorted lists

**Difficulty:** Easy–Medium  
**Pattern:** Two pointers / merge step

### Prompt

Given two ascending integer lists, return one ascending list containing all values, including duplicates. Do not mutate either input. For equal values, take from the left list first; although values are indistinguishable here, make the tie policy explicit because it matters for records.

### Hints

1. Repeatedly choose the smaller current head.
2. Advance only the pointer for the value you emitted.
3. Once one input is exhausted, append the remainder of the other input.

<details>
<summary>Solution and reasoning</summary>

```dart
List<int> mergeSorted(List<int> left, List<int> right) {
  final merged = <int>[];
  var i = 0;
  var j = 0;

  while (i < left.length && j < right.length) {
    if (left[i] <= right[j]) {
      merged.add(left[i++]);
    } else {
      merged.add(right[j++]);
    }
  }
  while (i < left.length) {
    merged.add(left[i++]);
  }
  while (j < right.length) {
    merged.add(right[j++]);
  }
  return merged;
}
```

**Baseline:** Concatenate and sort: typically `O((m+n) log(m+n))` time, with storage for the combined list, and it ignores the fact the inputs are already sorted.

**Correctness:** At each main-loop boundary, `merged` contains the smallest `i + j` input values in sorted order. The next smallest remaining value must be one of the two current heads; emit the smaller and advance its source. Once a source is exhausted, every remaining value in the other source is already ordered and no longer competes with another head.

**Complexity:** `O(m+n)` time and `O(m+n)` output space. Apart from the output, pointer state is `O(1)`.

**Tests:**

```dart
expect(mergeSorted([1, 4, 8], [2, 3, 9]), [1, 2, 3, 4, 8, 9]);
expect(mergeSorted([], [1, 1]), [1, 1]);
expect(mergeSorted([2, 2], [2]), [2, 2, 2]);
expect(mergeSorted([], []), isEmpty);
```

For records with an identity field, test that equal sort keys preserve the specified source/tie order—not just that the numeric keys are sorted.

**Follow-ups:** Merge `k` sorted lists (a min-heap commonly gives `O(N log k)`). Merge into a preallocated destination when the first input has spare capacity. Merge pages where boundary IDs may overlap; define de-duplication separately from sorting.

</details>

## Problem 3 — Merge overlapping closed intervals

**Difficulty:** Medium  
**Pattern:** Sort + greedy scan

### Prompt

Given intervals `[start, end]` with `start <= end`, merge all intervals that overlap and return them sorted by start. Inputs are closed intervals, so `[1, 3]` and `[3, 5]` overlap. Do not mutate the input list.

### Clarify

- Are endpoints inclusive? **Yes.** Thus overlap is `next.start <= current.end`.
- Are zero-length intervals allowed? **Yes.**
- Must the input's order be preserved? **No; output is sorted by start.**

### Hints

1. Why does an arbitrary input order make local merging difficult?
2. Sort by start, then compare each interval only to the last output interval.
3. If overlapping, extend the output end to the maximum of the two ends.

<details>
<summary>Solution and reasoning</summary>

```dart
class Interval {
  const Interval(this.start, this.end);

  final int start;
  final int end;
}

List<Interval> mergeIntervals(List<Interval> intervals) {
  if (intervals.isEmpty) return const [];

  final sorted = List<Interval>.of(intervals)
    ..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.end.compareTo(b.end);
    });

  final merged = <Interval>[];
  var currentStart = sorted.first.start;
  var currentEnd = sorted.first.end;

  for (final next in sorted.skip(1)) {
    if (next.start <= currentEnd) {
      if (next.end > currentEnd) currentEnd = next.end;
    } else {
      merged.add(Interval(currentStart, currentEnd));
      currentStart = next.start;
      currentEnd = next.end;
    }
  }
  merged.add(Interval(currentStart, currentEnd));
  return merged;
}
```

The sorted copy means the caller's list order is unchanged. `Interval` itself is immutable, so sharing its instances in the copy is safe.

**Baseline:** Compare every pair and repeatedly merge/restart until no overlaps remain. This is more complex and can be quadratic or worse depending on implementation.

**Correctness:** After sorting, intervals are visited by nondecreasing start. `currentStart..currentEnd` represents the merged union of the current overlapping run. If `next.start <= currentEnd`, it intersects the current closed interval, so replacing the end by `max(currentEnd, next.end)` preserves the union. Otherwise, no later interval can overlap the completed interval because later starts are at least `next.start`; emit it and begin a new run.

**Complexity:** `O(n log n)` time for sorting plus `O(n)` scan; `O(n)` additional storage for the sorted copy and output. If input mutation is permitted, sorting in place can avoid the explicit input copy, but that changes the function contract.

**Tests:**

```dart
List<(int, int)> pairs(List<Interval> values) =>
    values.map((value) => (value.start, value.end)).toList();

expect(
  pairs(mergeIntervals([
    const Interval(1, 3),
    const Interval(2, 6),
    const Interval(8, 10),
    const Interval(15, 18),
  ])),
  [(1, 6), (8, 10), (15, 18)],
);
expect(
  pairs(mergeIntervals([const Interval(1, 3), const Interval(3, 5)])),
  [(1, 5)],
);
expect(pairs(mergeIntervals([])), isEmpty);
expect(
  pairs(mergeIntervals([const Interval(2, 2), const Interval(2, 2)])),
  [(2, 2)],
);
```

**Follow-ups:** Change to half-open intervals `[start, end)` where touching intervals do not overlap (`next.start < currentEnd`). Return the number of disjoint intervals. Merge time windows that carry metadata and specify how conflicting metadata combines. Preserve original order among equal starts if the product contract requires it; do not rely on sort stability implicitly.

</details>

## Problem 4 — Three Sum: unique value triplets

**Difficulty:** Medium–Advanced  
**Pattern:** Sort + fixed anchor + two pointers + duplicate skipping

### Prompt

Given an integer list, return every unique triplet of values whose sum is zero. Triplets are unique by values, not by input indices. Output order may be any order. Do not mutate the input.

### Clarify

- May input contain duplicates? **Yes.**
- Can the same element position be used twice? **No; use three distinct positions.**
- Is a triplet with the same value repeated valid? **Yes, if there are enough occurrences**, such as `[-1, -1, 2]`.

### Hints

1. Sorting gives an ordered search space and makes duplicate values adjacent.
2. Fix one value; solve a two-sum problem in the suffix.
3. After a match, move both pointers and skip equal values to avoid duplicate output.

<details>
<summary>Solution and reasoning</summary>

```dart
List<List<int>> threeSumZero(List<int> values) {
  final sorted = List<int>.of(values)..sort();
  final result = <List<int>>[];

  for (var anchor = 0; anchor < sorted.length - 2; anchor++) {
    if (anchor > 0 && sorted[anchor] == sorted[anchor - 1]) continue;

    var left = anchor + 1;
    var right = sorted.length - 1;
    while (left < right) {
      final sum = sorted[anchor] + sorted[left] + sorted[right];
      if (sum == 0) {
        result.add([sorted[anchor], sorted[left], sorted[right]]);
        left++;
        right--;
        while (left < right && sorted[left] == sorted[left - 1]) {
          left++;
        }
        while (left < right && sorted[right] == sorted[right + 1]) {
          right--;
        }
      } else if (sum < 0) {
        left++;
      } else {
        right--;
      }
    }
  }
  return result;
}
```

**Baseline:** Enumerate all triples: `O(n³)` time; use a set of canonicalized triples to deduplicate, adding memory and implementation complexity.

**Correctness:** Sorting allows each fixed anchor to use the pair-sum invariant: if the sum is too small, only increasing the left value can move it toward zero; if too large, decrease the right value. Equal anchors produce the same value-triplets and are skipped. After recording a match, skipping repeated left/right values prevents emitting the same value combination again. Pointers move inward, so selected positions remain distinct.

**Complexity:** Sorting costs `O(n log n)`; the anchor loop and two-pointer scans cost `O(n²)`, for `O(n²)` total time. The sorted copy uses `O(n)` space; output uses `O(k)` space for `k` triplets. No additional set is required.

**Tests:**

```dart
expect(
  threeSumZero([-1, 0, 1, 2, -1, -4]),
  [[-1, -1, 2], [-1, 0, 1]],
);
expect(threeSumZero([0, 0, 0, 0]), [[0, 0, 0]]);
expect(threeSumZero([1, 2, -2, -1]), isEmpty);
expect(threeSumZero([]), isEmpty);
```

The exact output ordering here follows this implementation; if order is unspecified, canonicalize/sort results in the test before comparing. State whether addition can overflow under the problem constraints.

**Follow-ups:** Generalize target from zero. Return unique index triplets instead of value triplets. Prune anchors when the smallest/largest possible sums cannot reach target. Compare `O(n²)` time against a hash-based approach and explain duplicate handling.

</details>

## Review prompts

1. For each algorithm, name the property that makes its pointer move safe.
2. Which solutions sort a copy? Account for that copy in both mutation policy and space complexity.
3. What exactly changes between closed and half-open interval overlap?
4. Why must Three Sum skip duplicates at the anchor and after a match?
5. When do ties require an explicit stable-order policy?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Arrays and hash maps problem set](01-arrays-and-hash-maps.md)
- [Practice collection index](README.md)
