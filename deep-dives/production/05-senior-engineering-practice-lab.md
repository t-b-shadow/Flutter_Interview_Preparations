# Deep Dive — Senior Engineering Practice Lab

> **Goal:** Show senior-level impact through clear technical decisions, realistic planning, cross-team execution, mentorship, conflict resolution, incident leadership, and truthful communication.
>
> **Use note:** This guide provides structures and practice prompts—not fabricated personal stories. Use only experiences you actually had, distinguish your work from the team's, and be candid about unknowns and mixed outcomes.

**Prerequisites:** [Senior engineering and leadership](../../16-senior-engineering-and-leadership.md), [architecture styles and feature evolution](../architecture/01-architecture-styles-and-evolution.md), [build/release/rollout](03-build-release-and-rollout-lab.md), and [observability/incident operations](04-observability-and-incident-operations.md).

## 1. Senior impact: ownership beyond implementation

A senior engineer is expected to make an ambiguous problem tractable, deliver a safe outcome, and improve the team's ability to deliver future work. This is not “do everything alone” or “always choose the most complex design.” Strong senior behavior often looks like:

- clarify user/business outcomes, constraints, and non-goals;
- expose assumptions and risks early;
- make decisions proportional to reversibility and impact;
- coordinate dependencies and communicate status without surprises;
- protect reliability, privacy, accessibility, maintainability, and delivery quality;
- measure whether the result helped and own follow-up;
- share context, credit, and ownership so others can succeed.

At multinational companies, written context and asynchronous clarity are especially important: decisions may cross time zones, languages, product areas, and release trains.

## 2. RFCs and ADRs: choose process proportional to impact

An **RFC** invites feedback on a proposed direction before a team commits. An **ADR** records a decision and its consequences. Organizations use the terms differently; the important distinction is proposal/consultation versus durable decision history.

Use a lightweight note when a decision is cross-team, costly to reverse, security/data-sensitive, or likely to be questioned later. Do not write a multi-page RFC for a local naming choice.

### One-page RFC/ADR template

```text
Title / owner / status / reviewers / decision date:
Context and user/business problem:
Goals and non-goals:
Constraints, assumptions, and success measures:
Options considered (including “do nothing”):
Decision and rationale:
Risks, trade-offs, and mitigations:
Rollout/test/observability plan:
Dependencies and owners:
Revisit trigger / expiry / supersedes:
```

### Decision quality checklist

- Is the problem stated independently of the favored solution?
- Are non-goals explicit so scope does not expand silently?
- Are at least two plausible alternatives and their costs compared fairly?
- Are unknowns separated from facts and assumptions?
- Is the decision reversible? If not, is validation stronger?
- Are owners, rollout, monitoring, and rollback/mitigation included?
- Who decides, who must be consulted, and by when?

A good record makes future reconsideration easier; it is not a defense of a decision forever. Revisit when assumptions or evidence materially change.

## 3. Estimation under uncertainty

An estimate is a forecast with uncertainty, not a promise. Senior engineers make uncertainty visible early enough for product/team choices.

### Decompose the work

Break a feature into deliverable slices and unknowns:

```text
Outcome -> user flows -> implementation slices -> validation/release work
                                      |
                                      +-> unknowns/spikes/dependencies
```

For each slice, identify design, implementation, tests, review, native/platform work, migration, accessibility, rollout, and support. “Coding time” is not the entire delivery time.

### Use ranges and confidence

Instead of “five days exactly,” explain a range and its drivers (for example: a likely range assuming API contract is ready; a wider range if native permission behavior needs investigation). Do not invent statistical precision without historical calibration.

A practical estimation loop:

1. Clarify acceptance criteria, non-goals, supported platforms, and dependencies.
2. Identify unknowns with high impact; time-box a spike that answers a specific question.
3. Break work into reviewable/testable slices with observable completion criteria.
4. Estimate slices with the team using prior examples and explicit assumptions.
5. Include integration, review, QA/device matrix, store/release, and coordination time.
6. Communicate a range, confidence, dependencies, and decision points.
7. Update when evidence changes; explain the cause rather than silently moving dates.
8. Compare forecast vs. outcome after delivery to improve calibration, not assign blame.

### Scope cuts safely

When a date or capacity changes, preserve the product's safety and core value. Rank work by user outcome, risk reduction, dependency, and reversibility. Offer choices:

- deliver a smaller end-to-end slice;
- defer optional polish or lower-value platform support with explicit agreement;
- phase backend/app delivery compatibly;
- add capacity only if onboarding/coordination cost does not exceed benefit;
- move the date if quality/security/data-integrity criteria cannot be met safely.

Do not silently cut tests, privacy review, accessibility, migration safety, or rollback planning when they are essential to the feature's risk. Make debt and follow-up owners explicit.

## 4. Cross-team dependency management

A dependency is a schedule and contract risk, not just a person to message. Map teams, deliverables, decision owners, interface contracts, and dates early.

### Dependency map

