# Problem Set 08 — Backtracking and Dynamic Programming

> **Tags:** recursion, choose/explore/unchoose, duplicate pruning, memoization, tabulation, 1D DP  
> **Recommended time:** 90–120 minutes for all seven problems.  
> **Key distinction:** Backtracking explores candidate solutions and prunes; dynamic programming reuses overlapping subproblem results. A recursive solution is not automatically DP.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project. Use input limits from the prompt to assess recursion depth and memory.

## Part A — Backtracking

## Problem 1 — Generate all subsets of distinct values

**Difficulty:** Medium  
**Pattern:** Backtracking / power set

### Prompt

Given a list of distinct integers, return every subset, including the empty subset and the full input. Output order does not matter. Do not mutate input or share a mutable working path between returned subsets.

### Hints

1. At each position, a value is either excluded or included.
2. Alternatively, choose the next item from a starting index to avoid permutations of the same subset.
3. Copy the current path when recording a result.

<details>
<summary>Solution and reasoning</summary>

```dart
List<List<int>> allSubsets(List<int> values) {
  final result = <List<int>>[];
  final path = <int>[];

  void visit(int start) {
    result.add(List<int>.unmodifiable(path));
    for (var index = start; index < values.length; index++) {
      path.add(values[index]);
      visit(index + 1);
      path.removeLast();
    }
  }

  visit(0);
  return result;
}
```

**Baseline:** For every bitmask from `0` to `2^n - 1`, construct its subset. That is also valid and often iterative; both approaches must emit `2^n` results.

**Correctness:** At each recursive call, `path` contains one subset prefix chosen from indices before `start`. The loop tries each possible next index exactly once; recursion only considers larger indices, so no value is reused and no subset appears in a different order. Recording at every call includes the empty subset and every partial selection.

**Complexity:** There are `2^n` subsets. Copying each subset costs its size, so total time/output storage is `O(n * 2^n)`; recursion/path auxiliary space is `O(n)` excluding returned output.

**Tests:**

```dart
final subsets = allSubsets([1, 2, 3]);
expect(subsets.length, 8);
expect(subsets.any((subset) => subset.isEmpty), isTrue);
expect(subsets.any((subset) => subset.toSet().containsAll([1, 2, 3]) && subset.length == 3), isTrue);
expect(allSubsets([]), [[]]);
```

Because result order is unspecified, compare canonicalized subsets (for example, sorted strings) rather than list order.

**Follow-ups:** Return only subsets whose sum is target; discuss pruning conditions. Allow duplicate input values and return unique subsets. Generate subsets iteratively using bitmasks.

</details>

## Problem 2 — Unique permutations when input contains duplicates

**Difficulty:** Medium–Advanced  
**Pattern:** Backtracking + sorting + duplicate pruning

### Prompt

Return every unique permutation of an integer list that may contain duplicate values. Do not mutate input. Output ordering does not matter.

### Hints

1. A naïve positional permutation repeats answers when equal values occupy different input positions.
2. Sort a copy so equal values are adjacent.
3. At a depth, do not choose an equal value while its previous equal value is still unused.

<details>
<summary>Solution and reasoning</summary>

```dart
List<List<int>> uniquePermutations(List<int> values) {
  final sorted = List<int>.of(values)..sort();
  final used = List<bool>.filled(sorted.length, false);
  final path = <int>[];
  final result = <List<int>>[];

  void visit() {
    if (path.length == sorted.length) {
      result.add(List<int>.unmodifiable(path));
      return;
    }

    for (var index = 0; index < sorted.length; index++) {
      if (used[index]) continue;
      if (index > 0 &&
          sorted[index] == sorted[index - 1] &&
          !used[index - 1]) {
        continue;
      }

      used[index] = true;
      path.add(sorted[index]);
      visit();
      path.removeLast();
      used[index] = false;
    }
  }

  visit();
  return result;
}
```

For empty input, the empty path is already a complete permutation, so the result is `[[]]`.

**Why duplicate pruning works:** At one recursion depth, equal values are interchangeable choices. The rule allows the first unused equal value, but blocks the next copy until its previous equal copy has been used. This produces one ordering for each value permutation without excluding valid arrangements where equal copies occupy multiple positions.

