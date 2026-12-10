# Timed Round 06 — Production Incident: Duplicate Offline Comments

**Time:** 45 minutes

**Focus:** Incident command, mobile rollout containment, data integrity, communication, and learning

**Goal:** Protect users and data under uncertainty, coordinate a response across client/backend/support teams, and move from containment to a verified recovery plan.

> **Candidate note:** Read the incident brief only. The interviewer will reveal new evidence in stages. Treat the initial report as incomplete, state what you know versus what you suspect, and make decisions that can be revised as evidence changes. Do not jump straight to a code fix.

## Incident brief

You are the senior Flutter engineer on call for a mobile collaboration app. Version `6.12.0` is in a staged rollout. It added offline comment creation: comments are stored locally and synchronized when connectivity returns.

Support reports that some users see duplicate comments after reconnecting. The release has reached approximately 12% of eligible devices. A dashboard shows a modest increase in comment-write requests, but the duplicate rate and affected-user count are not yet established. No confirmed data loss or unauthorized access has been reported.

The sync worker retries after timeouts. The client sends a stable local operation ID with each queued comment, but the request's HTTP idempotency key is generated for each network attempt. The server's deduplication behavior for the local operation ID is unclear. A remote configuration flag can pause processing of queued offline comments; the team believes queued records remain on-device while paused, but this has not yet been verified on the release build.

You are asked to lead the initial response. The interviewer may provide updates as you ask questions or take actions.

## Candidate prompt

Talk through your first 45 minutes. Cover:

1. How you assess severity, establish ownership, and coordinate responders.
2. What evidence you gather and how you distinguish duplicate submissions from duplicate rendering or analytics noise.
3. What you contain immediately, including rollout, remote controls, backend behavior, and user data preservation.
4. How you communicate internally and externally while facts are incomplete.
5. How you verify recovery, handle already-created duplicates, and prevent recurrence.

State your immediate next actions before proposing a long-term code change. Do not assume that pausing store rollout removes the new binary from devices that already installed it.

## Interviewer run sheet

| Time | Activity |
|---:|---|
| 0–5 min | Candidate establishes incident roles, severity, and immediate priorities |
| 5–12 min | Clarifying questions; identify evidence and unknowns |
| 12–20 min | First containment and decision log |
| 20–30 min | Reveal updates; revise mitigation and communications |
| 30–38 min | Recovery, reconciliation, rollout/rollback strategy |
| 38–45 min | Prevention, follow-up ownership, and candidate self-review |

## Progressive incident updates

Reveal when the candidate asks relevant questions or at the specified time. A strong candidate updates the plan and records why.

### Update 1 — About 8 minutes: request pattern

> Backend logs show that some comments were accepted, but the client timed out before receiving the response. The client retried with the same local operation ID but a new HTTP idempotency key. The API currently does not deduplicate by local operation ID. Client analytics show repeated submit attempts, but analytics may be sampled.

Ask: What can you conclude? What would you avoid concluding from these signals?

### Update 2 — About 16 minutes: rollout control

> Store rollout can be halted, but already-installed clients remain active. The remote flag can pause the queue worker, and the backend can deploy a compatibility change. The team has not tested whether disabling the worker preserves all pending comments through process restart and app upgrade.

Ask: What is your immediate containment, and what verification must precede or accompany it?

### Update 3 — About 24 minutes: impact and user concern

> A privacy-reviewed aggregate indicates a small but real duplicate rate among version `6.12.0` comment submissions, concentrated on Android devices with intermittent connectivity. No other versions show the same pattern. Support has three reports of users manually deleting duplicates. Product asks whether the team can automatically remove duplicates from all affected feeds.

Ask: How do you prevent more impact, measure the affected population, and handle existing duplicates safely?

### Update 4 — About 32 minutes: proposed mitigation

> Backend engineers can add deduplication using the stable local operation ID, scoped by authenticated account and project. They estimate a short deployment, but it must not collapse two intentional comments that happen to have identical text. The current client sends the operation ID on every retry. A hotfix build is possible, but store review and adoption will take time.

Ask: Which mitigation do you choose first? What compatibility, privacy, and rollout checks are required?

## Useful questions to ask

- What is the customer and data-integrity impact? Is this a confirmed duplicate write, duplicated rendering, duplicate analytics, or a mixture?
- Which app versions/platforms, API paths, accounts, and connectivity patterns are affected? What is the denominator and time window?
- Is there evidence of data loss, unauthorized access, or corruption beyond duplicate records?
- Is the remote flag available to the affected cohort, does the worker read it promptly, and does pausing preserve the durable queue?
- Can support reproduce the sequence safely with a test account: server accepts a write, response is dropped, then the client retries?
- Can backend logs correlate a request with a client operation ID without exposing comment content or over-collecting identifiers?
- Which roles are available: incident lead, client engineer, backend engineer, QA, product, support/comms, and release manager?
- What is the threshold for holding or expanding rollout, and who owns that decision?

