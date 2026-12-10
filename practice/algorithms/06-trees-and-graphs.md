# Problem Set 06 — Trees and Graphs

> **Tags:** tree traversal, BFS, DFS, shortest unweighted path, connected components, cycles, topological sort  
> **Recommended time:** 75–100 minutes for all six problems.  
> **Key idea:** Be precise about graph direction, visited-state timing, cycle assumptions, and whether every vertex is represented—even isolated ones.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project. BFS examples import `dart:collection`.

## Shared tree model

```dart
class TreeNode {
  const TreeNode(this.value, {this.left, this.right});

  final int value;
  final TreeNode? left;
  final TreeNode? right;
}
```

The tree problems assume an acyclic binary tree in which each child has at most one parent. A general graph with shared children or cycles requires visited tracking and a different contract.

## Problem 1 — Maximum depth of a binary tree

**Difficulty:** Easy–Medium  
**Pattern:** Depth-first traversal / explicit stack

### Prompt

Return the number of nodes on the longest path from root to any leaf. An empty tree has depth zero. Use an iterative solution so a very deep, skewed tree does not consume the Dart call stack.

### Hints

1. A recursive definition is `1 + max(leftDepth, rightDepth)`.
2. An explicit stack can carry both a node and its depth.
3. Track the maximum depth seen; push each non-null child with `depth + 1`.

<details>
<summary>Solution and reasoning</summary>

```dart
int maximumTreeDepth(TreeNode? root) {
  if (root == null) return 0;

  final pending = <(TreeNode, int)>[(root, 1)];
  var maximum = 0;

  while (pending.isNotEmpty) {
    final (node, depth) = pending.removeLast();
    if (depth > maximum) maximum = depth;

    final left = node.left;
    if (left != null) pending.add((left, depth + 1));
    final right = node.right;
    if (right != null) pending.add((right, depth + 1));
  }
  return maximum;
}
```

**Baseline:** Recursive DFS is concise and `O(n)` time, but uses call-stack depth proportional to tree height and can fail on adversarially deep inputs.

**Correctness:** Every pushed pair records a reachable node and its exact root-to-node depth. Every child is pushed with parent depth plus one. Each node is processed once, so the maximum recorded depth is the longest root-to-node path; in a finite tree that maximum ends at a leaf.

**Complexity:** `O(n)` time and `O(h)` auxiliary stack space for a depth-first traversal, where `h` is tree height (worst-case `O(n)`).

**Tests:**

```dart
expect(maximumTreeDepth(null), 0);
expect(maximumTreeDepth(const TreeNode(1)), 1);
expect(
  maximumTreeDepth(
    const TreeNode(1,
      left: TreeNode(2, left: TreeNode(4)),
      right: TreeNode(3),
    ),
  ),
  3,
);
```

**Follow-ups:** Compare recursive DFS, iterative DFS, and BFS by levels. Compute minimum depth and ensure a node is a leaf before returning. Discuss how to detect cycles if input is not actually a tree.

</details>

## Problem 2 — Iterative inorder traversal

**Difficulty:** Easy–Medium  
**Pattern:** Explicit traversal stack

### Prompt

Return the inorder sequence of a binary tree: left subtree, node, right subtree. Values may repeat. Do not mutate the tree.

### Hints

1. Recursive inorder is simple, but uses call stack.
2. Descend left while saving ancestors.
3. Visit the last saved node, then move to its right child.

<details>
<summary>Solution and reasoning</summary>

```dart
List<int> inorderValues(TreeNode? root) {
  final result = <int>[];
  final ancestors = <TreeNode>[];
  TreeNode? current = root;

  while (current != null || ancestors.isNotEmpty) {
    while (current != null) {
      ancestors.add(current);
      current = current.left;
    }

    final node = ancestors.removeLast();
    result.add(node.value);
    current = node.right;
  }
  return result;
}
```

**Baseline:** Recursive traversal visits each node once, with `O(h)` call-stack space. Iteration moves that state into an explicit list so depth and lifecycle are visible and not limited by recursive call depth.

