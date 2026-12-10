# Problem Set 03 — Sliding Windows and Prefix Sums

> **Tags:** fixed window, variable window, prefix sums, frequency/earliest-index maps  
> **Recommended time:** 60–80 minutes for all five problems.  
> **Key distinction:** A sliding window relies on what happens when its boundaries move. Negative values often break the monotonic reasoning used by sum-based windows.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project.

## Problem 1 — Maximum sum of a fixed-size window

**Difficulty:** Easy  
**Pattern:** Fixed-size sliding window

### Prompt

Given a list of integers and a window size `k`, return the maximum sum among all contiguous windows of exactly `k` elements. Return `null` when `k <= 0` or `k > values.length`. Values may be negative. Do not mutate input.

### Hints

1. Recompute each window directly as a baseline.
2. Adjacent windows share all but one value.
3. To move the window, subtract the value leaving and add the value entering.

<details>
<summary>Solution and reasoning</summary>

```dart
int? maximumFixedWindowSum(List<int> values, int k) {
  if (k <= 0 || k > values.length) return null;

  var windowSum = 0;
  for (var index = 0; index < k; index++) {
    windowSum += values[index];
  }
  var best = windowSum;

  for (var right = k; right < values.length; right++) {
    windowSum += values[right] - values[right - k];
    if (windowSum > best) best = windowSum;
  }
  return best;
}
```

**Baseline:** Sum every window independently: `O(nk)` time and `O(1)` auxiliary space.

**Invariant:** Before evaluating the window ending at `right`, `windowSum` is the sum of exactly the `k` values from `right-k+1` through `right`. The previous window loses index `right-k` and gains index `right`.

**Complexity:** `O(n)` time and `O(1)` auxiliary space. Initializing the first window costs `O(k)`, then each remaining element is processed once.

**Tests:**

```dart
expect(maximumFixedWindowSum([2, 1, 5, 1, 3, 2], 3), 9);
expect(maximumFixedWindowSum([-5, -2, -8], 1), -2);
expect(maximumFixedWindowSum([1, 2, 3], 3), 6);
expect(maximumFixedWindowSum([1, 2], 0), isNull);
expect(maximumFixedWindowSum([1, 2], 3), isNull);
expect(maximumFixedWindowSum([], 1), isNull);
```

Do not initialize the best sum to zero: all valid windows can be negative.

**Follow-ups:** Return the start index. Return all windows tied for maximum. Compute a moving average as a stream arrives and discuss which previous value must be retained.

</details>

## Problem 2 — Longest substring without repeated Unicode scalar values

**Difficulty:** Medium  
**Pattern:** Variable window + last-seen index

### Prompt

Return the length of the longest contiguous substring with no repeated Unicode scalar values. In this problem, a “character” means a Unicode code point (`rune`), not necessarily a user-perceived grapheme cluster. Do not normalize case or Unicode.

### Hints

1. Use a set to describe valid values in the current window; a simple approach may move the left edge one step at a time.
2. A map from rune to last-seen position can jump the left edge forward.
3. Never move the left edge backward when a rune was last seen before the current window.

<details>
<summary>Solution and reasoning</summary>

```dart
int longestUniqueRuneSubstring(String text) {
  final runes = text.runes.toList(growable: false);
  final lastSeenIndex = <int, int>{};
  var left = 0;
  var longest = 0;

  for (var right = 0; right < runes.length; right++) {
    final previous = lastSeenIndex[runes[right]];
    if (previous != null && previous >= left) {
      left = previous + 1;
    }
    lastSeenIndex[runes[right]] = right;
    final currentLength = right - left + 1;
    if (currentLength > longest) longest = currentLength;
  }
  return longest;
}
```

**Baseline:** For every start index, extend a set until a duplicate is found: worst-case `O(n²)` time and `O(k)` space.

**Invariant:** At each iteration, `[left, right]` contains no repeated rune. If the current rune last appeared inside that window, every valid window ending at `right` must start after its previous occurrence. If the previous occurrence is before `left`, it does not constrain the current window.

**Complexity:** Expected `O(n)` time and `O(u)` space, where `n` is the number of runes and `u` the number of distinct runes. The map's hash behavior is expected, not worst-case guaranteed.

**Tests:**

```dart
expect(longestUniqueRuneSubstring('abcabcbb'), 3);
expect(longestUniqueRuneSubstring('bbbbb'), 1);
expect(longestUniqueRuneSubstring('pwwkew'), 3);
expect(longestUniqueRuneSubstring(''), 0);
expect(longestUniqueRuneSubstring('a🙂b🙂'), 3);
```

