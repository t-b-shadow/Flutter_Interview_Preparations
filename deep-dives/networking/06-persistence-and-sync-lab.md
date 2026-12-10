# Deep Dive — Persistence and Synchronization Lab

> **Goal:** Design a local data layer that remains consistent through app crashes, network outages, retries, migrations, account changes, and server conflicts.
>
> **Stability note:** Database package APIs, migration behavior, encryption support, and background execution differ by platform and dependency version. Examples use relational/SQL concepts and package-neutral Dart pseudocode; validate transaction, isolation, locking, and migration guarantees against the selected database.

**Prerequisites:** [Persistence and offline-first](../../08-persistence-and-offline-first.md), [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md), [realtime communication and synchronization](02-realtime-communication-and-sync.md), and [server-state/query caching](../state-management/05-server-state-and-query-caching.md).

## 1. Start with data semantics and invariants

Before choosing a database, define the behavior for each dataset:

- Is it a durable user record, a rebuildable cache, a credential, a queued command, or a temporary file?
- Which screens must work offline? Are offline writes supported, or only stale reads?
- What is the source of truth, and how fresh must a value appear?
- What query patterns, sort/filter combinations, record count, and payload sizes matter?
- Which changes must be atomic together?
- How are concurrent edits/conflicts resolved?
- What happens during logout, account switching, device restore, and schema upgrade?

Write invariants before implementation. Examples:

- A pending note edit is visible locally and has a durable outbox record.
- An outbox command is never sent under a different account from the one that created it.
- A pulled sync cursor never advances unless all records up to that cursor were applied.
- Replaying the same server acknowledgment cannot create duplicate domain rows.

Those invariants guide schema, transaction boundaries, sync order, and tests.

## 2. Select storage by query and durability needs

| Storage approach | Fits well | Important trade-offs |
|---|---|---|
| Key-value/preferences | Small settings and flags | Poor for relational queries, transactions across records, large data, and complex migrations |
| Relational database (often SQLite-backed) | Related/queryable data, indexes, transactions, constraints, offline collections | Schema/migration ownership, query tuning, concurrency rules, file lifecycle |
| Document/object database | Nested records or object-centric access patterns | Query/index capabilities, transaction semantics, interoperability, and migration model vary by product |
| In-memory cache | Derived/rebuildable state and hot data | Lost on process death; eviction and freshness policy required |
| Filesystem + metadata store | Large media and documents | Partial download cleanup, URI/permission lifetime, metadata consistency, backup/storage policy |
| Secure key store | Small secrets/keys/tokens | Not a general database; performance, backup, access-control and device migration semantics vary |

Do not choose solely from a benchmark or package popularity. Prototype real queries and data volume; verify maintenance, supported platforms, encryption threat model, migration testing, isolate/thread behavior, and backup/restore implications.

## 3. Schema design, transactions, and indexes

A relational schema should reflect access patterns and integrity constraints, not only mirror an API response. Use stable primary keys; store server IDs and client-generated operation IDs separately when they serve different purposes. Normalize where relationships/updates benefit; denormalize selectively for measured read needs and maintain consistency transactionally.

Example local note table (illustrative SQL):

```sql
CREATE TABLE notes (
  account_id TEXT NOT NULL,
  local_id TEXT NOT NULL,
  server_id TEXT,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  sync_state TEXT NOT NULL,
  server_revision TEXT,
  updated_at_utc TEXT NOT NULL,
  PRIMARY KEY (account_id, local_id)
);

CREATE UNIQUE INDEX notes_account_server_id
  ON notes(account_id, server_id)
  WHERE server_id IS NOT NULL;

CREATE INDEX notes_account_updated
  ON notes(account_id, updated_at_utc DESC);
```

This assumes the database supports partial indexes; otherwise use an equivalent constraint/index strategy. Indexes speed reads that use them but cost storage and write work. Add them based on observed filters/orderings, then inspect query plans and representative data. Avoid indexing every field “just in case.”

