# FieldOps Capstone — Release, Compatibility, and Senior Review

## 1. Purpose and current limits

This is the Milestone 8 release/readiness package for the synthetic FieldOps client. It defines a safe release sequence and gives a candidate an integrated system-design and code-review exercise.

It is not a store-release approval. The capstone now has a local Go/PostgreSQL API, local password/session auth, and filesystem-backed resumable uploads, but none is a production deployment: identity-provider integration, TLS hosting, managed object storage, data classification approval, encryption/key lifecycle, telemetry backend, store credentials, and an operational owner remain open. Android release signing is intentionally not configured; never distribute a debug-signed or unsigned build.

## 2. Release principles

1. **Server contracts remain backward compatible during mobile rollout.** Installed clients cannot be upgraded at the same time as the backend.
2. **A client rollback must not destroy local work.** Work orders, pending outbox operations, and attachment bytes can survive several releases while a device is offline.
3. **Database migrations are forward-only.** A binary downgrade after a schema upgrade is not generally safe. Prefer a compatible hotfix and data-preserving recovery over a destructive reverse migration.
4. **Release artifacts are reproducible and attributable.** Record source commit, Flutter/Dart toolchain, lockfile, build flavor, version/build number, signing identity, and test evidence.
5. **Secrets are limited to protected release jobs.** Pull-request workflows use synthetic configuration and never receive signing credentials or production tokens.
6. **A rollout is a controlled experiment.** Expand only when user-impact, crash, sync, migration, and upload guardrails remain healthy.

## 3. Build identity and artifact policy

The sample currently declares `0.1.0+1` in `pubspec.yaml` and uses a placeholder Android application ID. Before a real release:

- Choose the final reverse-domain application/bundle IDs and supported OS/device matrix.
- Use `major.minor.patch+build` consistently. Store build numbers must increase monotonically; do not reuse an uploaded number.
- Generate flavor-specific configuration for development, staging, and production. Fail closed if a production build has a test endpoint, demo account, missing auth provider, or invalid environment configuration.
- Keep endpoint URLs non-secret but environment-specific. Keep tokens, signing materials, provisioning profiles, and store credentials in a protected secret manager.
- Sign Android/iOS artifacts only in protected release jobs. Android Play App Signing and iOS distribution credentials need named owners, rotation/revocation procedures, and recovery storage.
- Preserve native symbols, Dart obfuscation maps (if obfuscation is enabled), build logs, SBOM/dependency inventory, and artifact checksums with restricted access and a defined retention period.
- Do not publish the current debug/demo data, custom scheme as a verified association, or synthetic transport contract as production capability.

The GitHub Actions workflow currently performs quality checks plus Android debug and iOS no-code-sign builds. A no-code-sign or unsigned release artifact is only a compile check; it is not a distributable build. The hosted workflow, signing, store upload, and artifact provenance have not been verified.

## 4. Compatibility and migration strategy

### Supported client/API window

For a real service, product and operations must set an explicit support window (for example, current and previous supported app releases) based on adoption, risk, and store policy. The backend should:

- Add fields/endpoints before clients depend on them; tolerate unknown optional fields and enum values according to a documented policy.
- Keep old request shapes working until the minimum supported client version has moved past the compatibility window.
- Validate authorization and assignment on every request. A cached link, attachment ID, or local account scope is not authorization.
- Keep idempotency records for at least the maximum client retry/offline window. A stale client retry must not duplicate a server-side effect.
- Provide machine-readable errors and conflict/version context without returning sensitive record content unnecessarily.

### SQLite schema

The current local schema is version 9. Tests cover migration from v1 to current and a legacy v5 checklist migration. The repository intentionally rejects downgrade attempts. For future migrations:

1. Back up or otherwise preserve recoverable local state before destructive transformations where platform/storage policy permits.
2. Use additive/expand changes first: create nullable columns/tables and keep old reads/writes working.
3. Migrate in a transaction, validate row counts/invariants, and only then advance the schema version.
4. Deploy clients that can read both old and new shapes; backfill only when safe and measurable.
5. Remove obsolete fields only after the supported client and pending-operation window has expired.
6. Test fresh install, every still-supported upgrade origin, interrupted migration, disk-full/permission failure, and process death.

Do not promise an in-place binary rollback across an incompatible schema. If an emergency rollback is needed, prefer a forward-compatible hotfix. Any export/restore or database replacement procedure must preserve account scoping and pending operations and be tested on representative devices.

### Server and client rollout ordering

