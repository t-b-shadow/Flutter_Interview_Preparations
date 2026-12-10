# Integrated Loop 02 — Design, Reliability, and Operations

**Time:** 110 minutes

**Panel:** Mobile architect, backend partner, reliability/release interviewer

**Purpose:** Practice designing a mobile feature, defending its boundaries, and responding when the design encounters production constraints.

> **Candidate instruction:** This is one evolving case study. Explain assumptions and draw the client/backend data flow. When new information appears, revise the design rather than treating the original proposal as fixed.

## Case: Offline field-service work orders

Design a Flutter application for technicians who receive work orders, review task instructions, complete checklists, add notes, and attach photos. Technicians may work in basements or remote locations with no reliable connectivity. A work order may be reassigned while a device is offline. The company supports Android and iOS, and devices can remain on older app versions for weeks.

For the first release, assume:

- A technician can read work orders already synchronized to the device.
- Checklist answers, notes, and photo attachments can be captured offline and must survive process death.
- The user must be told whether a submission is local, uploading, accepted, or needs action.
- The server remains authoritative for assignment, approval, and final work-order status.
- Photos may contain customer or site information and require privacy-aware storage/transfer.

The backend is in scope only at its mobile API contract and ownership boundaries. Do not design a complete enterprise backend unless a contract decision requires it.

## Schedule

| Time | Segment | Focus |
|---:|---|---|
| 0–5 min | Setup | Roles, format, clarify use of diagram/notes |
| 5–45 min | System design | Requirements, data model, offline flow, sync and conflict rules |
| 45–60 min | Architecture challenge | State/data boundaries, package/module seams, testability |
| 60–85 min | Incident simulation | Duplicate or partial submissions after reconnect |
| 85–100 min | Release and operations | Compatibility, privacy, observability, staged rollout |
| 100–110 min | Candidate questions and debrief | Summarize trade-offs and evidence |

## Segment 1 — System design (40 minutes)

Ask the candidate to clarify requirements, state assumptions, draw the mobile architecture and API boundary, and walk through one offline work-order completion. The interviewer may reveal these prompts progressively:

1. **At minute 15:** The device can capture 20 photos while offline, but uploads are expensive and can be interrupted. Explain what is durable locally, how upload resumes, and what the UI reports.
2. **At minute 25:** While the technician is offline, the work order is reassigned to someone else. What may the first technician still edit or submit? Which system decides acceptance?
3. **At minute 35:** The user taps Submit, the server accepts the report, but the response is lost. Explain how the client retries without creating a second report or falsely showing failure.

Look for explicit operation identity, server authority, durable outbox/attachment metadata, bounded retry behavior, and clear pending/accepted/rejected UI states. Do not require a particular local database, state-management package, or upload protocol; require the candidate to explain the contract and trade-offs.

## Segment 2 — Architecture challenge (15 minutes)

Ask:

- Which parts belong to the work-order feature, shared offline/sync infrastructure, and platform adapters?
- How would a screen observe local data and submit a command without depending directly on HTTP details?
- What should be unit-tested, database-tested, widget-tested, and contract-tested?
- Where would you avoid abstraction in the first release?

Then add:

> A second feature team also needs resumable photo uploads. Which behavior is genuinely reusable, and what would you keep feature-specific?

Strong answers discuss a narrow stable capability (for example, upload/resume primitives) while leaving domain validation, work-order status, and retry policy ownership explicit. Reuse should not erase distinct business semantics.

## Segment 3 — Incident simulation (25 minutes)

Read the incident brief:

> After release, support reports that some work orders appear submitted twice after connectivity returns. The report rate is not yet known. A staged rollout is at 8%. A remote flag can pause background synchronization, but the team has not verified whether pending photo metadata and form answers remain durable when the flag is enabled.

Ask the candidate to lead the first response: identify immediate roles/actions, establish how to pause exposure safely, scope the impact, and protect local user work. At minute 70, reveal:

> Backend logs show a timeout-after-acceptance pattern. One client retry creates a fresh submission ID. The existing server endpoint has no documented deduplication contract. Some reports include large photo uploads, and server cleanup based only on similar timestamps would risk removing valid work.

At minute 78, reveal:

> The candidate's proposed flag stops new sync attempts, but already-started uploads may still complete. A backend compatibility fix is possible; a client update will not reach all installed devices quickly.

Expect layered containment and explicit verification, not simply “roll back the app.” Look for preserving user data, handling in-flight work, privacy-safe impact analysis, and cautious remediation of accepted records.

For more response structure, the interviewer may refer after the session to [Timed Round 06 — Production Incident](../timed-rounds/06-production-incident.md).

## Segment 4 — Release and operations (15 minutes)

Ask the candidate to define a release/mitigation plan that covers:

- API compatibility for older clients and staged client adoption.
- Schema migration and pending-operation compatibility across app upgrades.
- Privacy-aware logging and minimal data needed to correlate retries/uploads.
- Health guardrails and denominators for duplicate submission, upload completion, queue age, and app-version cohorts.
- A rollback/forward-fix strategy that accounts for local queued data and already-installed binaries.
- A clear go/no-go owner and re-enable criteria for synchronization.

Ask one final trade-off question:

> Would you make all offline submissions automatic on reconnect, or require the technician to review and confirm a pending report? What product and operational evidence informs that choice?

## Interviewer evaluation rubric

| Dimension | 0 | 2 | 4 |
|---|---|---|---|
| Requirements and design | Skips offline/assignment semantics or presents components without flows | Produces a plausible design with some missing guarantees | Clarifies acceptance, durability, assignment authority, photo constraints, and gives traceable read/write flows |
| Architecture and boundaries | UI/network/storage tightly coupled or abstractions are unexplained | Reasonable layers with unclear ownership | Separates domain policy, local durability, sync capability, platform concerns, and backend authority without overengineering |
| Reliability and incident response | Suggests binary rollback or destructive cleanup as sole response | Pauses rollout and proposes a fix with incomplete verification | Contains safely, preserves work, addresses in-flight operations and unknown outcomes, coordinates owners, and defines measured recovery gates |
| Security/privacy and compatibility | Ignores sensitive media or old clients | Names privacy and compatibility but lacks controls | Covers scoped access, protected local data/transport, metadata minimization, migrations, backward compatibility, and staged exposure |
| Communication and adaptation | Cannot revise assumptions or explain trade-offs | Understandable but reactive | Summarizes decisions, states uncertainty, adapts to injections, and assigns evidence/ownership for unresolved questions |

Use intermediate scores (1 and 3); write down specific evidence.

## Candidate closing summary

In the final two minutes, summarize:

1. The source of truth for assignment and accepted reports.
2. How the client persists an offline completion and its photos.
3. How retry and unknown outcomes avoid duplicate submissions.
4. The first safe containment and what must be verified before resuming sync.
5. One trade-off you would validate with product, security, platform, or backend partners.

## Debrief checklist

- Did I distinguish local capture from server acceptance?
- Did I account for process death, partial upload, retry, reassignment, and old clients?
- Did I define a safe, scoped operation identity and avoid using content similarity for deduplication?
- Did I preserve evidence and user work during incident containment?
- Did I explain privacy and lifecycle constraints rather than assuming background work is guaranteed?
- Did I choose metrics with denominators, version/platform dimensions, and privacy limits?
- Which part of the design is still an assumption rather than a verified contract?
