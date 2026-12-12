# FieldOps Capstone — Architecture, Quality Strategy, and Milestones

This document is the evolving design record for the capstone. Treat the architecture as a hypothesis tied to requirements, not a rule that every screen must have many layers.

## 1. Proposed client boundaries

```text
Flutter application
  ├── app shell: theme, routes, localization, dependency composition
  ├── work-orders feature
  │     ├── presentation: list/detail/forms and user-visible state
  │     ├── application: load, save-draft, submit, retry use cases
  │     └── domain: work order, checklist, submission and policy types
  ├── data boundary
  │     ├── repository: feature-facing source-of-truth contract
  │     ├── local store: cached records, drafts, schema version, outbox
  │     ├── remote API: transport DTOs, mapping, error classification
  │     └── sync coordinator: eligible operations, retry, reconciliation
  └── platform adapters (only when justified)
        ├── image/camera/file selection
        ├── secure credential storage
        └── lifecycle/background scheduling integration

Backend contract owns: identity/authorization, assignment, canonical work-order
state, accepted submissions, idempotency, conflict/version semantics, and upload
acceptance.
```

Milestone 1 started with a model, two screens, and synthetic data. Milestone 2 added a repository contract and injectable state loading. Milestone 3 added a SQLite-backed local cache. Milestone 4 persists note drafts and checklist answers with coalesced outbox operations. A local Go/PostgreSQL service now accepts account-scoped idempotent note/checklist operations, and an opt-in Flutter development build can sync them. Remote cache refresh, production identity, attachment storage, and conflict/version policy remain future work. Add further layers only when a real behavior needs them; do not create unused abstractions just to match the diagram.

## 2. Data and state ownership

- **Widget-local state:** ephemeral interaction such as an expanded panel or a temporary input focus state.
- **Feature state:** selected work order, visible loading/empty/error state, validation feedback, and current draft interaction.
- **Repository/server state:** cached work orders, refresh cursor/version, and authoritative server responses.
- **Durable local draft/outbox:** user-entered checklist answers, notes, pending commands, and attachment metadata that must survive process death.
- **Server authority:** account membership, assignment, permissions, accepted submission, and final status.

A feature UI should express user intent and render state. It should not own HTTP retry semantics, database transactions, or identity policy directly.

### Milestone 3 persistence decision

The capstone uses `sqflite` for the mobile SQLite store and `sqflite_common_ffi` for host-side database tests. This keeps persistence local and testable without adding code generation or a server dependency. Revisit the choice if schema complexity, query volume, or team standards justify a typed database such as Drift.

The `work_orders` table is keyed by `(account_scope_id, id)` and stores the synthetic record fields, stable list position, and cache timestamp. Reads and snapshot replacement are always filtered by the repository's account scope. Snapshot replacement uses a transaction so readers do not observe a partially replaced list.

Schema version 2 added `cached_at`; schema version 3 added `work_order_drafts` and `outbox`; schema version 4 adds cached checklist definitions, account-scoped `checklist_answers`, and `entity_id` plus a partial unique index for pending checklist-item operations; schema version 5 adds outbox `reason_code`; schema version 6 adds checklist-answer `sync_state` and `reason_code`; schema version 7 adds durable `next_attempt_at` and an account-scoped expiring sync lease; schema version 8 adds the optional authoritative `server_is_complete` value used in checklist conflict resolution. Existing checklist answers migrate as pending, and existing outbox operations are immediately eligible. Migrations from version 1 apply these changes in order while preserving existing work orders and answers. Downgrades fail rather than deleting local data. Tests cover supported migration paths, persistence across reopen, account-scope isolation, operation coalescing, backoff deadlines, lease expiry/recovery, and sync outcomes.

In offline mode, `main` opens an account-scoped local repository and seeds sample rows only when that scope is empty. With the API URL configured, the authenticated session fetches remote assignments after the cached UI is available and merges the snapshot transactionally. Pending drafts, answers, outbox operations, and locally edited work orders absent from the latest snapshot are preserved. Remote cache freshness is tracked locally; cursor-based incremental sync is not implemented.

