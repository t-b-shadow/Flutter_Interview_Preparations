# FieldOps Capstone — Product Requirements and Acceptance Criteria

## 1. Product problem

Field technicians receive assignments and complete work in locations where mobile connectivity may be slow or unavailable. A network-dependent form can lose work, while a locally saved form can be mistaken for an accepted submission. The application must make saved, pending, uploading, accepted, and failed states understandable and recoverable.

The capstone focuses on mobile-client responsibilities and the contracts it needs from backend services. It does not implement a real service backend, identity provider, or payment flow.

## 2. Users and primary jobs

### Primary user: field technician

- See work assigned to their authenticated account.
- Open a work order and understand its site, instructions, and current status.
- Record checklist answers, notes, and photo attachments while online or offline.
- Know whether work is saved locally, awaiting sync, accepted, or blocked by a recoverable/permanent problem.
- Resume safely after app restart, connectivity changes, or an update.

### Supporting roles

- **Dispatcher/manager:** assigns or reassigns work through the authoritative backend; outside the first mobile implementation.
- **Support/operations:** needs privacy-safe diagnostics and a way to understand a sync issue without seeing sensitive field content.

## 3. Initial scope

### In scope

- Android and iOS Flutter client.
- Assigned-work-order list and detail view.
- Checklist, notes, and photo attachment workflow in later milestones.
- Cache-first access to previously synchronized work orders.
- Durable local user actions and explicit pending/sync/error states.
- Retry/reconciliation against a backend contract.
- Accessibility, privacy, testing, observability, release compatibility, and operational recovery.

### Not in initial scope

- Implementing the backend, dispatcher web application, or identity provider.
- Real customer records, real locations, or real image uploads.
- Claiming guaranteed OS background execution or immediate delivery while offline.
- Conflict-free multi-user editing of the same form without a defined product rule.
- A production security certification or store release.

## 4. Functional requirements

### FR-1: Work-order list

- Show work orders belonging to the signed-in account/tenant only.
- Present a useful loading state, populated list, empty state, and recoverable error/retry state.
- Indicate when cached information may be stale once real synchronization exists.
- Do not show sample/demo work as if it came from a production server.

### FR-2: Work-order detail

- Show stable work-order identity, assignment/status, site/instructions, checklist progress, notes, and attachment state as those features are implemented.
- Preserve user-entered data when moving between screens and when the app is interrupted.
- Clearly distinguish server-owned assignment/status from locally edited draft content.

### FR-3: Offline editing

- A technician can edit a previously synchronized work order when offline, subject to the product's permission and assignment policy.
- Each local change is persisted before the UI claims it is saved.
- Local pending work is clearly distinct from server-accepted work.
- On reconnect, eligible operations are submitted with stable logical identity and retry policy.
- A timeout after a possible server acceptance is treated as an unknown outcome and reconciled; it is not blindly converted into a new operation.

**Current capstone slice:** Notes and checklist answers are saved to the local SQLite draft/outbox with stable operation IDs. An optional authenticated app mode signs into the local Go/PostgreSQL API, refreshes assignments cache-first, and sends pending operations through the existing coordinator. The backend enforces account-scoped assignment and idempotency. Offline demo mode remains the default when no API URL is configured. The local password/session system is for learning only; production identity-provider integration and conflict/version policy remain open.

### FR-4: Conflict and reassignment

- Server authorization and assignment are authoritative.
- If a work order is reassigned while a device is offline, the client must not claim that a later submission was accepted without server confirmation.
- The API must return a usable conflict/rejection state and enough version/context for an appropriate recovery path.
- Product policy must decide whether a technician can retain a local draft after reassignment and how support/review handles it. The client must not discard it silently.

### FR-5: Attachments

- Attachments have explicit local/uploading/uploaded state; local or uploaded metadata is not proof that the containing work order was accepted.
- Interrupted upload can resume or safely restart according to the backend protocol, using server-authoritative progress and a stable attachment identity.
- The client applies limits and user feedback for size/type, handles picker cancellation and permission errors, and preserves the local item if upload fails.
- Sensitive media follows an explicit retention/deletion policy and is not copied into logs or test fixtures. Removing a local item does not imply deletion of a previously uploaded server object unless a separate deletion contract confirms it.

**Milestone 5 client slice:** photos selected through the platform picker are copied to account-specific application-support storage, with metadata and resumable progress in SQLite schema v9. Current type detection is based on the picked filename extension and the size limit is 10 MiB; production services must validate content independently. The upload coordinator/HTTPS adapter are exercised with fakes and a local test server only. The demo has no real upload service, authenticated account binding, encryption/key lifecycle, background worker, or device permission validation.