Use a transaction when related writes must succeed or fail together: update the local note and enqueue its sync command; apply a batch of server changes and advance a cursor; or reconcile an acknowledgment and mark an outbox item delivered. Do not hold a database transaction open while waiting for the network.

## 4. Migrations: expand, backfill, contract

Schema migrations must support data already on devices, not only a clean install. A practical process:

1. Increase the schema version and write an ordered, deterministic migration.
2. Prefer additive/expand changes first (new nullable/defaulted field or table).
3. Backfill existing records in a bounded and restart-safe way when needed.
4. Ship code that can read old and new shapes during a rollout window if server/app versions overlap.
5. Remove old columns/paths only after usage and rollback policy allow it.
6. Test migration from each supported prior schema and verify row counts/data invariants.

Migration code should run transactionally when supported, but large migrations may need resumable chunks. Plan for process termination, storage exhaustion, corrupted data, device restore, and diagnostics. Do not assume app-store update means every database is exactly the previous release's latest schema.

Migration test fixtures should be real database files created by prior schema versions or a faithful schema/data setup. Testing only “fresh database opens” misses upgrade failures.

## 5. Offline write model and transactional outbox

A local-first mutation should atomically persist both the user-visible local state and the intent to synchronize. Otherwise the app can display a successful local edit that was never queued for delivery.

Illustrative outbox schema:

```sql
CREATE TABLE outbox (
  operation_id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  aggregate_type TEXT NOT NULL,
  aggregate_id TEXT NOT NULL,
  operation_type TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  base_revision TEXT,
  created_at_utc TEXT NOT NULL,
  state TEXT NOT NULL,
  attempt_count INTEGER NOT NULL DEFAULT 0,
  next_attempt_at_utc TEXT,
  lease_expires_at_utc TEXT,
  last_error_code TEXT
);

CREATE INDEX outbox_ready
  ON outbox(account_id, state, next_attempt_at_utc, created_at_utc);
```

For a local edit, one transaction should:

1. update/insert the local entity with a pending state;
2. create an outbox record with stable `operation_id`, `account_id`, target, intent, payload, base revision, and ordering metadata;
3. commit before reporting the local action as durably saved.

Use a stable idempotency/operation ID across retries. Do not store credentials or sensitive payloads in the outbox unless necessary and protected. Prefer typed/versioned payloads and define how old queued operations are decoded after an app upgrade.

### Outbox worker algorithm

```text
loop while policy allows work:
  transactionally claim one eligible operation for the active account
  mark it leased with an expiration and increment/record attempt metadata
  commit transaction

  send request outside the database transaction using operation_id as idempotency key

  if accepted:
    transactionally reconcile canonical server response
    mark operation delivered (or delete only after safe reconciliation)
    commit
  else if transient and retry-safe:
    transactionally clear/expire lease and schedule bounded retry with jitter
  else if conflict or permanent failure:
    persist actionable conflict/failure state for feature recovery
```

A lease recovers operations left “in flight” after process death. Keep the server request outside the transaction; never lock local storage across network latency. On restart, reclaim expired leases. If multiple workers/processes are possible, claim must be atomic in the database.

Do not mark delivered merely because bytes were sent. The server may have committed while the acknowledgment was lost. Retry with the same idempotency key or query/reconcile operation status. Exactly-once delivery is not guaranteed by the client queue; deduplication and server contract are required.

## 6. Pull sync, cursors, and atomic checkpoints

For server-to-client changes, the server should define cursor semantics, ordering scope, replay window, deletions/tombstones, and behavior if a cursor expires. A safe pull cycle:

1. Read the current cursor for the account/sync scope.
2. Fetch a bounded page of changes after that cursor.
3. Validate and map payloads.
4. In one local transaction, apply idempotent changes and store the returned next cursor.
5. Continue until caught up or a budget/lifecycle limit is reached.

Never advance the cursor before all corresponding changes commit. If the process dies before commit, refetching is safe only if applying events is idempotent. If the server returns a snapshot plus cursor, it must guarantee they represent a consistent point.

