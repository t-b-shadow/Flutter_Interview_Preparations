# Tagged Interview Question Collections

This practice library expands the concise [question bank](../../18-interview-question-bank.md) into topic-specific collections. Answers are practice scaffolds, not scripts; add evidence from your own projects and verify version-sensitive details against the linked chapter.

## Question collection format

Each question is tagged by topic, difficulty, expected answer time/depth, and related chapter. Practice a direct answer first, then an expanded explanation, example, trade-off, misconception, and follow-up. Score yourself on correctness, communication, evidence, and ability to handle follow-ups—not on memorized wording.

## Recommended sequence

| Collection                                                                   | Focus                                                                 | Status                                                                      |
| ---------------------------------------------------------------------------- | --------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Dart language and concurrency](01-dart-language-and-concurrency.md)         | Types, null safety, API design, collections, async, streams, isolates | Available                                                                   |
| [Flutter framework and internals](02-flutter-framework-and-internals.md)     | Widget/element/render, lifecycle, keys, constraints, frames           | Available                                                                   |
| [State management and server state](03-state-management-and-server-state.md) | Ownership, Provider/Riverpod/BLoC, caching, races                     | Available                                                                   |
| [Algorithms and coding patterns](04-algorithms-and-coding-patterns.md)       | Complexity, collections, search, graphs, DP, coding communication     | Available; worked problems in [algorithm practice](../algorithms/README.md) |
| [Architecture and modularization](05-architecture-and-modularization.md)     | Boundaries, DI, packages, migration, trade-offs                       | Available                                                                   |
| [Networking and data](06-networking-and-data.md)                             | HTTP, realtime, schema evolution, persistence/offline                 | Available                                                                   |
| [Testing and quality](07-testing-and-quality.md)                             | Test strategy, determinism, review, CI, performance                   | Available                                                                   |
| [Platform and accessibility](08-platform-and-accessibility.md)               | Channels, lifecycle, permissions, semantics, adaptive UI              | Available                                                                   |
| [Security and privacy](09-security-and-privacy.md)                           | Threat model, sessions, data lifecycle, telemetry                     | Available                                                                   |
| [Release and operations](10-release-and-operations.md)                       | Signing, rollout, observability, incident response                    | Available                                                                   |
| [System design](11-system-design.md)                                         | Mobile design prompts with requirements, scale, failure modes         | Available                                                                   |
| [Behavioral and leadership](12-behavioral-and-leadership.md)                 | STAR+R, estimation, disagreement, mentoring, incident ownership       | Available                                                                   |

## Timed interview rounds

See the [timed-round index](timed-rounds/README.md) for all seven standalone sessions, and the [integrated mock loops](mock-loops/README.md) for full interview simulations and weak-area remediation.

## Capstone project

The [FieldOps capstone](../capstone/README.md) provides an incremental implementation project with product requirements, architecture, tests, offline behavior, security/privacy, release, and senior-review milestones.

## Mastery matrix

Use one evidence level per topic:

| Level          | Evidence                                                                                     |
| -------------- | -------------------------------------------------------------------------------------------- |
| 0 — Unfamiliar | Cannot explain without reading                                                               |
| 1 — Explain    | Gives a correct concise definition                                                           |
| 2 — Apply      | Solves a small example and handles common edge cases                                         |
| 3 — Defend     | Compares alternatives, explains failure modes, tests the design, and responds to follow-ups  |
| 4 — Lead       | Uses production evidence, coordinates trade-offs, and explains rollout/operational ownership |

Track evidence (chapter, code/test artifact, mock date, feedback) rather than marking a topic complete merely after reading it.
