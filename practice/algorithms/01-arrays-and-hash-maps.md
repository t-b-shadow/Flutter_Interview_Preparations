# Problem Set 01 — Arrays and Hash Maps

> **Tags:** arrays, `List`, `Set`, `Map`, frequency counts, prefix sums  
> **Recommended time:** 45–60 minutes for all five prompts, then another pass explaining proofs without looking.  
> **Rule:** Try the prompt and hints before scrolling to its solution.

Examples use Dart core collections. They are self-contained snippets rather than a complete package; tests assume `package:test/test.dart` or `flutter_test` is available in the host project.

## Problem 1 — Stable unique values by key

**Difficulty:** Easy  
**Pattern:** Hash set + stable scan

### Prompt

Implement `uniqueBy<T, K>` that returns the first value for each derived key, preserving input order. Keys obey the equality/`hashCode` contract. Do not mutate the input.

Example: for `[(id: a, label: old), (id: b), (id: a, label: new)]`, keep the first `a` and then `b`.

### Clarify

- Is first or last occurrence retained? **First.**
- Is output sorted by key? **No; preserve first-occurrence order.**
- Can key extraction have side effects? **Assume it is deterministic and side-effect free.**

### Hints

1. A nested scan can tell whether an earlier item has the same key.
2. A set can remember keys already emitted.
3. `Set.add(key)` returns whether the key was newly added.

<details>
<summary>Solution and reasoning</summary>

```dart
List<T> uniqueBy<T, K>(Iterable<T> values, K Function(T) keyOf) {
  final seen = <K>{};
  final result = <T>[];

  for (final value in values) {
    if (seen.add(keyOf(value))) {
      result.add(value);
    }
  }
  return result;
}
```

**Baseline:** For each item, scan prior output for an equal key. This preserves order but costs `O(n²)` time in the worst case.

**Correctness:** Before processing an item, `seen` contains exactly the keys of earlier input values already emitted. The first value for a key is appended because `add` returns true; later values are skipped. Since values are visited in input order, output order is stable.

**Complexity:** Expected `O(n)` time and `O(u)` auxiliary space, where `u` is the number of unique keys. Hash operations may degrade under pathological hashing. The output list itself also stores `u` values.

**Tests:**

```dart
final values = [
  ('a', 'old'),
  ('b', 'only'),
  ('a', 'new'),
];
final result = uniqueBy(values, (entry) => entry.$1);
expect(result, [('a', 'old'), ('b', 'only')]);
expect(uniqueBy<int, int>([], (value) => value), isEmpty);
expect(uniqueBy([1, 2, 3], (value) => value), [1, 2, 3]);
```

Records are used only to make the example compact; named domain classes work equally well. A collection matcher may compare records structurally; use the host test framework's appropriate matcher.

**Follow-ups:** How would you retain the last item but order by last appearance? How does the answer change if the key has mutable equality? What if `keyOf` is expensive?

</details>

## Problem 2 — Two Sum indices

**Difficulty:** Easy–Medium  
**Pattern:** Hash map / complement lookup

### Prompt

Given an integer list and a target, return the indices of two distinct elements whose sum equals the target. Return `null` if no pair exists. Any valid pair is acceptable. Do not mutate input.

### Clarify

- Duplicates are allowed; an element cannot pair with itself.
- The input is not sorted.
- Assume arithmetic fits the supported integer range for the target platform/problem constraints.

### Hints

1. Compare every pair first; what is the cost?
2. For a value `x`, which previously seen value would complete the target?
3. Check the map before inserting the current value so the same index is not reused.

<details>
<summary>Solution and reasoning</summary>

```dart
List<int>? twoSumIndices(List<int> values, int target) {
  final firstIndexByValue = <int, int>{};

  for (var index = 0; index < values.length; index++) {
    final value = values[index];
    final complement = target - value;
    final otherIndex = firstIndexByValue[complement];
    if (otherIndex != null) return [otherIndex, index];

    firstIndexByValue.putIfAbsent(value, () => index);
  }
  return null;
}
```

**Baseline:** Check all pairs `i < j`. This is `O(n²)` time and `O(1)` auxiliary space.

