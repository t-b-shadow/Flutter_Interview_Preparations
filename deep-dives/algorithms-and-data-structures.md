# Algorithms and Data Structures — Senior Flutter Interview Deep Dive

> **Goal:** Solve coding problems methodically, choose suitable data structures, implement idiomatic Dart, and explain correctness, complexity, and trade-offs. Interview algorithms are not isolated from app engineering: the same reasoning appears in pagination, caching, search, event processing, and UI performance.

> **Practice collection:** [Algorithms practice index](../practice/algorithms/README.md). The collection is being built progressively; use its prompts before reading full solutions.

## 1. What interviewers evaluate

A strong solution is more than code that passes the happy path. Interviewers commonly look for whether you can:

1. Clarify the contract and constraints before coding.
2. Choose a simple correct baseline and identify its cost.
3. Recognize a useful pattern or data structure from the constraints.
4. State and maintain a correctness invariant.
5. Implement cleanly in Dart, including edge cases and equality behavior.
6. Analyze time and auxiliary space honestly.
7. Test boundaries and explain trade-offs without overengineering.

A practical communication loop:

```text
Restate → clarify constraints → baseline → optimize → prove → test → analyze
```

Think aloud, but keep the narration relevant. State assumptions that affect the solution: sorted input, duplicate handling, stable ordering, whether mutation is allowed, whether an answer always exists, and how large the input can be.

## 2. Read constraints before selecting an algorithm

Input size is often the strongest clue for an acceptable complexity, but time limits and constant factors matter too. Ask for bounds rather than inferring them from the story.

| Typical input scale                            | Often worth considering first                     | Caution                                                                |
| ---------------------------------------------- | ------------------------------------------------- | ---------------------------------------------------------------------- |
| Tiny, tightly bounded (`n` around a few dozen) | Simple quadratic solution, exhaustive search      | A clearer simple solution can be preferable if bounds truly stay small |
| Hundreds or low thousands                      | `O(n²)` may be viable                             | Nested work can still be too large in repeated operations              |
| Tens/hundreds of thousands                     | `O(n log n)` or `O(n)` is a common target         | Sorting, allocation, and expensive inner-loop work are visible         |
| Very large or streaming                        | Near-linear, bounded-memory, incremental approach | Clarify whether input can be revisited or stored                       |

These are rough heuristics, not guarantees. Ask about memory limits, value ranges, sortedness, duplicates, mutability, and whether input is a stream. Prefer a correct complexity argument to guessing a platform's exact operation budget.

## 3. Complexity analysis that is useful in practice

- **Time complexity:** How work grows with input size. State worst-case or expected/average-case assumptions as appropriate.
- **Auxiliary space:** Extra working memory, commonly excluding the returned output. Say explicitly if your convention includes output.
- **Best/average/worst case:** Relevant when input shape or hashing affects work. Do not present average behavior as a worst-case guarantee.
- **Amortized cost:** Average cost across a sequence of operations, even if one operation can be expensive. A growable array append is the classic example: occasional resizing costs more, but appends are amortized constant time under the conventional dynamic-array model.
- **Output-sensitive complexity:** When the algorithm must emit `k` answers, its running time may depend on both input size and output size.

Examples:

- One pass over `n` values with a hash map: expected `O(n)` time, `O(n)` auxiliary space; pathological hash behavior can be worse.
- Sort then scan: typically `O(n log n)` time; the library/API contract and implementation determine exact auxiliary storage and stability.
- Generate every subset: `2^n` subsets before counting the cost of copying each output.

Do not stop at Big-O when a Flutter/mobile workload is involved. Also consider allocation volume, copying, large strings/images, garbage collection, battery, main-isolate blocking, and whether the work should be incremental or offloaded after profiling.

## 4. Dart collection costs and behavior

The table below describes conventional costs for the standard growable list and hash-based collection use cases. Dart APIs do not promise every implementation detail as a universal Big-O contract; verify a specific collection's documentation when the guarantee matters.

