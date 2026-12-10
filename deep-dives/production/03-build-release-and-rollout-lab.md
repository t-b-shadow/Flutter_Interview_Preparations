# Deep Dive — Flutter Build, Release, and Rollout Lab

> **Goal:** Produce traceable Flutter artifacts, protect signing and CI trust boundaries, roll changes out safely, and recover when a mobile binary cannot be immediately rolled back.
>
> **Stability note:** Store policies, signing workflows, Flutter build flags, native toolchains, and rollout controls vary by platform and SDK. Treat commands as examples, pin the actual toolchain, and verify current Android/iOS store and organization requirements.

**Prerequisites:** [Build, release, and DevOps foundations](../../13-build-release-and-devops.md), [security/privacy case studies](02-security-and-privacy-case-studies.md), [platform compatibility](01-lifecycle-process-death-and-compatibility.md), and [code quality and CI](../architecture/05-code-quality-review-and-ci.md).

## 1. Treat a release as a traceable artifact

A release is more than `flutter build`. For every artifact, be able to answer:

- Which source revision/tag and reviewed change produced it?
- Which Flutter/Dart SDK, native toolchains, lockfiles, generators, and build configuration were used?
- Which flavor/environment and app identifiers are embedded?
- Which signing identity/package profile signed it, and who/what had access?
- Which tests, analyses, scans, approvals, and device checks passed?
- Where is the artifact stored, who can publish it, and how is integrity verified?

Keep a release record linking source revision, build number, environment/flavor, toolchain versions, dependency lock state, artifact digest, signing identity reference (not secret), CI run, approvals, and release notes. Preserve artifact provenance according to organizational policy. A reproducible build is valuable even when native/store signing means byte-for-byte reproduction needs special handling.

## 2. Environments, flavors, and configuration

Development, staging, and production should be explicit, distinguishable, and difficult to confuse. Platform flavors integrate with Android product flavors and iOS schemes/configurations; exact setup is native-project-specific.

For each flavor, review:

- application/bundle identifier and display name;
- backend/service endpoints and public environment selector;
- app icon, deep-link/app-link associations, push configuration, entitlements and permissions;
- analytics/crash environment tags and data handling;
- signing/profile choice and distribution channel;
- whether test builds are prevented from contacting production or using real user data.

Build-time values such as `--dart-define` are extractable from the shipped client. Use them for public, non-sensitive configuration—not passwords, private API keys, signing material, or server credentials. Fail closed when a production build has a staging endpoint or a test build can accidentally perform production mutations.

Illustrative command shape only (requires correctly configured native flavors/schemes):

```sh
flutter build appbundle --release --flavor production
flutter build ipa --release --flavor production
```

Validate actual flags, scheme names, signing, and output paths for the pinned Flutter version and project; commands alone do not configure a flavor.

## 3. Signing and CI trust boundaries

Signing keys/certificates and release credentials can publish malicious or impersonated apps. Treat them as high-value production secrets.

- Store secrets in protected CI secret systems or managed signing services; never commit them, print them, or bake them into app assets.
- Separate untrusted pull-request checks from protected release jobs. Fork/untrusted contributions must not gain signing or publishing credentials.
- Use least-privilege service identities, protected branches/environments, required approvals, audit logs, and controlled release tags.
- Limit which job can access signing material; do not expose secrets to dependency install/build scripts that do not need them.
- Avoid caching credential files or signing state in shared/untrusted caches.
- Define backup, rotation/revocation, access review, and incident procedures before a key issue occurs.
- Keep signing identity references in the release record, not secret values.

Signing configuration differs between Android and iOS and between store, enterprise, and internal distribution. Document ownership and recovery with the release team; avoid copying raw signing procedures/secrets into broadly readable docs.

## 4. Versioning and compatibility windows

Mobile clients remain installed at different versions. Store rollout is gradual; some users stay offline or delay updates. Backend and local-data changes must account for supported old clients.

- Keep user-visible version/build numbers consistent with store rules; build numbers must advance appropriately for each platform/distribution policy.
- Track minimum supported app version and use server compatibility policy deliberately; forced upgrades need a safe explanation and fallback when store/network is unavailable.
- Prefer additive API changes and staged deprecations; do not remove a field/endpoint still used by active supported binaries.
- Plan local database migrations for installed users, backups/restores, interrupted upgrade, and rollback limitations.
- When a client/server schema change spans releases, support old and new shapes during the overlap or use explicit capability/version negotiation.
- Test upgrade paths from supported older app/database versions, not just fresh installs.

A server can often roll back independently, but a client release may have already written data under a new schema. Design data/API migration order so server and client changes remain compatible during deployment and mitigation.

## 5. Build and verify in trust stages

A robust pipeline separates untrusted validation from release authority:

```text
pull request:
  format -> analyze -> tests -> generated-code check -> non-signing builds

protected release candidate:
  pinned toolchain -> full required tests -> platform builds -> provenance
  -> protected signing -> artifact verification -> approval

rollout:
  internal/beta -> limited exposure -> monitored expansion -> full availability
```

Artifact verification should cover:

- install/startup and correct environment endpoint;
- app identifiers, deep links, notifications, permissions, and entitlement configuration;
- authentication/session and critical user flows;
- crash/performance telemetry tags and absence of debug-only behavior;
- upgrade from supported prior version and local database migration;
- artifact signature/metadata and expected digest/provenance.

Use release/profile-equivalent behavior for performance checks. Never use production credentials or real user data in routine test jobs. Keep build logs free of secrets and collect useful artifacts (test results, symbols where policy permits, build metadata).

## 6. Feature flags and remote configuration

A feature flag can reduce deployment risk by separating app availability from exposure, but it introduces operational state and compatibility branches.

Each flag needs:

- named owner and product/technical purpose;
- safe default if the config service is unavailable or malformed;
- targeting rules that do not leak sensitive data or become authorization;
- rollout and kill-switch procedure with access control/audit;
- testing for both enabled and disabled paths, including mixed-version behavior;
- expiry/review date and cleanup plan.

Flags are not access control. A client binary may contain both code paths, so the backend must still enforce authorization and protect data. Do not remotely disable a security check or enable an unreviewed destructive path. Validate config schema/ranges and define last-known-good vs safe-default behavior based on feature risk.

## 7. Staged rollout and release health

A staged rollout limits initial exposure where platform/store capabilities support it. Define rollout gates before publication, not during an incident.

### Release decision loop

1. **Baseline:** record pre-release crash-free sessions/users, startup/frame performance, request error rate, and relevant conversion/completion signals.
2. **Canary/internal:** validate install, startup, auth, high-risk integrations, migration, and telemetry in a limited cohort.
3. **Small exposure:** expand to a small eligible population; account for delayed store availability and small sample sizes.
4. **Observe:** compare release cohort with baseline/control, segment by app version/OS/device/network where privacy policy permits, and inspect absolute user impact as well as rates.
5. **Gate:** expand, hold, or pause based on predeclared guardrails and confidence/sample volume.
6. **After full rollout:** monitor delayed failures, backend compatibility, support contacts, and older client cohorts.

Signals can include crash/ANR rate (platform-specific), startup/jank regression, critical API failures, login/checkout completion, migration failures, and support ticket trends. Avoid overreacting to noisy tiny cohorts; also do not wait for statistical certainty when a severe user-impact/security signal is clear. Set owners and decision authority.

## 8. When binary rollback is unavailable

Stores may not support immediate downgrade, and users update at different times. Recovery is therefore a layered plan:

1. Pause/stop staged rollout where store controls allow.
2. Disable the risky feature via a tested, safe server-side flag/config if the client honors it and doing so does not weaken security.
3. Mitigate at the backend: preserve old API fields/behavior, reject unsafe commands safely, or route to a compatible implementation.
4. Protect data: stop destructive migrations/writes if possible, reconcile partial operations, and retain a recovery path.
5. Communicate user guidance/support steps and publish a fixed compatible binary.
6. Monitor both fixed and old versions; remove temporary flags/compatibility only after supported clients have migrated.

A kill switch cannot repair a client crash that happens before remote config loads, and it cannot retract code/data already on device. Design critical paths to start in a safe state without remote config. Never use a flag as a substitute for a secure server policy.

## 9. Case study — New checkout flow with a local schema change

**Change:** A new checkout flow stores an extra local field and calls a new backend operation. Existing app versions remain active; rollout is gradual; the new code may cause elevated failures.

**Safer rollout plan:**

1. Deploy backend support for both old and new request shapes; keep old operation behavior available.
2. Ship a client release with the new local field optional/defaulted and migration tested from every supported database version.
3. Gate exposure behind an owner-controlled flag with a safe off default; verify both code paths.
4. Release to internal/beta devices, then a limited cohort; verify telemetry, checkout completion, crash rate, and migration success.
5. Expand only when guardrails pass. If failures rise, pause rollout and turn off the feature while preserving old API behavior and user cart data.
6. Ship a corrected client if necessary; maintain compatibility until old supported clients are retired.
7. Remove the flag and obsolete backend/client code only after usage data, release policy, and migration status permit.

**Key trade-off:** The compatibility window costs backend/code complexity temporarily but is safer than requiring all users to update before a server deployment.

## 10. Release checklist and ownership

### Before build

- [ ] Change scope, migration/API compatibility, and feature-flag plan reviewed.
- [ ] Toolchain, lockfile, generated outputs, and environment config pinned/verified.
- [ ] Required analysis/tests/builds pass on clean CI.
- [ ] Permissions/privacy declarations and dependency changes reviewed.

### Before signing/publishing

