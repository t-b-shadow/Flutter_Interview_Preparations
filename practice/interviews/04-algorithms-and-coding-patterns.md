# Interview Collection 04 — Algorithms and Coding Patterns

> **Practice rule:** Do not jump straight to code. Clarify the contract, state a baseline, use constraints to choose a pattern, explain an invariant, test boundaries, and then analyze time and auxiliary space. In senior interviews, connect the solution to correctness, resource limits, and maintainability in a real Flutter product.

## ALG-001 — How do you approach an unfamiliar coding problem?

**Tags:** `algorithms` `problem-solving` `beginner`
**Expected depth:** 3 minutes
**Related:** [Algorithms deep dive](../../deep-dives/algorithms-and-data-structures.md), [practice guide](../algorithms/README.md)

**Question:** Walk me through your process from prompt to implementation.

**Concise answer:** I restate the contract, clarify bounds and edge cases, work through a small example, propose a correct baseline, identify repeated work or useful structure, choose an optimization, state an invariant, implement in small steps, test boundaries, and give honest time and space complexity.

**Example:** For “find two values summing to a target,” first clarify whether the same element can be reused and what to return if there are multiple answers. Then compare every pair in `O(n²)` with scanning once while storing previously seen values in a map for expected `O(n)` time and `O(n)` space.

**Trade-off / misconception:** “I know this problem; it is Two Sum” is not a substitute for checking the contract. Small wording changes can change whether sorting, mutation, duplicate handling, or output order is valid.

**Follow-up:** What would you do if you cannot see an optimal solution immediately?

## ALG-002 — Explain Big-O, auxiliary space, and amortized cost

**Tags:** `complexity` `analysis` `beginner`
**Expected depth:** 3 minutes
**Related:** [Complexity chapter](../../deep-dives/algorithms-and-data-structures.md#3-complexity-analysis-that-is-useful-in-practice)

**Question:** How do you describe the complexity of a solution precisely?

**Concise answer:** I state how time and extra memory grow with input size, define what counts as auxiliary space, and qualify assumptions such as expected hash lookup or amortized append. If output size matters, I mention it separately.

**Example:** A hash-based deduplication pass is expected `O(n)` time and `O(n)` auxiliary space, excluding the returned list. If it mutates the input and uses no extra collection, its auxiliary space may be `O(1)` depending on the algorithm and library implementation.

**Trade-off / misconception:** Big-O is not a measurement of milliseconds. It suppresses constants and hardware effects; allocation, copying, cache locality, and input size still matter. Do not call expected hash behavior a worst-case guarantee.

**Follow-up:** Why can `List.add` be called amortized `O(1)` even though resizing can copy the list?

## ALG-003 — Choose among List, Set, Map, Queue, and heap

**Tags:** `dart` `collections` `data-structures` `beginner`
**Expected depth:** 3 minutes
**Related:** [Dart collection costs](../../deep-dives/algorithms-and-data-structures.md#4-dart-collection-costs-and-behavior)

**Question:** How do you choose a Dart collection for a problem?

**Concise answer:** Choose based on the operations and ordering contract: `List` for ordered/indexed values, `Set` for uniqueness or membership, `Map` for keyed lookup/aggregation, `Queue` for efficient end operations, and a heap when repeatedly selecting the next highest- or lowest-priority item.

**Example:** A breadth-first search uses `Queue<int>` from `dart:collection`; using `list.removeAt(0)` shifts the remaining list elements and can turn a linear traversal into quadratic work.

**Trade-off / misconception:** Familiarity is not a reason to use a `List` for every operation. Conversely, a custom tree or linked list is not automatically faster than Dart's built-in collections; measure and justify it.

**Follow-up:** What should you confirm before claiming a collection operation is `O(1)`?

## ALG-004 — Why do `==` and `hashCode` matter?

**Tags:** `dart` `equality` `hashing` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Equality and collections](../../deep-dives/algorithms-and-data-structures.md#dart-specific-correctness-details), [Dart API design lab](../../deep-dives/dart-api-design-and-type-system-lab.md)

**Question:** What correctness requirements apply to objects used as `Map` keys or `Set` members?

**Concise answer:** Equality and hashing must agree: if `a == b`, then `a.hashCode == b.hashCode`. Equality-relevant fields must remain stable while an object is stored as a key/member. Otherwise, lookup or uniqueness behavior can become incorrect.

**Example:** If a `ProductId` value object compares by its immutable string identifier and hashes from that same identifier, two separately created IDs for the same product can address the same cache entry.

**Trade-off / misconception:** Identity equality may be appropriate for mutable entities, but it is often wrong for value objects. Do not mutate an equality-defining field after inserting the object into a hash collection.

**Follow-up:** How would you test that a custom value type behaves correctly in a `Set`?

## ALG-005 — Hash lookup versus sorting

**Tags:** `algorithms` `trade-offs` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Arrays and hash maps](../algorithms/01-arrays-and-hash-maps.md), [Two pointers and sorting](../algorithms/02-two-pointers-and-sorting.md)

**Question:** When is sorting preferable to a hash-based approach?

**Concise answer:** A hash map/set often provides expected linear-time membership or aggregation at linear extra space. Sorting costs typically `O(n log n)` and may mutate or copy input, but it can enable two pointers, simplify ordering, reduce some auxiliary structures, and produce deterministic ordered results.

**Example:** To find a pair summing to a target, a map supports expected `O(n)` time if original positions are needed. Sorting plus two pointers is typically `O(n log n)`; it can use less extra lookup state but must preserve indices separately if the result requires original positions.

**Trade-off / misconception:** Do not compare only Big-O. Include output order, mutation, memory budget, duplicate semantics, and the actual input size.

**Follow-up:** What extra work is required if a sorting-based solution must return original indices?

## ALG-006 — Two pointers and sorted data

**Tags:** `patterns` `two-pointers` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Two pointers and sorting practice](../algorithms/02-two-pointers-and-sorting.md)