The last example treats the emoji as one rune. A grapheme may consist of multiple runes (for example, a base letter plus combining mark or a joined emoji sequence); for UI character limits, use a grapheme-aware policy/package rather than assuming rune length matches what a person sees as one character.

**Follow-ups:** Return the substring/range as well as its length. Explain why repeatedly calling `substring` inside the loop may allocate. Adapt to case-insensitive ASCII text and discuss normalization.

</details>

## Problem 3 — Minimum-length subarray with sum at least target

**Difficulty:** Medium  
**Pattern:** Shrinking sliding window

### Prompt

Given a positive target and a list of **strictly positive** integers, return the length of the shortest non-empty contiguous subarray whose sum is at least the target. Return `0` if none exists. The positivity precondition is essential.

### Hints

1. If the current sum is below target, extend the right boundary.
2. Once it reaches target, try shrinking from the left while it remains valid.
3. Why does this not work for arbitrary negative numbers?

<details>
<summary>Solution and reasoning</summary>

```dart
int minimumSubarrayLengthAtLeast(int target, List<int> values) {
  if (target <= 0) throw ArgumentError.value(target, 'target', 'Must be positive');
  if (values.any((value) => value <= 0)) {
    throw ArgumentError.value(values, 'values', 'Values must be strictly positive');
  }

  var left = 0;
  var sum = 0;
  var best = values.length + 1;

  for (var right = 0; right < values.length; right++) {
    sum += values[right];
    while (sum >= target) {
      final length = right - left + 1;
      if (length < best) best = length;
      sum -= values[left];
      left++;
    }
  }
  return best == values.length + 1 ? 0 : best;
}
```

**Baseline:** Enumerate every start/end pair and compute sums: `O(n³)` naïvely or `O(n²)` with a running sum for each start.

**Why the window works:** All values are positive. Extending the right side can only increase the sum; removing from the left can only decrease it. Once a window is valid, shrink it to find the shortest valid window ending at this right edge. After it becomes invalid, moving right is necessary to restore validity.

**Complexity:** `O(n)` time because each index enters and leaves the window at most once; `O(1)` auxiliary space.

**Tests:**

```dart
expect(minimumSubarrayLengthAtLeast(7, [2, 3, 1, 2, 4, 3]), 2);
expect(minimumSubarrayLengthAtLeast(4, [1, 4, 4]), 1);
expect(minimumSubarrayLengthAtLeast(11, [1, 1, 1, 1]), 0);
expect(minimumSubarrayLengthAtLeast(5, [5]), 1);
expect(minimumSubarrayLengthAtLeast(9, []), 0);
```

**Follow-ups:** If negative values are allowed, this monotonic-window proof fails. Consider prefix sums plus a monotonic deque for the shortest subarray with sum at least a target; it is a different, more advanced problem. Explain the algorithm rather than reusing this code outside its preconditions.

</details>

## Problem 4 — Immutable range-sum queries

**Difficulty:** Easy–Medium  
**Pattern:** Prefix sum / precomputation

### Prompt

Build an object over an integer list that answers many sum queries for half-open ranges `[start, end)`. The range may be empty. Input values are fixed after construction. Invalid ranges throw `RangeError`.

### Hints

1. A direct query scan is `O(range length)`; for many queries, precompute cumulative totals.
2. Include a leading zero to make ranges starting at index zero use the same formula.
3. The half-open range's right endpoint is excluded.

<details>
<summary>Solution and reasoning</summary>

```dart
class RangeSumIndex {
  RangeSumIndex(Iterable<int> values) : _prefix = _buildPrefix(values);

  final List<int> _prefix;

  static List<int> _buildPrefix(Iterable<int> values) {
    final prefix = <int>[0];
    for (final value in values) {
      prefix.add(prefix.last + value);
    }
    return List<int>.unmodifiable(prefix);
  }

  int sum(int start, int end) {
    final valueCount = _prefix.length - 1;
    if (start < 0 || end < start || end > valueCount) {
      throw RangeError('Expected 0 <= start <= end <= $valueCount');
    }
    return _prefix[end] - _prefix[start];
  }
}
```

**Baseline:** Sum each query's elements: `O(length)` per query and no prefix-index storage.

