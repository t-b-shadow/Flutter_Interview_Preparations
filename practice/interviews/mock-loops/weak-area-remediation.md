# Weak-Area Remediation Guide

Use this guide after a mock interview to turn observed gaps into focused practice. The goal is to improve a specific, observable behavior—not to label yourself as “bad at interviews” based on one session.

## 1. Collect evidence before choosing a topic

After each loop, write down what happened rather than a general feeling:

- The question or constraint that exposed the gap.
- What you said or did (brief notes or a recording timestamp).
- What the interviewer needed but did not receive.
- Whether the cause was knowledge, reasoning, communication, time, stress, or missing project evidence.
- Whether the issue repeated in another segment or interview.

Use the shared 0–4 scale in the [timed-round guide](../timed-rounds/README.md#common-scoring-scale). A low score is a signal to investigate, not a hiring prediction. A single prompt may be unfamiliar or poorly matched to your experience.

### Evidence log

| Date/loop | Dimension | Prompt and observed behavior | Likely cause (hypothesis) | Next experiment |
| --------- | --------- | ---------------------------- | ------------------------- | --------------- |
|           |           |                              |                           |                 |
|           |           |                              |                           |                 |

## 2. Diagnose the actual gap

Before drilling content, ask which failure mode best fits the evidence:

- **Knowledge gap:** The concept, API, algorithm, or trade-off was not known accurately.
- **Application gap:** You knew the concept but could not apply it to the concrete constraints or edge cases.
- **Reasoning gap:** You jumped to a solution without clarifying requirements, establishing an invariant, or comparing alternatives.
- **Communication gap:** The reasoning was sound but buried, overly long, unstructured, or hard to follow.
- **Evidence gap:** You made a claim about impact, performance, leadership, or ownership that you could not substantiate.
- **Time-management gap:** You over-invested in one detail and left no time to test, summarize, or answer follow-ups.
- **Stress/format gap:** Performance changed mainly under a timer, unfamiliar interviewer, or interruption. Practice the format in small exposures; do not assume more reading will solve it.
- **Experience gap:** You have not personally encountered the situation. Be honest, use an adjacent real example, and demonstrate sound hypothetical reasoning.

These are working hypotheses. A single answer can involve more than one, but choose no more than two primary causes for a practice cycle.

## 3. Choose a measurable target

A useful target describes behavior you can observe. Avoid “study Flutter more” or “be more confident.” Examples:

- “In three timed coding prompts, I will clarify input, output, ordering, and mutation rules before coding, then state an invariant and test two edge cases.”
- “For two system designs, I will draw a read path and write path, name the source of truth, and explain timeout-after-acceptance behavior before discussing packages.”
- “In five behavioral answers, I will keep the opening under 90 seconds, name my role separately from the team's result, and state evidence or an attribution limit.”
- “In a code review, I will identify the two highest-impact correctness issues first and write each comment as impact, reproduction, and requested change.”

Use a **practice target** and a **retest target**. Practice prompts should be narrow; the retest should be a different prompt that tests transfer rather than memorization.

## 4. Remediation menu by observed gap

| Gap                           | Focused practice                                                                                        | Evidence of improvement                                                                                            | Related material                                                                                                                                |
| ----------------------------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| Dart correctness/algorithms   | Work a small collection problem aloud: contract, baseline, invariant, edge cases, complexity, tests     | Correct solution plus accurate complexity and tests under a timer                                                  | [Dart live coding](../timed-rounds/02-dart-live-coding.md), [algorithms collection](../04-algorithms-and-coding-patterns.md)                    |
| Flutter mental model          | Explain a widget update and child identity on a diagram; trace one state/lifecycle case                 | Distinguishes widget configuration, element identity, and render work without saying rebuild means full recreation | [Flutter deep dive](../timed-rounds/03-flutter-deep-dive.md), [Flutter internals collection](../02-flutter-framework-and-internals.md)          |
| State and async races         | Use controlled futures to reason about out-of-order success, stale failure, disposal, and cancellation  | States the concurrency policy and passes deterministic ordering scenarios                                          | [State/server-state collection](../03-state-management-and-server-state.md), [debugging round](../timed-rounds/04-debugging-and-code-review.md) |
| Debugging/code review         | For each issue, write impact, reproducible sequence, confidence, and smallest safe fix                  | Correctly prioritizes root cause over style and separates confirmed fact from hypothesis                           | [Debugging and code review](../timed-rounds/04-debugging-and-code-review.md), [testing collection](../07-testing-and-quality.md)                |
| Architecture/system design    | Use a 30-minute design drill: requirements, ownership, data flows, failure, test, rollout               | Diagram is traceable; decisions include constraints, alternatives, and recovery                                    | [System-design round](../timed-rounds/05-architecture-and-system-design.md), [system-design collection](../11-system-design.md)                 |
| Offline/reliability reasoning | Model one durable user intent through retry, timeout, process death, account switch, and reconciliation | Distinguishes pending from accepted and explains idempotency and safe recovery                                     | [Design/reliability loop](02-design-and-reliability.md), [production incident](../timed-rounds/06-production-incident.md)                       |
| Performance judgment          | State a measurable symptom, reproduce in a relevant mode/device, inspect evidence, change one cause     | Does not prescribe `const`/boundaries/caching without tracing; compares before/after evidence                      | [Flutter deep dive](../timed-rounds/03-flutter-deep-dive.md), [performance chapter](../../../04-layout-rendering-and-performance.md)            |
| Testing strategy              | Write test cases from behavior and failure modes; replace timing races with controlled fakes            | Covers success, failure, edge cases, and regression behavior deterministically                                     | [Testing collection](../07-testing-and-quality.md), [testing chapter](../../../10-testing-and-quality-engineering.md)                           |
| Incident leadership           | Run a 15-minute tabletop: roles, containment, evidence, status update, recovery gate                    | Names owners, preserves data, communicates unknowns, and avoids premature resolution claims                        | [Production incident round](../timed-rounds/06-production-incident.md), [release/operations collection](../10-release-and-operations.md)        |
| Behavioral answers            | Build a truthful story outline with situation, role, action, result/evidence, reflection                | Direct answer in 60–90 seconds with follow-ups supported and no inflated claims                                    | [Behavioral round](../timed-rounds/07-behavioral-and-leadership.md), [behavioral collection](../12-behavioral-and-leadership.md)                |
| Concision/structure           | Practice answer-first format: direct answer, reason, example, trade-off; stop and invite follow-up      | Interviewer can summarize the answer accurately without repeated prompting                                         | All timed rounds; record and review one segment                                                                                                 |
| Time management               | Run a shortened prompt with explicit halfway and two-minute warnings                                    | Covers core decision, validation, and summary inside the timebox                                                   | [Technical execution loop](01-technical-execution.md)                                                                                           |

## 5. A two-week remediation cycle

Adapt the workload to your schedule. A short focused session is more useful than an unsustainable daily marathon.

### Day 1 — Review evidence (30–45 min)

Choose one technical gap and one communication/leadership gap only if both are clearly supported by evidence. Review notes or a recording. Write one target for each and select a different retest prompt.

### Days 2–4 — Focused practice (three 30–45 min sessions)

- Session A: refresh the relevant concept from its primary chapter; close the material and explain it from memory.
- Session B: solve a small applied exercise without a timer, focusing on the missing behavior (for example, test an async race deterministically).
- Session C: repeat a similar exercise under a short timer and record the result.

### Day 5 — Feedback and adjustment (30 min)

Ask a peer to assess the target behavior, not to give a general rating. If the behavior did not improve, revise the diagnosis: was this actually a knowledge gap, or did the prompt, communication, or time pressure cause the miss?

### Days 6–8 — Transfer practice (two or three sessions)

Use a different prompt in the same competency. Change one constraint. Examples: new duplicate policy for coding, process death for offline design, or a changed stakeholder preference for a behavioral scenario. Explain what changed in your approach.

### Day 9 — Rest or light recall

Review the evidence log and key diagrams. Avoid cramming new material immediately before the retest.

### Day 10 — Retest (one full or partial loop)

Run the relevant integrated mock loop or a standalone timed round with a different prompt variation. Score using the same observable target and ask the interviewer to note evidence before sharing their opinion.

### Days 11–14 — Decide the next action

- If target behavior improved and transferred to a new prompt, record evidence and move to the next gap.
- If it improved only on the practiced prompt, continue transfer practice with another variation.
- If performance was inconsistent, gather another observation before making a conclusion.
- If the gap is experience rather than knowledge, prepare an honest adjacent example and a thoughtful hypothetical approach.

## 6. Sample remediation plans

### Sample A — Good architecture knowledge, weak failure handling

**Evidence:** A design interview produced clear layers and package choices, but the candidate could not explain what happens after a timeout when the server accepted a write.

**Hypothesis:** The gap is failure-state modeling, not architecture vocabulary.

**Practice target:** In two designs, trace one write through local persistence, request, timeout, retry, process death, and reconciliation. State idempotency, user-visible status, and test cases.

**Practice:** Revisit the offline/sync sections in the system-design material; draw a sequence for a different domain; run the design/reliability loop with an interviewer injecting a lost response.

**Retest evidence:** The candidate describes an unknown outcome accurately, preserves the logical operation identity, and defines recovery without claiming the client can guarantee delivery.

### Sample B — Strong technical answer, too much context

**Evidence:** A code-review answer found the right async race but spent most of the time retelling the scenario and missed test design.

**Hypothesis:** The main gap is answer structure/time allocation, not root-cause skill.

**Practice target:** Give a 30-second summary: impact, sequence, root cause, fix. Then use remaining time for success/failure tests.

**Practice:** Record three 3-minute review responses. For each finding, use “impact → reproducible sequence → requested change → regression test.”

**Retest evidence:** A reviewer can identify the top two findings and the validation plan after one listen; no unsupported technical claims are added.

### Sample C — Behavioral claims lack evidence

**Evidence:** The candidate describes leadership and results, but cannot identify their personal contribution or how the outcome was observed.

**Hypothesis:** Story selection or evidence gathering is the gap; memorizing STAR wording will not fix it.

**Practice target:** Prepare three real story outlines with role boundaries, evidence, attribution limits, and reflection. Verify details that can be checked without revealing confidential information.

**Retest evidence:** Answers are concise, specific, truthful under follow-up, and distinguish personal actions from team results. Qualitative evidence is labeled honestly.

## 7. When to seek another perspective

Ask for feedback from a trusted peer, mentor, or interviewer when:

- The same issue repeats across different prompts and formats.
- You cannot tell whether the problem is content knowledge or answer delivery.
- Interview stress is materially changing recall or communication.
- A technical claim depends on version-specific behavior you have not verified.
- A story involves sensitive information or uncertain attribution.

Request specific feedback: “Where did my explanation become hard to follow?” or “Which requirement did I fail to validate?” is more actionable than “Was I good?”

## Remediation log

Copy one entry per practice cycle:

```text
Observed loop / date:
Dimension and score:
Specific evidence:
Likely cause (hypothesis):
Practice target:
Practice sessions/material:
Retest prompt and date:
Retest evidence:
Next action:
```