**Question:** Why can two pointers reduce a pair-search problem from quadratic to linear time?

**Concise answer:** On sorted input, the value at the two ends tells which pointer movement can safely eliminate a group of impossible pairs. Each pointer moves in one direction at most `n` times, giving `O(n)` scanning after sorting or `O(n)` if input is already sorted.

**Example:** For ascending values and target `t`, if `values[left] + values[right] < t`, keeping `left` and decreasing `right` cannot increase the sum; move `left` forward. If the sum is too large, move `right` backward.

**Trade-off / misconception:** The argument relies on sorted order and exact duplicate/output requirements. Sorting first changes total cost and may mutate input.

**Follow-up:** How would you adapt this for all unique triplets rather than one pair?

## ALG-007 — Sliding window: when does it work?

**Tags:** `patterns` `sliding-window` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Sliding windows and prefix sums](../algorithms/03-sliding-window-and-prefix-sums.md)

**Question:** What property lets a variable-size sliding window find a longest or shortest valid range in linear time?

**Concise answer:** The validity condition must change predictably as boundaries move—commonly, extending the right edge adds information and advancing the left edge can restore validity without needing to move backward. Each endpoint advances at most `n` times.

**Example:** For the longest substring with at most `k` distinct characters, add the right character to a frequency map; while distinct count exceeds `k`, remove characters from the left. Track the largest valid window.

**Trade-off / misconception:** A standard shrink-while-invalid window does not directly solve every subarray-sum problem. With negative numbers, extending a window can decrease the sum, so the usual monotonic argument for positive values fails; prefix sums or another technique may be needed.

**Follow-up:** What assumption is hidden in the common positive-number minimum-subarray-sum solution?

## ALG-008 — Prefix sums and range queries

**Tags:** `patterns` `prefix-sum` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Sliding windows and prefix sums](../algorithms/03-sliding-window-and-prefix-sums.md)

**Question:** What do prefix sums make easier, and what is their limitation?

**Concise answer:** A prefix array stores cumulative totals so a range sum can be computed by subtracting two prefixes. A hash map of prior prefixes can count or find subarrays with a target sum, including when values are negative.

