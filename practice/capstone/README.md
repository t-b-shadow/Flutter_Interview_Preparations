# FieldOps Flutter Capstone

FieldOps is an incremental senior-level Flutter capstone: a mobile app for technicians to receive work orders, complete checklists, add notes, and attach photos in environments with unreliable connectivity.

This is a learning project, not a production-ready field-service product. The capstone is intentionally built in milestones so each feature can be reviewed, tested, and discussed like an interview design exercise.

## Current status

- **Milestone 0 — Product and architecture brief:** documented.
- **Milestone 1 — Flutter app shell and work-order list/detail slice:** implemented with synthetic sample data; `flutter analyze` and widget tests pass.
- **Milestone 2 — Repository boundary and screen states:** implemented with an injectable demo repository; loading, empty, error, retry, and data states have widget coverage.
- **Milestone 3 — SQLite cache and schema migration:** implemented with account-scoped reads/writes, versioned migrations, and persistence/isolation tests.
- **Milestone 4 — Offline drafts and sync orchestration:** the client retains a durable account-scoped outbox with idempotent sync. The local Go/PostgreSQL API supports password login, revocable sessions, account-scoped cache refresh, and note/checklist operations. The Flutter authenticated mode merges server snapshots without discarding pending local work. The API uses local learning credentials, not a production identity provider.
- **Milestone 5 — Photo attachments and resumable upload boundary:** SQLite schema v9 persists account-scoped metadata and upload progress. The authenticated Flutter mode can upload/resume files to the Go API, which stores blobs on local disk and upload metadata/checksums in PostgreSQL. This is development storage, not production object storage; device-level upload validation remains open.
- **Milestone 6 — Session boundaries, links, and lifecycle:** the offline mode retains its demo account boundary. Authenticated mode uses database-backed local username/password credentials, server-derived account scope, revocable sessions, and secure token storage on the device. This custom local auth still requires a production identity provider before distribution.
- **Milestone 7 — Quality, security, and operations foundations:** added GitHub Actions format/analyze/test, Android/iOS no-signing builds, and a PostgreSQL-backed Go integration-test job; added privacy-safe diagnostics and security/contract tests. The previously reported client workflow passed; the newly extended workflow needs a hosted rerun. No remote telemetry sink is configured.
- **Milestone 8 — Release and senior review:** documented compatibility/migration/rollout/rollback policy, operational release checklist, integrated system-design prompt, and code-review exercise. Removed Android's unsafe debug-key release signing default; verified an unsigned release bundle build. This is a review package, not store approval.
- **Still external or future work:** integrate a production identity provider; replace local-disk uploads with managed object storage; define production encryption/key lifecycle, retention and background-work policy; add translated ARB resources; verify auth, plugins, uploads, deep links, permissions and lifecycle on physical Android/iOS devices; and complete production TLS/signing/store operations, backup/restore and telemetry.

The project includes a [Go/PostgreSQL backend](backend/README.md) with local password authentication, account-scoped work-order APIs, idempotent sync, and resumable uploads. In the Flutter app, unset `FIELDOPS_API_BASE_URL` to use the original offline demo; set it to use the sign-in flow, secure session storage, cache-first remote refresh, sync, and upload features. The local backend uses a custom learning auth flow and filesystem blob storage; neither is a production IdP/object-storage deployment. Local SQLite and app-support files are not encrypted by this capstone. Foreground retry scheduling is not OS background execution. Do not use real customer data or present the demo as production-ready.

## Start the app

From the `app/` directory, run:

```sh
flutter pub get
flutter run
```

### Optional Go/PostgreSQL backend

Follow the [backend setup guide](backend/README.md) to create the local database and start the API. The setup script writes local login credentials to ignored `backend/.env.local`. For an Android emulator, forward the local API port:

```powershell
adb reverse tcp:8080 tcp:8080
```

Then run the app with only the loopback API URL; sign in using a generated local username/password from `backend/.env.local`:

```powershell
flutter run --dart-define=FIELDOPS_API_BASE_URL=http://127.0.0.1:8080
```

The Android cleartext exception is debug-only; the API binds to loopback and the Dart clients reject non-loopback HTTP endpoints. Without the API URL, the app remains in its offline demo mode. These local credentials and storage are not suitable for a distributed or production build.

Run checks with:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --coverage
flutter build apk --debug
flutter build appbundle --release
```

The repository also includes [GitHub Actions quality gates](../../.github/workflows/fieldops-capstone.yml) for Flutter quality/build checks and Go/PostgreSQL integration tests. The earlier Flutter-only workflow passed; rerun Actions to validate the newly added backend job. The Android release bundle is intentionally unsigned and not distributable.

The project was scaffolded with Flutter **3.47.8** and Dart **3.13.7** in the preparation workspace. iOS builds and simulator/device validation require macOS with the appropriate Xcode tooling; Android checks can run on supported developer environments with the Android SDK installed. Review SDK constraints and platform tooling before using a different environment.

## Guide and implementation sequence

1. [Product requirements and acceptance criteria](guide/01-product-requirements.md)
2. [Architecture, quality strategy, and milestones](guide/02-architecture-and-milestones.md)
3. [Release, compatibility, and senior review](guide/03-release-and-senior-review.md)
4. Implement and review each milestone in the app; update this status only after the acceptance checks pass.

## Milestone overview

| Milestone | Scope                                                                                                          | Status                                                               |
| --------- | -------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| 0         | Product brief, scope, risks, and architecture plan                                                             | Complete                                                             |
| 1         | App shell, accessible work-order list, and detail route using synthetic work-order data                        | Complete                                                             |
| 2         | Repository contract, demo implementation, loading/empty/error/retry states                                     | Complete                                                             |
| 3         | SQLite local cache, account scoping, schema versioning/migration, persistent reads                             | Complete                                                             |
| 4         | Durable drafts/outbox, retry/backoff, worker lease, checklist reconciliation; live backend integration remains | Client complete; live integration open                               |
| 5         | Photo capture/selection, account-scoped local lifecycle, resumable upload boundary and tests                   | Client complete; backend/device validation open                      |
| 6         | Demo session boundaries, safe deep links, lifecycle privacy, accessibility/localization review                 | Client slice complete; real auth and device review open              |
| 7         | Integration/contract tests, CI quality gates, observability, security/privacy review                           | Client foundations complete; hosted CI/device/production checks open |
| 8         | Release strategy, compatibility/rollback, final system-design and code-review exercise                         | Review package complete; signed release/store/device acceptance open |

## Capstone rules

- Keep server acceptance authoritative for assignment and final work-order status. A locally saved action is pending until the server confirms it.
- Do not add a package until a milestone has a requirement that justifies it; document alternatives and consequences.
- Make offline behavior explicit and test process death, duplicate delivery, timeout-after-acceptance, account switching, and migrations before claiming reliability.
- Use synthetic data only. Do not add real credentials, customer details, location traces, or photos to the repository.
- Track evidence: implementation, tests, design decisions, accessibility checks, and production considerations—not just completed checkboxes.