Deletions need tombstones or equivalent versioned deletion records; simply omitting deleted rows from a response cannot communicate deletion to an offline client. Define tombstone retention long enough for supported offline clients to observe them.

## 7. Conflict detection and resolution strategies

A conflict occurs when local and remote updates were based on different versions. Detect it using server revision/ETag/version tokens or explicit domain rules—not wall-clock timestamps unless the clock/ordering contract is trustworthy.

| Strategy | Suitable when | Risk |
|---|---|---|
| Server-wins | Server state must be canonical and local edits are disposable or easily retried | User work may appear lost unless explained/recovered |
| Client-wins | Narrow domain where local intent should override and data loss is acceptable | Can overwrite meaningful remote edits |
| Last-write-wins by server revision/time | Data is naturally replaceable and server ordering is authoritative | Loses concurrent edits; define timestamp precision/ties |
| Field-level merge | Independent fields can be merged without semantic conflict | Complexity and invalid combinations |
| Operation-based/domain merge | Operations are commutative or have domain-specific merge rules | Requires carefully designed operations and stronger backend support |
| User-visible resolution | Human judgment is necessary (documents, records, important edits) | More UX and persistence state; sync cannot silently finish |

Keep conflict state explicit and recoverable: preserve local draft, remote canonical version, base revision, and resolution options. Avoid silently replacing local text with remote text. For operations like increments, model the command (“increase by 1”) rather than stale full-object replacement if server semantics support it.

## 8. Cache invalidation and freshness boundaries

Persistent cache is not automatically the source of truth. For each query, define:

- cache key dimensions (account, filters, sort, locale, permission scope);
- freshness/stale policy and fetch-on-resume behavior;
- which mutation or realtime events invalidate/update it;
- whether stale data remains visible on refresh error;
- eviction/size limits and disk retention;
- logout/account-switch cleanup;
- reconciliation between optimistic local writes and server response.

Keep server-state cache separate conceptually from user-authored offline data and durable commands. A cached GET result can often be discarded/refetched; an unsynced user edit cannot.

## 9. Account isolation, logout, and recovery

Partition local rows, cache keys, cursors, and outbox items by account/tenant. Enforce the account filter in repository queries, not only widgets. On switch/logout:

1. stop or invalidate old account sync workers/subscriptions;
2. prevent in-flight old responses from mutating the new account's state;
3. define whether local data is cleared, retained encrypted, or available for reauthentication;
4. never send old outbox commands with the new user's token;
5. clear credential material with the secure-storage policy;
6. handle restore/relogin and pending old-account work explicitly.

Use a session/account generation to reject late async completions. A database transaction can scope local changes but cannot by itself prevent a response from an old session being applied later in memory.

## 10. Deterministic offline and migration testing

Build tests around injected storage, transport, clock, and sync scheduler. Avoid relying only on airplane mode or real sleeps.

### Unit/repository tests

- local mutation and outbox enqueue are atomic;
- duplicate operation acknowledgment is idempotent;
- transient failure schedules bounded retry; permanent failure becomes actionable;
- crash/restart with a live lease eventually retries after expiry;
- account switch cannot leak or send another account's pending commands;
- stale pull page cannot advance cursor or overwrite newer data;
- cursor and applied records commit atomically;
- conflict preserves local/remote versions and resolution intent;
- cache invalidation respects account/filter keys.

### Migration/integration tests

- migrate each supported old schema fixture to current;
- verify record counts, constraints, indexes, and representative values;
- simulate interruption/failure where the DB/tooling permits;
- exercise real storage adapter transaction behavior;
- test backup/restore or device migration if product supports it;
- run integration against a fake/server contract that can duplicate, delay, reorder, and reject operations.

A fake repository validates feature decisions; it does not prove SQLite locking, platform encryption, or production backend idempotency. Test the chosen database adapter and server contract at their respective boundaries.

## 11. Common failure patterns