**Example:** Let `prefix[0] = 0` and `prefix[i + 1] = prefix[i] + values[i]`. Then sum of half-open range `[left, right)` is `prefix[right] - prefix[left]`.

**Trade-off / misconception:** A static prefix array takes `O(n)` extra space and does not make arbitrary point updates cheap; updates may require a Fenwick tree/segment tree or recomputation. Be explicit about inclusive versus half-open range boundaries.

**Follow-up:** How can a prefix-frequency map count subarrays whose sum equals `target`?

## ALG-009 — Binary search and loop invariants

**Tags:** `patterns` `binary-search` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Binary search practice](../algorithms/04-binary-search.md)

**Question:** How do you prevent off-by-one bugs in binary search?

**Concise answer:** Define the search interval and invariant before coding. A half-open interval `[low, high)` is convenient for lower bound: the answer remains in that interval, and each branch strictly shrinks it until `low == high`.

**Example:**

```dart
int lowerBound(List<int> values, int target) {
  var low = 0;
  var high = values.length; // half-open [low, high)
  while (low < high) {
    final mid = low + (high - low) ~/ 2;
    if (values[mid] < target) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low; // first index whose value is >= target
}
```

**Trade-off / misconception:** Binary search applies to a sorted sequence or a monotonic predicate, not only to “find a number in an array.” Check whether the returned index can equal `values.length` before indexing it.

**Follow-up:** How would you find the first value strictly greater than `target`?

## ALG-010 — Interval merging and comparator correctness

**Tags:** `patterns` `sorting` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Two pointers and sorting practice](../algorithms/02-two-pointers-and-sorting.md)

**Question:** Describe a correct interval-merge strategy and the questions you clarify first.

**Concise answer:** Clarify whether touching endpoints count as overlap, sort by start (with a deliberate tie-break), then scan while maintaining the current merged interval. Extend its end when the next interval overlaps; otherwise emit it and start another.

**Example:** With closed intervals `[1, 3]` and `[3, 5]`, they overlap at `3`; with half-open intervals `[1, 3)` and `[3, 5)`, they do not. That contract changes the comparison operator.

**Trade-off / misconception:** Sorting usually dominates at `O(n log n)`. Never silently change endpoint semantics or rely on an unspecified stable sort to resolve equal starts.

**Follow-up:** Why might a tie-break on end time matter in a later scheduling algorithm?

## ALG-011 — Stack versus deque

**Tags:** `data-structures` `stack` `deque` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Stacks and deques practice](../algorithms/05-stacks-and-deques.md)

**Question:** Give an example where a monotonic stack or deque improves on a naive scan.

**Concise answer:** A monotonic stack keeps candidates in sorted order so each item is pushed and removed at most once, supporting next-greater/smaller queries in linear total time. A deque supports both ends and can retain only useful candidates for a sliding-window maximum.

**Example:** For each array value, pop smaller values from a decreasing stack until the top is greater; the current value is then the next greater value for popped entries. Each index is pushed once and popped once: `O(n)` time.

**Trade-off / misconception:** The order direction and duplicate handling depend on whether the question asks for strictly greater or greater-or-equal. State what each stored index/value represents.

**Follow-up:** Why store indices rather than values for sliding-window maximum?

## ALG-012 — Tree traversal: recursion or explicit stack?

**Tags:** `data-structures` `trees` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Trees and graphs practice](../algorithms/06-trees-and-graphs.md)

**Question:** When would you replace recursive tree traversal with an explicit stack?

**Concise answer:** Recursive DFS is concise and uses `O(h)` call-stack space for tree height `h`. For potentially deep or adversarial trees, an explicit stack avoids relying on call-stack depth and makes traversal state visible; breadth-first traversal uses a queue and can use `O(w)` space for maximum width `w`.

**Example:** An iterative preorder traversal pushes the root, repeatedly pops one node, processes it, then pushes its right child before its left child so left is processed first.

**Trade-off / misconception:** A balanced tree has logarithmic height, but a degenerate tree can have height `n`. Do not state tree traversal as `O(log n)`; visiting all nodes is `O(n)`.

