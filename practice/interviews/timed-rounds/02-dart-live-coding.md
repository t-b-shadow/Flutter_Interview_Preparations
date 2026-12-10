# Timed Round 02 — Dart Live Coding: Stable Page Merge

**Time:** 50 minutes
**Language:** Dart
**Goal:** Clarify a contract, implement a correct collection algorithm, test edge cases, and communicate complexity/trade-offs.

> **Candidate note:** Start with the prompt only. Do not read the solution section until the timer ends or you are explicitly asked to compare approaches. You may ask clarifying questions; state assumptions out loud.

## Interviewer run sheet

| Time | Activity |
|---:|---|
| 0–5 min | Read prompt; candidate clarifies contract |
| 5–10 min | Candidate states baseline, chosen strategy, and invariant |
| 10–28 min | Implement in Dart |
| 28–36 min | Test examples and edge cases |
| 36–44 min | Follow-ups and trade-offs |
| 44–50 min | Complexity, candidate review, and debrief |

## Candidate prompt

A feed has a currently displayed list of items and receives another page from an API. Page boundaries can overlap, and an item can appear more than once in either list.

Implement:

```dart
List<FeedItem> mergeFeedPage(
  List<FeedItem> current,
  List<FeedItem> incoming,
)
```

Requirements:

1. Identify items by `id`.
2. Preserve the order of the first occurrence of each ID in `current`, then append IDs that were not in `current` in their first-seen order from `incoming`.
3. If an incoming item has an ID already present, replace the stored item's fields without changing that ID's position.
4. If `incoming` contains the same ID multiple times, the last incoming value wins while its position remains the position of its first occurrence in that incoming page (or its existing position if already in `current`).
5. Do not mutate either input list.
6. Return a new list. You may assume IDs are non-null strings and compare exactly/case-sensitively.

A minimal model for the exercise:

```dart
class FeedItem {
  const FeedItem({required this.id, required this.title});

  final String id;
  final String title;

  @override
  String toString() => 'FeedItem($id, $title)';
}
```

Example:

```text
current:  [a:old-A, b:old-B, a:duplicate-A]
incoming: [b:new-B, c:new-C, c:latest-C]
result:   [a:old-A, b:new-B, c:latest-C]
```

The first existing occurrence of `a` wins because `current` is authoritative for its duplicates; `b` is updated in place; `c` is appended once at its first incoming position and updated by its later incoming duplicate.

## Clarifying questions worth asking

- Does the result need to be immutable, or merely a new list? (Assume new and mutable unless interviewer says otherwise.)
- Should updates move an item according to a changed sort key? (No; preserve position as specified.)
- Is equality of IDs case-sensitive? (Yes.)
- What should duplicate IDs within `current` do? (Keep the first occurrence.)
- Can the caller's list be sorted or modified in place? (No.)

A strong candidate does not need to ask every question if the prompt answers it; identify ambiguities before they affect the implementation.

## Hints (ask only if needed)

1. A nested scan can be correct but may repeat work as the page grows.
2. Track the result position for each ID.
3. Process the current list first, then incoming items, with different duplicate policies.
4. State the invariant: the result contains one entry per ID, in first-seen order, and the index map points to that entry.

## Follow-up prompts

1. What is the time and auxiliary-space complexity? What assumptions apply to `Map` operations?
2. If a changed `updatedAt` should move the item to a new sorted position, what changes?
3. If IDs are case-insensitive, where should normalization occur and how do you preserve the original ID?
4. How would you model a deletion/tombstone arriving in a page?
5. What would you do if an item can move between pages while pagination is in progress?
6. How would you test that neither input list nor its item objects were unexpectedly mutated?

## Interviewer evaluation rubric

| Dimension | 0 | 2 | 4 |
|---|---|---|---|
| Contract | Starts coding without resolving key duplicate/order rules | Implements main rules, misses one boundary | Restates all relevant semantics and states assumptions efficiently |
| Correctness | Wrong order/duplicates or mutates input | Main cases pass; some edge cases missed | Correct stable ordering and replacement policy for all specified duplicates |
| Dart implementation | Unclear or unnecessary complexity | Readable, mostly idiomatic solution | Clear names, explicit data structures, no hidden mutation or unnecessary abstraction |
| Validation | No meaningful tests | Tests ordinary overlap and empty case | Tests duplicates, replacement, order, no mutation, and explains invariant |
| Analysis/communication | Cannot explain costs | Gives reasonable complexity with limited caveat | Explains invariant, expected map cost assumptions, output/auxiliary space, and relevant trade-off |

Use intermediate scores (1 and 3) where appropriate. This rubric evaluates the observed round, not the person's overall capability.

## Suggested test cases

| Current | Incoming | Expected property |
|---|---|---|
| `[]` | `[]` | Empty result, distinct list |
| `[]` | `[a:1, b:2]` | Incoming order retained |
| `[a:1, b:2]` | `[]` | Existing order retained; no input mutation |
| `[a:1]` | `[a:2]` | `a` updates in its original position |
| `[a:1]` | `[b:1, b:2]` | `b` appears once with last incoming value |
| `[a:1, a:2]` | `[]` | First existing `a` is retained |
| `[a:1, b:1]` | `[c:1, b:2, c:2]` | Result order `a,b,c`; latest values for incoming IDs |

## Solution and debrief — read after the round

One direct implementation uses a result list plus a map from ID to result index:

```dart
List<FeedItem> mergeFeedPage(
  List<FeedItem> current,
  List<FeedItem> incoming,
) {
  final merged = <FeedItem>[];
  final indexById = <String, int>{};

  void addIfNew(FeedItem item) {
    if (indexById.containsKey(item.id)) return;
    indexById[item.id] = merged.length;
    merged.add(item);
  }

  for (final item in current) {
    addIfNew(item);
  }

  for (final item in incoming) {
    final existingIndex = indexById[item.id];
    if (existingIndex == null) {
      indexById[item.id] = merged.length;
      merged.add(item);
    } else {
      merged[existingIndex] = item;
    }
  }

  return merged;
}
```

This preserves the first position while allowing later incoming values to replace an existing entry. Duplicate items in `current` are ignored after the first; incoming duplicates replace the value at the first-seen position. The input lists are not changed, though the returned list contains references to the immutable `FeedItem` objects.

**Invariant:** After processing each prefix, `merged` contains exactly one item per ID seen so far in first-seen order, and `indexById[id]` points to that item's slot. Processing an existing incoming ID replaces only the slot, so order is preserved.

**Complexity:** Expected `O(n + m)` time and `O(u)` extra space for `n` current items, `m` incoming items, and `u` unique IDs, assuming typical hash-map behavior. The returned list itself also requires `O(u)` space. Do not present expected hash lookup as an unconditional worst-case guarantee.

**Alternative:** A simple nested scan may be easier for tiny bounded lists but can take `O((n + m) × u)` time. Explain when the simplicity is worth the cost.

**Important limitation:** If replacing an item should move it according to a changed server sort key, preserving position is no longer the contract. Define authoritative ordering and tie-breaking, then sort or maintain an ordered structure deliberately.

## Debrief checklist

- Did I clarify duplicate and position semantics before implementing?
- Did I propose a baseline and explain why I chose the map-based approach?
- Did I use an invariant to guide the loop?
- Did I test duplicates within both inputs, overlap, empty values, and input immutability?
- Did I explain expected time and auxiliary/output space accurately?
- Which follow-up changed my assumptions, and how did I adapt?

Record one concrete improvement before repeating the task with a different merge/update policy.