### Milestone 4 local draft/outbox decisions

A note draft and its outbox operation are written in one SQLite transaction. The outbox operation receives a random UUID-style logical ID once; repeated saves of the same still-pending note update its payload while keeping the same ID. A partial unique index prevents more than one pending `save_note` operation per account/work-order. This coalescing rule is specific to a draft's desired final note, not a general policy for append-only events such as comments.

Each checklist answer and its outbox operation are also written in one SQLite transaction. Repeated changes to the same account/work-order/checklist item update the latest desired boolean while preserving the pending operation ID and creation time. The checklist answer row and operation are account-scoped. The UI updates the displayed answer only after persistence succeeds and labels stored changes as **Saved on this device · waiting to sync**; a failed write leaves the prior value visible and reports the error.

A `WorkOrderSyncCoordinator` defines delivery orchestration through injected `WorkOrderSyncStore` and `WorkOrderSyncTransport` ports. It acquires an account-scoped SQLite lease, renews it between operations, records an attempt before sending, uses the operation ID unchanged as the idempotency key, records a typed outcome, and stops the batch at the first non-accepted result. Retryable and unknown outcomes receive a persisted exponential-backoff deadline with equal jitter and a hard maximum. The screen schedules a foreground retry while active; the durable deadline is checked on subsequent attempts, but OS background scheduling is intentionally not configured. An unexpected transport exception is treated as unknown because the request may have reached the server. The SQLite repository marks a request `sending` before transport; a user edit during that request creates a new operation ID so an old response cannot falsely confirm the newer value. If a worker disappears, its expired lease allows a later worker to recover `sending` operations as unknown and retry with the same ID. Draft/answer projections change in the same transaction as their outbox outcome, guarded by the matching operation ID.

`HttpWorkOrderSyncTransport` implements the capstone wire contract: POST JSON containing `operationId`, `workOrderId`, `operationType`, and a typed payload; send `Authorization: Bearer …` from the authenticated session and unchanged `Idempotency-Key`; and require a matching response `operationId`. Responses map to accepted, retryable, unknown, or needs-attention. The adapter limits response size, sanitizes reason codes, requires HTTPS except on loopback, and does not log content. The local API derives account scope from a bcrypt-provisioned user session, stores only a hash of each opaque bearer token, supports revocation/expiry, and transactionally applies idempotent operations. Flutter stores the token with platform secure storage. This first-party local learning auth is not a replacement for a production identity provider, rate limiting, account recovery, or security operations.

Notes are synthetic in this capstone. This SQLite implementation does not encrypt note content; production work must define data classification, platform-protected storage/encryption, retention, sign-out cleanup, and support/export policy before storing sensitive field notes.

### Milestone 5 attachment decisions

`WorkOrderAttachmentService` owns the local file lifecycle and depends on a picker port, a metadata store, and `PrivateAttachmentStorage`. The platform picker is not allowed to own durable storage: selected files are copied into an account-specific directory under application support through a temporary file and rename, then their metadata is inserted into SQLite. If metadata insertion fails, the copied file is deleted; startup orphan cleanup removes unreferenced files. The repository filters every attachment query and mutation by its account scope. SQLite schema v9 stores attachment ID, work-order ID, local path, detected content type, byte size, upload state, acknowledged byte offset, session ID, and remote attachment ID. Schema upgrades from v8 create the table without changing earlier data.

The current five-photo and 10 MiB limits are client policy, not a security boundary. Type recognition uses the selected filename extension; a production API must independently validate bytes, authorization, limits, and work-order association. Generated IDs and constrained extensions prevent user-controlled path components. Account-specific directories aid separation/cleanup but do not encrypt files: define platform encryption/key lifecycle, backup exclusion, retention, sign-out/account-switch policy, and remote deletion before using sensitive photos.