**Follow-up:** What changes for a graph where nodes can have cycles or multiple incoming edges?

## ALG-013 — BFS for shortest unweighted paths

**Tags:** `graphs` `bfs` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Trees and graphs practice](../algorithms/06-trees-and-graphs.md)

**Question:** Why does breadth-first search find a shortest path in an unweighted graph?

**Concise answer:** BFS processes nodes in nondecreasing number of edges from the source. Mark each node visited when enqueuing it so it enters the queue once; the first discovered distance is therefore shortest. With adjacency lists, traversal is `O(V + E)`.

**Example:**

```dart
import 'dart:collection';

Map<int, int> distancesFrom(int start, Map<int, List<int>> graph) {
  final distances = <int, int>{start: 0};
  final queue = Queue<int>()..addLast(start);
  while (queue.isNotEmpty) {
    final node = queue.removeFirst();
    for (final next in graph[node] ?? const <int>[]) {
      if (distances.containsKey(next)) continue;
      distances[next] = distances[node]! + 1;
      queue.addLast(next);
    }
  }
  return distances;
}
```

**Trade-off / misconception:** BFS does not find minimum total weight when edges have different costs. Use an algorithm suited to the weight constraints.

**Follow-up:** Where should the visited mark happen, at enqueue time or dequeue time, and why?

## ALG-014 — Graph visited state, cycles, and topological order

**Tags:** `graphs` `cycles` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Trees and graphs practice](../algorithms/06-trees-and-graphs.md)

**Question:** How do you detect a cycle or order dependency tasks in a directed graph?

**Concise answer:** For directed DFS, distinguish unseen, currently visiting, and completed nodes; an edge to a currently visiting node indicates a back edge and cycle. Alternatively, Kahn's algorithm repeatedly removes zero-indegree nodes; if fewer than `V` nodes are emitted, a cycle remains.

**Example:** Model build tasks as vertices and prerequisite edges. A topological order gives a valid execution order; a cycle means the dependency constraints cannot all be satisfied.

**Trade-off / misconception:** In an undirected graph, the parent edge must be treated differently from a back edge. Make the graph's direction and duplicate-edge semantics explicit.

**Follow-up:** How can Kahn's algorithm also identify which tasks are blocked by a cycle?

## ALG-015 — Dijkstra, negative edges, and shortest paths

**Tags:** `graphs` `shortest-path` `advanced`
**Expected depth:** 4 minutes
**Related:** [Trees and graphs practice](../algorithms/06-trees-and-graphs.md)

**Question:** When is Dijkstra's algorithm appropriate, and what commonly invalidates it?

**Concise answer:** Dijkstra finds shortest paths from a source when edge weights are nonnegative, commonly using a min-priority queue. Negative edges can make a previously finalized distance improve later, violating its greedy assumption; algorithms such as Bellman–Ford address different weight constraints.

**Example:** For travel routes with nonnegative duration, maintain the best known distance and push improved candidates into a heap. When removing an entry, skip it if it is stale compared with the current best distance.

**Trade-off / misconception:** Dijkstra's conventional heap-based complexity depends on the priority-queue implementation and graph representation. Dart core does not expose a general-purpose heap, so use a suitable maintained dependency or implement only when justified.

**Follow-up:** Why can duplicate heap entries be simpler than implementing decrease-key?

## ALG-016 — Top-k with a heap or full sort

**Tags:** `data-structures` `heap` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Heaps and greedy practice](../algorithms/07-heaps-and-greedy.md)

**Question:** How do you choose between sorting all values and maintaining a heap for top-k?

**Concise answer:** Sorting all `n` values is typically `O(n log n)`. If `k` is much smaller than `n`, a size-`k` heap can take `O(n log k)` time and `O(k)` extra space; for one pass over a stream, it can avoid storing all values.

**Example:** To retain the largest `k` scores, keep a min-heap of size at most `k`. If the next score exceeds the minimum, replace the minimum; the root is the smallest member of the current top `k`.

