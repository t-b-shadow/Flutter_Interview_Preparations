# Problem Set 05 — Stacks and Deques

> **Tags:** LIFO, monotonic stack, amortized analysis, monotonic deque, window maximum  
> **Recommended time:** 55–75 minutes for all four problems.  
> **Key idea:** A nested loop can still be linear when each item is pushed and popped at most once. Prove the per-item lifecycle rather than judging complexity from indentation.

Examples are standalone Dart snippets. Tests assume `package:test/test.dart` or `flutter_test` is available in the host project. Deque examples import `dart:collection`.

## Problem 1 — Validate bracket nesting

**Difficulty:** Easy  
**Pattern:** Stack

### Prompt

Given a string containing only `()[]{}`, return whether every opener has the matching closer in the correct nested order. In this version, any non-bracket character makes the input invalid. Empty input is valid.

### Hints

1. A closing bracket must match the most recently opened bracket that has not yet closed.
2. Store the expected closing bracket when you see an opener.
3. At the end, there must be no unmatched opening brackets.

<details>
<summary>Solution and reasoning</summary>

```dart
bool hasBalancedBrackets(String input) {
  const expectedCloseByOpen = <String, String>{
    '(': ')',
    '[': ']',
    '{': '}',
  };
  const openByClose = <String, String>{
    ')': '(',
    ']': '[',
    '}': '{',
  };

  final expectedClosers = <String>[];
  for (final rune in input.runes) {
    final character = String.fromCharCode(rune);
    final expectedClose = expectedCloseByOpen[character];
    if (expectedClose != null) {
      expectedClosers.add(expectedClose);
      continue;
    }

    if (!openByClose.containsKey(character)) return false;
    if (expectedClosers.isEmpty || expectedClosers.removeLast() != character) {
      return false;
    }
  }
  return expectedClosers.isEmpty;
}
```

**Baseline:** Repeatedly remove adjacent matched pairs. It can require many full string scans and makes complexity harder to control; the stack follows the nesting structure directly.

**Correctness:** The stack contains, in order, the closers required for all currently unmatched openers. A closer is valid only if it matches the last expected closer, which is the most recently opened unmatched bracket. Invalid symbols or mismatched/extra closers fail immediately; an empty stack at the end means all openers closed.

**Complexity:** `O(n)` time and `O(n)` auxiliary space in the worst case, where `n` is the number of runes. The contract only accepts ASCII bracket symbols, but rune iteration makes the rejection of non-ASCII input explicit.

**Tests:**

```dart
expect(hasBalancedBrackets('()[]{}'), isTrue);
expect(hasBalancedBrackets('{[()]}'), isTrue);
expect(hasBalancedBrackets('([)]'), isFalse);
expect(hasBalancedBrackets('((('), isFalse);
expect(hasBalancedBrackets(')'), isFalse);
expect(hasBalancedBrackets(''), isTrue);
expect(hasBalancedBrackets('(a)'), isFalse);
```

**Follow-ups:** Ignore non-bracket characters (change the contract). Add quotes/escape sequences, where brackets inside strings should not count. Stream input without retaining the entire string.

</details>

## Problem 2 — Next greater value to the right

**Difficulty:** Medium  
**Pattern:** Monotonic decreasing stack of indices

### Prompt

For every element, return the first strictly greater value to its right, or `null` if none exists. Equal values do not count as greater. Preserve one output position per input element.

Example: `[2, 1, 2, 4, 3]` → `[4, 2, 4, null, null]`.

### Hints

1. A naïve approach scans the suffix for each index.
2. Keep indices whose next-greater answer has not been found yet.
3. When the current value is strictly greater than a pending value, it answers that pending index.

<details>
<summary>Solution and reasoning</summary>