`ResumableAttachmentUploadCoordinator` persists each server-acknowledged offset, obtains the authoritative server offset before resuming an existing session, and records the remote ID only after completion. The HTTP adapter requires an injected access-token provider, HTTPS except on loopback for tests, and a bounded JSON response; its contract is synthetic. The manual UI action appears only when an upload coordinator is injected. The default demo does not inject one or any credentials, so it stores photos locally and makes no upload claim. A local upload completion would still not mean the work order itself was accepted. Server support for idempotent session creation/completion, concurrent range handling, expiry, checksum verification, cancellation/deletion, and authorization must be agreed and tested before production integration.

### Milestone 6 session, navigation, and lifecycle decisions

`DemoSessionShell` is a UI/composition boundary, not an authentication implementation. It opens a fresh service scope for a selected synthetic account and disposes the old repository after removing its UI. The SQLite repository and attachment storage receive the same account scope ID. Sign-out only drops the in-memory demo session; cached work, pending outbox entries, and photos remain partitioned under that account. No sync/upload transport is injected, so this milestone cannot send data. A production session provider must own credential lifecycle and authorize every operation; token acquisition must be bound to the same immutable account/tenant identity as the repository, and stale in-flight work must be canceled or quarantined during account changes.

`WorkOrderDeepLink` accepts only the `fieldops:` scheme or a Flutter route path with exactly `/work-orders/{safe-id}`. It rejects query/fragment data, unsupported schemes, malformed IDs, and additional path components. Resolution goes through the current account's assigned-work-order repository; absence and authorization denial share a generic unavailable screen. Android/iOS register the custom scheme only. Custom schemes are not domain-verified and may be claimed by another app; they are routing hints, never authorization. If verified web links are required, configure associated domains/app links and still perform server authorization after opening.

The root privacy shield covers the UI and excludes its semantics whenever the lifecycle is not `resumed`; the work-order screen also cancels its foreground retry timer while backgrounded and may schedule it after resume. This reduces app-switcher exposure but does not prevent screenshots, guarantee delivery, or replace platform secure-window controls. The OS can terminate the process at any point, so durable state must remain in the repositories and every resume path should reload/reconcile it. The current UI is English-only; translation catalogs, RTL review, and locale-aware formatting remain required before claiming localization support.

## 3. Read path and write path

### Current local read path

1. The app opens the local database before constructing the root widget.
2. A demo-only bootstrap inserts synthetic sample work orders once for the demo scope if it has no cached rows.
3. The screen requests work orders from the repository; the repository selects only rows for its configured account scope and orders them by stored position.
4. The UI renders loading, empty, error/retry, or data state. It never displays a raw storage exception.

### Planned remote cache-refresh path

1. Feature requests work orders for the authenticated account/tenant.
2. Repository returns local rows promptly with explicit freshness metadata.
3. A remote refresh fetches an incremental page or snapshot from the API.
4. Validated records and cursor/version are committed transactionally to the local store without deleting pending user operations.
5. Database changes update feature state; refresh errors preserve useful cached content and offer retry.

### Current local note-write path

1. The detail screen loads a draft scoped to its repository account and work-order ID.
2. The user edits the note and explicitly saves it.
3. One transaction writes the draft and a `pending` outbox record. If a pending note operation already exists for that work order, its payload is replaced while the original operation ID and creation time are retained.
4. Only after the transaction commits does the UI show the local-saved/pending state.
5. The outbox is queryable by account scope, status, and creation order. A configured coordinator uses a persisted lease and retry deadline; manual sync is available, and foreground retry is scheduled after a transient outcome. The default composition root intentionally does not configure a coordinator.

### Current local checklist-write path

1. The detail screen loads account/work-order-scoped answers; absent answer rows are treated as incomplete.
2. The user changes one checklist item. The repository transaction upserts the boolean answer and a `pending` `set_checklist_item` operation.
3. If the same item already has a pending operation in that scope, its payload is replaced while the operation ID and creation time remain stable.
4. The UI confirms the changed answer only when the transaction completes; failures keep the previous answer and show an actionable retry-by-changing-again message. Stored answers also retain a durable sync state and optional machine-readable reason code.
5. Pending/unknown operations can be queried locally, and terminal outcomes are persisted in the outbox. The answer projection is updated atomically only if its operation ID still matches. If a needs-attention response supplies an authoritative checklist value, the UI offers **Use server value** or an explicit, confirmed **Keep my answer** retry; without a server value, it requires review before retry. These flows are tested against a local service test double; a production service contract is not yet verified.