**Trade-off / misconception:** If the result must be sorted, add the cost to order the selected `k` results. Tie policy, comparator consistency, and input mutability still matter.

**Follow-up:** At what relationship between `k` and `n` might full sorting be simpler or faster in practice?

## ALG-017 — How do you defend a greedy algorithm?

**Tags:** `algorithms` `greedy` `advanced`
**Expected depth:** 4 minutes
**Related:** [Heaps and greedy practice](../algorithms/07-heaps-and-greedy.md)

**Question:** What evidence do you need before trusting a locally optimal choice?

**Concise answer:** A plausible heuristic is not a proof. Show an exchange argument, a cut/stays-ahead argument, or another correctness proof that a locally optimal choice can be part of a global optimum. If that structure is missing, compare against exhaustive small cases or consider dynamic programming.

**Example:** For selecting the maximum number of non-overlapping activities, sorting by earliest finishing time is defensible: replace the first activity of any optimal solution with the earliest-finishing compatible choice; this cannot reduce the remaining available time.

**Trade-off / misconception:** “Pick the largest reward first” often fails when choices interact. A counterexample is a useful way to reject an invalid greedy rule, not a proof that every greedy rule is wrong.

**Follow-up:** How would you turn a failed greedy intuition into a dynamic-programming state?

## ALG-018 — Backtracking and pruning

**Tags:** `algorithms` `backtracking` `advanced`
**Expected depth:** 4 minutes
**Related:** [Backtracking and dynamic programming practice](../algorithms/08-backtracking-and-dp.md)

**Question:** What makes backtracking correct, and when is pruning safe?

**Concise answer:** Backtracking explores a decision tree: choose, recurse, then undo the choice. It is complete when every valid candidate is represented by a path. Pruning is safe only when a partial state cannot lead to a valid or better solution under the stated objective.

**Example:** For generating subsets, at index `i` either exclude or include the item, recurse to `i + 1`, and restore the working selection. There are `2^n` subsets, before accounting for copying emitted results.

**Trade-off / misconception:** Pruning based on an unstated assumption can drop valid solutions. For duplicate values, sorting and skipping equivalent choices at the same depth may avoid duplicate outputs, but the exact rule depends on the problem.

**Follow-up:** How can memoization help if different decision paths reach an equivalent remaining subproblem?

## ALG-019 — Dynamic programming: state, recurrence, and order

**Tags:** `algorithms` `dynamic-programming` `advanced`
**Expected depth:** 5 minutes
**Related:** [Backtracking and dynamic programming practice](../algorithms/08-backtracking-and-dp.md)

**Question:** How do you derive a dynamic-programming solution rather than memorize one?

**Concise answer:** Define the subproblem state so it contains enough information to determine future choices, write a recurrence from smaller states, establish base cases, prove the recurrence covers the optimum, choose memoization or tabulation, and analyze the number and cost of states.

**Example:** For minimum coins to make amount `a`, `dp[a] = 1 + min(dp[a - coin])` over usable coins, with `dp[0] = 0` and unreachable states represented explicitly. With `A` target amount and `C` coin types, the basic approach is `O(A × C)` time and `O(A)` space.

**Trade-off / misconception:** Memoization and tabulation are evaluation strategies, not different recurrences. Compressing dimensions saves memory only when discarded states will not be needed later; iteration direction can change whether an item may be reused.

**Follow-up:** What state would you add if the problem limits the number of uses of each coin?

## ALG-020 — Design an LRU cache

**Tags:** `algorithms` `design` `advanced`
**Expected depth:** 5 minutes
**Related:** [App-flavored algorithms](../algorithms/09-app-flavored-algorithms.md)

**Question:** How can an LRU cache support expected `O(1)` lookup, insertion, and eviction?

**Concise answer:** Combine a hash map from key to node with a doubly linked list ordered by recency. A successful `get` moves the node to the most-recent end; insertion adds there; when capacity is exceeded, remove the least-recent node and its map entry.

**Example:** If capacity is two and accesses are `A`, `B`, `A`, then inserting `C` evicts `B`, not `A`.

