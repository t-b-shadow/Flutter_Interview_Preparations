# FieldOps Flutter Capstone

FieldOps is an incremental senior-level Flutter capstone: a mobile app for technicians to receive work orders, complete checklists, add notes, and attach photos in environments with unreliable connectivity.

This is a learning project, not a production-ready field-service product. The capstone is intentionally built in milestones so each feature can be reviewed, tested, and discussed like an interview design exercise.

## Current status

- **Milestone 0 — Product and architecture brief:** documented.
- **Milestone 1 — Flutter app shell and work-order list/detail slice:** implemented with synthetic sample data; `flutter analyze` and widget tests pass.
- **Milestone 2 — Repository boundary and screen states:** implemented with an injectable demo repository; loading, empty, error, retry, and data states have widget coverage.
- **Milestone 3 — SQLite cache and schema migration:** implemented with account-scoped reads/writes, versioned migrations, and persistence/isolation tests.
- **Milestone 4 — Offline drafts and sync orchestration:** client-side implementation and test-double acceptance are complete; production integration remains open. SQLite schema v8 persists outbox retry deadlines, expiring account-scoped worker leases, checklist sync status, and an optional server checklist value. The coordinator applies ordered retries with bounded exponential backoff, protects against concurrent workers, and recovers interrupted sends. The UI offers an explicit checklist conflict choice when the service provides authoritative state.
- **Milestone 5 — Photo attachments and resumable upload boundary:** client-side implementation and local contract tests are complete. SQLite schema v9 persists account-scoped attachment metadata and upload progress. Picked photos are copied to an account-specific application-support directory; the UI supports local add/remove and clearly distinguishes local state from upload state. A resumable coordinator and authenticated HTTPS adapter are tested against fakes/local HTTP only, but are not configured in the default app.
- **Milestone 6 — Session boundaries, links, and lifecycle:** implemented a demo-only account switch boundary that rebuilds account-scoped repositories and closes the prior session scope; added strict custom-scheme work-order link parsing/resolution, inactive-screen privacy masking, and session/link/text-scale tests. This is not a real sign-in or authorization system.
- **Milestone 7 — Quality, security, and operations foundations:** added GitHub Actions format/analyze/test and Android/iOS no-signing build jobs; added typed, bounded diagnostic events for sync/upload with a no-op default and tests; wired the existing local HTTP security/contract suite into CI and documented the privacy/security review. The workflow has not yet run on GitHub, and no remote telemetry sink is configured.
- **Milestone 8 — Release and senior review:** documented compatibility/migration/rollout/rollback policy, operational release checklist, integrated system-design prompt, and code-review exercise. Removed Android's unsafe debug-key release signing default; verified an unsigned release bundle build. This is a review package, not store approval.
- **Still external or future work:** connect a real identity provider and account-bound backend, define encrypted storage/key lifecycle and retention, choose OS background scheduling, add translated ARB resources, verify custom links/permissions on Android and iOS devices, run hosted CI, and complete signing/store/device operations.

The app persists synthetic demonstration work orders, local note drafts, checklist answers, retry deadlines, leases, outbox outcomes, and attachment metadata in SQLite. Picked photo files are stored in app support under an account-specific directory, but that is sandboxing—not encryption. The default `main` does not inject sync or upload coordinators, endpoints, credentials, or a telemetry sink; transport tests use local test doubles, and nothing is sent to a real server by the running demo. No operation or attachment is server-accepted in the default app. Foreground retries use an in-memory timer while the app is active; durable progress is resumed only when another attempt is made, and no OS background scheduler is configured. Do not use real customer data or present the demo as production-ready.

## Start the app

From the `app/` directory, run:

```sh
flutter pub get
flutter run
```

Run checks with:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --coverage
flutter build apk --debug
flutter build appbundle --release
```

The repository also includes [GitHub Actions quality gates](../../.github/workflows/fieldops-capstone.yml) for locked dependency resolution, format/analyze/tests, and unsigned Android/iOS builds. The Android release bundle is intentionally unsigned and not distributable. Those hosted jobs must pass in GitHub before treating CI execution as verified.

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