**Complexity:** Let `P = n! / (c1! * c2! * ...)` be the number of unique permutations for multiplicities `c`. Output copying costs `O(nP)`; sorting costs `O(n log n)`. Auxiliary recursion/path/used storage is `O(n)` excluding output.

**Tests:**

```dart
expect(
  uniquePermutations([1, 1, 2]).map((values) => values.toString()).toSet(),
  {'[1, 1, 2]', '[1, 2, 1]', '[2, 1, 1]'},
);
expect(uniquePermutations([]), [[]]);
expect(uniquePermutations([7]), [[7]]);
expect(uniquePermutations([1, 1, 1]), [[1, 1, 1]]);
```

For stronger tests, canonicalize each permutation to a stable representation and compare sets; avoid relying on `List` identity equality.

**Follow-ups:** Explain the version that uses a per-depth `Set` of chosen values. Return permutations in lexicographic order. Estimate output size before running when `n` is large.

</details>

## Problem 3 — Combination sum with reusable positive candidates

**Difficulty:** Medium  
**Pattern:** Backtracking + pruning

### Prompt

Given distinct positive integer candidates and a nonnegative target, return all unique combinations summing to target. A candidate may be used unlimited times; combinations are unique regardless of order. Return `[[]]` when target is zero. Candidate input is not mutated.

### Hints

1. Sort a copy so you can stop when a candidate exceeds the remaining amount.
2. Pass the same candidate index on recursion to permit reuse.
3. Keep the same start index or move forward to prevent permutations of a combination.

<details>
<summary>Solution and reasoning</summary>

```dart
List<List<int>> combinationSum(List<int> candidates, int target) {
  if (target < 0) throw ArgumentError.value(target, 'target');
  if (candidates.any((candidate) => candidate <= 0)) {
    throw ArgumentError('Candidates must be positive');
  }
  if (candidates.toSet().length != candidates.length) {
    throw ArgumentError('Candidates must be distinct');
  }

  final sorted = List<int>.of(candidates)..sort();
  final path = <int>[];
  final result = <List<int>>[];

  void visit(int start, int remaining) {
    if (remaining == 0) {
      result.add(List<int>.unmodifiable(path));
      return;
    }

    for (var index = start; index < sorted.length; index++) {
      final candidate = sorted[index];
      if (candidate > remaining) break;
      path.add(candidate);
      visit(index, remaining - candidate);
      path.removeLast();
    }
  }

  visit(0, target);
  return result;
}
```

**Correctness:** A path is always nondecreasing by candidate index, so one multiset combination is generated in only one order. Recursing with the same index allows reusing that candidate. Remaining sum strictly decreases because candidates are positive, so recursion terminates. Sorting permits safe pruning once candidate exceeds remaining.

**Complexity:** Output size can be exponential in the target/candidate set. The running time is output/search-tree dependent; do not claim a simple polynomial bound. Recursion/path space is proportional to the maximum number of selected candidates, at most `target / minCandidate` for positive candidates, excluding output.

**Tests:**

```dart
expect(
  combinationSum([2, 3, 6, 7], 7).map((item) => item.toString()).toSet(),
  {'[2, 2, 3]', '[7]'},
);
expect(combinationSum([2], 0), [[]]);
expect(combinationSum([2, 4], 3), isEmpty);
expect(combinationSum([], 0), [[]]);
```

**Follow-ups:** Each candidate may be used once (advance recursion to `index + 1`, with duplicate pruning if candidates are not distinct). Return the fewest candidate count instead of all combinations (often DP). Add constraints and pruning for a bounded output budget.

</details>

## Part B — Dynamic programming

## How to derive a DP instead of memorizing one

For every DP problem, write these down before coding:

1. **State:** What subproblem does `dp[...]` represent?
2. **Recurrence:** What choices produce its value?
3. **Base cases:** What smallest states are already known?
4. **Evaluation order:** Which dependencies must be computed first?
5. **Answer:** Which state is returned?
6. **Space:** Which prior states are truly needed?

