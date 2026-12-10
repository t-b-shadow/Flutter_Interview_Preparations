# 17 — Coding Exercises and Solutions

> **Use this chapter actively:** attempt each problem under a time limit before reading the solution. In an interview, clarify requirements, communicate, test edge cases, and keep the first solution simple.

## How to practice

For each exercise:

1. Restate the expected behavior and ask about ambiguous cases.
2. Identify input constraints, nullability, error behavior, and complexity requirements.
3. Describe a simple approach before coding.
4. Implement the smallest correct version.
5. Test normal, boundary, and failure cases.
6. Discuss complexity, alternatives, and production concerns.

Do not optimize for typing speed at the expense of reasoning or correctness.

## Exercise 1 — Stable unique values by key (easy)

**Prompt:** Implement `uniqueBy<T, K>` that returns the first item for each key, preserving input order. Assume keys have stable equality and `hashCode`.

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

**Reasoning:** A set tracks seen keys while the result list preserves order. `Set.add` returns false for a duplicate.

**Complexity:** Expected O(n) time and O(n) additional space, assuming typical hash-set operations.

**Tests to discuss:** Empty input, repeated key with different objects (first wins), all unique, key type with custom equality.

**Follow-up:** How would you make last occurrence win while preserving the order of last appearances?

## Exercise 2 — Parse a network model safely (easy–medium)

**Prompt:** Convert an untyped JSON map into a typed `Task` model. `id` and `title` are required strings; `completed` is optional and defaults to false.

```dart
class Task {
  const Task({required this.id, required this.title, required this.completed});

  final String id;
  final String title;
  final bool completed;

  factory Task.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final title = json['title'];
    final completed = json['completed'];

    if (id is! String || title is! String) {
      throw const FormatException('Task requires string id and title');
    }
    if (completed != null && completed is! bool) {
      throw const FormatException('Task completed must be a boolean');
    }

    return Task(
      id: id,
      title: title,
      completed: completed as bool? ?? false,
    );
  }
}
```

**Reasoning:** Validate at the untyped boundary instead of propagating dynamic values. Optionality and defaults are explicit. Do not silently replace malformed required fields with empty strings.

**Tests to discuss:** Missing/null required value, wrong types, omitted optional value, valid false (must stay false), valid true, unknown extra field.

**Follow-up:** What if the server later returns an unknown status string? Decide whether to preserve an unknown variant, map to an `unknown` state, or fail based on domain impact.

## Exercise 3 — Latest request wins (medium)

**Prompt:** A search field starts asynchronous requests. Ensure a slow older request cannot overwrite a newer query's results. This example returns `null` for a stale response; a UI controller may instead emit explicit loading/success/error state.

```dart
typedef SearchFunction = Future<List<String>> Function(String query);

class LatestSearch {
  LatestSearch(this._search);
  final SearchFunction _search;
  int _generation = 0;

  Future<List<String>?> query(String rawQuery) async {
    final generation = ++_generation;
    try {
      final results = await _search(rawQuery.trim());
      if (generation != _generation) return null;
      return results;
    } catch (_) {
      // Ignore failures from obsolete requests; preserve current failures.
      if (generation != _generation) return null;
      rethrow;
    }
  }

  void invalidate() {
    _generation++;
  }
}
```

**Reasoning:** Each new query advances a generation. A response is accepted only if it still corresponds to the current generation. This protects result ordering but does not cancel network work.

**Important discussion:** Decide how current-request errors are surfaced, how stale errors are handled, whether blank queries clear results, and how disposal invalidates work. Use actual request cancellation if the client supports it and it is worth the complexity.

**Test strategy:** Use `Completer<List<String>>` instances. Start request A, start B, complete B, then A, and verify only B is presented. Also make obsolete request A fail after B starts and verify its stale error is ignored; test invalidation/disposal and verify a current error is propagated.

**Follow-up:** How does debounce differ from cancellation or generation checks? Debounce reduces request starts; cancellation may stop work if supported; generation checks prevent stale results from being applied.

