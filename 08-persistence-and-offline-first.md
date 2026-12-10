# 08 — Persistence and Offline-First Design

> **Goal:** Choose storage by data semantics, preserve useful behavior without connectivity, and synchronize safely when the network returns.

## 1. Start with data requirements

For every persisted value, ask:

- Is it a preference, credential, cache, document, queue, or source-of-truth record?
- Must it survive process death, app updates, or device migration?
- Is it sensitive? How long may it remain stored?
- Does the feature need offline reads, offline writes, or both?
- How large is the data, how is it queried, and what migration guarantees are required?
- Can the user have multiple accounts on one device?

Do not choose storage by habit. Preferences are not a database, secure key storage is not general-purpose document storage, and a cache is not automatically durable data.

## 2. Storage categories

| Need                            | Typical option                                          | Key considerations                                                                  |
| ------------------------------- | ------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| Small non-sensitive preferences | Shared preferences/key-value package                    | Simple values; not for transactional or relational data.                            |
| Structured/queryable local data | SQLite-backed database or an appropriate local database | Schema, indexes, transactions, migrations, concurrency, and query patterns.         |
| Sensitive small secrets/tokens  | Platform-backed secure storage                          | Keychain/Keystore behavior, backup rules, access control, and platform limitations. |
| Temporary cache                 | Memory/disk cache or database cache tables              | Eviction, freshness, invalidation, and privacy.                                     |
| Large files/media               | File storage with metadata index                        | Download lifecycle, partial files, cleanup, and storage availability.               |

Exact package suitability depends on platform targets, maintenance, encryption expectations, and team constraints. Secure storage does not eliminate the need to manage token lifecycle or server authorization.

## 3. Repository as a data boundary

A repository can present a stable API to the feature while deciding whether data comes from memory, local storage, or the network.

```dart
abstract interface class NotesRepository {
  Stream<List<Note>> watchNotes();
  Future<void> saveNote(Note note);
  Future<void> syncPendingChanges();
}
```

The UI should not need to know whether a value was read from disk or fetched remotely unless freshness is part of the UX. Keep policies explicit: cache-first, network-first, stale-while-revalidate, or local-first are different behaviors, not interchangeable slogans.

## 4. Offline reads and writes

Offline reads are often implemented by rendering local data immediately, then refreshing from the network. Offline writes require more policy:

1. Persist the user's intent locally in a transaction.
2. Mark it pending with a stable operation/client ID and metadata.
3. Update the UI from local state so the action is visible immediately.
4. Attempt synchronization when connectivity and app policy permit.
5. Mark accepted changes as synced, or represent conflict/failure for recovery.
6. Retry only according to safe, bounded rules.

Connectivity APIs report network availability, not guaranteed internet access or backend health. Treat the actual request result as authoritative and handle captive portals, DNS failures, and intermittent service.

## 5. Synchronization and conflict resolution

A sync design needs a contract with the server. Define operation identity, ordering, acknowledgments, idempotency, versioning, and conflict policy. Common conflict strategies include:

- server-wins,
- client-wins (only where the product accepts data loss risk),
- last-write-wins with trustworthy/versioned timestamps,
- field-level merge,
- user-visible conflict resolution.

Do not select “last write wins” casually: device clocks can be wrong, and concurrent edits may be meaningful. Use server versions/ETags or explicit revision IDs when available. Make sync idempotent so retrying after a lost acknowledgment does not duplicate effects.

A transactional outbox stores local mutations and their delivery state together. It can prevent an app from showing a local edit that was never durably queued. For more complex data, design ordering, compaction, tombstones/deletes, and schema evolution explicitly.

## 6. Migrations and data integrity

Local schema changes need versioned migrations. Test upgrades from representative older schemas, not only fresh installs. Migrations should preserve user data, be safe to retry where feasible, and fail with actionable diagnostics. Backups and restores can introduce older data after an app update; account for that if the product supports them.

Use database transactions for related changes that must remain consistent. Add constraints/indexes based on query patterns and inspect actual performance as data grows.

## 7. Account isolation, privacy, and cleanup

When users sign out or switch accounts, decide what happens to cached and pending data. Partition records by account, prevent one user's content appearing in another session, and clear or retain data according to product policy. Never assume obscuring the UI is sufficient protection for persisted sensitive data.

Collect only data that is needed, define retention, and avoid writing secrets into ordinary preferences or logs. The dedicated security chapter will cover storage threat models and token handling in more depth.

## 8. Testing offline behavior

Use deterministic fake repositories and storage adapters to test:

- first launch with empty storage,
- cached reads while network refresh fails,
- offline create/update/delete,
- retry and duplicate acknowledgment,
- account changes,
- migration from old schemas,
- conflicts and user recovery,
- cleanup and storage exhaustion behavior.

Do not rely only on manually toggling airplane mode; unit/integration tests should control outcomes and ordering.

## 9. Interview questions

### Q1. How do you choose local storage?

**Answer:** I classify the data and requirements first—size, query patterns, durability, sensitivity, migration, and offline needs. Preferences fit small settings, secure storage fits small secrets, and structured/queryable offline records usually need a database. I verify platform behavior and maintenance before choosing a package.

### Q2. Does a connectivity check prove the API is reachable?

**Answer:** No. It indicates a network interface or connectivity state, not end-to-end reachability or backend health. The request result is authoritative, and the app should handle failure regardless of connectivity signals.

### Q3. How would you support offline edits?

**Answer:** Persist the intent transactionally with a stable operation ID, show local state, then sync with idempotent requests and explicit acknowledgment. I define ordering and conflict policy with the backend and make pending, failed, and conflict states recoverable.

### Q4. How do you handle schema changes?

**Answer:** Version the local schema, write explicit migrations, and test upgrades from older real schemas. I preserve data, use transactions where appropriate, and plan diagnostics/recovery for migration failures.

## 10. Exercises and checklist

1. Choose storage for preferences, auth tokens, a searchable offline catalog, and downloaded images. Explain each trade-off.
2. Design an outbox for offline note edits with idempotent sync and a conflict policy.
3. Write a test matrix for account switching and cache isolation.
4. Plan a schema migration that adds a required field to an existing table without losing old records.
5. [ ] Identify source of truth. [ ] Define freshness and invalidation. [ ] Plan offline writes and conflicts. [ ] Version migrations. [ ] Isolate accounts and sensitive data. [ ] Test retry and duplicate delivery.

## Related material

- [Networking, serialization, and caching](07-networking-serialization-and-caching.md)
- [State management and data flow](05-state-management-and-data-flow.md)
- [Security and privacy](12-security-and-privacy.md)