A recursive search becomes useful DP when it recomputes overlapping subproblems and a memo key fully captures what affects the result. Memoization caches states; tabulation computes them in dependency order. Both require a correct state definition and recurrence.

## Problem 4 — Count paths through a grid with obstacles

**Difficulty:** Medium  
**Pattern:** 2D DP compressed to one row

### Prompt

Given a rectangular grid where `true` means blocked and `false` means open, count paths from top-left to bottom-right moving only right or down. Return zero for an empty grid, zero-width grid, or blocked start/end. Assume the path count fits the integer range.

### Hints

1. Ways to reach a cell are the sum of ways from above and from the left.
2. A blocked cell has zero paths.
3. A one-dimensional array can represent the current row if updated left-to-right.

<details>
<summary>Solution and reasoning</summary>

```dart
int countGridPaths(List<List<bool>> blocked) {
  if (blocked.isEmpty || blocked.first.isEmpty) return 0;
  final columns = blocked.first.length;
  if (blocked.any((row) => row.length != columns)) {
    throw ArgumentError('Grid must be rectangular');
  }

  final ways = List<int>.filled(columns, 0);
  ways[0] = 1;

  for (final row in blocked) {
    for (var column = 0; column < columns; column++) {
      if (row[column]) {
        ways[column] = 0;
      } else if (column > 0) {
        ways[column] += ways[column - 1];
      }
    }
  }
  return ways.last;
}
```

**State/recurrence:** Before processing cell `(r, c)`, `ways[c]` is the paths from above in the prior row; after the update it is paths from above plus paths from the current row's left cell. A blocked cell resets the count to zero. `ways[0] = 1` seeds one path before any obstacles are processed.

**Correctness:** Every valid path entering an open cell must come from exactly one of its top or left neighbors. These path sets are disjoint by their last step, so adding counts is correct. Blocked cells contribute no paths. Left-to-right update preserves the current row's left count while `ways[column]` still holds the previous row's count.

**Complexity:** `O(rows * columns)` time and `O(columns)` auxiliary space. Counts can grow rapidly; use appropriate constraints or a defined modulo/large-number policy when required.

**Tests:**

```dart
expect(countGridPaths([[false, false], [false, false]]), 2);
expect(countGridPaths([
  [false, false, false],
  [false, true, false],
  [false, false, false],
]), 2);
expect(countGridPaths([[true]]), 0);
expect(countGridPaths([[false]]), 1);
expect(countGridPaths([]), 0);
expect(countGridPaths([[], []]), 0);
```

**Follow-ups:** Allow diagonal moves. Return one path, not the count. Support a very large grid with modulo arithmetic. Discuss how to validate a jagged grid.

</details>

## Problem 5 — Minimum number of coins

**Difficulty:** Medium  
**Pattern:** Unbounded knapsack / bottom-up DP

### Prompt

Given positive coin denominations and a nonnegative amount, return the fewest coins needed to make that amount, or `null` if impossible. Each denomination may be used unlimited times. Coin order does not matter. Assume amount is small enough for an `amount + 1` DP array.

### Hints

1. Define `dp[x]` as the fewest coins to make amount `x`.
2. For each coin that fits, consider one coin plus the best solution for the remaining amount.
3. Initialize unreachable amounts to a sentinel larger than any valid answer.

<details>
<summary>Solution and reasoning</summary>

```dart
int? minimumCoins(List<int> coins, int amount) {
  if (amount < 0) throw ArgumentError.value(amount, 'amount');
  if (coins.any((coin) => coin <= 0)) {
    throw ArgumentError('Coin values must be positive');
  }

  final unreachable = amount + 1;
  final dp = List<int>.filled(amount + 1, unreachable);
  dp[0] = 0;

  for (var subtotal = 1; subtotal <= amount; subtotal++) {
    for (final coin in coins) {
      if (coin <= subtotal && dp[subtotal - coin] != unreachable) {
        final candidate = dp[subtotal - coin] + 1;
        if (candidate < dp[subtotal]) dp[subtotal] = candidate;
      }
    }
  }

  return dp[amount] == unreachable ? null : dp[amount];
}
```