- Updating local state and queueing the operation in separate non-transactional writes.
- Holding a transaction open while a network request waits.
- Marking commands successful on send instead of server acknowledgment/reconciliation.
- Generating a new idempotency key for each retry.
- Advancing a sync cursor before applying its page transactionally.
- Using device timestamps as the only conflict detector.
- Letting expired “in flight” outbox items remain stuck forever after process death.
- Sending queued work under a newly active account.
- Testing only a fresh schema or manually toggled airplane mode.
- Treating all local data as disposable cache and deleting unsynced user intent.

## 12. Interview questions with model answers

### Q1. How do you design an offline write?

**Answer:** I persist the user intent and local visible change atomically, assign a stable operation ID, then deliver through a durable outbox with bounded retry and server idempotency. I model pending/synced/conflict states and recover expired leases after process death. A send or timeout alone is not confirmation.

### Q2. What is the transactional outbox pattern?

**Answer:** It writes a domain change and a durable delivery record in the same local transaction, preventing the UI from claiming an edit is saved while the sync command was lost. A worker claims records, sends outside the transaction, and reconciles the server acknowledgment idempotently.

### Q3. How do you avoid data loss in migrations?

**Answer:** I version schemas, use expand/backfill/contract where rollout skew matters, test from supported prior database fixtures, and verify invariants/row counts. I plan for interrupted migrations and restore scenarios, and I avoid relying only on a fresh install test.

### Q4. How do you resolve conflicts?

**Answer:** I first detect using server revisions or domain operations, then choose a policy based on data semantics: server-wins, safe merge, operation merge, or user resolution. I preserve local drafts when overwriting would lose meaningful user work and never use unsynchronized device clocks casually.

### Q5. What account-switch hazards exist offline?

**Answer:** Cached rows, cursors, outbox commands, and late network results can cross session boundaries. I partition local identity by account, stop old workers, reject stale completions using session generation, and ensure queued commands are never sent with the next account's credentials.

### Q6. How do you test offline sync deterministically?

**Answer:** I inject transport, storage, clock, and scheduler. Tests force duplicate acknowledgments, crash/lease expiry, ordering, conflicts, migration versions, and account changes without real waits. Then I add integration tests for actual database transaction semantics and backend idempotency.

## 13. Exercises

1. Model a local-first notes table and outbox. Identify primary keys, indexes, account scope, operation ID, revision, and retry state.
2. Walk through a crash after the server commits but before the client receives the acknowledgment. Prove retry does not create a duplicate.
3. Design a pull cursor transaction and show what happens if the app crashes before commit and after commit.
4. Write a migration that adds a required field to an existing table while preserving old rows; define a safe backfill and rollback limitation.
5. Define conflict policies for a shopping-cart quantity, a user profile field, and a collaborative document.
6. Build deterministic tests for account switching with pending outbox records and a late completion from the prior account.

## Readiness checklist

- [ ] I can choose storage from query, durability, privacy, and migration requirements.
- [ ] I know which writes must share a transaction and why network waits stay outside it.
- [ ] I can explain outbox leasing, idempotency, retry, acknowledgment, and crash recovery.
- [ ] I can design pull cursors/tombstones and atomically apply changes with checkpoints.
- [ ] I can choose and justify conflict policy using domain semantics.
- [ ] I isolate caches, data, cursors, and pending commands by account.
- [ ] I test migration and sync failure cases with fake time/transport plus real adapter tests.

## References

- [SQLite transactions](https://www.sqlite.org/lang_transaction.html)
- [SQLite foreign keys](https://www.sqlite.org/foreignkeys.html)
- [SQLite query planner](https://www.sqlite.org/queryplanner.html)
- [Flutter persistence cookbook](https://docs.flutter.dev/cookbook/persistence)
- [Flutter offline-first support](https://docs.flutter.dev/app-architecture/design-patterns/offline-first)

## Related material

- [Persistence and offline-first design](../../08-persistence-and-offline-first.md)
- [Networking deep-dive series](README.md)
- [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md)
- [Realtime communication and synchronization](02-realtime-communication-and-sync.md)
- [Server state and query caching](../state-management/05-server-state-and-query-caching.md)
- [Security and privacy](../../12-security-and-privacy.md)
