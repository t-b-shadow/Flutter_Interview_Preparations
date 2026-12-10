# Timed Round 01 — Senior Flutter Technical Screen

**Time:** 45 minutes
**Format:** Project discussion, Dart/Flutter fundamentals, one debugging scenario, brief behavioral evidence, candidate questions
**Goal:** Demonstrate strong fundamentals and senior judgment in concise, evidence-based answers.

> **Candidate note:** Keep answers direct and adapt details to your actual experience. If you do not know a detail, say what you know, state the assumption, and explain how you would verify it. Do not invent experience or metrics.

## Round schedule

| Time | Segment | Focus |
|---:|---|---|
| 0–4 min | Introduction | Relevant experience and role fit |
| 4–14 min | Project deep dive | Ownership, decisions, trade-offs, outcome |
| 14–24 min | Dart and async | Runtime/concurrency understanding |
| 24–33 min | Flutter and state | Framework fundamentals and state ownership |
| 33–40 min | Debugging scenario | Diagnose stale async UI behavior |
| 40–43 min | Behavioral follow-up | Learning and collaboration |
| 43–45 min | Candidate questions | Evaluate role/team and close clearly |

If a discussion runs long, the interviewer should preserve the debugging and candidate-question time rather than turning the screen into an unstructured project history.

## Segment A — Introduction (0–4 minutes)

**Prompt:** Give me a concise introduction to your Flutter experience and the work most relevant to this role.

**Candidate target:** 60–90 seconds, then leave space for follow-up.

**Follow-ups:**

- Which feature best demonstrates your current scope?
- What did you personally own versus the team?
- What kind of technical or product problem are you looking to solve next?

**Strong-answer signals:** A coherent professional through-line; relevant scope; specific but truthful impact; clear personal contribution; no lengthy resume recital.

**Watch for:** Unsupported seniority claims, invented metrics, or a response that never connects to the target role.

## Segment B — Project deep dive (4–14 minutes)

**Prompt:** Choose a Flutter feature you worked on and walk me through one difficult decision you made.

**Follow-ups:**

1. What user or business outcome did the feature need to achieve?
2. What alternatives did you consider, including a simpler option?
3. What was the most important failure mode or constraint?
4. How did you test or observe whether the decision worked?
5. What would make you change the design now?

**Strong-answer signals:** Explains context and constraints before solution; shows at least one real trade-off; distinguishes personal actions from team outcomes; covers error/lifecycle/platform concerns where relevant; can acknowledge a decision's costs.

**Watch for:** A list of technologies without the problem they solved; claiming ownership of team work; describing only the happy path.

## Segment C — Dart and asynchronous behavior (14–24 minutes)

Ask these in sequence; spend about five minutes per main prompt.

### Prompt 1: Does `async` move CPU work to another thread?

**Follow-ups:** What happens to a synchronous JSON parse before the first `await`? When might you consider an isolate?

**Strong-answer signals:** `async` provides asynchronous control flow; synchronous CPU work still occupies its isolate; profile first; isolates can help substantial CPU-bound work but add startup/transfer costs and platform considerations.

### Prompt 2: Two requests can complete out of order. How do you prevent stale state?

**Follow-ups:** Is cancellation enough? What changes after account switch or widget disposal?

**Strong-answer signals:** Define latest-wins or other policy; use request identity/generation and check it before publication; cancel where useful but do not rely on best-effort cancellation; scope work to route/session; avoid applying results after disposal/account change.

### Optional follow-up: How do `Future` and `Stream` differ?

A good answer distinguishes one eventual completion from multiple events and notes stream subscription ownership, cancellation, and error behavior.

## Segment D — Flutter, state, and ownership (24–33 minutes)

**Prompt:** Where would you place state for a multi-screen feature that uses cached server data and also has a temporary text input?

**Follow-ups:**

- Which state belongs to a widget/route, a feature, a session, or a server cache?
- What should happen when refresh fails but cached data exists?
- How do you prevent account A's cached data or pending request from appearing for account B?

**Strong-answer signals:** Classifies state by ownership and lifetime; keeps ephemeral input local where possible; describes server-state freshness/invalidation separately from client UI state; includes loading/stale/error states; handles account isolation and testing.

**Watch for:** “Put everything in global state,” “the state package solves caching,” or a single error/loading boolean that cannot represent stale data and refresh.

## Segment E — Debugging scenario (33–40 minutes)

**Scenario:** A search screen sometimes shows results for an older query. The team added a debounce, but the bug remains. It occurs more often on slow networks.

**Ask the candidate to reason aloud:**

1. What are the plausible causes?
2. What evidence or reproduction would you seek?
3. What is the smallest safe fix and how would you test it?

**Strong-answer signals:** Recognizes that debounce limits request starts but not response completion order; proposes controlled reproduction with delayed/out-of-order responses; tags requests or uses a generation/latest-query guard; cancels obsolete work where supported; tests stale success, stale failure, and disposal/account change; checks analytics/logging for sensitive query data.

**Follow-ups:** What if cancellation is not supported? What should the UI show while the latest request is pending? How would you know the fix did not suppress valid cached data?

## Segment F — Behavioral evidence (40–43 minutes)

**Prompt:** Tell me about a time you changed your mind or learned from a technical mistake.

**Candidate target:** Use concise STAR+R: context, your responsibility, actions, outcome/evidence, reflection.

**Strong-answer signals:** Honest ownership and attribution; describes what changed based on evidence; identifies a specific lesson or follow-up.

**Watch for:** Blame, hindsight claims, or a “failure” story with no impact or learning.

## Segment G — Candidate questions (43–45 minutes)

Choose one or two questions that help you assess the role. Examples:

- How are Flutter architecture and platform ownership divided across teams?
- What are the most important reliability or delivery challenges for this product?
- How does the team validate releases and learn from production issues?

Avoid asking for confidential details or using questions only to impress. Candidate questions are also your chance to evaluate mutual fit.

## Scorecard

Score 0–4 using the common scale in the [timed-round index](README.md).

| Dimension | Score | Evidence / note |
|---|---:|---|
| Technical correctness |  |  |
| Problem framing and assumptions |  |  |
| Trade-offs and failure modes |  |  |
| Testing/validation reasoning |  |  |
| Communication and ownership |  |  |

## Debrief checklist

- Did I answer the actual question before adding detail?
- Did I separate facts, assumptions, and unknowns?
- Did I explain why an approach fits rather than naming a package?
- Did I consider lifecycle, offline, error, and account-boundary behavior where relevant?
- Did I make truthful, specific claims about my own contribution?
- What one answer should I repeat with a shorter opening and clearer evidence?

## Practice variations

- Replace search with duplicate pagination requests or refresh racing with load-more.
- Ask the candidate to explain a widget rebuild/layout issue rather than server state.
- Use a project where the outcome was mixed and evaluate reflection, not just success.