- [ ] Protected release job and approvals used; secrets not exposed to untrusted jobs.
- [ ] Artifact provenance, digest, version/build number, flavor, and signing identity recorded.
- [ ] Install/startup, environment, critical flows, links, permissions, migration, and telemetry verified.
- [ ] Rollout cohort, health guardrails, pause authority, and incident contacts documented.

### After release

- [ ] Monitor release-specific crash, performance, API, and product signals.
- [ ] Expand/pause decisions recorded with owner and evidence.
- [ ] Compatibility/flags/deprecations have expiry/review dates.
- [ ] Rollout notes, issues, and follow-up debt are captured.

## 11. Interview questions with model answers

### Q1. How do you keep staging and production builds from being confused?

**Answer:** I make flavor-specific identifiers, names, endpoints, entitlements, service config, and telemetry explicit, then verify the final artifact—not just the build command. CI checks that production cannot target staging and test builds cannot mutate production. Public build defines are never secrets.

### Q2. How do you protect signing credentials in CI?

**Answer:** I isolate signing to protected release jobs/environments, restrict and audit access, keep untrusted PRs credential-free, avoid secret-bearing caches/logs, and define rotation/revocation. The artifact record identifies the signing identity without exposing key material.

### Q3. What is artifact provenance?

**Answer:** Evidence linking a binary to source revision, toolchain, dependencies/configuration, CI run, approvals, signing identity reference, and digest. It lets the organization verify what was built, how, and whether the released artifact is the reviewed one.

### Q4. How do you roll back a mobile feature?

**Answer:** First pause store rollout where possible, then use a tested safe server-side flag or backend compatibility mitigation. Protect user data and old-client behavior, communicate support steps, and ship a fix. Since binary downgrade/adoption is constrained, I plan compatibility and kill-switch behavior before release.

### Q5. What should a feature flag have?

**Answer:** Owner, purpose, safe default, targeting/authorization boundaries, audit/access control, both-path tests, kill-switch procedure, and expiry/removal plan. A flag is not authorization and cannot repair failures that occur before remote config loads.

### Q6. How do you determine whether to expand a staged rollout?

**Answer:** I compare predefined crash/performance/API/product guardrails against baseline/control with adequate cohort volume, segmenting for platform/version where appropriate. I assign a decision owner and pause threshold in advance, while allowing immediate pause for severe impact/security signals.

### Q7. Why do backend and app releases need compatibility windows?

**Answer:** App adoption is gradual and older clients remain active; the backend may deploy first. I use additive changes, staged deprecations/capability checks, migration compatibility, and telemetry for supported versions so neither rollout assumes all users upgrade together.

## 12. Exercises

1. Draft a CI trust-boundary diagram showing which jobs can access signing, store publishing, and production credentials.
2. Create a release provenance record schema and specify which values are public metadata versus protected secrets.
3. Plan a staged rollout for a feature that changes both local schema and API requests; define pause guardrails and old-client support.
4. Simulate a crash-rate increase after 5% rollout. Choose pause/flag/backend actions and define what user data must be preserved.
5. Audit a feature flag for safe defaults, authorization confusion, offline behavior, both-path tests, and removal date.
6. Build a flavor matrix for Android/iOS with identifiers, endpoints, entitlements, signing, telemetry environment, and artifact smoke tests.

## Readiness checklist

- [ ] I can trace an artifact to source, toolchain, config, tests, signing identity, and digest.
- [ ] I isolate signing/release secrets from untrusted CI jobs and logs.
- [ ] I validate the final flavor-specific artifact, not just the build command.
- [ ] I plan backend/API/local-schema compatibility across gradual app adoption.
- [ ] I define flag owners, safe defaults, rollout controls, and expiry.
- [ ] I set release-health baselines and pause thresholds before staged rollout.
- [ ] I have a mitigation plan that works when a binary rollback is unavailable.

## References

- [Flutter deployment](https://docs.flutter.dev/deployment)
- [Android app signing](https://developer.android.com/studio/publish/app-signing)
- [Apple code signing](https://developer.apple.com/support/code-signing/)
- [Android staged rollouts](https://support.google.com/googleplay/android-developer/answer/6346149)
- [Apple phased release](https://developer.apple.com/help/app-store-connect/update-your-app/release-a-version-update-in-phases/)
- [SLSA provenance concepts](https://slsa.dev/spec/v1.0/provenance)
- [Flutter flavors and launch configuration](https://docs.flutter.dev/deployment/flavors)

## Related material

- [Mobile production deep-dive series](README.md)
- [Build, release, and DevOps foundations](../../13-build-release-and-devops.md)
- [Security and privacy case studies](02-security-and-privacy-case-studies.md)
- [Lifecycle and platform compatibility](01-lifecycle-process-death-and-compatibility.md)
- [Code quality, review, and CI](../architecture/05-code-quality-review-and-ci.md)
- [Observability and operations](../../14-observability-debugging-and-operations.md)
