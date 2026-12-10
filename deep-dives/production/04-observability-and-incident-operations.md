# Deep Dive — Mobile Observability and Incident Operations

> **Goal:** Instrument Flutter features so teams can detect user-impacting failures, diagnose them without collecting unnecessary sensitive data, and coordinate mitigations and follow-up improvements.
>
> **Stability note:** Telemetry SDKs, OS crash/ANR definitions, sampling behavior, privacy requirements, and store rollout timing vary by platform and vendor. Validate the exact signals and retention behavior of the chosen tools; mobile telemetry may be delayed, sampled, or unavailable while a device is offline.

**Prerequisites:** [Observability and operations foundations](../../14-observability-debugging-and-operations.md), [security/privacy case studies](02-security-and-privacy-case-studies.md), [release and rollout lab](03-build-release-and-rollout-lab.md), and [testing strategy](../architecture/04-testing-strategy-and-deterministic-systems.md).

## 1. Start with an operational question

Instrumentation should answer a decision someone needs to make. Examples:

- Did the latest release increase crashes for a specific platform/version?
- Are users able to complete sign-in or checkout?
- Is a sync outage affecting pending user data or only freshness?
- Is a long API tail latency causing visible loading/jank?
- Did a permission/configuration change make a feature unavailable?

For each signal, name its owner, source, event definition, denominator, dimensions, sampling, retention, alert/action, and privacy classification. “Track everything” creates cost, noise, and exposure without improving diagnosis.

## 2. Logs, events, metrics, traces, and crash reports

| Signal | Answers | Example | Main cautions |
|---|---|---|---|
| Structured log | What happened in this execution? | `operation=sync_page outcome=timeout retry=1` | High volume, sensitive fields, local log retention |
| Product/diagnostic event | How often did a meaningful user/feature action occur? | `checkout_submit outcome=validation_error` | Event schema drift, duplicate delivery, consent/privacy |
| Metric | How does an aggregate change over time? | request failure rate, p95 duration, crash-free sessions | Denominators, sampling, cardinality, delayed clients |
| Trace/correlation | Which operations contribute to one request/workflow? | client request ID linked to backend trace | Context propagation, identifier privacy, sampling |
| Crash/fatal report | Where did an unhandled failure terminate execution? | symbolicated stack grouped by signature | PII in breadcrumbs, missing symbols, noisy grouping |
| Performance trace | Which stage/frame/resource is slow? | startup phase, screen load, frame timing | Device variation, instrumentation overhead, representative workload |

These signals complement each other. A log is not a metric; a crash count without a session denominator can mislead; a client event does not prove the backend committed a transaction.

## 3. Define a stable event and metric schema

A useful schema names the operation and outcome with bounded values:

```text
Event: checkout_submit
Fields:
  schema_version: integer
  outcome: success | validation_failed | unavailable | timed_out | canceled
  app_version: release version
  platform: android | ios | web | desktop (only shipped targets)
  duration_ms: bounded numeric measurement where relevant
  retry_count: bounded integer
  correlation_id: opaque short-lived identifier if approved
  experiment_group: approved non-sensitive cohort value if needed
```

Avoid raw email/user ID, payment details, address, message content, unrestricted exception text, arbitrary URL/query values, or free-form dimensions. If joining user-level events is genuinely required, use an approved pseudonymous identifier with access and retention limits; pseudonymous is still potentially personal data.

### Metrics need a denominator

Prefer rates with explicit populations:

- crash-affected sessions / eligible sessions;
- successful sync operations / attempted sync operations;
- completed checkouts / eligible checkout attempts;
- requests exceeding latency threshold / completed requests.

Document whether the denominator is users, sessions, installs, attempts, or requests. For mobile, an offline device may upload telemetry much later; define event time vs. ingest time and how duplicate/reordered events are handled. Segmenting every metric by arbitrary ID creates high cardinality and privacy risk; use bounded platform/version/feature dimensions and minimum cohort thresholds.

### Schema evolution