**Correctness:** Before visiting a node, every node on the path to its leftmost unvisited descendant is saved in ancestor order. Popping visits the next node after its left subtree; then traversing its right subtree completes the left-node-right order.

**Complexity:** `O(n)` time and `O(h)` auxiliary stack space, excluding the `O(n)` returned output.

**Tests:**

```dart
expect(inorderValues(null), isEmpty);
expect(
  inorderValues(
    const TreeNode(4,
      left: TreeNode(2, left: TreeNode(1), right: TreeNode(3)),
      right: TreeNode(6, left: TreeNode(5), right: TreeNode(7)),
    ),
  ),
  [1, 2, 3, 4, 5, 6, 7],
);
expect(inorderValues(const TreeNode(2, left: TreeNode(2))), [2, 2]);
```

**Follow-ups:** Preorder and postorder traversal. Iterate a BST in ascending order. If the tree is not guaranteed acyclic, define visited semantics and avoid infinite traversal.

</details>

## Graph representation contract

For the graph problems below, use an adjacency list such as `Map<int, List<int>>`. Every vertex—including isolated vertices—must appear as a key. Neighbors must also be keys. Complexity is expressed in `V` vertices and `E` stored edges (counting each adjacency entry); avoid silently treating an adjacency matrix as an adjacency list.

## Problem 3 — Shortest path in an unweighted directed graph

**Difficulty:** Medium  
**Pattern:** BFS + parent reconstruction

### Prompt

Given a directed, unweighted adjacency list, return any shortest path from `start` to `target` as a list of vertices, including both endpoints. Return `null` if unreachable. Return `[start]` when they are the same known vertex. Each vertex must be a key in the graph map.

### Hints

1. BFS explores all vertices at distance `d` before distance `d + 1`.
2. Mark a node discovered when enqueueing it, not when later removing it.
3. Store each discovered node's parent so the path can be reconstructed.

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:collection';

List<int>? shortestUnweightedPath(
  Map<int, List<int>> graph,
  int start,
  int target,
) {
  if (!graph.containsKey(start) || !graph.containsKey(target)) return null;
  if (start == target) return [start];

  final parent = <int, int?>{start: null};
  final queue = Queue<int>()..addLast(start);

  while (queue.isNotEmpty) {
    final node = queue.removeFirst();
    for (final neighbor in graph[node]!) {
      if (parent.containsKey(neighbor)) continue;
      parent[neighbor] = node;
      if (neighbor == target) {
        final reversedPath = <int>[];
        int? cursor = target;
        while (cursor != null) {
          reversedPath.add(cursor);
          cursor = parent[cursor];
        }
        return reversedPath.reversed.toList();
      }
      queue.addLast(neighbor);
    }
  }
  return null;
}
```

**Baseline:** DFS can find a path but not necessarily a shortest one; enumerating simple paths may be exponential. BFS is appropriate because every edge has equal unit cost.

**Correctness:** FIFO order processes vertices in nondecreasing distance from `start`. The first time a vertex is discovered, its recorded parent gives a shortest path to it. Therefore the first discovery of `target` yields a shortest path. Recording on enqueue also ensures each vertex enters the queue at most once.

**Complexity:** `O(V + E)` time and `O(V)` auxiliary space.

**Tests:**

```dart
final directed = <int, List<int>>{
  0: [1, 2],
  1: [3],
  2: [3, 4],
  3: [5],
  4: [5],
  5: [],
  6: [],
};
final path = shortestUnweightedPath(directed, 0, 5)!;
expect(path.first, 0);
expect(path.last, 5);
expect(path.length, 4); // Three edges, which is shortest.
expect(shortestUnweightedPath(directed, 0, 6), isNull);
expect(shortestUnweightedPath(directed, 3, 3), [3]);
expect(shortestUnweightedPath(directed, 99, 3), isNull);
```

Do not assert one exact path if multiple shortest paths are valid. Check every consecutive pair is an edge and the path length is minimal.

**Follow-ups:** Weighted nonnegative edges require Dijkstra's algorithm, not ordinary BFS. Explain why negative weights need a different algorithm. Return distance only, or all shortest paths (which may be numerous).

</details>

## Problem 4 — Count connected components in an undirected graph

**Difficulty:** Medium  
**Pattern:** DFS/BFS over disconnected graph

### Prompt

Given an undirected adjacency list with all vertices represented, return the number of connected components. An isolated vertex forms its own component. The adjacency list is symmetric.

### Hints

1. Traversal from one unvisited vertex marks its entire component.
2. Repeat from each still-unvisited vertex.
3. Increment the component count only when beginning a new traversal.

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:collection';

int countConnectedComponents(Map<int, List<int>> graph) {
  final visited = <int>{};
  var components = 0;

  for (final start in graph.keys) {
    if (!visited.add(start)) continue;
    components++;

    final queue = Queue<int>()..addLast(start);
    while (queue.isNotEmpty) {
      final node = queue.removeFirst();
      for (final neighbor in graph[node]!) {
        if (visited.add(neighbor)) queue.addLast(neighbor);
      }
    }
  }
  return components;
}
```