**Correctness:** `_prefix[i]` stores the sum of input indices `[0, i)`. Subtracting the prefix before `start` from the prefix before `end` cancels all values before the requested interval and leaves exactly `[start, end)`.

**Complexity:** Build `O(n)` time and `O(n)` space. Query `O(1)` time. This immutable snapshot does not update when original inputs later change; updateable range sums need a different structure (for example, Fenwick tree/segment tree) and update/query trade-offs.

**Tests:**

```dart
final index = RangeSumIndex([2, -1, 4, 3]);
expect(index.sum(0, 4), 8);
expect(index.sum(1, 3), 3);
expect(index.sum(2, 2), 0);
expect(index.sum(0, 0), 0);
expect(() => index.sum(-1, 2), throwsRangeError);
expect(() => index.sum(3, 5), throwsRangeError);
```

**Follow-ups:** If values change often, compare a Fenwick tree and segment tree. Discuss integer overflow and whether the result type/constraints support the maximum possible prefix.

</details>

## Problem 5 — Longest subarray with sum equal to target (negative values allowed)

**Difficulty:** Medium–Advanced  
**Pattern:** Prefix sum + earliest-index map

### Prompt

Given integers that may be negative, zero, or positive, return the half-open index range `(start, end)` of any longest non-empty contiguous subarray whose sum equals target. Return `null` if none exists. Do not mutate input.

### Hints

1. Let `prefix` be the sum through the current index. A matching prior prefix differs by `target`.
2. To maximize the length for a given current prefix, which index should be stored for a prior prefix sum?
3. Seed the prefix before index zero to represent ranges that start at zero.

<details>
<summary>Solution and reasoning</summary>

```dart
(int start, int end)? longestSubarrayWithSum(List<int> values, int target) {
  final earliestIndexByPrefix = <int, int>{0: -1};
  var prefix = 0;
  var bestStart = 0;
  var bestEnd = 0;
  var bestLength = 0;

  for (var index = 0; index < values.length; index++) {
    prefix += values[index];
    final priorIndex = earliestIndexByPrefix[prefix - target];
    if (priorIndex != null) {
      final length = index - priorIndex;
      if (length > bestLength) {
        bestLength = length;
        bestStart = priorIndex + 1;
        bestEnd = index + 1;
      }
    }
    earliestIndexByPrefix.putIfAbsent(prefix, () => index);
  }

  if (bestLength == 0) return null;
  return (bestStart, bestEnd);
}
```

**Baseline:** Enumerate all contiguous ranges: `O(n²)` with running sums or `O(n³)` if each range is resummed from scratch.

**Correctness:** For an end position after index `i`, a range has target sum exactly when the prefix before it equals `currentPrefix - target`. Keeping the earliest index for each prefix gives the longest range ending here. Seed prefix zero at index `-1` to represent a range beginning at index zero. `putIfAbsent` preserves the earliest prefix position, which is what maximizes later lengths.

**Complexity:** Expected `O(n)` time and `O(n)` auxiliary space.

**Tests:**

```dart
expect(longestSubarrayWithSum([1, -1, 5, -2, 3], 3), (0, 4));
expect(longestSubarrayWithSum([-2, -1, 2, 1], 1), (1, 3));
expect(longestSubarrayWithSum([1, 2, 3], 20), isNull);
expect(longestSubarrayWithSum([0, 0, 0], 0), (0, 3));
expect(longestSubarrayWithSum([], 0), isNull);
```

Several longest ranges may tie. If any is allowed, test that the returned range is non-empty, in bounds, sums to target, and has maximal length. The exact tie policy in production should be explicit; this implementation keeps the first maximum encountered by increasing end index.

**Follow-ups:** Count all target-sum subarrays (use prefix frequencies; see [Problem Set 01](01-arrays-and-hash-maps.md)). Return the earliest longest range under a different tie policy. Explain why replacing the map with a standard sliding window is invalid when negative values are present.

</details>

## Review prompts

1. Which window algorithms require positive values, and where is that requirement used in the proof?
2. What is the difference between keeping prefix frequencies and keeping the earliest index for a prefix?
3. Why does a half-open range simplify empty ranges and prefix subtraction?
4. When do precomputed prefix sums become stale, and what data structure would support updates?
5. Which costs are expected due to hashing, and which solutions are deterministic scans?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Arrays and hash maps problem set](01-arrays-and-hash-maps.md)
- [Two pointers and sorting problem set](02-two-pointers-and-sorting.md)
- [Practice collection index](README.md)