```dart
List<int?> nextGreaterToRight(List<int> values) {
  final answer = List<int?>.filled(values.length, null);
  final unresolvedIndices = <int>[];

  for (var index = 0; index < values.length; index++) {
    while (unresolvedIndices.isNotEmpty &&
        values[index] > values[unresolvedIndices.last]) {
      final previousIndex = unresolvedIndices.removeLast();
      answer[previousIndex] = values[index];
    }
    unresolvedIndices.add(index);
  }
  return answer;
}
```

The stack stores indices in increasing order; their values are non-increasing from bottom to top. A current value resolves the most recently pending indices that are strictly smaller. Keeping equal values on the stack is necessary because “strictly greater” excludes equality.

**Baseline:** For each position, scan right until a greater value is found: `O(n²)` time and `O(1)` auxiliary space beyond output.

**Correctness:** When index `i` is removed from the unresolved stack at position `j`, all positions between `i` and `j` that were processed and could have been greater would already have resolved it. The current value is greater than `values[i]`, so it is the first strictly greater value to the right. Any index left on the stack has not yet encountered a strictly greater value.

**Complexity:** `O(n)` time and `O(n)` auxiliary space. Each index is pushed once and removed at most once; total stack operations are linear even though one iteration may pop many indices.

**Tests:**

```dart
expect(nextGreaterToRight([2, 1, 2, 4, 3]), [4, 2, 4, null, null]);
expect(nextGreaterToRight([5, 4, 3]), [null, null, null]);
expect(nextGreaterToRight([2, 2, 3]), [3, 3, null]);
expect(nextGreaterToRight([]), isEmpty);
```

**Follow-ups:** Return indices instead of values. Change “strictly greater” to “greater than or equal” and update the comparison. Find next greater in a circular array, where a bounded second traversal is needed.

</details>

## Problem 3 — Stack with constant-time minimum

**Difficulty:** Medium  
**Pattern:** Stack + auxiliary minima stack

### Prompt

Design a stack supporting `push`, `pop`, `top`, and `minimum`, each in `O(1)` time. `pop`, `top`, and `minimum` return `null` when the stack is empty. Duplicate minimum values must be handled correctly.

### Hints

1. A single stack supports top/pop, but finding minimum requires a scan.
2. Track the minimum at each stack depth, or track only changes to the minimum.
3. If storing only changes, what must happen when the same minimum is pushed twice?

<details>
<summary>Solution and reasoning</summary>

```dart
class MinStack {
  final _values = <int>[];
  final _minima = <int>[];

  bool get isEmpty => _values.isEmpty;

  void push(int value) {
    _values.add(value);
    if (_minima.isEmpty || value <= _minima.last) {
      _minima.add(value);
    }
  }

  int? pop() {
    if (_values.isEmpty) return null;
    final value = _values.removeLast();
    if (value == _minima.last) _minima.removeLast();
    return value;
  }

  int? top() => _values.isEmpty ? null : _values.last;

  int? minimum() => _minima.isEmpty ? null : _minima.last;
}
```

The `<=` is intentional. If the current minimum is pushed more than once, each copy is recorded; popping one copy must not remove the remaining minimum prematurely.

**Baseline:** Scan all stack elements for each `minimum()` query: `O(n)` per query, while other operations are `O(1)`.

**Correctness:** `_minima.last` is the minimum of all values currently in `_values`. On push, add a value if it is no greater than the current minimum. On pop, remove the matching top minimum only when that value is popped. Therefore the previous minimum becomes available again when the last copy of the smaller value leaves the main stack.

**Complexity:** `push`, `pop`, `top`, and `minimum` are `O(1)` typical list-end operations. Auxiliary space is `O(n)` worst case; `_minima` can store every value if values arrive in non-increasing order.

**Tests:**

```dart
final stack = MinStack();
expect(stack.minimum(), isNull);
stack.push(3);
stack.push(1);
stack.push(1);
expect(stack.minimum(), 1);
expect(stack.pop(), 1);
expect(stack.minimum(), 1);
expect(stack.pop(), 1);
expect(stack.minimum(), 3);
expect(stack.top(), 3);
expect(stack.pop(), 3);
expect(stack.pop(), isNull);
expect(stack.minimum(), isNull);
```

