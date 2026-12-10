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

Milestone 1 started with a model, two screens, and synthetic data. Milestone 2 added a repository contract and injectable state loading. Milestone 3 adds a SQLite-backed local cache. Add further layers only when a real behavior needs them; do not create unused abstractions just to match the diagram.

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

Schema version 2 adds `cached_at`; the migration from version 1 preserves existing work orders and gives legacy rows a default timestamp. Downgrades fail rather than deleting local data. Tests exercise persistence across repository reopen, scope isolation, and the v1-to-v2 migration.

`main` opens a repository for the fixed demo account and seeds sample rows only when that scope is empty. This is a development bootstrap, not a server refresh policy; remove or replace it when remote data is introduced. The current repository returns local rows but does not yet expose freshness metadata or fetch from a backend.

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

### Write path (future milestone)

1. User edits a draft; validation runs locally for immediate feedback.
2. A transaction persists the draft and operation identity before presenting it as saved.
3. UI labels it pending/waiting; it does not label it accepted.
4. Sync coordinator submits an eligible operation with a stable idempotency/operation key and current account scope.
5. Confirmed acceptance maps local IDs to canonical server IDs and updates local state atomically.
6. Timeout/unknown outcome is reconciled using the same logical operation identity before retrying.
7. Rejection/conflict preserves user work and exposes a product-defined safe next step.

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

- **Implemented:** persistence across repository reopen, account-scope isolation, and v1-to-v2 schema migration preserving cached records.
- **Future:** cache-first remote refresh with cached data retained on refresh failure.
- **Future:** atomic draft/outbox persistence and process-restart recovery.
- **Future:** cursor update only after data commit.
- Migration from each supported schema; migration failure must not silently erase user data.
- Account/tenant scoping and sign-out policy (authentication/sign-out behavior is not implemented yet).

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
- Threat-model deep links, notification payloads, imported attachments, and authorization changes before implementing them.

## 8. Observability and operations plan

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

The generated app currently has only the default single flavor and no release automation. Do not imply these controls are implemented until the relevant milestone is complete and verified.

## 10. Milestones and exit criteria

| Milestone              | Deliverable                                                                        | Exit evidence                                                                       |
| ---------------------- | ---------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| 0 — Brief              | Product scope, acceptance criteria, risks, architecture hypothesis                 | Requirements and non-goals reviewed; unresolved questions listed                    |
| 1 — UI slice           | App shell, work-order list/detail, synthetic data                                  | `flutter analyze` and widget tests pass; accessibility smoke review                 |
| 2 — State boundaries   | Domain types, repository interface, fake implementation, loading/empty/error/retry | Unit/widget tests cover state transitions; UI independent of transport              |
| 3 — Local reads        | Local persistence, cache-first read, migration versioning                          | Repository tests prove restart and migration behavior                               |
| 4 — Offline writes     | Draft/outbox, stable operation identity, sync/reconcile                            | Deterministic tests for retries, unknown outcomes, process restart, conflicts       |
| 5 — Attachments        | Permission flow, local file lifecycle, resumable upload boundary                   | Tests cover denial, interruption, cleanup, account scope, upload/submit distinction |
| 6 — Auth/lifecycle     | Session boundaries, account switching, links, resume behavior                      | Tests prove no cross-account send; platform-specific flows reviewed                 |
| 7 — Quality/operations | CI, contract/integration tests, privacy review, telemetry/runbook                  | Release checks and incident drill are reproducible                                  |
| 8 — Senior review      | ADRs, trade-off review, performance/accessibility/security checks                  | Candidate can defend decisions, limits, and rollout/recovery plan                   |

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