| Operation / structure                   | Typical cost           | Notes                                                                                                     |
| --------------------------------------- | ---------------------- | --------------------------------------------------------------------------------------------------------- |
| `List[index]`, replace at index         | `O(1)`                 | Requires an in-range valid index                                                                          |
| Growable `List.add`                     | Amortized `O(1)`       | A resize may copy elements                                                                                |
| `List.insert(i, value)` / `removeAt(i)` | `O(n)`                 | Elements after `i` shift                                                                                  |
| `List.contains` / `indexOf`             | `O(n)`                 | Linear scan                                                                                               |
| `List.sort`                             | Typically `O(n log n)` | Mutates the list; do not assume stable ordering unless guaranteed by the API in use                       |
| Hash `Set` add/contains/remove          | Expected `O(1)`        | Depends on well-behaved `==`/`hashCode`; worst case can degrade                                           |
| Hash `Map` get/put/remove               | Expected `O(1)`        | Same hashing caveat; custom map implementations may differ                                                |
| `Queue` add/remove at ends              | `O(1)` typical         | `Queue` from `dart:collection`; avoid using `list.removeAt(0)` as a queue                                 |
| Binary heap peek                        | `O(1)`                 | Insert/remove-best typically `O(log n)`; Dart's standard core library does not provide a general heap API |
| Tree lookup/insert                      | `O(log n)` if balanced | A plain unbalanced BST can degrade to `O(n)`                                                              |

### Dart-specific correctness details

- A `final List<T>` prevents rebinding the variable, not mutation of the list. Use an unmodifiable copy/view when a caller must not mutate shared state.
- `Map` and `Set` use key equality and `hashCode`. If two keys compare equal, they must have equal hash codes. Mutating a key in a way that changes its equality/hash while stored can make lookup incorrect.
- The default map/set commonly used for ordinary literals are hash-based; iteration ordering is not a substitute for an explicit ordering contract. Choose an ordered/sorted collection deliberately when order matters.
- `List.sort` mutates the receiver. Copy first if the input must remain unchanged, and include an explicit tie-breaker if stable order matters.
- Repeatedly concatenating immutable strings can allocate repeatedly. Prefer a `StringBuffer` when assembling many pieces.
- Dart strings are sequences of UTF-16 code units. `String.length`, indexing, Unicode scalar values (`runes`), and user-perceived grapheme clusters are not always the same. Use the right unit for the problem; a UI word/character counter may need grapheme-cluster handling.
- Recursion uses stack space. For input-dependent deep traversal, an explicit stack/queue may avoid stack overflow and make memory usage clearer.

## 5. Data structures: choose from required operations

| Structure                 | Use when you need                                    | Common operations / cost                                 | Dart notes                                                                                           |
| ------------------------- | ---------------------------------------------------- | -------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `List<T>` (dynamic array) | Indexed access, ordered values, iteration            | Index `O(1)`; middle insert/delete `O(n)`                | Great default for ordered results and UI collections                                                 |
| `Set<T>`                  | Uniqueness or membership checks                      | Expected membership/update `O(1)`                        | Equality and `hashCode` define identity                                                              |
| `Map<K,V>`                | Lookup/aggregation by key                            | Expected lookup/update `O(1)`                            | Frequency maps, indexes, memoization                                                                 |
| Stack                     | Last-in-first-out work                               | Push/pop `O(1)`                                          | A `List` with `add`/`removeLast` or `Queue` with `addLast`/`removeLast`                              |
| Queue/deque               | First-in-first-out or both-end operations            | End operations `O(1)` typical                            | `Queue` from `dart:collection`; useful for BFS and sliding windows                                   |
| Linked list               | Local splice when node identity is already available | Splice `O(1)`; finding node `O(n)`                       | Usually not the best default in Dart because pointer/object overhead and cache locality can dominate |
| Heap / priority queue     | Repeatedly retrieve smallest/largest priority        | Peek `O(1)`, insert/remove `O(log n)`                    | Use an existing maintained package if needed; implement only when the exercise requires it           |
| Tree                      | Hierarchy, ordered search, range queries             | Depends on balanced structure                            | Distinguish binary tree, BST, balanced tree, and heap; they are not synonyms                         |
| Trie                      | Prefix lookup/autocomplete                           | `O(L)` in key length, subject to alphabet/representation | Memory can be high; compare against sorted lists or backend search                                   |
| Graph                     | Relationships and paths                              | Traversal `O(V + E)` with adjacency lists                | Model directed/undirected and weighted/unweighted edges explicitly                                   |