Do not delay a reversible, low-risk containment action while waiting for perfect impact estimates. Preserve enough evidence for diagnosis without collecting sensitive content.

## Evaluation rubric

| Dimension | 0 | 2 | 4 |
|---|---|---|---|
| User/data protection | Focuses on blame or code before impact; risks losing queued work | Recognizes duplicate writes and pauses rollout | Prioritizes harm reduction, queue preservation, and verified containment while distinguishing confirmed facts from hypotheses |
| Incident leadership | No clear owner, roles, or update cadence | Assigns some actions but coordination is informal | Establishes incident lead/roles, shared timeline, decision log, cadence, escalation path, and explicit decision owners |
| Evidence and diagnosis | Treats one dashboard/report as proof | Checks version and logs with gaps | Uses a privacy-conscious denominator, correlates client/server evidence, tests the timeout-after-acceptance sequence, and separates write, display, and telemetry duplication |
| Mitigation and recovery | Assumes store rollback is immediate or deletes data blindly | Halts rollout and suggests a flag/hotfix | Uses layered containment, verifies flag semantics and queue durability, plans compatible server/client recovery, and handles existing records cautiously |
| Communication and learning | Makes unsupported assurances or promises | Gives reasonable status updates but little follow-through | Communicates impact/unknowns/actions to audiences, defines update cadence, and converts findings into owned prevention work without blame |

Use intermediate scores (1 and 3). Assess decisions and communication based on evidence revealed during the exercise, not whether the candidate guessed the hidden update.

## Debrief: a strong response sequence

### First 5 minutes: create control and reduce risk

1. **Acknowledge and declare the incident.** Use the team's incident process and severity rubric. A confirmed integrity defect in a user-authored content path warrants urgent attention even if the rollout is small; severity should reflect impact, data sensitivity, and continued exposure rather than a guessed percentage.
2. **Assign roles.** Name an incident lead who coordinates and records decisions; a client, backend, and QA/verification owner; and a communications/support liaison. Keep investigation channels separate from a concise status channel if that is the team's practice.
3. **Pause expansion.** Halt the staged rollout while evidence is gathered. This limits new installs but does not stop installed clients.
4. **Prepare reversible containment.** Evaluate pausing offline queue processing through remote configuration. Before or as it is enabled, verify that it stops sends without deleting, mutating, or incorrectly acknowledging durable pending comments. Test on the release artifact or a representative device and confirm the flag reaches the affected cohort. If the risk of continued duplicates is greater than the temporary loss of sync, pause processing and tell users/support what behavior to expect.
5. **Set a communication cadence.** Provide a timestamped internal update with confirmed facts, unknowns, actions, owners, and next update time. Avoid declaring the incident resolved based on a flag change alone.

### Establish the failure and scope

Trace the write lifecycle:

```text
User creates comment
  -> client persists operation ID + pending record
  -> request reaches server and may be accepted
  -> response is lost or times out
  -> client retries the same logical operation
  -> new transport idempotency key is generated
  -> server sees a new create and stores a duplicate
```

This is a plausible root-cause path supported by the update, but verify it with a controlled reproduction and logs. Also rule out duplicate rendering (same server item included from cache and response) and duplicate analytics (one write counted more than once). Measure unique affected logical operations and confirmed extra server records where possible; report the denominator, app version, platform, time window, and confidence. Do not infer affected users from raw event counts alone.

Coordinate a safe reproduction with a test account: allow the server to accept a request, drop the response before the client receives it, then observe the retry and resulting records. Do not test destructive cleanup on real user data.

### Contain without losing work

A layered mitigation may be appropriate:

- Stop rollout expansion.
- Pause the affected sync path using a verified remote control, preserving queued operations and preventing them from being marked successful or discarded.
- Confirm that the flag works on already-installed clients and define what users see while sync is paused. Do not encourage repeated manual submissions that may create additional server records.
- Coordinate a backend compatibility fix that deduplicates using the stable logical operation ID, scoped to the authenticated account and project. The key identifies one intended operation, not comment text. Identical text can represent two intentional comments and must not be used as the deduplication key.
- Keep server behavior compatible with older clients and any other supported request path. Validate authorization and scope checks as part of the change.
- Prepare a client hotfix if needed to use a stable idempotency key across retries, but do not rely on store adoption as the immediate containment mechanism.

