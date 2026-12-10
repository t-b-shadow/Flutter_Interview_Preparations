# Integrated Loop 01 — Technical Execution and Debugging

**Time:** 90 minutes

**Panel:** Technical interviewer, Flutter reviewer, hiring manager

**Purpose:** Practice moving between implementation, framework reasoning, debugging, and project communication without losing clarity or time discipline.

> **Candidate instruction:** Treat the sub-rounds as one interview. You may ask clarifying questions and state assumptions. Do not read linked solution/debrief material during the timed session.

## Schedule

| Time | Segment | Interviewer role |
|---:|---|---|
| 0–5 min | Setup and expectations | Explain session format; candidate checks tools and assumptions |
| 5–15 min | Introduction and project deep dive | Hiring manager asks for a concise introduction and one relevant project |
| 15–40 min | Dart live coding | Technical interviewer runs the [Dart live-coding exercise](../timed-rounds/02-dart-live-coding.md) |
| 40–60 min | Flutter framework discussion | Flutter interviewer uses the [Flutter deep-dive scenario](../timed-rounds/03-flutter-deep-dive.md) |
| 60–80 min | Debugging and code review | Reviewer uses the [search-race review exercise](../timed-rounds/04-debugging-and-code-review.md) |
| 80–90 min | Candidate questions and debrief | Candidate summarizes learning; interviewer records evidence |

## Interviewer guide

### 0–5 minutes: establish the format

Tell the candidate the timeboxes and that the interview includes coding, framework questions, and review. Ask them to think aloud selectively: clarify the requirement, state the plan, then work. Do not reward constant narration or penalize a brief pause to reason.

### 5–15 minutes: project discussion

Ask:

- Give me the short version of your background and one Flutter feature you helped deliver.
- What part did you personally own, and which decisions were shared?
- What was the most consequential trade-off or production concern?
- What evidence tells you the feature worked as intended?

Probe one claim for evidence or a limitation. Avoid requesting confidential company details.

### 15–40 minutes: live coding

Use the prompt and rubric in [Timed Round 02](../timed-rounds/02-dart-live-coding.md). Give approximately 25 minutes rather than the full standalone round. At minute 18, add this variation:

> The backend team now says an item's sort position can change after an update. Which requirement changes, and what alternative ordering contract would you propose before modifying the implementation?

Observe whether the candidate revises the contract instead of patching the code blindly. Reserve at least the final 3 minutes for complexity and tests.

### 40–60 minutes: Flutter reasoning

Use the scenario from [Timed Round 03](../timed-rounds/03-flutter-deep-dive.md), but prioritize:

- widget/element/render responsibilities and reconciliation;
- stable identity for stateful collection children;
- state ownership and latest-request-wins behavior;
- profiling evidence before performance changes.

At minute 52 of the loop (12 minutes into this segment), add:

> The list is small in the test build but can grow to several thousand items for enterprise accounts. Which part of your recommendation changes, and what would you measure before rollout?

### 60–80 minutes: code review

Use the code and candidate prompt from [Timed Round 04](../timed-rounds/04-debugging-and-code-review.md). Ask the candidate to state the two highest-priority findings before suggesting style changes. At minute 70, reveal:

> The repository cannot cancel a request, and an older request may fail after a newer one succeeds. Does your proposed guard cover both success and failure?

Look for a distinction between timer cancellation, request cancellation, stale-result invalidation, and `mounted` safety.

### 80–90 minutes: close

Ask the candidate to summarize:

- one decision they would keep;
- one assumption they would verify in a real codebase;
- one thing they would improve if given another attempt.

Leave time for candidate questions. Do not introduce a new technical prompt in the final minute.

## Candidate strategy

- On coding, restate ordering and duplicate semantics, keep an invariant visible, and test an edge case before optimizing.
- On framework questions, answer the direct concept first, then connect it to the reported behavior.
- On review, describe the user impact and failure sequence before naming a patch.
- Use short summaries at transitions; the interviewer should not have to infer what you decided.
- If you do not know a detail, say what you would inspect or measure rather than inventing a guarantee.

## Scorecard

Use the shared [mock-loop scorecard](README.md#shared-scorecard) and add segment evidence:

| Segment | Strongest evidence | Main gap | Score (0–4) |
|---|---|---|---:|
| Project discussion |  |  |  |
| Dart coding |  |  |  |
| Flutter reasoning |  |  |  |
| Code review/debugging |  |  |  |
| Communication/time management |  |  |  |

## Debrief prompts

- Did the candidate distinguish the requirement from the implementation choice?
- Did they state assumptions and reason through at least one edge case?
- Did they adapt when a new constraint invalidated an earlier assumption?
- Did they prioritize correctness and user impact over cosmetic review comments?
- Which remediation exercise would improve the weakest observed dimension?

For follow-up practice, revisit the relevant standalone round after a delay rather than immediately repeating the same prompt from memory.