### FR-6: Authentication and account boundaries

- Protected work-order data is scoped to the authenticated account and tenant.
- Sign-out/account switch has an explicit policy for cached content and pending operations.
- A pending action must never be sent using a different account's credentials.
- Incoming work-order links are treated as untrusted identifiers: validate the route shape, resolve only through the active account's repository, and show a generic unavailable result when the record is absent or unauthorized.

**Milestone 6 client slice:** an in-memory demo session switcher constructs and disposes account-scoped repository/file services; it demonstrates isolation but is not authentication. A `fieldops:/work-orders/{id}` custom URI is parsed strictly and resolves only within the active repository. App UI is obscured when lifecycle is not resumed, and the existing foreground retry timer is canceled while backgrounded. The code does not claim OS background execution, cryptographic screen capture prevention, or identity-provider authorization.

## 5. Quality attributes and measurable goals

These are initial targets for discussion; validate them against product/device requirements before treating them as contractual service-level objectives.

- **Reliability:** no acknowledged local draft disappears during normal process death/restart tests; duplicate delivery does not create duplicate server work.
- **Clarity:** users can identify local/pending/accepted/failed states through text and semantics, not color alone.
- **Accessibility:** interactive controls have meaningful labels, logical focus order, usable touch targets, and support text scaling/screen readers.
- **Performance:** the first locally available work-order content appears without waiting for a network round trip; large lists and images are profiled on representative devices before optimization.
- **Privacy/security:** least-privilege permissions, protected transport/storage as appropriate, minimal telemetry, no secrets or sensitive content in logs.
- **Compatibility:** supported older clients and local schema versions are considered during API and migration rollout.
- **Testability:** state transitions and sync outcomes can be exercised deterministically with fakes; device-only behavior is isolated behind platform boundaries.

## 6. User-visible state vocabulary

Use consistent labels across screens and notifications:

| State           | Meaning                                                                     | Candidate user-facing message                                           |
| --------------- | --------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| Saved on device | Draft/operation is durable locally but has not been accepted by the service | “Saved on this device”                                                  |
| Waiting to sync | Connectivity or policy currently prevents send                              | “Waiting to send”                                                       |
| Sending         | An upload/write attempt is in progress                                      | “Sending…”                                                              |
| Submitted       | Server confirmed acceptance                                                 | “Submitted”                                                             |
| Needs attention | Server rejected the operation or retry needs user action                    | Explain the next safe action without deleting the draft                 |
| Status unknown  | Request may have reached the server, but confirmation was not received      | “Checking submission status” rather than prompting duplicate submission |

The exact strings require product writing and localization review. The semantics are more important than these example labels.

## 7. Important product decisions to confirm

Before implementing offline writes, resolve:

1. Can users continue editing after reassignment or permission revocation?
2. Which fields are editable offline, and which require current server validation?
3. How are conflicting drafts resolved or preserved for review?
4. Are attachments uploaded before or with form submission? Can a report be accepted with some attachments pending?
5. How long may sensitive data remain on-device, and what happens on sign-out or device loss?
6. Which actions are allowed in background, and what delivery promise can the product make?
7. What minimum app/API version window must remain compatible?

Record answers in a decision log rather than burying assumptions in widget code.

## 8. Milestone 5 client-slice evidence and remaining acceptance

Implemented and locally verified:

- Camera/photo-library selection is isolated behind a picker adapter; cancellation creates no attachment record.
- Picked files are copied to an account-specific application-support directory using generated path components and a temporary `.partial` file before rename. The service enforces the five-photo-per-work-order and 10 MiB limits and supports supported image filename extensions.
- SQLite schema v9 adds `work_order_attachments`, scoped by account and attachment ID, with local path, content type, size, upload state, byte offset, session ID, and remote ID. Reads, updates, and deletion are account-scoped.
- UI supports local photo addition, size/type/error feedback, preview, and confirmed local removal. Resumable upload persists each acknowledged offset and checks server progress when resuming after interruption.
- Unit/repository tests cover local copy, account isolation, cancellation, orphan cleanup, limits, resumable progress recovery, invalid offsets, and the HTTP request contract against a loopback test server.

Not yet accepted as production behavior:

- Local resumable uploads now authenticate against the active account, validate work-order ownership, size/type/range and image signatures, and persist files on local disk with PostgreSQL metadata/checksums. Physical-device testing and managed object storage remain open.
- App-support sandbox storage is not encryption. Define key management, retention, sign-out/account-switch cleanup, and remote deletion semantics.
- OS background upload scheduling, real permission denial behavior, platform lifecycle recovery, and Android/iOS device/emulator checks remain open.