- Version important event schemas and maintain compatibility during rollout.
- Keep field names/types and enum values bounded and documented.
- Handle unknown values in dashboards and parsers without failing entire pipelines.
- Record event ownership and removal/deprecation plans.
- Validate telemetry schemas in tests/CI where possible.

## 4. Privacy-safe dashboards and access

A dashboard should help an on-call engineer answer impact and action questions without exposing user content. Use aggregation by default; apply role-based access and retention. Restrict raw event access and audit exceptions.

Review the full telemetry path:

```text
Flutter event/log -> SDK breadcrumbs/crash capture -> local queue
  -> network/vendor -> ingestion transforms -> storage -> dashboards/exports
```

A redaction rule in one log call does not cover crash breadcrumbs, HTTP client debug logs, URLs, analytics auto-capture, screenshots, support exports, or native logs. Prefer allowlisted event construction, disable unnecessary auto-capture, test payloads with sensitive canary values, and review vendor retention/region/access settings with privacy/security owners.

Dashboard dimensions should be bounded (release, platform, OS family/version bucket, device class, region only if justified). Do not display a low-volume cohort that can identify an individual. Retention and deletion must follow the product policy and applicable obligations.

## 5. Crash grouping and symbolication

Crash reporting is useful only when a team can connect a report to a release and interpret its stack. Release processes should preserve required symbol/debug information and mappings (for example, platform symbols and obfuscation mappings where used) under controlled access, tied to the artifact/version. Exact files and upload procedures depend on the platform and reporting tool.

Good crash operations include:

- group by stable normalized signature rather than full raw message alone;
- distinguish fatal crashes from handled/nonfatal errors;
- annotate release version, build number, platform, OS/device class, and safe feature stage;
- review breadcrumbs and attached context for personal data;
- track affected users/sessions and recurrence, not only event count;
- connect to source revision and owner; verify symbolication after release;
- deduplicate noisy reports and avoid treating one repeated crash loop as many independent users.

Do not upload private signing material or secrets with symbols. Debug symbols can reveal implementation details; limit access and retention according to organizational policy.

## 6. Alerts: actionable, user-impacting, owned

An alert should answer: what user impact may be happening, who responds, and what is the first safe action? Page on actionable user-impacting symptoms, not every metric fluctuation.

### Threshold design steps

1. Define the service/user outcome (e.g. login success or sync completion), its numerator/denominator, and eligible population.
2. Establish a representative baseline across release/platform cohorts and understand normal seasonality.
3. Choose severity and threshold from product tolerance and harm; avoid arbitrary universal percentages.
4. Require enough events/cohort volume or use appropriate uncertainty handling so tiny denominators do not page noisily.
5. Add duration/persistence or multi-window conditions for transient signals when appropriate.
6. Link the alert to dashboard, runbook, owner, and mitigation; test delivery and escalation.
7. Review false positives/negatives after incidents and adjust thresholds with evidence.

For critical flows, combine leading/lagging evidence (client completion + backend operation failures + crash/performance) rather than relying on one client event. Mobile telemetry can be delayed/offline, so backend observability often detects server incidents sooner. Avoid paging on a client metric that cannot distinguish user impact or has no actionable owner.

## 7. Performance baselines and regressions

Choose workloads tied to user journeys: cold/warm startup, first meaningful screen, scrolling a realistic list, image-heavy content, animation, large JSON parsing, or offline sync. Record build mode, SDK, device class, OS, dataset, network, and measurement method.

- Use profile/release-like builds on representative devices; debug timing is not a production baseline.
- Track distributions/percentiles and user-perceived milestones, not averages alone.
- Separate UI-thread, raster, network, disk, and startup components where tooling allows.
- Keep thresholds stable enough for CI; use trend detection or device labs for noisy measurements.
- Compare the same workload before/after and store traces/artifacts for diagnosis.
- Establish memory/startup/frame budgets for the product and assign ownership.

A CI performance threshold should account for machine variance and measurement confidence. Do not claim a regression based on one noisy run or hide a real issue by widening the threshold without investigation.