## Exercise 4 — Build an accessible result list (medium)

**Prompt:** Given `isLoading`, `error`, and `items`, render progress, error/retry, empty, or result states. Explain whether independent booleans could conflict; a production state model can use sealed variants.

```dart
class ResultsPanel extends StatelessWidget {
  const ResultsPanel({
    super.key,
    required this.isLoading,
    required this.error,
    required this.items,
    required this.onRetry,
  });

  final bool isLoading;
  final String? error;
  final List<String> items;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Loading results'),
      );
    }
    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error!),
            const SizedBox(height: 8),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (items.isEmpty) return const Center(child: Text('No results'));

    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, index) => ListTile(
        key: ValueKey(items[index]),
        title: Text(items[index]),
      ),
    );
  }
}
```

This intentionally simple prompt uses an error string and booleans; production code should avoid contradictory combinations and localize user-facing text. Keys must use stable unique item identity, not a possibly duplicated title.

**Widget test outline:** Pump loading state and assert progress; pump empty state and assert empty message; pump error state, tap retry, verify callback; pump items and verify visible rows.

**Follow-up:** How would large text, error localization, retry in progress, and preserving stale items affect the state model?

## Exercise 5 — Diagnose a layout failure (medium)

**Prompt:** A vertical scroll view contains a `Column` with `Expanded(child: Chart())` and throws an unbounded-height constraint error.

**Solution approach:** Explain that the scroll view permits unbounded height in its scroll direction while `Expanded` requires a finite main-axis extent from its `Flex` parent. Ask what UX is intended. If the chart has a known height, constrain it; if all content is one scrolling document, remove `Expanded`; if a complex header/list should scroll together, use slivers in one `CustomScrollView`. Do not apply `shrinkWrap` or arbitrary fixed heights without considering the product behavior and cost.

**Follow-up:** What would change if the chart should fill the viewport when content is short but scroll when long? Discuss a deliberate bounded viewport/scroll composition and test short and long content.

## Exercise 6 — Add deterministic repository tests (medium)

**Prompt:** A controller loads items from a repository and exposes loading/success/failure. Propose tests without making live HTTP requests.

**Solution:** Inject the repository, provide a fake that returns controlled data or throws a typed expected failure, then assert the sequence of externally observable states. Use a `Completer` to assert loading before completion. Test empty success separately from failure. Verify retry behavior and ensure any subscriptions/resources are disposed.

**What to avoid:** Arbitrary sleeps, tests that depend on call ordering not part of the contract, and mocking every internal method.

## Exercise 7 — Senior design exercise: offline edits (advanced)

**Prompt:** Design offline edits for a note-taking feature that synchronizes across devices.

**Expected discussion:** Local transaction/outbox, stable operation IDs, idempotent server API, pending/synced/conflict states, retry/backoff, account isolation, ordering/version contract, clock-skew handling, deletion/tombstones, migration, observability, privacy, and conflict resolution. Ask whether last-write-wins is acceptable before choosing it. See the [system design chapter](15-scalability-and-system-design.md) for the design walkthrough framework.

## Exercise 8 — Refactor and review scenario (advanced)

**Prompt:** A screen calls HTTP directly from `build`, has several booleans for mutually exclusive states, stores a token in ordinary preferences, and uses `UniqueKey` for every row. Identify issues and propose a safe incremental refactor.

**Possible response:** Move I/O to an owned controller/repository flow; model legal request states explicitly; move credentials to an appropriate secure session design; use stable domain IDs for list keys; add tests for behavior before changing structure; then verify loading/error paths and telemetry redaction. Prioritize security/data correctness before cosmetic cleanup and avoid an untested rewrite.

## Practice scoring

For each timed exercise, score 0–2 for: requirement clarification, correctness, edge cases, communication, tests, complexity/trade-offs, and safe production reasoning. Review the lowest two categories before repeating the task. Avoid comparing only elapsed time.