The best data structure minimizes the operations your contract actually needs. Do not implement a linked list or balanced tree merely because it appears in an interview syllabus.

## 6. A reliable problem-solving and proof method

### Step A — Clarify the contract

Write down:

- input shape/ranges, empty input, and nullability;
- output format and whether there may be zero, one, or many answers;
- duplicates, ordering, ties, and stable behavior;
- mutation constraints and ownership of input/output;
- sortedness, value range, graph direction/weight, or other useful preconditions.

### Step B — Produce a baseline

State a simple approach even if it is not optimal. Example: checking every pair for Two Sum is `O(n²)` time and `O(1)` auxiliary space. This provides a correctness reference for optimization.

### Step C — Find structure in repeated work

Ask:

- Am I recomputing membership/counts? Use a set/map.
- Is the input sorted or can sorting simplify the relationship? Consider two pointers/binary search.
- Does the solution depend on a contiguous region? Consider a sliding window or prefix sums.
- Are choices nested and reversible? Consider backtracking.
- Do subproblems repeat? Consider memoization or dynamic programming.
- Is the next item always the globally best available by priority? Consider a heap, greedy proof, or both.
- Is the problem a reachability/dependency relation? Consider BFS/DFS/topological ordering.

### Step D — State an invariant

An invariant is a fact that remains true at a loop boundary and justifies the next step. Examples:

- A sliding-window map contains exactly the counts of values in the current window.
- A BFS queue contains discovered but not-yet-processed vertices, and each vertex is enqueued once.
- A lower-bound binary search keeps the answer in `[low, high)`.
- A monotonic stack is ordered by the property needed to resolve the next candidate.

### Step E — Prove, test, analyze

Explain initialization, why each transition preserves the invariant, and why termination yields the answer. Then test the smallest input, boundaries, duplicates, already-sorted/reverse-sorted cases, and adversarial ordering. Finally state time and auxiliary space, including output/copy costs where relevant.

## 7. Core algorithm patterns

### 7.1 Frequency map / membership index

**Recognition:** Count occurrences, find complements, detect duplicates, group values, or turn repeated scans into lookups.

Two Sum demonstrates the pattern. The map stores the earliest index for each seen number. Check the complement before inserting the current value so an element is not paired with itself.

```dart
List<int> twoSumIndices(List<int> values, int target) {
  final firstIndexByValue = <int, int>{};

  for (var index = 0; index < values.length; index++) {
    final value = values[index];
    final complement = target - value;
    final matchIndex = firstIndexByValue[complement];
    if (matchIndex != null) return [matchIndex, index];
    firstIndexByValue.putIfAbsent(value, () => index);
  }

  return const [];
}
```

**Correctness idea:** Before processing index `i`, the map contains a valid earlier index for every previously seen value. If a complement exists, those two indices satisfy the target; otherwise record the current value for future elements.

**Complexity:** Expected `O(n)` time and `O(n)` auxiliary space. This contract returns an empty list when no pair exists; an interview prompt may instead guarantee a solution or require an exception/null.

### 7.2 Two pointers

**Recognition:** Sorted input, pairs/triples, merging, partitioning, or converging from both ends.

For sorted `numbers`, a pair sum below target needs a larger value, so advance the left pointer; a sum above target needs a smaller value, so retreat the right pointer. This depends on sorted order. Sorting arbitrary input first changes the cost and may lose original indices unless preserved.

**Common bug:** Moving both pointers after every comparison can skip valid answers. State which pointer movement is justified by the ordering invariant.

### 7.3 Sliding window

**Recognition:** A contiguous subarray/substring whose validity can be updated when one item enters/leaves.

For a longest substring with no repeated Unicode scalar values, one can track each rune's most recent index and move the left edge forward. This is a problem over runes, not necessarily user-perceived grapheme clusters.