### Sync orchestration, HTTP adapter, and optional manual trigger

1. `WorkOrderSyncCoordinator` acquires an account-scoped expiring lease and asks its `WorkOrderSyncStore` for operations in repository order.
2. Before transport, the store marks the operation `sending` and increments attempts. A local edit during send gets a separate operation ID.
3. The transport maps protocol outcomes to accepted, retryable failure, unknown outcome, or needs attention; raw response bodies are not exposed as user-facing errors.
4. The store records the typed result and, for retryable/unknown outcomes, a jittered exponential retry deadline. The coordinator stops after a non-accepted result so later work cannot overtake it.
5. A `sending` operation left behind after process death is recovered as unknown after its lease expires. The next attempt reuses the same idempotency key; this is safe only when the eventual backend supports idempotency/reconciliation.
6. Checklist conflicts may include authoritative `serverIsComplete`. The user can choose that value or explicitly keep and resubmit the local value; no automatic overwrite of local work occurs.

**Still required beyond the local integration:** replace local learning auth with a selected account-bound identity provider; move upload blobs to managed object storage; define conflict/version and retention policies; choose OS/background scheduling; and validate behavior on target Android/iOS devices. Local filesystem uploads do not establish production durability, scanning, backup, or access-control readiness.

## 4. Error and offline strategy

Do not represent all failures as one error string or an empty list.

- **Network unavailable/transient server failure:** retain local data and pending action; retry with bounded backoff and a foreground/resume path.
- **Authentication expired:** preserve or quarantine local work according to policy; require re-authentication before sending; never use another account's token.
- **Validation/permission/assignment conflict:** stop blind retries; preserve the draft and surface a meaningful action or review path.
- **Timeout after possible acceptance:** status is unknown until reconciled; reuse the logical operation ID.
- **Local storage/migration failure:** fail safely, avoid destructive reset, and provide diagnostics/recovery guidance.
- **Attachment upload interruption:** retain attachment metadata and resumable state; distinguish upload success from report acceptance.

Operating-system background execution is best-effort and platform-controlled. Design reliable foreground/resume work and tell users what may remain pending.

## 5. Testing strategy

### Unit tests

- Domain validation and state transitions.
- Retry eligibility, idempotency identity, conflict classification, and outbox ordering.
- Mapping between transport errors and user-actionable feature states.

### Repository/database tests