| Dependency | Owning team/person | Needed by | Contract/status | Fallback / decision date |
|---|---|---|---|---|
| API contract | Backend owner | Integration milestone | Fields/error/retry/versioning | Mock contract or reduced slice |
| Design/accessibility review | Design/accessibility partner | UI freeze | Interaction/semantics acceptance | Reuse approved component |
| Native SDK/permission | Platform owner | Device validation | OS versions/capability | Feature fallback |
| Release/telemetry | Operations/release owner | Rollout | Guardrails/dashboards/flag | Hold rollout |

Make the interface testable before all teams finish: agreed schema, mock contract, feature flag, or adapter boundary. Communicate changes at the point where they affect another team; do not wait for a missed date to reveal a dependency.

For distributed collaboration:

- send concise written context with decision requested and deadline;
- include alternatives and consequences, not only a vague request;
- record decisions/actions after meetings and name owners;
- avoid making a time zone or language difference look like lack of commitment;
- escalate risk with facts/options, not blame.

## 5. Mentoring and delegation

Mentoring builds another engineer's judgment and independence. Adapt support to experience, task risk, and their goals.

A practical progression:

1. Ask what they understand, tried, and are uncertain about.
2. Provide context/constraints and invite them to propose a plan.
3. Pair or model one bounded technique if needed; explain reasoning.
4. Let them own an appropriately scoped implementation/decision.
5. Review outcomes with specific feedback and ask what they learned.
6. Gradually increase scope; make sure they receive visible credit and opportunity.

Delegation is not dumping an ambiguous task. Define outcome, decision authority, constraints, support channel, checkpoint, and success criteria. Avoid taking the task back at the first mistake; intervene when risk exceeds the agreed boundary, and explain why.

### Feedback that is useful