```dart
int longestUniqueRuneSpan(String text) {
  final runes = text.runes.toList(growable: false);
  final lastSeen = <int, int>{};
  var left = 0;
  var best = 0;

  for (var right = 0; right < runes.length; right++) {
    final previous = lastSeen[runes[right]];
    if (previous != null && previous >= left) {
      left = previous + 1;
    }
    lastSeen[runes[right]] = right;
    final length = right - left + 1;
    if (length > best) best = length;
  }
  return best;
}
```

Each pointer only moves forward, so traversal is `O(n)` expected time and `O(k)` space for distinct runes in the input. Use a different representation if the prompt defines “character” as a grapheme cluster.

### 7.4 Prefix sums

**Recognition:** Many range-sum queries or subarray sums where the sum can be represented as a difference of cumulative prefixes.

For half-open range `[start, end)`, define `prefix[0] = 0`; then `sum(start, end) = prefix[end] - prefix[start]`. With negative numbers, a sliding window based only on sum comparisons may fail; a prefix-sum frequency map can solve “subarray sum equals target” in expected linear time.

Clarify integer range/overflow constraints when inputs can be large. Prefix arrays use `O(n)` additional memory; for one query, a direct scan may be simpler.

### 7.5 Binary search and boundary search

**Recognition:** Monotonic predicate over a sorted array or answer range. Search the boundary, not just a matching value.

```dart
int lowerBound(List<int> sorted, int target) {
  var low = 0;
  var high = sorted.length; // half-open: answer may be length
  while (low < high) {
    final middle = low + (high - low) ~/ 2;
    if (sorted[middle] < target) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}
```

The invariant is that the first qualifying index remains in `[low, high)`. The result is the insertion point before the first value `>= target`, including `sorted.length` if none qualifies. Complexity is `O(log n)` time and `O(1)` auxiliary space.

For “binary search on answer,” first prove feasibility is monotonic (for example, if capacity `c` is feasible, any larger capacity is also feasible). Without monotonicity, binary search is not justified.

### 7.6 Sorting and intervals

**Recognition:** Merge overlaps, schedule work, find a median/order statistic, or simplify pairwise comparisons.

A standard interval merge strategy sorts by start, then scans while maintaining the merged interval with greatest end. Typical total time is `O(n log n)`, with additional output storage. Clarify whether touching endpoints overlap (e.g. `[1,3]` and `[3,5]`) and whether input order must be preserved.

Dart's `List.sort` mutates its receiver. If input immutability matters, copy it. Add a deterministic tie-breaker when equal primary keys need reproducible ordering; never assume stability without an API guarantee.

### 7.7 Monotonic stack or deque

**Recognition:** Next greater/smaller element, histogram spans, or maintaining a rolling min/max.

A monotonic stack discards candidates that can no longer be answers. Though a loop may contain a nested `while`, each item is pushed and popped at most once, yielding amortized `O(n)` time. Be precise about strict vs. non-strict comparison when equal values occur.

A monotonic deque supports sliding-window minimum/maximum: remove expired indices from the front and dominated values from the back. Store indices when window expiration matters.

### 7.8 Graph traversal: BFS and DFS

**Recognition:** Reachability, shortest path in an unweighted graph, connected components, dependency traversal, or flood fill.

BFS explores by distance layers and gives shortest edge-count paths in an unweighted graph. Mark a node visited when enqueueing, not only when dequeued, to prevent duplicate queue entries in graphs with converging paths.

```dart
import 'dart:collection';

List<int> breadthFirstOrder(Map<int, List<int>> graph, int start) {
  final visited = <int>{start};
  final queue = Queue<int>()..addLast(start);
  final order = <int>[];

  while (queue.isNotEmpty) {
    final node = queue.removeFirst();
    order.add(node);
    for (final neighbor in graph[node] ?? const <int>[]) {
      if (visited.add(neighbor)) queue.addLast(neighbor);
    }
  }
  return order;
}
```

With adjacency lists, traversal is `O(V + E)` over reachable vertices/edges and uses `O(V)` auxiliary space. For a directed graph, adjacency direction matters. DFS can use recursion or an explicit stack; recursive depth can be unsafe for adversarially deep input.

For topological ordering of a directed acyclic graph, Kahn's algorithm uses in-degrees and a queue; if fewer than `V` nodes are emitted, a cycle exists. That cycle check is essential when the graph may not be acyclic.