## 8. Case study — Crash and checkout failures rise after a rollout

**Signal:** Following a small release cohort, crash-free sessions fall on one platform family and checkout completion also declines. Some clients are offline and upload events late.

### Triage sequence

1. Confirm event/metric definitions, denominators, ingest delay, and whether the affected cohort is large enough to interpret.
2. Segment by app build, platform/OS bucket, device class, and checkout step using only approved dimensions.
3. Correlate first-seen time with rollout, feature flag, backend deploy, config, and dependency changes.
4. Inspect symbolicated crash group and safe breadcrumbs; check if failed checkouts share an API/error category or are downstream of the crash.
5. Assess user/data impact and decide whether to pause rollout immediately; severe safety/security/data-loss signals do not wait for statistical certainty.
6. Mitigate with rollout pause, a safe flag/config, or compatible backend change; do not disable authorization or integrity controls.
7. Verify recovery in server and client signals, accounting for delayed telemetry and active older app versions.
8. Communicate status to stakeholders/support and record a timeline.
9. After stabilization, identify contributing conditions (test gap, rollout guardrail, dependency/platform assumption) and assign measurable actions.

Do not jump directly to a hotfix before containing continuing harm. Keep incident updates factual and distinguish confirmed facts from hypotheses.

## 9. Incident runbook template

```text
Incident name/severity:
User impact and affected versions/platforms:
Start/detection time and current confidence:
Incident lead / responders / communications owner:
Dashboards, logs, crash groups, and safe query links:
Recent releases/config/backend/dependency changes:
Containment options and risks:
Decision log and timestamps:
Mitigation verification signals:
User/support/privacy/legal communication path:
Resolution criteria:
Post-incident review owner/date:
Follow-up actions with measurable outcomes:
```

### Operational roles

For a significant incident, explicitly assign incident lead, technical investigation, communications/scribe, and relevant platform/backend/security/privacy owners. One person may temporarily hold multiple roles in a small team, but name the responsibilities. Keep a single source of status and decision log; avoid spreading sensitive incident data through uncontrolled chat channels.

### Blameless review

A useful review describes impact, detection, timeline, contributing system conditions, why safeguards/alerts did or did not work, what mitigated the issue, and specific follow-ups with owners and dates. “Human error” is not a root cause; examine interface, procedure, defaults, test coverage, observability, and workload conditions that made an error likely.

## 10. Operational readiness review

Before launch, ask:

- What user-visible failure modes exist and how are they represented?
- Which signals identify success, latency, failure, and affected cohort?
- Are dimensions bounded, private, and useful for action?
- Who owns dashboards/alerts and what response is expected?
- Can a risky behavior be paused safely if the binary cannot be rolled back?
- Are symbol files, source mapping, build metadata, and test artifacts available to responders?
- How are offline/delayed client events interpreted?
- What is the privacy/data-retention review for logs, metrics, crashes, and exports?
- How do support and engineering reproduce without production user data?

## 11. Common observability failures

- Tracking events without a decision, owner, schema, or retention policy.
- Using raw identifiers or free-form strings as metric dimensions.
- Treating client telemetry as authoritative proof of a server-side transaction.
- Alerting on noisy low-volume rates without denominators or minimum sample sizes.
- Grouping every crash under one exception string or fragmenting one issue into many signatures.
- Missing symbolication/artifact metadata for the current release.
- Collecting full HTTP bodies/URLs or assuming crash breadcrumbs are automatically safe.
- Benchmarking only on a developer's debug device and calling it a baseline.
- Writing runbooks with no tested mitigation or named decision authority.
- Running a blame-focused postmortem that discourages reporting future failures.

## 12. Interview questions with model answers

### Q1. What observability would you add to a new mobile feature?

**Answer:** I start from the user/reliability questions, then define bounded events and metrics for outcome, latency, and failure category, with explicit denominator, dimensions, sampling, privacy, retention, and owner. I add safe correlation to backend work where possible and verify emitted payloads.

