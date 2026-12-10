# 14 — Observability, Debugging, and Operations

> **Goal:** Diagnose issues in production using safe, useful signals and turn incidents into durable improvements.

## 1. Observability for a mobile app

Observability combines signals that help infer system behavior. A mobile product may use:

- **Logs/events:** discrete diagnostic facts with context and severity.
- **Metrics:** aggregated measurements over time, such as crash-free sessions or request latency.
- **Traces/correlation IDs:** connect a client action to related backend operations where supported.
- **Crash and error reports:** stack traces, device/app versions, and carefully selected breadcrumbs.

Instrumentation should answer product and operational questions. More telemetry is not automatically better; every field has privacy, cost, and noise implications.

## 2. Choose meaningful signals

Examples include startup time, crash-free users/sessions, fatal/nonfatal error rates, API latency/failure categories, frame/jank behavior, memory pressure, sync success, and key funnel completion. Define metric names, units, dimensions, sampling, and ownership consistently.

Avoid high-cardinality or sensitive dimensions such as raw user IDs, emails, full URLs with query values, or arbitrary exception text. Use approved pseudonymous identifiers only when needed, access-controlled, and retained for a defined period.

## 3. Structured, privacy-safe diagnostics

Prefer structured fields over concatenated log strings. Include context such as operation name, app version, environment, platform, and correlation ID when safe. Redact tokens, personal information, payment details, and request/response bodies. Do not assume crash breadcrumbs are private: review what the SDK captures and configure it deliberately.

A useful error report should help answer: what operation failed, under what app/device conditions, how often, and what user impact occurred? It should not need to expose user content.

## 4. Debugging from symptom to cause

A disciplined workflow:

1. Clarify impact, scope, start time, affected versions/platforms, and reproduction steps.
2. Check telemetry for a change correlated with a release, configuration, backend, or OS version.
3. Reproduce in a controlled environment using comparable conditions.
4. Inspect stack traces, logs, performance traces, and recent changes; form a testable hypothesis.
5. Mitigate user impact safely (flag/config rollback where available, server fix, or hotfix).
6. Verify the mitigation and monitor recovery.
7. Document root cause and follow-up actions without blaming individuals.

Use Flutter DevTools for local performance, memory, and widget diagnostics. Production telemetry is complementary; do not expect it to provide the same detail as a local profiler.

## 5. Incident response

For significant incidents, define severity and an incident lead, preserve clear communication, focus first on containment and user impact, and coordinate app/backend/platform owners. Keep a timeline of decisions and observations. After resolution, run a blameless review that identifies contributing system conditions and assigns measurable follow-up actions.

Mobile-specific constraints include delayed user upgrades, store review times, device/OS diversity, and limited ability to roll back a binary. Feature flags and backward-compatible services can reduce recovery time, but must themselves be operated safely.

## 6. Performance and reliability monitoring

Monitor distributions (for example, percentiles) rather than averages alone; a good average can hide severe tail latency. Segment by app version/platform/device class when the sample size and privacy policy permit. Establish alert thresholds based on user impact and expected baseline, not every transient event.

Client metrics may be sampled or delayed and devices can be offline. Correlate them carefully with backend signals and use aggregate trends. Avoid treating one client event as authoritative evidence of a server transaction.

## 7. Operational readiness

Before a feature ships, ask:

- What user-visible failure can occur and how is it surfaced?
- What can be monitored without collecting unnecessary personal data?
- Who responds to alerts and what is the mitigation?
- Can the behavior be disabled or changed remotely and safely?
- Are client/server versions compatible during rollout?
- How do support and engineering reproduce the issue without production user data?

## 8. Interview questions

### Q1. What telemetry would you add to a new feature?

**Answer:** I start from user and reliability questions, then add a small set of metrics/events for success, latency, and failure categories. I define dimensions and sampling, avoid sensitive/high-cardinality data, and ensure someone owns dashboards and alerts.

### Q2. How would you respond to a crash spike after release?

**Answer:** Confirm scope and user impact by version/platform, correlate with rollout and recent changes, inspect crash groups, and halt or limit rollout if warranted. Mitigate via safe server configuration/feature flag or a fix, then verify recovery and document prevention work.

### Q3. Why not log every request and response?

**Answer:** That can expose personal data and credentials, increase cost/noise, and create compliance risk. I log sanitized metadata and explicit diagnostic fields, with controlled access and retention.

### Q4. What makes a useful post-incident review?

**Answer:** A blameless account of impact, timeline, contributing conditions, why safeguards did not prevent or detect it, and specific owned actions with success criteria. The goal is to improve the system, not assign personal fault.

## 9. Exercises and checklist

1. Define privacy-safe telemetry for a profile update, including success, validation failure, timeout, and retry.
2. Create an incident runbook for a rising API failure rate and a client crash spike.
3. Design dashboard metrics with units, dimensions, sampling, and an alert owner.
4. [ ] Define user impact and response ownership. [ ] Minimize telemetry. [ ] Redact sensitive fields. [ ] Monitor rollout health. [ ] Record mitigation and follow-up actions.

## Related material

- [Build, release, and DevOps](13-build-release-and-devops.md)
- [Security and privacy](12-security-and-privacy.md)
- [Scalability and mobile system design](15-scalability-and-system-design.md)
- [Tagged release and operations interview questions](practice/interviews/10-release-and-operations.md)