**Baseline:** From every vertex, search every other vertex for reachability, repeating work; a straightforward implementation can cost `O(V(V+E))`.

**Correctness:** Starting at an unvisited vertex marks exactly the vertices reachable from it, which form one component. Every vertex in that component is marked before the outer loop can count it again. Each later unvisited start therefore belongs to a distinct component.

**Complexity:** `O(V + E)` time and `O(V)` auxiliary space.

**Tests:**

```dart
expect(countConnectedComponents({}), 0);
expect(countConnectedComponents({0: [], 1: [], 2: []}), 3);
expect(
  countConnectedComponents({
    0: [1],
    1: [0],
    2: [3],
    3: [2],
    4: [],
  }),
  3,
);
expect(countConnectedComponents({0: [1], 1: [0]}), 1);
```

**Follow-ups:** Count components in a directed graph (weakly connected vs. strongly connected are different definitions). Identify the largest component. Use union-find when edges arrive incrementally and only connectivity queries are required.

</details>

## Problem 5 — Detect a cycle in a simple undirected graph

**Difficulty:** Medium–Advanced  
**Pattern:** DFS + parent tracking

### Prompt

Return whether a simple undirected graph contains a cycle. The adjacency list is symmetric, with no self-loops and no parallel edges. It may be disconnected.

### Hints

1. A visited neighbor is not automatically a cycle in an undirected graph: the parent edge is expected.
2. Track each discovered vertex's parent.
3. A visited neighbor other than the current vertex's parent signals a non-tree edge and therefore a cycle under these assumptions.

<details>
<summary>Solution and reasoning</summary>

```dart
bool hasUndirectedCycle(Map<int, List<int>> graph) {
  final visited = <int>{};

  for (final start in graph.keys) {
    if (!visited.add(start)) continue;
    final parent = <int, int?>{start: null};
    final pending = <int>[start];

    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      for (final neighbor in graph[node]!) {
        if (neighbor == parent[node]) continue;
        if (!visited.add(neighbor)) return true;
        parent[neighbor] = node;
        pending.add(neighbor);
      }
    }
  }
  return false;
}
```

**Baseline:** Enumerate paths looking for a repeated vertex, which can repeat large amounts of work and grow exponentially without careful pruning.

**Correctness:** A DFS forest's parent edges are not cycles. For every other edge from a visited vertex to an already visited vertex, the forest path between the endpoints plus this non-tree edge forms a cycle. If no such edge appears in any component, the graph is a forest and has no cycle.

**Complexity:** `O(V + E)` time and `O(V)` auxiliary space.

**Tests:**

```dart
expect(hasUndirectedCycle({0: [1], 1: [0], 2: []}), isFalse);
expect(
  hasUndirectedCycle({0: [1, 2], 1: [0, 2], 2: [0, 1]}),
  isTrue,
);
expect(
  hasUndirectedCycle({
    0: [1], 1: [0],
    2: [3, 4], 3: [2, 4], 4: [2, 3],
  }),
  isTrue,
);
```