### Q2. How do you set alert thresholds for mobile clients?

**Answer:** I establish a baseline, define user impact and denominator, account for sample size and telemetry delay, and set a threshold that has a responder and mitigation. I avoid paging on a single low-volume client metric; I correlate with backend and release signals and review false positives/negatives.

### Q3. How do you triage a crash spike after staged rollout?

**Answer:** I confirm scope/version/platform and user impact, check cohort volume and ingest delay, inspect symbolicated groups and safe breadcrumbs, correlate with recent changes, and pause rollout if guardrails or severity warrant. I mitigate, verify recovery, communicate facts, and follow with a blameless review.

### Q4. What makes telemetry privacy-safe?

**Answer:** Data minimization and allowlisted fields at source, bounded dimensions, redaction before upload, restricted access, sampling/retention, and inspection of SDK auto-capture, URLs, breadcrumbs, and exports. I treat pseudonymous data as potentially sensitive and apply policy accordingly.

### Q5. What should a mobile incident runbook contain?

**Answer:** Impact/severity, named roles, current signals and recent changes, containment choices/risks, decision log, mitigation verification, communication path, resolution criteria, and a blameless follow-up owner/date. It must be usable under pressure and tested before an incident.

### Q6. Why is a crash count alone insufficient?

**Answer:** It lacks a denominator and may count repeated crashes from one user/session, delayed/offline reports, or different release cohorts. I look at affected users/sessions, rates, platform/version distribution, impact, and a stable crash signature.

### Q7. How do you make a performance baseline actionable?

**Answer:** I define a realistic user workload, build mode, device/OS, dataset, and measurement. I track distributions and relevant pipeline stages, set a product-owned budget with variance-aware thresholds, retain traces, and compare before/after on representative hardware.

## 13. Exercises

1. Define a privacy-safe event/metric schema for a profile update, including success, validation error, timeout, cancellation, and retry.
2. Design a dashboard for sync reliability: denominators, dimensions, delayed/offline client events, alert ownership, and safe drill-down.
3. Write crash grouping and symbolication requirements for a Flutter Android/iOS release pipeline.
4. Draft a runbook for checkout completion falling after a 5% staged rollout; include pause thresholds and decision roles.
5. Define a repeatable startup/scroll performance baseline with hardware, build mode, workload, percentiles, and noise policy.
6. Review a sample analytics event for excessive data/cardinality; propose a minimal replacement and retention rule.

## Readiness checklist

- [ ] I connect every signal to a user/operational question and named owner.
- [ ] I define metrics with denominators, bounded dimensions, sampling, and privacy review.
- [ ] I can explain client telemetry delay and why client events are not transaction authority.
- [ ] I can diagnose crashes with stable grouping, release metadata, and symbolication.
- [ ] I design alerts from baselines/sample sizes and actionable response plans.
- [ ] I establish performance baselines with reproducible workloads and representative devices.
- [ ] I can coordinate containment, communication, verification, and blameless follow-up.

## References

- [Flutter DevTools performance](https://docs.flutter.dev/tools/devtools/performance)
- [Flutter app size and obfuscation](https://docs.flutter.dev/deployment/obfuscate)
- [OpenTelemetry concepts](https://opentelemetry.io/docs/concepts/)
- [Google SRE: Alerting on SLOs](https://sre.google/workbook/alerting-on-slos/)
- [Google SRE: Incident response](https://sre.google/workbook/incident-response/)
- [OWASP MASVS privacy and data storage](https://mas.owasp.org/MASVS/)

## Related material

- [Mobile production deep-dive series](README.md)
- [Observability, debugging, and operations foundations](../../14-observability-debugging-and-operations.md)
- [Build, release, and rollout lab](03-build-release-and-rollout-lab.md)
- [Security and privacy case studies](02-security-and-privacy-case-studies.md)
- [Testing strategy and deterministic systems](../architecture/04-testing-strategy-and-deterministic-systems.md)
- [Senior engineering and leadership](../../16-senior-engineering-and-leadership.md)