- **Implemented:** persistence across repository reopen, account-scope isolation, v1-to-v9 migration preserving local data, note/checklist coalescing, durable retry deadlines, lease exclusion and crash recovery, operation-ID protection for edits during an in-flight send, conflict reconciliation, restart-persistent sync outcomes, and attachment metadata persistence.
- **Future:** cache-first remote refresh with cached data retained on refresh failure.
- **Implemented at coordinator/unit level:** ordered processing, attempt-before-send ordering, stable idempotency-key forwarding, exception-to-unknown mapping, non-accepted stop behavior, and per-instance overlap protection (all with fake ports).
- **Implemented locally:** manual sync button behavior with a fake store/transport, HTTP request/response mapping against a local test server, and SQLite outcome persistence/retry across repository restart.
- **Implemented locally:** HTTP contract checks, idempotent response replay against a local test double, foreground retry scheduling, and checklist conflict actions using optional server state.
- **Implemented locally:** PostgreSQL migrations/seed, account-scoped reads, bcrypt login, opaque expiring/revocable sessions, idempotent note/checklist writes, and database-backed tests. Flutter stores sessions securely, refreshes the cache without discarding pending local work, and can submit queued operations.
- **Implemented locally:** authenticated resumable upload API and Flutter coordinator using local disk blobs plus PostgreSQL metadata/checksums, with range replay, signature validation and tenant-isolation tests.
- **Future:** production identity provider and object storage, upload retention/scanning/backup, OS background scheduling, and physical-device end-to-end validation.
- **Future:** cursor update only after remote data commit.
- Migration coverage currently includes v1-to-current (including creation of the v9 attachment table), v5 checklist migration, and a newer-schema downgrade rejection test that proves existing rows are retained. Add focused fixtures for each schema boundary as migrations evolve; migration failure must not silently erase user data.
- **Implemented locally:** account-scoped attachment file copy/metadata, resumable client upload, authenticated Go upload endpoints with local filesystem persistence, range recovery, and server-side type/size/signature checks. No managed object store, malware scan, background scheduler, or physical-device permission flow is configured.
- **Implemented locally:** password login, bcrypt password hashes, expiring/revocable opaque sessions, server-derived account scope, secure client token storage, sign-out revocation, and scoped service disposal. This is a local learning auth system, not production identity; local cache remains partitioned on sign-out under the documented demo policy.
- Application-support storage is not encryption; test on-device lifecycle, backup policy, key management, retention, and remote deletion before production.
- UI copy is currently English-only; translated resources, RTL, locale-aware formatting, and device screen-reader review remain open.
- **Implemented locally:** CI workflow definition, privacy-safe bounded diagnostic events with a no-op default, backend/client contract tests, and database-backed tests for authentication, revocation, account isolation, idempotency, and upload resume/completion. The earlier Flutter-only hosted workflow passed; the newly added Go/PostgreSQL job awaits a hosted rerun. Production telemetry and release security remain unverified.

### Widget tests

- Loading, data, empty, offline/stale, validation, failure, and retry states.
- Keyboard/screen-reader semantics, focus order, large text, and error announcements where applicable.
- Draft state is not shown as accepted; user can recover from a rejected submission.

### Integration/contract tests

- Timeout-after-server-acceptance followed by retry produces one logical submission.
- Reassignment/permission change while offline is handled without falsely confirming acceptance.
- App restart during upload and during sync.
- Old client/new API and new client/old server compatibility within the supported rollout window.
- Platform permission denial and attachment behavior on representative Android/iOS versions.

Use controlled fakes for ordinary correctness tests. Reserve device/emulator tests for plugin, lifecycle, permission, and end-to-end behavior that cannot be reliably represented by a unit fake.

## 6. Accessibility and localization review

For each milestone, verify:

- Screen readers announce control purpose, current status, and actionable errors.
- Color is not the sole indicator of assignment, pending, failure, or completion.
- Text scaling, keyboard navigation where relevant, focus order, and touch target size remain usable.
- Form errors are associated with fields and can be corrected without losing other input.
- Date/time, number, and status presentation are localized; do not embed server-formatted display strings into domain entities.
- Meaning is not dependent on a visual icon without a semantic label.

## 7. Security and privacy review

- Use synthetic data only in the repository and test fixtures.
- Do not hardcode credentials, tokens, customer content, or production URLs/secrets.
- Scope every local record and pending operation to an account/tenant; clear or protect data according to a documented sign-out and retention policy.
- Request camera/photo/location permissions only when a selected feature needs them and explain purpose in context.
- Protect sensitive local files and transport according to platform and backend policy; define encryption/key lifecycle rather than assuming a storage package is sufficient.
- Avoid logging work-order text, notes, images, precise location, tokens, or unbounded identifiers.
- Keep threat-modeling deep links, notification payloads, imported attachments, and authorization changes as their contracts evolve; a route parser is not an authorization control.

## 8. Observability and operations plan

The capstone now has `PrivacySafeDiagnostics`, an allowlisted event model for sync-run and attachment-upload outcomes. It records only bounded outcome enums, count buckets, size buckets, and a resumed flag—never IDs, account names, paths, tokens, request bodies, or free-form errors. Coordinator integration is opt-in and defaults to `NoopDiagnosticSink`; no telemetry leaves the demo. A production sink still needs privacy/legal review, sampling/retention policy, consent/notice where required, and tests proving redaction at the sink boundary.

