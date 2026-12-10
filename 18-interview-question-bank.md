# 18 — Interview Question Bank and Mock Interviews

> Answers are concise starting points, not scripts. Expand with your own examples, assumptions, and trade-offs. Follow-ups are designed to test depth; practice explaining rather than memorizing.

## How to use this bank

- Hide the answers and respond aloud in 1–3 minutes.
- Start with a direct answer, then give an example, trade-off, and validation method.
- For experience questions, use truthful STAR stories from `16-senior-engineering-and-leadership.md`.
- Mark each item: **0** cannot answer, **1** partial/needs notes, **2** clear with example and follow-up.
- Revisit 0/1 responses after studying the related chapter.

## Dart and async

### Beginner: What is the difference between `final` and `const`?

**Answer:** Both prevent reassignment; `const` requires a compile-time constant while `final` can be assigned at runtime. `final` does not make the referenced object deeply immutable.

**Follow-up:** Can a final list be mutated? What would you expose if callers must not mutate it?

### Intermediate: What does sound null safety provide?

**Answer:** Nullability is represented in static types, so safe code must handle nullable values before using non-null members. It reduces null-reference failures but cannot protect against incorrect `!` assertions or unsafe boundaries.

**Follow-up:** When is `late` appropriate, and what failure does it defer?

### Intermediate: Does `async` mean parallel execution?

**Answer:** No. It gives asynchronous control flow; I/O can progress without blocking the isolate, but synchronous CPU work still blocks that isolate. For expensive CPU work I profile and consider an isolate with its transfer/overhead constraints.

**Follow-up:** How would you prevent a stale async response from updating state?

### Advanced: When do you use a stream instead of a future?

**Answer:** A future models one eventual value/error; a stream models multiple events over time. A stream also requires decisions about subscription ownership, errors, cancellation, and buffering.

**Follow-up:** What does broadcast change, and does it replay events?

## Flutter framework and UI

### Beginner: Explain widget, element, and render object.

**Answer:** A widget is immutable configuration, an element is the persistent tree instance that reconciles widget updates and connects state, and a render object performs lower-level layout/paint/hit-testing work. Not every widget owns a render object.

**Follow-up:** What does `setState` mark, and does it immediately paint?

### Intermediate: Why does `BuildContext` placement matter?

**Answer:** It represents an element's location. Ancestor lookups can only see above that location. I introduce a descendant context when needed and check mounted state before using context after an async gap.

**Follow-up:** Why might `didChangeDependencies` run more than once?

### Intermediate: When do list items need keys?

**Answer:** When stable identity must be maintained across insertion or reordering, especially for stateful rows. I use stable domain IDs, not unique-on-every-build keys.

**Follow-up:** What does a key not do? It is not a general performance switch.

### Advanced: How do you approach a layout overflow?

**Answer:** Inspect the parent constraints and understand the intended UX. Flutter passes constraints down, children choose sizes, parents position; for unbounded flex issues I choose a scroll, bounded layout, or sliver composition rather than applying a random `Expanded`/`shrinkWrap`.

**Follow-up:** How do rebuild, relayout, repaint, and raster work differ?

### Advanced: How do you investigate scrolling jank?

**Answer:** Reproduce in profile mode on representative hardware, capture a trace, classify UI versus raster pressure, inspect build/layout/image/memory costs, change one measured cause, and compare again.

**Follow-up:** When could `RepaintBoundary` make things worse?

## State, architecture, and data

### Beginner: Where should state live?

**Answer:** As close as practical to the smallest set of consumers that need to coordinate it. I distinguish local UI, feature, session, server, and persisted state and choose an owner/lifecycle for each.

**Follow-up:** How would you prevent stale search responses?

### Intermediate: Is a repository always necessary?

**Answer:** No. It is useful when it owns a meaningful data contract, source coordination, cache policy, or test seam. A pass-through wrapper with no benefit adds ceremony.

**Follow-up:** Where should DTO-to-domain mapping happen?

### Intermediate: How do you test a feature controller?

**Answer:** Inject a repository/fake, control success and failure deterministically, assert public state transitions, and use widget tests for important rendering/interaction. I avoid live network dependencies and arbitrary sleeps.

**Follow-up:** When is a mock better than a fake?

### Advanced: How do you design offline writes?

**Answer:** Persist local intent transactionally with a stable operation ID, show pending state, sync idempotently, and define acknowledgment, retry, account isolation, and conflict policy with the backend. Device connectivity is only a hint.

**Follow-up:** Why is device-clock last-write-wins risky?

### Advanced: How would you evolve a mobile API?

**Answer:** Favor additive changes and compatibility windows because clients update gradually. Version breaking behavior deliberately, monitor supported versions, and coordinate deprecation and rollout with backend/product teams.

## Navigation, platform, and security

### Intermediate: How do you handle a protected deep link?

**Answer:** Validate the URI and parameters, retain a safe internal destination through sign-in if appropriate, then re-check authorization and data availability. A client route guard is not backend authorization.

**Follow-up:** How do you avoid an open redirect or redirect loop?

