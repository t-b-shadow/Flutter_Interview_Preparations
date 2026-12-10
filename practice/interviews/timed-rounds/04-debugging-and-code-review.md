# Timed Round 04 — Debugging and Code Review: Search Results Race

**Time:** 55 minutes

**Focus:** Defect isolation, async UI correctness, lifecycle safety, code-review judgment, and regression tests

**Goal:** Use evidence to identify root causes, make the smallest safe correction, and communicate review feedback in a way the team can act on.

> **Candidate note:** Start with the scenario and diff only. Do not read the diagnosis or suggested fix until the round ends. Prioritize findings by user impact and confidence; distinguish confirmed defects from questions that need investigation.

## Interviewer run sheet

| Time | Activity |
|---:|---|
| 0–5 min | Read the report and clarify expected search behavior |
| 5–12 min | Inspect the changed code; summarize the execution path |
| 12–25 min | Explain reproducible failure sequences and root causes |
| 25–37 min | Propose a minimal correction and discuss trade-offs |
| 37–47 min | Design regression tests and operational verification |
| 47–55 min | Review feedback, additional findings, and candidate debrief |

## Candidate scenario

A catalog search screen recently added a 300 ms debounce. After release, users report that results sometimes do not match the text in the search field. A smaller number of users see a framework exception after leaving the screen quickly. The issue is most reproducible on slower networks, but the team has not confirmed that network speed is the cause.

The product expectation is:

- Search is delayed until typing has paused briefly.
- The visible result set must correspond to the latest query entered.
- Clearing the query immediately returns to the unfiltered catalog and stops showing stale search results.
- Leaving the screen while a request is in progress must not cause a lifecycle exception.
- Failures should be recoverable with a retry; a failed request should not silently look like a valid empty result.

## Candidate prompt

Review the following simplified diff as if it were a pull request. Explain what you believe is wrong, what you need to clarify, and the smallest safe change you would propose. Then outline tests that would prove the fix.

```dart
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.repository});

  final ProductRepository repository;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Product> _products = [];
  bool _loading = false;
  String? _error;

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _load(query);
    });
  }

  Future<void> _load(String query) async {
    try {
      final products = await widget.repository.search(query);
      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (error) {
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(controller: _controller, onChanged: _onQueryChanged),
        if (_loading) const CircularProgressIndicator(),
        if (_error != null) Text(_error!),
        Expanded(
          child: ListView.builder(
            itemCount: _products.length,
            itemBuilder: (context, index) => ProductTile(_products[index]),
          ),
        ),
      ],
    );
  }
}
```

Assume the imports and model definitions are otherwise correct. You may propose pseudocode or a focused patch; do not redesign the whole feature or introduce a state-management package unless you can explain why it is needed.

## Clarifying questions worth asking

- What should an empty/whitespace-only query mean: empty result, full catalog, or no network request? (For this exercise, clearing the query immediately shows the unfiltered catalog and invalidates pending searches.)
- Does the repository support cancellation? (Assume it does not; stale-result rejection is still required.)
- Is the latest query defined by raw text or normalized text? (Assume leading/trailing whitespace is ignored for searching, while the text field retains what the user typed.)
- Can the widget's repository change while the same state object remains mounted? (Assume it does not for the focused bug; note if your design relies on that assumption.)
- Should the prior results remain visible while a new query loads? (Product decision; for the exercise, keep current results while loading, except that clearing the query resets immediately.)

A senior review separates product-contract questions from defects that are already evident in the code.

## Hints (interviewer may reveal progressively)

1. Write down the order of events for query A and query B, including when each timer fires and when each future completes.
2. Canceling a `Timer` prevents its callback only if it has not fired. It cannot cancel an HTTP request that already started.
3. A request that is no longer relevant must not commit either success or failure into current UI state.
4. Empty-query handling is a state transition, not merely a special backend query.
5. Fix state correctness first. Cancellation may reduce wasted work, but it is not a substitute for guarding result application.
6. Use controlled futures in tests so completion order is deterministic rather than relying on “slow network” timing.

## Follow-up prompts