When backend integration exists, collect only privacy-reviewed, necessary signals, such as:

- Sync queue size/age buckets and operation outcome by error category.
- Time from local save to server acknowledgement, with an explicit denominator.
- Attachment upload completion/failure and resume rates.
- Migration failures, crash-free sessions, startup time, and key-screen performance by app version/platform.
- Conflict/reassignment rate and recovery path usage.

Avoid content-bearing logs and high-cardinality identifiers. Define dashboards, alert owner, thresholds, and runbook actions before broad rollout. Distinguish server-accepted operations from local retries in metric definitions.

## 9. CI and release plan

Incrementally add a CI pipeline that:

1. Checks formatting, static analysis, and unit/widget tests.
2. Builds Android artifacts for the intended flavors; iOS build/signing checks run on a macOS runner.
3. Keeps signing credentials out of untrusted pull-request jobs and uses protected release stages.
4. Records Flutter/Dart toolchain, dependency lock state, commit, build flavor, artifact identity, and test results.
5. Uses synthetic/test backend configuration for verification and fails closed on invalid environment combinations.
6. Exercises upgrade/migration paths before a release that changes local schema.
7. Uses staged exposure, compatible server contracts, health guardrails, and a mitigation plan that accounts for installed mobile binaries and pending local operations.

The repository now has a GitHub Actions workflow for locked dependency resolution, format/analyze/test-with-coverage, Android debug and unsigned release bundle builds, and an iOS no-code-sign build. It uses read-only repository permissions and no secrets. The hosted workflow has not yet been run in this workspace; action references should be pinned to reviewed full commit SHAs and updated deliberately before production use. Release signing, flavors, deployment, staged rollout, and rollback automation remain future work. The Android Gradle release variant intentionally has no debug-key signing fallback. `kotlin.incremental=false` is set to avoid a reproduced Windows multi-volume cache failure; this trades some incremental build speed for reliable local/CI builds.

## 10. Milestones and exit criteria

| Milestone              | Deliverable                                                                        | Exit evidence                                                                                                                        |
| ---------------------- | ---------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| 0 — Brief              | Product scope, acceptance criteria, risks, architecture hypothesis                 | Requirements and non-goals reviewed; unresolved questions listed                                                                     |
| 1 — UI slice           | App shell, work-order list/detail, synthetic data                                  | `flutter analyze` and widget tests pass; accessibility smoke review                                                                  |
| 2 — State boundaries   | Domain types, repository interface, fake implementation, loading/empty/error/retry | Unit/widget tests cover state transitions; UI independent of transport                                                               |
| 3 — Local reads        | Local persistence, cache-first read, migration versioning                          | Repository tests prove restart and migration behavior                                                                                |
| 4 — Offline writes     | Draft/outbox, stable operation identity, sync/reconcile                            | Deterministic tests for retries, unknown outcomes, process restart, conflicts                                                        |
| 5 — Attachments        | Picker/local file lifecycle, scoped metadata, resumable upload boundary            | Local tests cover cancellation, interruption, cleanup, account scope and contract; real permission/backend/device checks remain open |
| 6 — Auth/lifecycle     | Demo session boundary, safe links, lifecycle/privacy and accessibility review      | Tests cover scope switch/disposal, link allowlist, inactive masking and large text; real auth and device review remain open          |
| 7 — Quality/operations | CI workflow, local contract/security tests, privacy-safe diagnostics and review    | Local gates pass; hosted jobs, production telemetry sink, device review and incident drill remain open                               |
| 8 — Senior review      | Release/compatibility/rollback plan, system-design and code-review exercises       | Local unsigned Android release build and review package complete; signed store/device acceptance remains external                    |

## 11. Decision log template

Copy for significant decisions:

```text
Decision ID / date:
Context and user need:
Constraints and assumptions:
Options considered:
Chosen option and why:
Trade-offs / risks:
Test and observability evidence:
Migration / rollout / rollback impact:
Owner and revisit trigger:
```