```text
Additive backend capability
        ↓
Contract tests + canary client build
        ↓
Internal/device acceptance
        ↓
Small staged rollout
        ↓
Guardrail review and gradual expansion
        ↓
Remove old contract only after support window closes
```

The backend can usually be rolled back faster than already-installed mobile binaries. Keep server-side feature flags/kill switches where they can safely disable a risky operation without deleting its local draft. A kill switch must leave work visibly pending and recoverable.

## 5. Rollout guardrails and incident response

Before expanding a release, define each metric's denominator, owner, alert threshold, and action. Candidate guardrails:

- Crash-free sessions and startup failure rate by app version/platform.
- Migration success/failure and app-start duration.
- Sync queue age/size buckets, accepted/retryable/unknown/needs-attention rates, and time to acknowledgement.
- Attachment completion/resume/failure rates and storage usage buckets.
- Authentication failures, authorization denials, reassignment conflicts, and stale-client rate.
- Accessibility, performance, and store crash feedback from internal and staged testers.

No dashboard, SLO, alert, or runbook is configured in this capstone. Do not log notes, photos, tokens, precise locations, or raw request/response bodies to investigate an incident.

### Incident runbook outline

1. Confirm affected app versions, platforms, operation category, time window, and user impact without collecting content.
2. Stop rollout or disable the relevant server capability/feature flag if this is safe for already-pending work.
3. Preserve idempotency keys and unknown outcomes; do not ask users to blindly resubmit or clear app data.
4. Verify API compatibility, auth/authorization, migration health, and local queue behavior using synthetic reproductions.
5. Publish a mitigation or forward hotfix; test against the oldest supported app and schema versions.
6. Communicate status and user-safe recovery steps; provide a support route that does not request secrets or sensitive media.
7. After recovery, reconcile pending work, document cause/impact, add a regression test, and track follow-up owners and due dates.

## 6. Release readiness checklist

### Engineering

- [x] The earlier Flutter-only hosted workflow passed formatting, analysis, tests, and unsigned CI builds.
- [ ] Rerun the extended workflow, including the new Go/PostgreSQL integration-test job, after merging these changes.
- [ ] Release build uses the intended flavor, unique application IDs, locked dependencies, and protected signing configuration; no debug key is used.
- [ ] Dependency/license/security review and SBOM are recorded; critical advisories have owners and dispositions.
- [ ] Android and iOS install, upgrade, permission, link, lifecycle, accessibility, and offline flows pass representative-device tests.
- [ ] API supports the installed client window and idempotent replay; auth/session binding is tested against the real service.
- [ ] Schema upgrade and recovery are tested with existing local drafts, outbox entries, and attachments; no migration deletes pending work silently.
- [ ] Performance, memory, storage, battery, text scaling, screen-reader, and localization checks meet agreed targets.

### Operations and product

- [ ] Data classification, encryption/key management, backup exclusion, retention/deletion, sign-out/account-switch, and remote attachment deletion are approved.
- [ ] Privacy-reviewed telemetry, dashboards, alert ownership, incident/runbook, support communication, and data-retention controls are ready.
- [ ] Staged rollout percentages, pause/rollback authority, kill-switch semantics, compatibility window, and support plan are agreed.
- [ ] Store metadata, privacy disclosures, permission rationale, accessibility claims, and release notes match implemented behavior.

**Current evidence:** local Go/PostgreSQL integration tests, `flutter analyze`, Flutter unit/widget/contract tests, and an Android debug Gradle build have passed. The earlier hosted Flutter workflow passed; hosted validation of the newly added backend job is pending. iOS/macOS device validation, signed artifacts, production identity/object storage, telemetry, security certification, and store/device release checks remain unverified.

## 7. Integrated senior system-design exercise

### Prompt

Design the mobile client and required service contracts for a field technician app that lists assigned work, edits checklists and notes offline, attaches several photos, and eventually submits the work. Connectivity is intermittent; a server may reassign work while a device is offline. Duplicate delivery must not create duplicate accepted work. The app supports Android and iOS, accessibility, and a defined set of older installed versions.

### Clarifying questions before drawing boxes

- What is the authoritative source for assignment, checklist definitions, work status, and attachment acceptance?
- Can work be edited after reassignment or permission revocation? How long can a device remain offline?
- Are partial submissions allowed while photos are pending? What is the maximum size/type/count?
- What are latency, startup, storage, battery, accessibility, privacy, and supported-version goals?
- What is the required behavior on sign-out, account switch, device loss, data deletion, and app downgrade?
- Which operations need background execution, and what promise can product make on each OS?