1. Give a concrete event sequence where results for an older query overwrite newer results.
2. Why does canceling `_debounce` not solve the race once `_load` has started?
3. What is the difference between guarding with `mounted` and guarding with a request generation/token?
4. If an old request fails after a newer request succeeds, what should happen to the error state?
5. Should the UI clear existing products immediately when the user types? Explain the user-experience and correctness trade-off.
6. How would you cancel actual network work if the client supports cancellation? What correctness guard would you retain anyway?
7. How would the approach change if search state were shared across multiple widgets or cached by a repository?
8. What should `didUpdateWidget` or provider subscription behavior consider if the repository instance can change?
9. Which findings block approval, which are non-blocking suggestions, and how would you phrase each comment?
10. How would you verify the fix in a widget test, a repository test, and production telemetry without collecting raw search terms?

## Interviewer evaluation rubric

| Dimension | 0 | 2 | 4 |
|---|---|---|---|
| Reproduction and diagnosis | Guesses without describing an event sequence | Finds one symptom but misses a related race/lifecycle path | Reconstructs debounce, request-completion, clear-query, and disposal sequences; separates facts from hypotheses |
| Root-cause reasoning | Treats timer cancellation as request cancellation or only adds a delay | Identifies stale completion or mounted issue with incomplete handling | Distinguishes timer, request, widget lifetime, and relevance; protects both success and failure commits |
| Patch quality | Broad rewrite or incomplete guards | Mostly safe fix with unclear state transitions | Small, explicit state-transition change; invalidates stale work, handles blank query, errors, and disposal |
| Test strategy | Relies on manual timing or happy-path test only | Covers ordinary success and one failure | Deterministically controls completion order and tests stale success/failure, clearing, disposal, loading, and retry behavior |
| Review communication | Vague, personal, or nit-focused | Understandable but weak prioritization | Impact-focused, actionable comments; distinguishes blocker from optional improvement and avoids unsupported claims |

Use intermediate scores (1 and 3). The goal is to assess debugging and review behavior, not typing speed.

## Debrief: diagnosis and repair strategy

### Confirmed issues

1. **Older requests can overwrite newer results.** Once the timer fires and `_load` begins, canceling a later debounce timer does not stop the in-flight future. If query A's request completes after query B's, A writes its products and clears loading even though B is current. The same stale-commit problem applies to failures: an old error can replace the state of a newer successful search.
2. **State can be updated after disposal.** `_load` calls `setState` after awaiting repository work without checking whether the page is still mounted. Navigating away during an active request can trigger a lifecycle exception.
3. **The timer survives disposal.** `dispose` does not cancel `_debounce`; if its callback fires after the page is gone, it can start unnecessary work. The request completion still needs guarding even after the timer is fixed.
4. **Clearing the query does not meet the stated contract.** It schedules a search for an empty string and leaves old products visible while waiting. There is no immediate reset or invalidation of pending/in-flight searches.
5. **The loading state can become inaccurate.** An older request can set `_loading = false` while a newer request remains pending or in flight. Loading should describe the current query/request policy.

The scenario's correlation with slow networks is useful evidence, but not proof of a network defect. The key failure is a concurrency ordering problem that slower completions make easier to observe.

### A small robust pattern

Increment a generation when the user changes the query, before starting or scheduling work. Only the currently active generation may commit state. Cancel the pending timer on each edit and in `dispose`. Treat blank input as an immediate explicit transition. The repository API below is illustrative; adapt `copyWith`/`emit`/`setState` to the feature's existing state model.

```dart
int _generation = 0;

void _onQueryChanged(String rawQuery) {
  final generation = ++_generation;
  _debounce?.cancel();
  final query = rawQuery.trim();

  if (query.isEmpty) {
    setState(() {
      _products = widget.unfilteredProducts;
      _loading = false;
      _error = null;
    });
    return;
  }

  setState(() {
    _loading = true;
    _error = null;
  });

  _debounce = Timer(const Duration(milliseconds: 300), () {
    _load(query, generation);
  });
}

Future<void> _load(String query, int generation) async {
  try {
    final products = await widget.repository.search(query);
    if (!mounted || generation != _generation) return;
    setState(() {
      _products = products;
      _loading = false;
      _error = null;
    });
  } catch (error, stackTrace) {
    if (!mounted || generation != _generation) return;
    setState(() {
      _loading = false;
      _error = mapSearchError(error);
    });
    reportSearchFailure(error, stackTrace);
  }
}

@override
void dispose() {
  ++_generation;
  _debounce?.cancel();
  _controller.dispose();
  super.dispose();
}
```