Describe the observed behavior and impact, ask for their context, agree on a change/experiment, and follow up. Give feedback privately when sensitive; praise specifically and publicly when appropriate. Avoid attributing intent (“you don't care”) from one outcome.

## 6. Disagreement and decision follow-through

A respectful disagreement process:

1. Restate the shared goal and the other person's concern fairly.
2. Separate facts, assumptions, preferences, and risk tolerance.
3. Agree on evaluation criteria (user impact, reliability, cost, reversibility, timeline).
4. Compare options with evidence; run a small experiment if uncertainty is material.
5. Identify the accountable decision maker and deadline.
6. Record decision/rationale and unresolved risks.
7. Support the decision once made, unless new evidence or unacceptable safety/security risk changes the situation.

Escalation is appropriate when impact, policy, or decision authority exceeds the team—not as a way to win a technical argument. Raise a safety/security/data-loss concern clearly and through the appropriate channel.

Interview answers should not frame colleagues as incompetent. Explain the trade-off and how the team reached a decision, including what you learned if your preferred option was not selected.

## 7. Incident leadership and accountability

During an incident, optimize for user impact reduction and shared situational awareness:

- establish severity, incident lead, technical responders, and communications owner;
- state confirmed facts, unknowns, and next update time;
- stop conflicting investigations through one incident channel/timeline;
- prioritize reversible containment and protect data/security;
- coordinate mobile/backend/release/support/privacy owners;
- verify mitigation using agreed signals rather than assuming deployment solved it;
- hand off clearly across time zones and keep a decision log;
- after stabilization, run a blameless review with owners and measurable follow-up.

Blameless does not mean no accountability. Individuals own actions and follow-through; the review examines system conditions, defaults, process, incentives, and missing safeguards that made failure possible or hard to detect.

## 8. Truthful STAR+R interview stories

Use STAR plus Reflection (STAR+R):

- **Situation:** concise context, scale/stakes, and constraints.
- **Task:** your responsibility and what you owned (not the whole team's responsibility).
- **Action:** specific decisions, collaboration, risk handling, and alternatives considered.
- **Result:** measurable or observable outcome, attribution limits, and mixed results where applicable.
- **Reflection:** what changed in your practice/team and what you would do differently.

### Worksheet

```text
Question/theme:
Real situation and approximate timeframe:
My responsibility / what I did not own:
Constraints and uncertainty:
Options I considered:
Actions I personally took:
How I collaborated / who deserves credit:
Result and evidence (or what was not measured):
What went poorly or remained unresolved:
What I learned / changed afterward:
Likely follow-up questions:
```

Never invent impact numbers, team size, title, or ownership. If you do not know a metric, state what evidence exists and what you would measure next. A credible mixed outcome with learning is stronger than an implausible perfect story.

### Story bank coverage

Prepare real examples for:

- end-to-end ownership under ambiguity;
- a technical decision or migration;
- disagreement/feedback;
- delivery risk or scope cut;
- incident/mistake and system improvement;
- mentoring/cross-team influence;
- a failure or outcome that did not meet the original target.

One story can answer multiple prompts, but adapt the emphasis to the question and be clear about your contribution.

## 9. Practice scenarios

### Scenario A — Deadline at risk

A backend contract is late and launch is fixed. Clarify which user value is essential, identify safe feature slices, request an API decision date, prototype the uncertain integration, present date/scope/risk choices, and preserve security/data-integrity gates. Do not promise a date based on an unowned dependency.

### Scenario B — Team disagrees about architecture

One proposal adds a clean/domain layer and another keeps a feature-local repository. Define expected change, domain complexity, offline behavior, test seam, and team scale. Prototype only the uncertainty that could change the decision, select the least costly design that meets current needs, record revisit triggers, and support the decision.

### Scenario C — Production incident during a rollout

A release cohort has increased checkout failures. Pause/limit exposure if guardrails warrant, coordinate backend/release/support, communicate confirmed impact and unknowns, use a safe compatible mitigation, and verify outcomes. Preserve customer data and create a blameless review with specific owners.

### Scenario D — Mentoring a struggling teammate

Clarify the block and desired learning, reduce ambiguity, agree on a bounded milestone/checkpoint, pair on reasoning rather than take over, give specific feedback, and ensure the teammate retains ownership and credit.

## 10. Interview questions with model answers

### Q1. How do you estimate an ambiguous Flutter project?

**Answer:** I clarify outcomes and non-goals, split work into testable slices, identify high-impact unknowns/dependencies, and time-box spikes. I estimate ranges with assumptions and include native testing, migration, review, rollout, and coordination. I communicate decision points early and recalibrate as evidence changes.

### Q2. How do you cut scope without compromising quality?

**Answer:** I preserve core user value and non-negotiable safety/security/data/accessibility requirements, then defer lower-value scope or phase delivery. I present options and impacts to the decision owner, record accepted debt with an owner/date, and avoid silently removing validation or recovery work.

### Q3. How do you influence another team that does not report to you?

**Answer:** I connect the dependency to shared user outcomes, provide a clear contract and decision request, surface timing/risk early, offer a testable fallback, and document owners/next steps. I respect their constraints and escalate only through agreed decision paths.

### Q4. Tell me about a disagreement with a senior colleague.

**Answer outline:** Use a real example. Explain the shared goal, their valid concern, evidence/options, how the decision was made, what you did after the decision, and what you learned. Do not exaggerate conflict or portray the other person as unreasonable.

### Q5. How do you mentor without becoming a bottleneck?

**Answer:** I match support to task risk, share context and reasoning, set an explicit ownership boundary/checkpoint, and gradually transfer decisions. I make feedback specific and ensure the engineer gets credit; I step in only when risk or a blocker requires it.

### Q6. How do you lead an incident?

**Answer:** I establish impact/severity and roles, communicate facts/unknowns and update cadence, prioritize safe containment, coordinate teams, and verify recovery with signals. Afterward I lead a blameless review with measurable, owned actions and follow up.

### Q7. How do you answer when you have not done the exact thing asked?

**Answer:** I say so directly, connect to adjacent experience without claiming equivalence, explain how I would investigate/validate, and identify risks or people/sources I would consult. I do not invent a story to fit the prompt.

## 11. Exercises

1. Write a one-page RFC for an offline-capable feature. Include alternatives, compatibility, privacy, rollout, success signals, and revisit trigger.
2. Estimate an ambiguous feature as a range. List assumptions, high-impact unknowns, spike questions, dependencies, and what would change the range.
3. Practice a scope-cut conversation with product: preserve a safe end-to-end slice and communicate trade-offs without making a false date promise.
4. Create a dependency map for a feature spanning Flutter, backend, design, QA, security, and release; identify fallback and decision dates.
5. Use the STAR+R worksheet on six real experiences. Have a peer challenge ownership, evidence, and likely follow-ups.
6. Run a mock incident-lead exercise with timed updates; distinguish confirmed fact, hypothesis, action, and owner.
7. Give a code review comment that identifies impact and offers a path without prescribing personal style.

## Readiness checklist

- [ ] I can draft a concise RFC/ADR with options, risks, ownership, validation, and revisit criteria.
- [ ] I estimate with ranges/assumptions and surface dependencies before they become surprises.
- [ ] I can propose a safe scope cut while protecting critical quality attributes.
- [ ] I coordinate cross-team decisions clearly in async and distributed settings.
- [ ] I mentor/delegate in a way that transfers ownership and gives credit.
- [ ] I disagree respectfully, identify a decision owner, and support decisions appropriately.
- [ ] I can coordinate incident response and drive measurable follow-up.
- [ ] My STAR stories are truthful, specific about my contribution, and honest about outcomes/metrics.

## References

- [Google Engineering Practices: Code Review](https://google.github.io/eng-practices/review/)
- [Google SRE workbook: Incident response](https://sre.google/workbook/incident-response/)
- [Atlassian: DACI decision framework](https://www.atlassian.com/team-playbook/plays/daci)
- [Flutter app architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations)
- [Senior engineering and leadership foundations](../../16-senior-engineering-and-leadership.md)

## Related material

- [Mobile production deep-dive series](README.md)
- [Senior engineering and leadership foundations](../../16-senior-engineering-and-leadership.md)
- [Observability and incident operations](04-observability-and-incident-operations.md)
- [Build, release, and rollout](03-build-release-and-rollout-lab.md)
- [Architecture styles and feature evolution](../architecture/01-architecture-styles-and-evolution.md)
- [Mobile system design](../../15-scalability-and-system-design.md)