**Correctness:** Before processing index `i`, the map contains a prior index for each value seen earlier. If the complement exists, that earlier value plus the current value equals target and the indices are distinct. If no complement exists, storing the current index makes it available for future elements. Returning `null` after the scan means no later element completed any earlier/current value.

**Complexity:** Expected `O(n)` time and `O(n)` auxiliary space.

**Tests:**

```dart
expect(twoSumIndices([2, 7, 11, 15], 9), [0, 1]);
expect(twoSumIndices([3, 3], 6), [0, 1]);
expect(twoSumIndices([3], 6), isNull);
expect(twoSumIndices([], 0), isNull);
expect(twoSumIndices([-4, 8, 1], 4), [0, 2]);
```

Do not assert a particular valid pair if the prompt allows multiple answers; assert that returned indices are distinct, in range, and sum to target.

**Follow-ups:** Return all unique value pairs; return lexicographically smallest index pair; solve with sorted two pointers while retaining original indices; discuss integer overflow constraints.

</details>

## Problem 3 — First non-repeating value

**Difficulty:** Easy  
**Pattern:** Frequency map + second pass

### Prompt

Given a list of integers, return the first value that occurs exactly once, or `null` if there is none. “First” means first in original input order.

### Hints

1. A single pass can count each value.
2. Counts alone do not preserve which unique value occurred earliest.
3. Make a second pass over the original input and return the first count of one.

<details>
<summary>Solution and reasoning</summary>

```dart
int? firstNonRepeating(List<int> values) {
  final counts = <int, int>{};
  for (final value in values) {
    counts.update(value, (count) => count + 1, ifAbsent: () => 1);
  }

  for (final value in values) {
    if (counts[value] == 1) return value;
  }
  return null;
}
```

**Baseline:** For each value, count occurrences by scanning the entire list, then return the first count-one value: `O(n²)` time.

**Correctness:** After the first pass, `counts[v]` equals the number of occurrences of `v` in the entire input. The second pass visits values in the required order and returns the first with count one. If it finds none, no value is unique.

**Complexity:** Expected `O(n)` time and `O(u)` auxiliary space, where `u` is the number of distinct values.

**Tests:**

```dart
expect(firstNonRepeating([4, 5, 1, 2, 0, 4]), 5);
expect(firstNonRepeating([7, 7, 8, 8]), isNull);
expect(firstNonRepeating([]), isNull);
expect(firstNonRepeating([9]), 9);
```

**Follow-ups:** Return the first unique index rather than value. How would you support a very long event stream without retaining every distinct count forever? What changes if equality is custom?

</details>

## Problem 4 — Anagram check with a defined text contract

**Difficulty:** Easy–Medium  
**Pattern:** Frequency counting

### Prompt

Write `areAnagrams` for two strings, treating them as case-sensitive sequences of Unicode scalar values (`runes`). Combining marks remain separate values; this is not locale-aware or grapheme-aware text normalization. Return true when both contain the same rune counts.

### Clarify

Text problems are ambiguous. This contract does **not** ignore spaces/punctuation, lowercase input, or normalize Unicode. Those choices must be explicit in a product or interview prompt.

### Hints

1. Different rune counts imply different multisets.
2. Add counts from the first string and subtract for the second.
3. A zero count for every rune means the multisets match.

<details>
<summary>Solution and reasoning</summary>

```dart
bool areAnagrams(String first, String second) {
  final firstRunes = first.runes;
  final secondRunes = second.runes;
  if (firstRunes.length != secondRunes.length) return false;

  final counts = <int, int>{};
  for (final rune in firstRunes) {
    counts.update(rune, (count) => count + 1, ifAbsent: () => 1);
  }

  for (final rune in secondRunes) {
    final count = counts[rune];
    if (count == null) return false;
    if (count == 1) {
      counts.remove(rune);
    } else {
      counts[rune] = count - 1;
    }
  }
  return counts.isEmpty;
}
```

**Baseline:** Sort both rune lists and compare: typically `O(n log n)` time and `O(n)` storage for rune lists. An alternative nested count is quadratic.