**State/recurrence:** `dp[x]` is the minimum number of coins for subtotal `x`. For each denomination `c <= x`, a solution that uses `c` last has cost `dp[x-c] + 1`; choose the minimum. `dp[0] = 0`, and unreachable states remain at the sentinel.

**Correctness:** Any optimal nonzero amount solution has some last coin `c`; removing it leaves a solution for `x-c`. The recurrence considers every available last coin and chooses the best subproblem solution. By increasing subtotal order, every needed smaller state is already computed.

**Complexity:** `O(amount * coinCount)` time and `O(amount)` auxiliary space.

**Tests:**

```dart
expect(minimumCoins([1, 2, 5], 11), 3);
expect(minimumCoins([2], 3), isNull);
expect(minimumCoins([2], 0), 0);
expect(minimumCoins([], 0), 0);
expect(minimumCoins([], 5), isNull);
```

A greedy strategy that always takes the largest coin is not generally optimal for arbitrary denominations; for example, denominations `[1, 3, 4]` and amount `6` need three coins greedily (`4+1+1`) but only two optimally (`3+3`).

**Follow-ups:** Return the actual coin combination. Count the number of combinations (loop order matters to avoid counting permutations). Explain when a greedy algorithm is valid for a particular canonical currency system and why that cannot be assumed for arbitrary denominations.

</details>

## Problem 6 — 0/1 knapsack: maximum value under capacity

**Difficulty:** Medium–Advanced  
**Pattern:** 0/1 knapsack / descending-capacity DP

### Prompt

Each item has a positive integer weight and an integer value. Choose each item at most once, with total weight at most `capacity`, maximizing total value. You may choose no items. Assume `capacity >= 0`; values may be negative (a negative-value item need not be selected).

### Hints

1. Let `dp[c]` mean the best value achievable within capacity `c` after processing some items.
2. For one item, either skip it or take it if it fits.
3. Why must capacities be iterated downward for 0/1 use?

<details>
<summary>Solution and reasoning</summary>

```dart
class KnapsackItem {
  const KnapsackItem({required this.weight, required this.value});
  final int weight;
  final int value;
}

int maximumKnapsackValue(List<KnapsackItem> items, int capacity) {
  if (capacity < 0) throw ArgumentError.value(capacity, 'capacity');
  if (items.any((item) => item.weight <= 0)) {
    throw ArgumentError('Item weights must be positive');
  }

  final bestAtCapacity = List<int>.filled(capacity + 1, 0);
  for (final item in items) {
    for (var available = capacity; available >= item.weight; available--) {
      final take = bestAtCapacity[available - item.weight] + item.value;
      if (take > bestAtCapacity[available]) {
        bestAtCapacity[available] = take;
      }
    }
  }
  return bestAtCapacity[capacity];
}
```

**State/recurrence:** `dp[c]` is the best value using already processed items with total weight at most `c`. For the current item, choose `max(dp[c], dp[c-weight] + value)` when it fits.

**Why descend:** When capacities are processed high to low, `dp[c-weight]` still describes the prior item set. The current item cannot feed its own updated value into a larger capacity in the same iteration. Ascending order would allow the same item to be reused repeatedly, turning this into unbounded knapsack.

**Correctness:** Induct over items. Before processing an item, each capacity contains the optimal value using earlier items. The recurrence compares the only two possibilities for an optimal solution: omit the item or include it once and combine its value with the best prior solution for remaining capacity. Descending iteration ensures that prior-solution condition is maintained.

**Complexity:** `O(itemCount * capacity)` time and `O(capacity)` auxiliary space. The integer capacity is a pseudo-polynomial parameter; this is not polynomial in the bit length of an arbitrarily large capacity.

**Tests:**

```dart
expect(
  maximumKnapsackValue([
    const KnapsackItem(weight: 1, value: 1),
    const KnapsackItem(weight: 3, value: 4),
    const KnapsackItem(weight: 4, value: 5),
    const KnapsackItem(weight: 5, value: 7),
  ], 7),
  9,
);
expect(maximumKnapsackValue([], 5), 0);
expect(
  maximumKnapsackValue([const KnapsackItem(weight: 2, value: -3)], 2),
  0,
);
expect(maximumKnapsackValue([const KnapsackItem(weight: 2, value: 3)], 1), 0);
```

