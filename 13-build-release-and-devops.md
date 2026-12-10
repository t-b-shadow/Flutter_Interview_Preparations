# 13 — Build, Release, and DevOps

> **Goal:** Produce trustworthy Flutter artifacts repeatedly, manage environment/signing differences safely, and release changes with a controlled recovery plan.

## 1. Build modes and artifacts

Flutter commonly distinguishes debug, profile, and release modes. Debug supports development diagnostics; profile is intended for performance analysis with behavior closer to release; release is optimized for distribution. Confirm the exact command and target for each platform and test the final release artifact, not only debug builds.

A release process should make it clear which source revision, SDK/toolchain, dependencies, configuration, and signing identity produced an artifact. Keep build instructions reproducible and maintain a software bill of materials/dependency inventory where organizational policy requires it.

## 2. Environments and flavors

Separate development, staging, and production endpoints/configuration. Flutter flavor mechanisms integrate with Android product flavors and iOS schemes/configurations; exact setup is platform-specific. Keep application identifiers, display names, entitlements, service configuration, and backend endpoints explicit per environment.

Build-time configuration (including `--dart-define`) can select public environment values, but is not secret storage. Do not embed privileged credentials. Validate that a production build cannot accidentally point at a development backend, and that test builds cannot send real user data.

## 3. Versioning and compatibility

Use an intentional user-visible version and monotonically increasing build number consistent with store/platform requirements. Keep API and local database changes backward compatible where older mobile clients remain active. Mobile users do not all upgrade immediately; backend rollout should account for supported client versions, feature flags, and deprecation windows.

## 4. Signing and CI security

Signing credentials and certificates are high-value assets. Store them in protected CI secret systems or managed signing services, limit access, audit use, rotate according to policy, and never place private material in source control or build logs. Use least privilege for CI tokens and separate release approval from routine test permissions where appropriate.

A typical pipeline may:

1. check out a pinned revision and install the required SDK/toolchain;
2. resolve dependencies reproducibly;
3. format-check and analyze;
4. run unit/widget tests and targeted integration tests;
5. build required platform artifacts;
6. sign/package through a protected release job;
7. upload artifacts and provenance/metadata;
8. publish only after required reviews and approvals.

Cache dependencies carefully; avoid caching credentials or allowing untrusted pull-request jobs to access release secrets. Keep logs free of secret values.

## 5. Store delivery and staged rollout

App-store review and policies differ. Prepare privacy declarations, permission rationale, screenshots, release notes, and support plans. Use internal/beta testing before broad rollout. A staged percentage rollout can limit impact, but define health signals and a pause threshold before launching.

Mobile rollback is constrained: stores may not permit downgrades and adoption is gradual. Recovery often means halting rollout, using server-side feature flags/configuration to disable a risky behavior, or shipping a fixed version. Design API changes so currently supported clients continue to function.

## 6. Feature flags and remote configuration

Flags can decouple deploy from release and support gradual exposure, but they introduce operational state. Assign an owner, expiry/review date, safe default, targeting policy, and kill-switch procedure. Do not use a flag as authorization or to hide sensitive data from a client that already has it.

Test both enabled and disabled paths and avoid permanent accumulation of obsolete branches. Remote configuration should be validated, versioned where necessary, and have a safe fallback when unavailable.

## 7. Reproducibility and release verification

Record the Flutter/Dart version, native toolchain, lockfile, build flavor, commit, and signing identity used. Verify artifact install/startup, critical flows, deep links, permissions, crash reporting, and environment endpoints on representative devices. Compare release behavior and performance with expectations. Have a documented owner for store submission and post-release monitoring.

## 8. Interview questions

### Q1. What belongs in `--dart-define`?

**Answer:** Public, non-sensitive build configuration such as an environment selector or non-privileged endpoint value. It can be extracted from the client, so it must not contain private keys or server credentials.

### Q2. How do you safely release a mobile feature?

**Answer:** Build a reproducible signed artifact, validate it in internal testing, release gradually where supported, monitor defined health signals, and have a pause/mitigation plan. Because app rollback and adoption are constrained, I also ensure backend/API compatibility and server-side mitigations.

### Q3. How do you protect signing material in CI?

**Answer:** Use restricted secret storage or managed signing, least-privilege access, approval boundaries, audit logs, and rotation. Untrusted jobs should not have access, and secrets must not appear in source, artifacts, or logs.

### Q4. Why do mobile API changes need compatibility windows?

**Answer:** Users update at different times and store rollout is gradual; older clients may remain active. I use additive changes and explicit deprecation/version policies, and coordinate server behavior with minimum supported app versions.

## 9. Exercises and checklist

1. Draw a CI/CD workflow from pull request to staged production rollout; identify which jobs have signing credentials.
2. Define environment configuration and prove production artifacts cannot accidentally target staging.
3. Write a release pause/mitigation plan for a crash increase after rollout.
4. [ ] Pin toolchain/dependencies. [ ] Separate public config from secrets. [ ] Protect signing. [ ] Validate final artifacts. [ ] Define rollout metrics and mitigation. [ ] Preserve backend compatibility.

## Related material

- [Security and privacy](12-security-and-privacy.md)
- [Observability and operations](14-observability-debugging-and-operations.md)
- [Testing and quality engineering](10-testing-and-quality-engineering.md)
- [Tagged release and operations interview questions](practice/interviews/10-release-and-operations.md)