### 7.9 Backtracking

**Recognition:** Enumerate combinations/permutations, solve constraint assignments, or explore choices where invalid partial candidates can be pruned.

General recipe:

1. If the current partial solution is complete, record/copy it.
2. Iterate legal next choices.
3. Apply a choice.
4. Recurse.
5. Undo the choice (backtrack).

Worst-case time is often exponential. Pruning can reduce explored paths but usually does not change the worst-case bound. Copy a solution at the point it is recorded; otherwise later mutation may change all stored answers.

### 7.10 Greedy algorithms

**Recognition:** A locally best choice appears to move toward an optimum—but intuition is not proof.

A greedy solution needs a correctness argument, often an exchange argument or a “stays ahead” proof. Interval scheduling by earliest finish time is a classic example under its precise assumptions. If you cannot show why a local choice preserves an optimal solution, compare against dynamic programming or search rather than labeling it greedy.

### 7.11 Dynamic programming

**Recognition:** Overlapping subproblems plus an optimal-substructure/recurrence relation.

Before coding, define:

- the state (what information uniquely describes a subproblem);
- the recurrence (how a state depends on smaller states);
- base cases;
- evaluation order (top-down memoization or bottom-up tabulation);
- whether memory can be reduced after dependencies are understood.

For Fibonacci, naive recursion repeats work exponentially; memoization/tabulation computes each index once, `O(n)` time. Space may be reduced to `O(1)` because only two prior values are needed. For more complex recurrences, do not compress storage until you can explain which previous rows/columns remain necessary.

### 7.12 Divide and conquer

**Recognition:** Split a problem into smaller independent subproblems, solve them, and combine results. Analyze the recurrence (e.g. merge sort has `O(n log n)` time). Recursion depth and temporary allocations matter in Dart; use iterative alternatives if stack depth or allocation becomes an issue.

## 8. Common interview implementation patterns in Dart

### Frequency map

```dart
Map<T, int> frequencies<T>(Iterable<T> values) {
  final counts = <T, int>{};
  for (final value in values) {
    counts.update(value, (count) => count + 1, ifAbsent: () => 1);
  }
  return counts;
}
```

Map keys rely on equality/hash contracts. For composite values, implement stable `==` and `hashCode` or map to a canonical key.

### Stack and queue

```dart
final stack = <int>[];
stack.add(10);
final top = stack.removeLast();

final queue = Queue<int>()..addLast(10);
final first = queue.removeFirst();
```

Guard empty pops/removals if emptiness is possible. `List.removeAt(0)` shifts later items and is not an efficient queue operation for large inputs.

### Immutable output versus mutation

State whether the function mutates its input. Copying an `n`-element list costs `O(n)` time and space. A view may still expose mutable backing storage; understand ownership. Avoid defensive copies in every layer without a reason, but do not leak mutable internals when callers depend on invariants.

## 9. App-flavored algorithm problems

Algorithms show up in senior Flutter work, often as product behavior rather than puzzle prompts:

- **LRU cache:** hash map for lookup plus doubly linked ordering for recency; average `O(1)` get/put with careful eviction and ownership. Prefer a maintained cache when production requirements include TTL, size limits, persistence, or concurrency.
- **Deduplicate paginated feed:** use stable domain IDs and define “first wins,” “last wins,” or merge fields; preserve intended ordering.
- **Merge sorted pages:** two-pointer merge can avoid resorting if both pages are sorted; define duplicate identity and cursor overlap.
- **Debounce/throttle:** timers reduce work frequency; define leading/trailing behavior, cancellation, and disposal. They do not cancel requests already in flight.
- **Bounded retry/backoff:** cap attempts and delay, add jitter, honor server policy, and only retry operations safe under their idempotency semantics.
- **Stale request suppression:** generation/version checks prevent late responses from replacing newer state; transport cancellation is separate.
- **Event aggregation:** maps/count-min structures or windows may help, but privacy, retention, ordering, and memory bounds are part of the design.

When an interview question has a practical-app version, discuss the data policy and failure cases as well as the data structure.

## 10. A coding interview checklist

Before finalizing an answer, ask:

- [ ] Did I clarify duplicates, ordering, mutation, and no-solution behavior?
- [ ] Does the algorithm handle empty and minimal input?
- [ ] Are indices and inclusive/exclusive boundaries consistent?
- [ ] Does the map/set key have correct equality and `hashCode`?
- [ ] Is the algorithm iterative where recursion depth can grow with input?
- [ ] Did I account for sorting/copying/output allocation in complexity?
- [ ] Does the loop invariant explain pointer movement or state updates?
- [ ] Did I test repeated, negative, boundary, sorted, and adversarial cases as relevant?
- [ ] Did I explain assumptions behind expected or amortized costs?
- [ ] Can a simpler implementation meet the constraints with lower risk?

## 11. Interview questions and concise answers

### Q1. When is a hash map solution `O(1)`?

**Answer:** A single lookup/update is expected constant time under normal hash distribution and a suitable equality/hash implementation. It is not a universal worst-case guarantee. A full pass doing a bounded number of such operations is expected `O(n)` time and typically `O(n)` additional space.

### Q2. Why is `List.removeAt(0)` a poor BFS queue?

**Answer:** A growable list must shift the remaining elements after removing index zero, making each dequeue linear in the current length and potentially turning a traversal quadratic. A queue/deque supports end operations without that repeated shift.

### Q3. What is the difference between amortized and average-case complexity?

**Answer:** Amortized analysis bounds the cost across a sequence of operations, even if an individual operation is expensive. Average-case analysis assumes a distribution over inputs or execution cases. They are different assumptions and should be named accurately.

### Q4. How do you know a greedy algorithm is correct?

**Answer:** I need a proof, commonly an exchange argument showing that an optimal solution can be transformed to include the greedy choice without making it worse, or a stays-ahead argument. A locally attractive choice is not enough.

### Q5. When should you use dynamic programming?

**Answer:** When subproblems overlap and the problem has a valid recurrence/optimal substructure. I define state, recurrence, base cases, and evaluation order first, then decide between memoization and tabulation and optimize memory only after correctness is clear.

### Q6. How do you choose between sorting and a hash-based approach?

**Answer:** Compare constraints and requirements: expected hash time/extra space versus sort cost, deterministic ordering, ability to exploit sorted input, and whether output needs sorting anyway. Include mutation/copying and custom equality costs.

### Q7. Does `List.sort` preserve the order of equal values?

**Answer:** I do not assume stability unless the API contract guarantees it. If stable ordering is required, add an original-index tie-breaker or use an explicitly stable algorithm/API.

### Q8. Would you implement a heap or linked list in a Flutter app?

**Answer:** Only if the workload benefits from its operations and existing abstractions do not fit. For interview practice, I can implement one to demonstrate invariants; in production I consider maintenance, allocation, package quality, and workload measurements before owning a custom structure.

## 12. Progressive study plan

1. **Foundations:** complexity, Dart collections, frequency maps, stable deduplication, two pointers.
2. **Core patterns:** sliding window, prefix sums, binary search, intervals, stacks/queues, sorting.
3. **Traversal:** BFS/DFS, trees, graphs, topological ordering, cycle detection.
4. **Optimization:** greedy proofs, heaps, backtracking, dynamic programming, divide-and-conquer.
5. **Application problems:** LRU, paginated merge/dedup, debounce/throttle, retry/backoff, stale request suppression.
6. **Mock rounds:** solve unseen problems under time constraints, then explain correctness and trade-offs aloud.

Move on when you can recognize the pattern from a prompt, implement without copied templates, test edge cases, and explain complexity. Reading a solution is not evidence of mastery.

## Related material

- [Coding exercises and solutions](../17-coding-exercises-and-solutions.md)
- [Advanced Dart and concurrency](../02-dart-advanced-and-concurrency.md)
- [State management and data flow](../05-state-management-and-data-flow.md)
- [State-management comparison lab](state-management/06-state-management-comparison-lab.md)
- [Algorithms practice collection](../practice/algorithms/README.md)
- [Problem Set 01 — Arrays and hash maps](../practice/algorithms/01-arrays-and-hash-maps.md)
- [Expansion roadmap](../plan.md)