### Expected design outline

1. **Model the local source of truth:** account-scoped work-order cache, draft projections, transactional outbox, attachment metadata and app-private files. Server-owned assignment/status remain clearly separate from local edits.
2. **Define commands and identity:** stable logical IDs for each operation/attachment; idempotency and status reconciliation on the service; never create a new logical action merely because a response timed out.
3. **Specify sync state transitions:** local → pending → sending → accepted, retryable, unknown, or needs attention. Persist before showing “saved”; retry with bounded backoff, ordering policy, and conflict recovery.
4. **Design resumable upload:** authenticated session creation, server-authoritative byte offset, chunk validation, integrity/checksum, completion identity, expiration, cancellation and deletion semantics. Explain upload accepted vs. work order accepted.
5. **Bound account/session lifetime:** token provider bound to immutable account/tenant scope; on switch, stop/quarantine active work and never send old records with new credentials.
6. **Plan compatibility:** additive API changes, old-client support window, forward migrations, staged release, and no destructive downgrade assumption.
7. **Make failure observable and safe:** privacy-bounded events, user-readable states, dashboards/runbook, no content-bearing logs, and recovery for process death, storage pressure, server conflicts, and partial completion.
8. **Prove the design:** repository/unit tests, widget/accessibility tests, local HTTP contract tests, migration/restart tests, and device/system integration tests.

### Trade-offs to defend

- SQLite/sqflite vs. a typed ORM; local-first vs. server-first UI; foreground retry vs. OS scheduling; chunk size and upload protocol; per-operation ordering vs. throughput; preserving drafts vs. deleting on sign-out; feature modules vs. simpler feature-first folders; generated localization vs. manual strings.

A senior answer does not claim a universal choice. It names requirements, failure modes, operational cost, rollback impact, and what evidence would change the decision.

## 8. Final code-review exercise

### Proposed change

A pull request proposes to make submission “more reliable” by generating a fresh UUID every retry, deleting the local draft after any HTTP 2xx response, storing the access token in the work-order table for background retries, and logging the full request body when the service returns an error.

### Review findings expected

- **Fresh UUID per retry breaks idempotency.** Preserve one logical operation ID across attempts and reconcile unknown outcomes before creating a new operation.
- **Any 2xx is not acceptance.** Validate the documented response shape, operation identity, and accepted outcome. A timeout or malformed/mismatched response is unknown, not a successful submission.
- **Deleting a draft on transport success loses recoverability.** Retain local data until the server contract confirms durable acceptance and product retention rules permit cleanup; preserve needs-attention/unknown work.
- **Persisting tokens beside work data violates separation and increases exposure.** Use a platform-appropriate credential store and an injected account-bound token provider; never write tokens to logs or general-purpose tables.
- **Logging request bodies leaks notes/identifiers.** Emit allowlisted, bounded error categories and operation metrics only; sanitize at the source and sink.
- **No migration, tests, or rollout plan is included.** Require an additive schema/API plan, restart/timeout/idempotency tests, old-client compatibility, staged rollout guardrails, and rollback/recovery notes.

### Review response structure

For each finding, state severity and user impact, cite the violated invariant/contract, request a targeted change and regression test, and identify any product/backend decision needed. Avoid personalizing criticism; distinguish a blocking correctness/security issue from a follow-up improvement.

## 9. Candidate readiness rubric

Score each area from 1 (needs substantial prompting) to 4 (independent and production-minded):

| Area             | Evidence of a strong senior answer                                                                                          |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Requirements     | Clarifies authority, offline duration, privacy, accessibility, and compatibility constraints before proposing architecture. |
| Correctness      | Handles duplicate delivery, timeout-after-acceptance, ordering, conflicts, process death, and storage failures.             |
| Security/privacy | Binds identity to account scope, protects secrets/media, avoids content logs, and treats links/inputs as untrusted.         |
| Trade-offs       | Compares viable choices, failure cost, rollout complexity, and evidence needed to revisit decisions.                        |
| Operations       | Defines measurable guardrails, alert ownership, staged rollout, and a safe recovery/rollback path.                          |
| Communication    | Explains the design clearly, states uncertainty, collaborates on alternatives, and does not invent past achievements.       |

A ready candidate can present the architecture in 10–15 minutes, drill into one failure path, review the proposed change, identify open decisions, and explain what is locally verified versus production-unverified.