**Correctness:** The map starts with the multiset counts for the first input. Each rune in the second input consumes one matching count. A missing count means the second contains an extra rune; a non-empty map at the end means the first has an unmatched rune. Equal total rune counts are a useful early rejection but are not sufficient on their own.

**Complexity:** Expected `O(n + m)` time and `O(k)` auxiliary space, where `k` is the number of distinct runes. Rune iteration cost is linear in the text representation.

**Tests:**

```dart
expect(areAnagrams('listen', 'silent'), isTrue);
expect(areAnagrams('aab', 'aba'), isTrue);
expect(areAnagrams('aab', 'abb'), isFalse);
expect(areAnagrams('', ''), isTrue);
expect(areAnagrams('A', 'a'), isFalse); // case-sensitive contract
expect(areAnagrams('ab ', 'ab'), isFalse); // spaces are significant
```

**Follow-ups:** Ignore ASCII whitespace and case. Support locale-aware case-folding. Treat grapheme clusters as user-perceived characters. Discuss why lowercasing and Unicode normalization are product/text-policy decisions rather than harmless implementation details.

</details>

## Problem 5 — Count subarrays with sum equal to target

**Difficulty:** Medium  
**Pattern:** Prefix sums + frequency map

### Prompt

Given an integer list (which may include negative values) and an integer target, return the number of non-empty contiguous subarrays whose sum equals target.

### Clarify

- Values may be negative, zero, or positive.
- Subarrays are contiguous and distinguished by their start/end positions.
- Assume the count and prefix arithmetic fit the integer range for the target platform/problem bounds.

### Hints

1. A prefix sum at index `j` minus a prior prefix sum at `i` gives the sum of a range.
2. For current prefix `p`, which earlier prefix would make the range sum equal target?
3. The empty prefix before index zero must be counted once.

<details>
<summary>Solution and reasoning</summary>

```dart
int countSubarraysWithSum(List<int> values, int target) {
  final prefixFrequency = <int, int>{0: 1};
  var prefixSum = 0;
  var total = 0;

  for (final value in values) {
    prefixSum += value;
    final wantedPrefix = prefixSum - target;
    total += prefixFrequency[wantedPrefix] ?? 0;
    prefixFrequency.update(
      prefixSum,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }
  return total;
}
```

**Why not a basic sliding window?** With negative values, extending a window does not always increase its sum and shrinking does not always decrease it. The monotonic reasoning required by the usual sum-window technique is absent.

**Correctness:** Let `p` be the current prefix sum. Every earlier prefix `q` satisfying `p - q == target` identifies a subarray ending at the current position. The map stores how many prior prefix positions equal each sum, so adding that frequency counts all such subarrays. Seed `{0: 1}` to count ranges starting at index zero. Add the current prefix only after querying so the algorithm counts non-empty ranges rather than pairing the prefix with itself at the same position.

**Complexity:** Expected `O(n)` time and `O(n)` auxiliary space.

**Tests:**

```dart
expect(countSubarraysWithSum([1, 1, 1], 2), 2);
expect(countSubarraysWithSum([1, -1, 0], 0), 3);
expect(countSubarraysWithSum([0, 0, 0], 0), 6);
expect(countSubarraysWithSum([], 0), 0);
expect(countSubarraysWithSum([2, 3, 4], 20), 0);
```

For `[0, 0, 0]`, the six zero-sum subarrays demonstrate why counting only whether a prefix exists is insufficient; frequency matters.

**Follow-ups:** Return the ranges, longest matching range, or whether any range exists. Discuss possible integer overflow and whether a streaming system can keep bounded memory (in general, exact arbitrary-prefix counts may grow with distinct sums).

</details>

## Timed practice review

After attempting all five, answer aloud:

1. Which problem used a set, which needed a map, and why?
2. Which solutions depend on stable iteration order, and where is that order preserved?
3. Which hash-based complexity claims are expected rather than guaranteed worst-case?
4. Which input mutation or Unicode assumptions did you make explicit?
5. Can you prove each optimized solution without referring to code line by line?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Practice collection index](README.md)
- [Original coding exercises](../../17-coding-exercises-and-solutions.md)