## 9. Milestone 6 client-slice evidence and remaining acceptance

Implemented and locally verified:

- The demo account chooser rebuilds the app with a newly opened account-scoped repository and attachment directory. The prior service scope is disposed after the old UI is removed; signing out does not silently delete local drafts or photos.
- The `fieldops:` work-order route parser rejects unsupported schemes, extra path segments, query/fragment data, malformed IDs, and authority-style path tricks. A valid route resolves only against the active repository; missing/unassigned work orders render a generic unavailable state.
- Android and iOS declare the custom `fieldops` scheme. These declarations are not verified universal links and still require device validation.
- The root app hides visible content and excludes its semantics while inactive, then restores the screen on resume. This is a UI privacy measure, not a secure-window or screenshot guarantee.
- Widget tests cover account switching/disposal, safe and unavailable deep links, lifecycle hide/restore, and large text scaling.

Not yet accepted as production behavior:

- The local username/password login uses bcrypt hashes and revocable opaque sessions, but is not an external production identity provider; add provider integration, rate limiting, account lifecycle, and production session policy before deployment.
- Local data is retained on sign-out under its account scope. Define policy for revocation, device loss, deletion, retention, encryption, and pending work before real user data is stored.
- Custom schemes can be claimed by other apps. Use verified platform links where product requirements need domain ownership, and still authorize every target on the server.
- Android/iOS cold/warm link delivery, process death, permission flows, screen-reader behavior on devices, and lifecycle/background task scheduling need device QA. Background execution remains best-effort.
- UI copy remains English-only; extracted localization resources, translation, RTL review, and locale-specific formatting are future work.

## 10. Milestone 7 client-slice evidence and remaining acceptance

Implemented locally:

- GitHub Actions workflow resolves the committed lockfile, checks formatting and analysis, runs Flutter tests, builds unsigned Android/iOS artifacts, and now includes Go/PostgreSQL integration tests. The earlier Flutter-only hosted workflow passed; rerun the extended workflow to validate the new backend job.
- Sync and attachment coordinators can emit typed privacy-safe diagnostic events. Default behavior is no-op; events contain only finite outcome enums and bounded counts/size buckets, not account/work-order IDs, text, media paths, tokens, or raw errors.
- Local HTTP contract tests cover HTTPS endpoint restrictions, missing credentials, redirects, malformed/oversized responses, idempotency replay, and outcome mapping.

Still open:

- Run and maintain the workflow in the actual repository host; pin third-party actions to reviewed immutable revisions before production use.
- Define a production telemetry backend, owner, sampling/retention, privacy/legal review, access control, consent/notice requirements, dashboards, and incident runbooks. No telemetry is sent by this demo.
- The local Go/PostgreSQL API now has database-backed tests for session revocation, account isolation, idempotency, and resumable uploads. Verify deployment TLS, provider-issued identity, object storage, and operational availability before production.
- Complete device-level Android/iOS testing, secret/dependency scanning and release-signing controls; no release pipeline or production security certification is present.

## 11. Milestone 8 client-slice evidence and remaining acceptance

Completed in the review package:

- Release/versioning, backward-compatible API rollout, forward-only local migration, staged rollout, rollback limits, guardrails, and incident-response guidance are documented in [03-release-and-senior-review.md](03-release-and-senior-review.md).
- The release readiness checklist distinguishes local evidence from production/store gates. It explicitly requires protected signing, compatibility/device testing, privacy approval, observability ownership, and rollback authority before a real release.
- An integrated offline work-order system-design prompt, expected solution outline, trade-offs, proposed-change code-review findings, and readiness rubric are included.
- Android no longer falls back to a debug key for the release build type. The local SQLite repository fails closed on downgrade; a regression test verifies the newer database and stored data remain intact.
- The Android unsigned release bundle task has been built locally. It is not signed or distributable.

Still open:

- Production application IDs, flavors, signing, store metadata/submission, iOS build, staged rollout, dashboards/runbooks, and real-device verification.
- Production identity-provider integration, managed object storage and retention, approved encryption/key lifecycle, background execution policy, translation resources, and security/privacy approvals.

## 12. First-slice acceptance criteria (Milestone 1)

The current first slice is deliberately narrower than the full product:

- The Flutter app launches to an assigned work-order list using clearly identified synthetic in-memory data.
- Selecting a row opens a detail route showing stable work-order identity and basic metadata.
- Empty-list behavior is present and testable.
- Core actions use standard accessible Material controls and semantic text; meaning is not conveyed only by color.
- Widget tests verify the list, empty state, and navigation.
- The UI and domain model do not claim that authentication, persistence, offline edits, or network sync exist.