`widget.unfilteredProducts`, `mapSearchError`, and `reportSearchFailure` stand for application-specific behavior. If the complete catalog itself loads asynchronously, model its loading/error state explicitly rather than pretending it is already available. Avoid exposing arbitrary exception text directly to end users; map failures to safe, actionable UI and retain diagnostic details only in appropriately protected logs.

The generation check and `mounted` guard answer different questions:

- `mounted`: is this `State` still part of the tree and allowed to update?
- `generation == _generation`: does this result still belong to the latest user intent?

If the transport supports cancellation, cancel work to reduce wasted network/CPU resources, but keep the relevance check. Cancellation can race with completion, may not be supported by every layer, and does not itself define which response is allowed to update the UI.

### Review approach

A useful review comment ties the code path to user impact and an actionable correction. For example:

> **Blocking — stale query results:** If the request for `ca` completes after the request for `cat`, this callback replaces the current results with the obsolete `ca` response. Please associate each query with a request generation (or equivalent cancellation/result policy) and ignore stale successes and failures. Add a controlled-completion test for out-of-order responses.

And for lifecycle safety:

> **Blocking — async work outlives this State:** Leaving the page while `search` is pending lets this continuation call `setState` after disposal. Please cancel the pending debounce in `dispose` and guard async commits with `mounted`; add a test that removes the page before completing the fake request.

Avoid phrasing like “this is bad” or making unrelated style preferences blockers. If there is a non-blocking cleanup (such as extracting a state type), separate it from correctness findings.

### Regression test plan

Use a fake repository whose calls return `Completer<List<Product>>` futures and expose each request to the test. Avoid real network and arbitrary sleeps for request completion order.

1. **Latest success wins:** Enter A, advance past debounce, enter B, advance past debounce, complete B first and A second; verify B remains visible.
2. **Stale failure is ignored:** Start A and B, complete B successfully, then fail A; verify the successful B state remains and no stale error replaces it.
3. **Clear invalidates pending work:** Enter a query, clear before its debounce expires, verify the unfiltered state appears immediately and the pending search does not start.
4. **Clear invalidates in-flight work:** Start a request, clear the field, then complete the old request; verify old results do not return.
5. **Dispose while pending/in flight:** Remove the widget, advance timers or complete the request; verify no exception and no post-disposal state update.
6. **Error and retry:** Fail the current request, verify a recoverable error state, retry, and verify success clears the error.
7. **Debounce contract:** Multiple rapid edits should schedule only the final query, if that is the stated product behavior.

A test can pump the widget through the debounce interval using the framework's controlled clock facilities, and complete fake futures explicitly. Keep assertions on rendered behavior; test private implementation details only when necessary to make the concurrency contract observable.

### Production verification

Before rollout, reproduce against a fake repository or deterministic harness, then exercise the real path in a staging build. After release, compare search failure rate, request volume, and screen-level errors by app version and device cohort. If using client-side performance or product telemetry, do not emit raw query text; use privacy-reviewed aggregates or non-reversible classifications only when justified. Define a mitigation/rollback threshold before increasing exposure.

## Common weak review responses

- **“Cancel the timer and the race is fixed.”** It fixes only a callback that has not fired; an already-started future remains live.
- **“Add `if (!mounted) return` and approve.”** That prevents a disposed-state update but does not prevent stale results while the page remains mounted.
- **“Debounce more, maybe to one second.”** It changes frequency/latency without defining ordering correctness.
- **“Catch all errors and show an empty list.”** It makes failure indistinguishable from valid no-results and prevents meaningful retry behavior.
- **“Rewrite this screen with a new state package.”** A broader refactor may be warranted later, but it is not necessary to repair the demonstrated race safely.
- **“The slow network caused it.”** Slow responses expose the ordering window; use a deterministic event sequence and verify the actual cause.

## Debrief checklist

- Did I map the callback/timer/future lifecycle before proposing a fix?
- Did I distinguish cancellation of scheduled work from cancellation or invalidation of in-flight work?
- Did I protect both success and failure from stale commits?
- Did I cover query clearing, disposal, loading, error, and retry transitions?
- Did I propose deterministic tests that force the problematic completion order?
- Were my review comments actionable, scoped, and prioritized by user impact?
- What evidence would I collect before claiming the network is the root cause?

Record one concrete improvement to your debugging or review process before repeating the scenario with a different failure policy.
