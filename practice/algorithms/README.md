# Dart Algorithms Practice Collection

> This collection is being built in stages alongside the [algorithms deep dive](../../deep-dives/algorithms-and-data-structures.md). For conceptual and communication practice, see the [tagged algorithms interview questions](../interviews/04-algorithms-and-coding-patterns.md). Attempt each prompt before reading a worked solution. Each solution should explain the contract, baseline, optimized strategy, invariant/proof, complexity, edge cases, and tests.

## How to practice

1. Read only the prompt and constraints; write down ambiguous assumptions.
2. Try a baseline before looking for a faster strategy.
3. Explain the invariant out loud while implementing.
4. Test empty/minimal input, duplicates, boundary values, and adversarial ordering.
5. State time and auxiliary space, including sorting and output-copy costs.
6. Re-solve the problem from memory later and vary one requirement.

Use Dart core collections unless implementing a structure is the actual learning goal. For code snippets that need `Queue`, import `dart:collection`. Do not assume every hash operation has a worst-case constant-time guarantee.

## Collection map

The directory will grow by pattern. Current status is explicit so a planned problem is not mistaken for a completed solution set.

| Pattern                              | Planned coverage                                                                                |
| ------------------------------------ | ----------------------------------------------------------------------------------------------- |
| Complexity and collections           | List/Set/Map costs, equality/hash, stable deduplication, frequency counts                       |
| Two pointers and sorting             | Pair sum, merge sorted inputs, interval merge, stable ordering                                  |
| Sliding window and prefix sums       | Longest/shortest valid range, subarray sum, streaming variants                                  |
| Binary search                        | Exact search, lower/upper bound, search on a monotonic answer                                   |
| Stack and deque                      | Balanced delimiters, next greater element, sliding-window maximum                               |
| Trees and graphs                     | Traversals, shortest unweighted path, components, cycle detection, topological sort             |
| Heap and greedy                      | Top-k, scheduling, interval selection, proof of greedy choice                                   |
| Backtracking and dynamic programming | Subsets/permutations, grid paths, knapsack-style state, memoization/tabulation                  |
| App-flavored algorithms              | LRU cache, pagination merge/dedup, debounce/throttle, bounded retry, stale response suppression |

## Available problem sets

- [01 — Arrays and hash maps](01-arrays-and-hash-maps.md): stable deduplication, Two Sum, first unique value, anagram counts, and subarray-sum counts.
- [02 — Two pointers and sorting](02-two-pointers-and-sorting.md): sorted pair sum, merging sorted arrays, interval merge, and Three Sum.
- [03 — Sliding windows and prefix sums](03-sliding-window-and-prefix-sums.md): fixed/variable windows, range sums, and subarray targets.
- [04 — Binary search](04-binary-search.md): exact search, bounds, rotated arrays, and monotonic answer search.
- [05 — Stacks and deques](05-stacks-and-deques.md): bracket validation, next-greater values, min stack, and sliding-window maximum.
- [06 — Trees and graphs](06-trees-and-graphs.md): tree traversals, BFS shortest paths, components, cycle detection, and topological ordering.
- [07 — Heaps and greedy](07-heaps-and-greedy.md): binary min-heap, kth largest, activity scheduling, and jump reachability.
- [08 — Backtracking and dynamic programming](08-backtracking-and-dp.md): subsets, permutations, combination search, grid paths, coin change, knapsack, and LCS.
- [09 — App-flavored algorithms](09-app-flavored-algorithms.md): LRU, page merging, debounce/throttle, retry/backoff, and stale-response suppression.

## Solution document standard

For every problem, include:

- Difficulty and pattern tags.
- Prompt, constraints, assumptions, and expected behavior.
- Hints that can be read one at a time.
- Baseline approach and why its cost may be too high.
- Optimized Dart solution with meaningful names and stated mutation behavior.
- Correctness argument or loop invariant.
- Time complexity and auxiliary space, including expected/amortized assumptions.
- Edge cases and adversarial tests.
- Follow-up variations and production/application connection where relevant.

## Readiness tracker

- [x] Create the algorithm fundamentals chapter.
- [x] Establish the progressive practice structure.
- [x] Add the first arrays-and-hash-maps problem set.
- [x] Add the two-pointers-and-sorting problem set.
- [x] Add the sliding-windows-and-prefix-sums problem set.
- [x] Add the binary-search problem set.
- [x] Add the stacks-and-deques problem set.
- [x] Add the trees-and-graphs problem set.
- [x] Add the heaps-and-greedy problem set.
- [x] Add the backtracking-and-dynamic-programming problem set.
- [x] Add the app-flavored algorithms problem set.
- [x] Add substantial worked problem sets across the scoped patterns.
- [x] Add timed coding rounds and integrated mock loops with weak-pattern remediation.
