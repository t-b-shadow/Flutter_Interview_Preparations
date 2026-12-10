# FieldOps Flutter Capstone

FieldOps is an incremental senior-level Flutter capstone: a mobile app for technicians to receive work orders, complete checklists, add notes, and attach photos in environments with unreliable connectivity.

This is a learning project, not a production-ready field-service product. The capstone is intentionally built in milestones so each feature can be reviewed, tested, and discussed like an interview design exercise.

## Current status

- **Milestone 0 — Product and architecture brief:** documented.
- **Milestone 1 — Flutter app shell and work-order list/detail slice:** implemented with synthetic sample data; `flutter analyze` and widget tests pass.
- **Milestone 2 — Repository boundary and screen states:** implemented with an injectable demo repository; loading, empty, error, retry, and data states have widget coverage.
- **Milestone 3 — SQLite cache and schema migration:** implemented with account-scoped reads/writes, versioned migrations, and persistence/isolation tests.
- **Milestone 4 — Offline draft/outbox foundation:** in progress; notes and checklist answers persist locally with coalesced pending operations and stable operation IDs. Schema v4 migrations, account scoping, persistence, and checklist UI have automated coverage.
- **Not implemented yet:** authentication, remote APIs/cache refresh, operation delivery/reconciliation/conflict handling, photo handling, notifications, production telemetry, signing, and deployment.

The app persists synthetic demonstration work orders, local note drafts, and checklist answers in SQLite. Pending operations remain on-device: there is no remote API or sync worker, so nothing is server-accepted. Do not use real customer data or present the demo as production-ready.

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

| Milestone | Scope                                                                                                              | Status      |
| --------- | ------------------------------------------------------------------------------------------------------------------ | ----------- |
| 0         | Product brief, scope, risks, and architecture plan                                                                 | Complete    |
| 1         | App shell, accessible work-order list, and detail route using synthetic work-order data                            | Complete    |
| 2         | Repository contract, demo implementation, loading/empty/error/retry states                                         | Complete    |
| 3         | SQLite local cache, account scoping, schema versioning/migration, persistent reads                                 | Complete    |
| 4         | Durable note/checklist drafts and coalesced outbox operations; network sync and conflict resolution remain         | In progress |
| 5         | Photo capture/selection, protected local lifecycle, resumable upload design and tests                              | Planned     |
| 6         | Authentication/session boundaries, deep links, lifecycle/background constraints, accessibility/localization review | Planned     |
| 7         | Integration/contract tests, CI quality gates, observability, security/privacy review                               | Planned     |
| 8         | Release strategy, compatibility/rollback, final system-design and code-review exercise                             | Planned     |

## Capstone rules

- Keep server acceptance authoritative for assignment and final work-order status. A locally saved action is pending until the server confirms it.
- Do not add a package until a milestone has a requirement that justifies it; document alternatives and consequences.
- Make offline behavior explicit and test process death, duplicate delivery, timeout-after-acceptance, account switching, and migrations before claiming reliability.
- Use synthetic data only. Do not add real credentials, customer details, location traces, or photos to the repository.
- Track evidence: implementation, tests, design decisions, accessibility checks, and production considerations—not just completed checkboxes.