### Intermediate: Can a mobile app keep an embedded API secret safe?

**Answer:** No. A distributed app runs on a user-controlled device. I avoid embedding privileged secrets and use scoped, short-lived/client-appropriate credentials or server mediation.

**Follow-up:** What belongs in secure storage versus ordinary preferences?

### Advanced: How should a platform permission be requested?

**Answer:** At point of need with context, minimal scope, and graceful denied/restricted behavior. Platform configuration and runtime handling must match; permission does not grant backend authorization.

**Follow-up:** How do you test native lifecycle and permission behavior?

### Advanced: Is certificate pinning always beneficial?

**Answer:** No. It may fit a specific threat model but adds certificate/key rotation and outage risks. I plan safe rotation and recovery before using it and never disable ordinary certificate validation.

**Follow-up:** What happens to users if a pin expires or changes unexpectedly?

## Build, release, and operations

### Intermediate: What is the difference between debug, profile, and release modes?

**Answer:** Debug supports development diagnostics, profile is intended for performance analysis with behavior nearer release, and release is optimized for distribution. I validate release artifacts because debug behavior is not a performance or store-release guarantee.

**Follow-up:** Why profile on representative hardware?

### Advanced: What should be monitored during a rollout?

**Answer:** Define user-impact signals such as crash/error rates, key flow success, request latency, and platform/version segments, with thresholds and an owner. Use staged rollout and a mitigation plan; minimize and redact telemetry.

**Follow-up:** How do you recover when binary rollback is unavailable?

### Advanced: How do you protect signing credentials in CI?

**Answer:** Restricted secret storage/managed signing, least privilege, audit, rotation, approval boundaries, and no secrets in untrusted jobs or logs.

**Follow-up:** How do you secure pull-request pipelines from untrusted contributions?

## Senior leadership and behavioral

### Senior: How do you balance speed and quality?

**Answer:** Identify the non-negotiable risks, reduce scope safely when needed, communicate options and residual risk, and give deferred work an owner/trigger. I do not silently omit security, correctness, or data-integrity requirements.

**Follow-up:** Tell me about a real time you made that trade-off.

### Senior: How do you handle a technical disagreement?

**Answer:** Align on the shared goal, understand the other position, compare options against explicit criteria, use evidence or a bounded experiment, clarify decision ownership, then support the outcome unless material new risk appears.

**Follow-up:** What if the decision is made against your recommendation?

### Senior: Tell me about a production mistake.

**Answer framework:** State impact and your contribution honestly, describe containment and communication, identify contributing system conditions, and explain verifiable changes. Avoid blame and avoid claiming the fix makes recurrence impossible.

**Follow-up:** How did you confirm the corrective action worked?

### Senior: How do you mentor another engineer?

**Answer:** I tailor support to their needs and task risk, ask what they tried, explain reasoning, pair or provide bounded guidance, and transfer ownership. I credit their contribution and check what helped them become more independent.

**Follow-up:** What if the deadline is close and the person is blocked?

## Mock interview sets

Use a timer and score communication, correctness, depth, and follow-up handling from 1–5. Leave 5 minutes for candidate questions and reflection.

### Set A — 45-minute Flutter fundamentals

1. Explain widget/element/render-object roles (5 min).
2. Diagnose an `Expanded` in an unbounded scroll view (8 min).
3. Implement a typed JSON parser and discuss malformed payloads (12 min).
4. Explain state ownership for a search screen with overlapping requests (10 min).
5. Discuss one relevant project experience (5 min).

### Set B — 60-minute architecture and mobile design

1. Design an offline-capable feed (25 min).
2. Deep dive into cursor pagination, cache freshness, account isolation, and failure behavior (15 min).
3. Describe test and rollout strategy (10 min).
4. Explain a trade-off or disagreement from real experience (5 min).

### Set C — 60-minute production and leadership

1. A crash rate rises after a staged release: explain first actions (15 min).
2. Design privacy-safe telemetry for a critical user flow (10 min).
3. Discuss a cross-team API compatibility risk (15 min).
4. Answer a failure and mentoring behavioral question (10 min).
5. Reflect on what you would improve (5 min).

## Final readiness checklist

- [ ] I can solve a moderate Dart problem while explaining and testing edge cases.
- [ ] I can reason about Flutter constraints, lifecycle, identity, and performance diagnosis.
- [ ] I can design state/data flows with failure, offline, and stale-response behavior.
- [ ] I can explain architecture choices without insisting on one universal template.
- [ ] I can discuss security, accessibility, privacy, release, and operations for a feature.
- [ ] I can lead a mobile system-design conversation from requirements to trade-offs.
- [ ] I have truthful project stories for ownership, disagreement, mentoring, incident, and learning.
- [ ] I can say what I do not know and propose how I would verify it.

## Weak-area revision loop

After each mock, choose at most three gaps. For each: identify the chapter, write the precise question you missed, study the relevant section, implement or explain a small example, then retry the question without notes after a delay. Update the self-assessment in the [roadmap](00-interview-roadmap.md) based on evidence, not confidence alone.