**Follow-ups:** Return chosen items (usually retain decisions or use a 2D table for reconstruction). Change to unbounded items and explain ascending capacity order. Discuss memory/time constraints when capacity is large.

</details>

## Problem 7 — Longest common subsequence length

**Difficulty:** Medium–Advanced  
**Pattern:** 2D DP compressed to two rows

### Prompt

Given two lists, return the length of their longest common subsequence. A subsequence preserves relative order but need not be contiguous. Elements compare using Dart `==`. Do not mutate input.

### Hints

1. Define `dp[i][j]` for prefixes of lengths `i` and `j`.
2. If the last elements match, include one plus the diagonal subproblem.
3. Otherwise, drop one last element from either prefix and take the better result.

<details>
<summary>Solution and reasoning</summary>

```dart
int longestCommonSubsequenceLength<T>(List<T> first, List<T> second) {
  var rows = first;
  var columns = second;
  if (columns.length > rows.length) {
    rows = second;
    columns = first;
  }

  var previous = List<int>.filled(columns.length + 1, 0);
  for (var row = 1; row <= rows.length; row++) {
    final current = List<int>.filled(columns.length + 1, 0);
    for (var column = 1; column <= columns.length; column++) {
      if (rows[row - 1] == columns[column - 1]) {
        current[column] = previous[column - 1] + 1;
      } else {
        final omitFromRows = previous[column];
        final omitFromColumns = current[column - 1];
        current[column] = omitFromRows > omitFromColumns
            ? omitFromRows
            : omitFromColumns;
      }
    }
    previous = current;
  }
  return previous[columns.length];
}
```

**State/recurrence:** For prefixes of lengths `i` and `j`, a matching pair of final elements extends the LCS of the previous prefixes by one. If final elements differ, an optimal subsequence must omit at least one of them, so take the maximum of those two smaller states. Empty prefixes have LCS length zero.

**Correctness:** The recurrence considers all possible ways an optimal common subsequence can end. Equal final elements can be paired; when they differ, they cannot both be the same final element of a common subsequence, so at least one is omitted. Each row depends only on the previous row and the already computed value to its left. Swapping inputs only chooses the shorter dimension for memory and does not change LCS length.

**Complexity:** `O(mn)` time and `O(min(m,n))` auxiliary space. To reconstruct the sequence, retain more decisions/state or use a reconstruction algorithm with a different space strategy.

**Tests:**

```dart
expect(longestCommonSubsequenceLength('abcde'.split(''), 'ace'.split('')), 3);
expect(longestCommonSubsequenceLength('abc'.split(''), 'abc'.split('')), 3);
expect(longestCommonSubsequenceLength('abc'.split(''), 'def'.split('')), 0);
expect(longestCommonSubsequenceLength<int>([], [1, 2]), 0);
expect(longestCommonSubsequenceLength([1, 2, 1], [2, 1, 2]), 2);
```

**Follow-ups:** Return an actual subsequence. Compare longest common substring (contiguous) with subsequence. Discuss element equality for custom objects and why equality/hash semantics still matter in other DP variants.

</details>

## Backtracking and DP review checklist

- [ ] Does a backtracking result copy the path before it is later mutated?
- [ ] Are duplicate choices pruned without removing distinct valid outputs?
- [ ] Does every recursive branch make progress and terminate?
- [ ] Have I defined the DP state in words before writing an array?
- [ ] Are the recurrence and base cases derived from the prompt?
- [ ] Does loop direction distinguish 0/1 from unbounded reuse?
- [ ] Have I accounted for output size and recursion depth?
- [ ] Can memoization key every variable that affects the subproblem?
- [ ] Is space compression safe given the dependency order?
- [ ] Are integer/count constraints realistic for the chosen representation?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Arrays and hash maps problem set](01-arrays-and-hash-maps.md)
- [Trees and graphs problem set](06-trees-and-graphs.md)
- [Practice collection index](README.md)
