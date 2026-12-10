# FieldOps Flutter Capstone

FieldOps is an incremental senior-level Flutter capstone: a mobile app for technicians to receive work orders, complete checklists, add notes, and attach photos in environments with unreliable connectivity.

This is a learning project, not a production-ready field-service product. The capstone is intentionally built in milestones so each feature can be reviewed, tested, and discussed like an interview design exercise.

## Current status

- **Milestone 0 — Product and architecture brief:** documented.
- **Milestone 1 — Flutter app shell and work-order list/detail slice:** implemented with synthetic sample data; `flutter analyze` and widget tests pass.
- **Milestone 2 — Repository boundary and screen states:** implemented with an injectable demo repository; loading, empty, error, retry, and data states have widget coverage.
- **Milestone 3 — SQLite cache and schema migration:** implemented with account-scoped reads/writes, versioned migrations, and persistence/isolation tests.
- **Milestone 4 — Offline drafts and sync orchestration:** client-side implementation and test-double acceptance are complete; production integration remains open. SQLite schema v8 persists outbox retry deadlines, expiring account-scoped worker leases, checklist sync status, and an optional server checklist value. The coordinator applies ordered retries with bounded exponential backoff, protects against concurrent workers, and recovers interrupted sends. The UI offers an explicit checklist conflict choice when the service provides authoritative state.
- **Still external or future work:** configure a real backend and account-bound token provider, verify its idempotency/auth contract, and decide the production background scheduling policy. Milestones 5–8 (attachments, full session/lifecycle, operations/CI, release) are not implemented.

The app persists synthetic demonstration work orders, local note drafts, checklist answers, retry deadlines, leases, and outbox outcomes in SQLite. The default `main` does not inject a sync coordinator, endpoint, or credentials, and transport tests use a local idempotency-aware test server; nothing is sent to a real server by the running demo. No operation is server-accepted in the default app. Foreground retries use an in-memory timer while the app is active; durable deadlines are rechecked on the next sync attempt, but no OS background scheduler is configured. Do not use real customer data or present the demo as production-ready.

## Start the app

From the `app/` directory, run:

```sh
flutter pub get
flutter run
```

Run checks with:

```sh
flutter analyze
flutter test
```

The project was scaffolded with Flutter **3.47.8** and Dart **3.13.7** in the preparation workspace. iOS builds and simulator/device validation require macOS with the appropriate Xcode tooling; Android checks can run on supported developer environments with the Android SDK installed. Review SDK constraints and platform tooling before using a different environment.

## Guide and implementation sequence

1. [Product requirements and acceptance criteria](guide/01-product-requirements.md)
2. [Architecture, quality strategy, and milestones](guide/02-architecture-and-milestones.md)
3. Implement and review each milestone in the app; update this status only after the acceptance checks pass.

## Milestone overview

| Milestone | Scope                                                                                                              | Status                                 |
| --------- | ------------------------------------------------------------------------------------------------------------------ | -------------------------------------- |
| 0         | Product brief, scope, risks, and architecture plan                                                                 | Complete                               |
| 1         | App shell, accessible work-order list, and detail route using synthetic work-order data                            | Complete                               |
| 2         | Repository contract, demo implementation, loading/empty/error/retry states                                         | Complete                               |
| 3         | SQLite local cache, account scoping, schema versioning/migration, persistent reads                                 | Complete                               |
| 4         | Durable drafts/outbox, retry/backoff, worker lease, checklist reconciliation; live backend integration remains     | Client complete; live integration open |
| 5         | Photo capture/selection, protected local lifecycle, resumable upload design and tests                              | Planned                                |
| 6         | Authentication/session boundaries, deep links, lifecycle/background constraints, accessibility/localization review | Planned                                |
| 7         | Integration/contract tests, CI quality gates, observability, security/privacy review                               | Planned                                |
| 8         | Release strategy, compatibility/rollback, final system-design and code-review exercise                             | Planned                                |

## Capstone rules

- Keep server acceptance authoritative for assignment and final work-order status. A locally saved action is pending until the server confirms it.
- Do not add a package until a milestone has a requirement that justifies it; document alternatives and consequences.
- Make offline behavior explicit and test process death, duplicate delivery, timeout-after-acceptance, account switching, and migrations before claiming reliability.
- Use synthetic data only. Do not add real credentials, customer details, location traces, or photos to the repository.
- Track evidence: implementation, tests, design decisions, accessibility checks, and production considerations—not just completed checkboxes.
