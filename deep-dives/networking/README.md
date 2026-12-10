# Networking and Integration Deep Dives

This series expands the networking and platform foundations into implementation strategy, protocol trade-offs, failure handling, and testable production patterns. Package APIs are intentionally kept separate from protocol concepts; verify package maturity and exact APIs against the app's pinned versions.

## Recommended order

1. [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md) — request boundaries, error mapping, middleware, cancellation, retries, idempotency, coordinated token refresh, pagination coordination, and tests.
2. [Realtime communication and synchronization](02-realtime-communication-and-sync.md) — WebSocket, server-sent events, polling, push notifications, reconnect strategy, ordering, deduplication, and presence trade-offs.
3. [REST, GraphQL, and gRPC comparison](03-rest-graphql-and-grpc.md) — schema/client tooling, caching, pagination, streaming, code generation, error models, and selection strategy.
4. [Serialization and contract evolution](04-serialization-and-contract-evolution.md) — generated vs. handwritten parsing, unknown fields/enums, backward compatibility, fixtures, and regeneration workflow.
5. [Platform channel and plugin integration lab](05-platform-channel-and-plugin-integration.md) — method/event channels, generated bindings, lifecycle, permission denial, background constraints, file/media access, notifications, and native debugging.
6. [Persistence and synchronization lab](06-persistence-and-sync-lab.md) — transactions/indexes, migrations, outbox, conflicts, account isolation, cache invalidation, and deterministic offline tests.

## How to use this series

For each chapter, implement one small example, write down the failure and concurrency cases, add tests that force those cases, and then explain the trade-offs without relying on a package-specific vocabulary. The application must remain correct when requests are delayed, duplicated, canceled, reordered, or interrupted by lifecycle and account changes. For interview practice, use the [tagged networking and data question collection](../../practice/interviews/06-networking-and-data.md).