**Trade-off / misconception:** A `Map` alone does not automatically provide the required recency-update and eviction contract. Define capacity-zero behavior, whether a cached `null` differs from a miss, concurrency assumptions, and whether entries need TTL or size weighting.

**Follow-up:** How does a production image/data cache differ from a simple interview LRU?

## ALG-021 — Merge paginated data without duplicates

**Tags:** `mobile` `pagination` `collections` `intermediate`
**Expected depth:** 4 minutes
**Related:** [App-flavored algorithms](../algorithms/09-app-flavored-algorithms.md), [server-state questions](03-state-management-and-server-state.md#state-012--pagination-and-infinite-queries)

**Question:** A paginated API can repeat an item across pages. How do you merge pages while preserving display order?

**Concise answer:** Define the stable item identity and duplicate-update policy. Scan existing and incoming items in display order while tracking IDs in a set/map; retain the first or latest occurrence according to the contract. This is expected `O(n + m)` time and `O(n + m)` identity storage for page sizes `n` and `m`.

**Example:** For a feed, append newly seen IDs, but replace an existing item's fields in its current position if the API returns an updated copy. Keep the policy deterministic and test overlap between adjacent pages.

**Trade-off / misconception:** Deduplication does not solve out-of-order page responses, deleted records, cursor invalidation, or inconsistent sort keys. Those require request identity and synchronization policy as well as a merge algorithm.

**Follow-up:** What would you do if a refreshed first page changes the ordering of items already loaded?

## ALG-022 — Debounce, throttle, and stale-result suppression

**Tags:** `mobile` `async` `timing` `intermediate`
**Expected depth:** 4 minutes
**Related:** [App-flavored algorithms](../algorithms/09-app-flavored-algorithms.md), [async and concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** Compare debounce, throttle, and latest-request-wins for search-as-you-type.

**Concise answer:** Debounce waits for a quiet interval before starting work; throttle limits starts to at most one per interval; latest-request-wins allows overlap but only publishes a result if it still corresponds to the newest input. These solve different timing and correctness problems.

**Example:** Increment a generation counter for each query. Capture it before awaiting the repository; after the await, publish only if the captured generation still equals the current generation. Also cancel a timer/request where supported to save work, but do not rely on cancellation alone to prevent stale publication.

**Trade-off / misconception:** Debouncing does not guarantee responses finish in request order. Cancellation may be best-effort, and an old request can still complete; guard result application as well.

**Follow-up:** What should happen to the current result while a newer debounced request is pending?

## ALG-023 — Correctness invariants and proof sketches

**Tags:** `reasoning` `correctness` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Problem-solving and proof method](../../deep-dives/algorithms-and-data-structures.md#6-a-reliable-problem-solving-and-proof-method)

**Question:** What is an invariant, and how do you use one during an interview?

**Concise answer:** An invariant is a property that remains true at each relevant program point. State why it holds initially, why each iteration preserves it, and why termination makes it imply the desired result.

**Example:** In the lower-bound search above, all indices below `low` contain values less than the target, and all indices at or above `high` are candidates not yet ruled out. Each iteration shrinks `[low, high)` while preserving the partition.

**Trade-off / misconception:** “The loop eventually works” is not a correctness explanation. A compact proof tied to the code is more useful than a formal proof unrelated to the actual invariant.

**Follow-up:** What invariant would you state for a sliding window with at most `k` distinct values?

## ALG-024 — Edge cases, property tests, and brute-force oracles

**Tags:** `testing` `algorithms` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md), [algorithms practice guide](../algorithms/README.md)

**Question:** How do you build confidence in an optimized algorithm during an interview and before production?

**Concise answer:** Test the contract's boundaries and invariants: empty/minimal input, duplicates, all-equal values, sorted/reversed input, no solution, multiple solutions, and maximum constraints. For manageable random inputs, compare the optimized solution against a simple brute-force oracle.

**Example:** Generate short integer arrays, compare an optimized subarray-target counter with a nested-loop implementation, and include negative, zero, and positive values. A mismatch gives a small reproducible counterexample.

**Trade-off / misconception:** Passing representative examples is not a proof; a brute-force oracle is useful only when its own semantics are clear and its input sizes stay small. Avoid flaky randomness by using a fixed seed or recording failing cases.

**Follow-up:** Which algorithm properties are especially suitable for property-based assertions?

## ALG-025 — Recursion, Unicode, and Dart-specific pitfalls

**Tags:** `dart` `correctness` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Dart collection behavior](../../deep-dives/algorithms-and-data-structures.md#dart-specific-correctness-details), [Dart fundamentals](../../01-dart-fundamentals.md)

**Question:** Name Dart details that can make an otherwise familiar algorithm incorrect or unexpectedly expensive.

**Concise answer:** Watch for `List.sort` mutating its receiver, equality/hash semantics in maps and sets, repeated list/string copying, recursive depth, nullable results, and what a “character” means. Dart string indices and `length` operate on UTF-16 code units, which do not always match Unicode scalar values or user-perceived grapheme clusters.

**Example:** A user-facing character counter may need grapheme clusters rather than `text.length`; a protocol algorithm may intentionally operate on code units or runes instead. State which unit the contract requires.

**Trade-off / misconception:** Translating a solution mechanically from another language can import incorrect assumptions about collection guarantees, string indexing, integer bounds, or mutation.

**Follow-up:** How would you avoid mutating caller-owned input before sorting it?

## ALG-026 — When should CPU-heavy work leave the UI isolate?

**Tags:** `flutter` `performance` `advanced`
**Expected depth:** 4 minutes
**Related:** [Dart concurrency](../../02-dart-advanced-and-concurrency.md), [layout and performance](../../04-layout-rendering-and-performance.md), [async/concurrency lab](../../deep-dives/dart-async-and-concurrency-lab.md)

**Question:** A large transformation causes visible jank. How do you decide whether to optimize it, chunk it, or use an isolate?

**Concise answer:** Profile first to confirm UI-isolate CPU work is the bottleneck. Reduce needless work and allocations, then consider incremental/chunked processing when responsiveness and cancellation matter, or an isolate for substantial CPU-bound work that can be transferred efficiently. Include serialization/copying and platform constraints in the decision.

**Example:** Parsing a large payload may be moved off the UI isolate if measurement shows parsing is responsible for frame misses; pass only the data needed and avoid repeated large transfers. For smaller work, simplifying the algorithm or processing a bounded chunk per frame may be cheaper.

**Trade-off / misconception:** `async` does not automatically move synchronous CPU work off the UI isolate. Isolates have startup and message-transfer costs; spawning one for every tiny calculation can make performance worse.

**Follow-up:** What metrics and representative device/data sizes would you gather before changing the design?

## ALG-027 — Communicate complexity and trade-offs under pressure

**Tags:** `interview` `communication` `senior`
**Expected depth:** 3 minutes
**Related:** [Algorithms deep dive](../../deep-dives/algorithms-and-data-structures.md), [timed practice rounds](README.md#timed-interview-rounds)

**Question:** How do you communicate a solution when the interviewer challenges your approach?

**Concise answer:** Separate facts from assumptions, explain the baseline and bottleneck, state the key invariant and complexity, and respond to the counterexample by revisiting the contract or proof. Treat hints as collaboration; update the solution transparently instead of defending a flawed idea.

**Example:** “I used a sliding window assuming nonnegative values. With negative values, shrinking is not monotonic, so that proof fails. I’ll switch to prefix sums and a map; the expected-time argument then depends on hash behavior.”

**Trade-off / misconception:** Confidence is not rigidity. Senior-level communication shows how you detect and correct an assumption without losing track of correctness or time.

**Follow-up:** How would you prioritize what to explain if only a few minutes remain?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record a solved problem, proof sketch, tested implementation, or mock-interview feedback as evidence.

| ID | Score | Evidence / next action |
|---|---:|---|
| ALG-001–006 |  |  |
| ALG-007–012 |  |  |
| ALG-013–018 |  |  |
| ALG-019–023 |  |  |
| ALG-024–027 |  |  |