Before resuming the queue, verify the server fix and client behavior with retries, lost responses, duplicate delivery, process restarts, and account/project boundaries. Release to an internal/test cohort first, then a small monitored cohort if safe. Define a fast way to pause again.

### Treat existing duplicates as a separate recovery decision

Do not automatically delete records solely because text matches or timestamps are close. That can remove intentional user content. Identify records only with high-confidence operation metadata and a reviewed rule. If the operation ID was not persisted on server records, automated cleanup may be unsafe; preserve data and provide a careful support or user-assisted path instead. If cleanup is justified, make it auditable, reversible where possible, authorized, and validated on a non-production sample. Communicate that duplicate records may remain while the team validates a safe correction.

### Communicate honestly

A useful internal status format:

- **Impact:** confirmed affected versions/platforms and what users experience; label estimates and confidence.
- **Status:** rollout halted or held; whether sync is paused; whether queued operations are preserved and how that was verified.
- **Risk:** whether new duplicate writes are still possible and what is not yet known.
- **Actions/owners:** backend dedupe, client verification, QA reproduction, support guidance, and monitoring.
- **Next update:** a specific time or meaningful event.

For users/support, explain the observable issue and safe guidance in plain language. Do not expose implementation details, imply that user content is lost if that is unconfirmed, or promise a cleanup timeline before a safe method is established. Avoid requesting screenshots or logs containing private comment content unless an approved support process requires it.

### Recovery, monitoring, and incident close

Resume sync only after:

- Idempotency behavior has been verified for timeout-after-acceptance and retries using the same logical operation ID.
- Queue persistence and replay are verified across app restart and account/session transitions.
- Client/server compatibility is checked for supported app versions.
- A staged cohort shows expected write-success and duplicate rates, with no increase in data loss, queue age, crashes, or authorization errors.
- Incident lead and product/support owners agree that the risk is acceptable and users have a clear status.

Monitor with privacy-reviewed aggregates: duplicate logical-operation rate, accepted writes per unique operation, retry rate, outbox depth/age, sync success/failure by version/platform, and support reports. Use suitable denominators and guard against low-volume cohort noise. Do not log comment text or secrets to make correlation easier.

Close the incident only after ownership is clear for any remaining user remediation and follow-up. Schedule a blameless review that examines system conditions and process gaps, not just the line of code that changed.

## Prevention actions to consider after containment

- Define a durable operation ID once when the user creates an action and reuse it across retries and process restarts.
- Make server deduplication semantics explicit, scoped, durable, and covered by API contract tests.
- Model timeout as an unknown outcome; reconcile before creating a new logical operation.
- Test retries after server acceptance with response loss, duplicate delivery, offline/online transitions, process death, and account switching.
- Add release guardrails for write duplication and sync queue health, segmented by app version and platform.
- Ensure remote flags have documented semantics, propagation expectations, safe defaults, ownership, and tests proving they preserve local user data.
- Review client/server compatibility and staged rollout gates for data-integrity features.
- Maintain a runbook with incident roles, kill-switch verification, support language, and escalation contacts.

## Common weak incident responses

- **“Roll back the mobile release.”** Pausing distribution does not uninstall a binary already on a device; plan for installed clients and delayed updates.
- **“Turn off sync; that fixes it.”** Only if the flag reaches the cohort and pauses processing without deleting or falsely acknowledging queued work.
- **“Delete duplicate-looking comments.”** Text similarity is not proof of duplicate intent; cleanup can create irreversible data loss.
- **“Generate a new ID for every retry.”** A retry is the same logical operation and needs stable identity; transport attempts are not separate user intent.
- **“We know the root cause from the dashboard.”** Establish whether the signal is a write, render, or analytics duplicate and calculate impact using a meaningful denominator.
- **“Wait until we know every detail before pausing rollout.”** Some reversible, low-risk containment can happen while diagnosis continues.
- **“The incident is resolved because the hotfix is published.”** Mobile adoption is gradual; verify installed-version behavior and operational health over an agreed window.

## Debrief checklist

- Did I establish clear incident ownership and a communication cadence?
- Did I protect user-authored data while stopping further harmful retries?
- Did I separate rollout halt, remote mitigation, backend change, and client hotfix?
- Did I verify that a kill switch preserves queued operations before relying on it?
- Did I use evidence and denominators to scope impact without collecting sensitive content?
- Did I avoid unsafe automatic cleanup and distinguish confirmed facts from hypotheses?
- Did I define recovery gates, monitoring, user/support communication, and follow-up owners?
- Which decision would I revisit if the affected rate or data-loss risk changed?

Record one incident-response behavior to practice next time, such as assigning roles, writing a concise status update, or defining a measurable recovery gate.