The simple-graph assumptions matter. A self-loop is a cycle of length one; parallel edges may form a length-two cycle. If those are allowed, handle them explicitly. For a directed graph, cycle detection needs different logic (such as DFS colors or topological elimination).

**Follow-ups:** Return an actual cycle. Detect cycles in directed graphs with white/gray/black states. Explain why checking `visited` without parent tracking falsely labels every ordinary undirected edge as a cycle.

</details>

## Problem 6 — Topological ordering and cycle detection

**Difficulty:** Medium–Advanced  
**Pattern:** Kahn's algorithm / in-degree queue

### Prompt

Given a directed graph representing prerequisites (`u -> v` means `u` must occur before `v`), return any topological ordering, or `null` if the graph contains a directed cycle. All vertices, including isolated ones, are map keys; all neighbors are keys.

### Hints

1. Which vertices can legally appear first?
2. Removing an emitted vertex reduces the in-degree of its outgoing neighbors.
3. If not all vertices are emitted, what does that imply?

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:collection';

List<int>? topologicalOrder(Map<int, List<int>> graph) {
  final inDegree = <int, int>{for (final vertex in graph.keys) vertex: 0};
  for (final neighbors in graph.values) {
    for (final neighbor in neighbors) {
      inDegree[neighbor] = inDegree[neighbor]! + 1;
    }
  }

  final ready = Queue<int>();
  for (final entry in inDegree.entries) {
    if (entry.value == 0) ready.addLast(entry.key);
  }

  final order = <int>[];
  while (ready.isNotEmpty) {
    final vertex = ready.removeFirst();
    order.add(vertex);
    for (final neighbor in graph[vertex]!) {
      final nextDegree = inDegree[neighbor]! - 1;
      inDegree[neighbor] = nextDegree;
      if (nextDegree == 0) ready.addLast(neighbor);
    }
  }

  return order.length == graph.length ? order : null;
}
```

**Baseline:** Try permutations until every directed edge points forward: up to `O(V! * E)` work. DFS with three-color states is another linear-time solution.

**Correctness:** A vertex with in-degree zero has no prerequisite remaining and is safe to emit. Removing it decrements the remaining in-degree of every outgoing neighbor. If all vertices are emitted, each edge's source preceded its destination. If vertices remain, each remaining vertex has an incoming edge from the remaining subgraph; following such edges eventually repeats a vertex, proving a cycle.

**Complexity:** `O(V + E)` time and `O(V)` auxiliary space. The returned ordering also stores `O(V)` output.

**Tests:**

```dart
final dag = <int, List<int>>{
  0: [2],
  1: [2],
  2: [3],
  3: [],
  4: [],
};
final order = topologicalOrder(dag)!;
final position = <int, int>{
  for (var index = 0; index < order.length; index++) order[index]: index,
};
for (final entry in dag.entries) {
  for (final neighbor in entry.value) {
    expect(position[entry.key]! < position[neighbor]!, isTrue);
  }
}
expect(topologicalOrder({0: [1], 1: [2], 2: [0]}), isNull);
expect(topologicalOrder({7: []}), [7]);
expect(topologicalOrder({}), isEmpty);
```

Do not assert one exact order; multiple valid topological orders may exist.

**Follow-ups:** Detect whether a unique topological order exists (at every step there must be exactly one ready vertex). Produce layers/parallelizable batches. Discuss how to report a concrete cycle, not just `null`.

</details>

## Graph interview checklist

- [ ] Is the graph directed or undirected? Weighted? Simple or multigraph?
- [ ] Are isolated vertices present in the representation?
- [ ] Are adjacency lists symmetric where required?
- [ ] When is a vertex marked visited: enqueue/push time or dequeue/pop time?
- [ ] Does BFS provide the needed shortest-path guarantee for this weight model?
- [ ] Does cycle logic distinguish the parent edge and graph direction?
- [ ] Does topological output include every vertex and detect a cycle?
- [ ] Is recursion depth bounded, or should traversal use an explicit stack?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Stacks and deques problem set](05-stacks-and-deques.md)
- [Practice collection index](README.md)