**Follow-ups:** Store a minimum at every depth instead of only minima changes; compare memory costs. Implement a max stack, or support `min` and `max`. Discuss integer sentinels versus nullable empty results.

</details>

## Problem 4 — Sliding-window maximum

**Difficulty:** Medium–Advanced  
**Pattern:** Monotonic deque of indices

### Prompt

Given integer values and a window size `k`, return the maximum for every contiguous window of size `k`, in left-to-right order. Return an empty list when `k <= 0` or `k > values.length`. Do not mutate input.

### Hints

1. Recomputing each maximum costs `O(nk)`.
2. Keep candidate indices in decreasing value order.
3. Expire indices outside the current window at the front; remove dominated smaller/equal candidates from the back.

<details>
<summary>Solution and reasoning</summary>

```dart
import 'dart:collection';

List<int> slidingWindowMaximum(List<int> values, int k) {
  if (k <= 0 || k > values.length) return const [];

  final candidates = Queue<int>();
  final maxima = <int>[];

  for (var right = 0; right < values.length; right++) {
    final firstValidIndex = right - k + 1;
    while (candidates.isNotEmpty && candidates.first < firstValidIndex) {
      candidates.removeFirst();
    }

    while (candidates.isNotEmpty &&
        values[candidates.last] <= values[right]) {
      candidates.removeLast();
    }
    candidates.addLast(right);

    if (right >= k - 1) {
      maxima.add(values[candidates.first]);
    }
  }
  return maxima;
}
```

**Baseline:** Scan each window: `O(nk)` time and `O(1)` extra space beyond output.

**Deque invariant:** Candidate indices are increasing from front to back, all are within the current window, and their values are strictly decreasing because values `<=` the new value are dominated. The front is therefore the maximum index/value candidate.

**Correctness:** An expired index cannot belong to the current window and is removed from the front. If a newer value is at least as large as an older candidate, the older index can never be the maximum in any future window containing the newer index: it is smaller/equal and expires earlier. Remove it from the back. The remaining front is the largest value among all indices in the current window.

**Complexity:** `O(n)` time and `O(k)` auxiliary space, excluding the result. Every index is added once and removed at most once from either end, so total deque operations are linear. With `<=`, equal earlier candidates are discarded; this returns correct maximum **values** and would choose the latest index if asked to return a maximum index.

**Tests:**

```dart
expect(slidingWindowMaximum([1, 3, -1, -3, 5, 3, 6, 7], 3), [3, 3, 5, 5, 6, 7]);
expect(slidingWindowMaximum([2, 2, 2], 2), [2, 2]);
expect(slidingWindowMaximum([-4, -2, -7], 1), [-4, -2, -7]);
expect(slidingWindowMaximum([1, 2], 0), isEmpty);
expect(slidingWindowMaximum([1, 2], 3), isEmpty);
expect(slidingWindowMaximum([], 1), isEmpty);
```

**Follow-ups:** Return the earliest index of the maximum (retain equal candidates by changing `<=` to `<` and specify ties). Support window minimum. Maintain both min and max. Discuss streaming input and what state must be retained.

</details>

## Review prompts

1. Why do monotonic stack/deque algorithms often have a loop inside a loop but remain `O(n)`?
2. Why must next-greater use `>` for strict greater, but the max deque may use `<=` when returning only values?
3. What state would a stack need to support minimum after popping the current minimum?
4. How do queue/deque operations differ from removing index zero from a growable list?
5. Which of these algorithms can process a stream incrementally, and what state grows with input/window size?

## Related material

- [Algorithms fundamentals and patterns](../../deep-dives/algorithms-and-data-structures.md)
- [Sliding windows and prefix sums problem set](03-sliding-window-and-prefix-sums.md)
- [Practice collection index](README.md)
