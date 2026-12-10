# Deep Dive — Mobile Security and Privacy Case Studies

> **Goal:** Apply defensive security and privacy principles to real Flutter product flows: authentication, deep links, telemetry, dependencies, data retention, and incident response.
>
> **Scope:** This chapter is for designing, building, and operating applications you own or are authorized to assess. Security controls are system-wide: Flutter client safeguards support defense in depth, while authorization and trusted decisions remain on backend services.
>
> **Stability note:** OS secure-storage behavior, privacy/store requirements, identity SDKs, and regulatory obligations vary by platform, version, jurisdiction, and product. Confirm current platform guidance and involve security/privacy/legal specialists for sensitive or regulated data.

**Prerequisites:** [Security and privacy foundations](../../12-security-and-privacy.md), [HTTP lifecycle and resilience](../networking/01-http-lifecycle-and-resilience.md), [platform integration lab](../networking/05-platform-channel-and-plugin-integration.md), and [deep links](../../06-navigation-and-deep-linking.md).

## 1. Begin with assets and data flows

Before choosing a library or control, identify:

- **Assets:** credentials, personal data, messages, payment actions, uploaded files, device identifiers, business rules, and signing material.
- **Actors:** user, backend, app process, OS, third-party SDK, support/operations staff, and a lost/shared device.
- **Trust boundaries:** app-to-network, app-to-native/plugin, local database/secure storage, deep links/notifications, logs/analytics/crash reporting, and CI/build artifacts.
- **Lifecycle:** collection, use, transmission, storage, sharing, retention, deletion, and incident handling.
- **Failure scenarios:** stale/revoked session, malformed route, accidental logging, dependency advisory, account-switch race, backup restore, and notification on a lock screen.

A mobile app runs on a user-controlled device. Obfuscation, route guards, hidden UI, or embedded configuration cannot replace server authorization or protect a permanent privileged secret.

## 2. Case study A — Authentication and session expiry

### Requirements and failure cases

A signed-in user's access credential expires. Refresh can fail, rotate, or race with logout/account switching. Several requests can fail together. The app must not send one user's queued data under another user's credentials, loop forever on unauthorized responses, or expose tokens in logs.

### Design outline

1. Use an established identity/OAuth/OIDC implementation and provider guidance rather than inventing a credential protocol.
2. Persist only credentials that must survive process death, using platform-backed secure storage when appropriate. Keep short-lived access credentials in memory where feasible.
3. Treat client storage as risk reduction, not a guarantee against a compromised or unlocked device.
4. Coordinate refresh as a single in-flight operation. Replay an eligible protected request at most once; exclude refresh endpoints and non-replayable/non-idempotent requests unless server semantics allow replay.
5. Bind async work to a session generation/account ID. On logout/account switch, invalidate that generation, stop scoped workers, clear or partition account data, and reject late results.
6. If refresh is rejected/revoked, clear session material and move to signed-out state. Preserve only the minimal safe navigation intent needed to resume after sign-in.
7. Keep authorization enforcement on the server for every protected resource/action.

```text
signedOut -> authenticating -> active(sessionGeneration)
                                  |
                                  +-> refreshing (single-flight)
                                         | success -> active(new credentials)
                                         | failure/revoked -> signedOut
active -> logout/account switch -> invalidate generation, close scoped work
```

A request started in generation `g` must not mutate account state after the active generation changes. A late refresh result must not restore a logged-out session. See the [HTTP resilience lab](../networking/01-http-lifecycle-and-resilience.md) for concurrency and replay details.

### Secure-storage review questions

- What exact values must persist, and for how long?
- Which platform-backed mechanism/plugin supports every shipped target?
- What happens on backup/device migration, reinstall, lock-state changes, or key invalidation?
- Are access-control and accessibility settings compatible with the user flow?
- How are rotation, revocation, deletion, and account switching handled?
- Could logs, crash reports, clipboard, notifications, or debug tools expose the value?

Do not store broad user records in a keychain/keystore abstraction simply because it is called “secure storage.” Protect small secrets/keys; use a suitable database/file policy for other data.

## 3. Case study B — Deep links and notification routes

A deep link is untrusted input even when the app is registered for a verified web domain. Verification helps establish route ownership; it does not prove that the current user may access the requested record.

### Safe routing steps

1. Parse with a URI parser and allowlist the expected scheme, host, and route; reject malformed or unexpected destinations.
2. Parse parameters into typed values with length, format, and range checks.
3. Avoid arbitrary redirects. Map post-login return destinations to internal route identifiers or allowlisted paths, not arbitrary external URLs.
4. Require normal authentication and server authorization before showing protected content or performing an action.
5. Handle signed-out, expired-session, offline, not-found, revoked, and unauthorized outcomes without redirect loops.
6. Treat notification payloads as hints: validate, navigate to a safe route, then fetch canonical data.
7. Never perform an irreversible action solely because a link opened; require an appropriate confirmation and authorized, idempotent backend operation.

```dart
sealed class LinkResult {
  const LinkResult();
}

final class OpenOrder extends LinkResult {
  const OpenOrder(this.orderId);
  final String orderId;
}

final class InvalidLink extends LinkResult {
  const InvalidLink();
}

LinkResult parseIncomingLink(Uri uri) {
  if (uri.scheme != 'https' || uri.host != 'app.example.com') {
    return const InvalidLink();
  }

  final segments = uri.pathSegments;
  if (segments.length != 2 || segments[0] != 'orders') {
    return const InvalidLink();
  }

  final orderId = segments[1];
  if (orderId.isEmpty || orderId.length > 80) {
    return const InvalidLink();
  }

  return OpenOrder(orderId);
}
```

This parser maps a URI to an intent; it does not authorize or fetch the order. Host canonicalization, port/path behavior, encoded segments, and app-link configuration must match the deployed contract. Successful parsing is not proof of access.

## 4. Case study C — Privacy-safe logging and telemetry

A log that prints request options, full URIs, user models, or crash breadcrumbs can leak tokens and personal data even if the app never explicitly logs a password.

### Build telemetry from an allowlist

Prefer constructing a small event from approved fields instead of serializing an arbitrary object and trying to redact it afterward:

```text
Allowed example fields:
  event_name: bounded enum
  operation: normalized endpoint/feature name
  result_category: success | timeout | unavailable | rejected
  duration_ms: bounded numeric value
  app_version: release version
  correlation_id: opaque, short-lived identifier where policy permits

Never include by default:
  access/refresh tokens, cookies, authorization headers
  message contents, payment details, precise location
  full request/response bodies or unfiltered query strings
```

Use structured logging, field-level allowlists, access controls, sampling, and retention limits. Redaction should happen before data leaves the process, not only in a dashboard. Review crash breadcrumbs, URLs, exception messages, screenshots, and object snapshots as possible data channels. Verify emitted payloads in tests and staging; do not assume a logger's default scrubber knows product-sensitive fields.

## 5. Case study D — Dependency and native SDK review

A Flutter dependency can bring Dart code, Android/iOS native code, transitive dependencies, permissions, network endpoints, and build scripts. Review a dependency before adoption and during upgrades:

- Does it have an appropriate maintainer/release history, license, supported platforms, and compatible SDK range?
- What permissions, native SDKs, network calls, telemetry, or data access does it introduce?
- Is the dependency necessary, or can a smaller maintained alternative or platform API meet the need?
- Are advisories/known issues monitored, and who owns upgrades?
- Can the app build/test reproducibly from a clean checkout with pinned versions?
- How will the team respond if the maintainer or transitive dependency is compromised or abandoned?

Use lockfiles/constraints and approved dependency scanners. Triage findings based on affected version, reachable functionality, impact, available fix, and rollout risk. Do not blindly accept or suppress advisories. Keep exceptions documented with owner, expiry/review date, and mitigation. Never include credentials in package manager config committed to source.

## 6. Privacy lifecycle: collect less, keep it briefly, delete predictably

For each field/event/file, document purpose, lawful basis/consent where applicable, source, recipients, storage location, retention, user controls, deletion path, and owner. Collecting a value “in case it helps analytics later” creates risk and future deletion work.

A privacy lifecycle review asks:

1. **Collect:** Is the field necessary for a stated feature/product purpose?
2. **Use:** Is it used only for the explained purpose? Is access limited?
3. **Transmit/share:** Is the recipient approved and payload minimized?
4. **Store:** Is location/protection/backup appropriate for sensitivity?
5. **Retain:** What is the shortest practical retention? Is expiry enforced?
6. **Delete/export:** Can user/account deletion cover local cache, backups, logs, and processors as required?
7. **Change:** Does a new SDK, analytics event, or feature require consent/policy updates?

Jurisdiction-specific obligations require qualified review. Do not claim compliance based solely on a technical checklist.

## 7. Case study E — Threat model a protected order flow

**Assets:** account/session credentials, order details/address, payment operation, and notification content.

**Trust boundaries:** external URI/notification, Flutter app, secure/local storage, network, identity provider, order/payment backend, analytics/crash vendor.

**Defensive controls:**

- validate route shape and allowlist destination;
- authenticate and authorize every order fetch/action on the backend;
- do not put secrets or sensitive order contents in the URI or push payload;
- require user confirmation for high-impact actions;
- use an idempotency contract for retryable writes;
- redact logs and emit only approved event categories;
- partition/cache data by account and clear it on logout according to retention policy;
- observe safe failure categories and have a feature-disable/mitigation path.

**Residual risks:** compromised account/device, user-visible lock-screen content, outdated client, third-party SDK behavior, and backend authorization mistakes. Name owners and mitigations for residual risk; do not imply the client eliminates it.

A threat model is useful when it changes a design/control or records consciously accepted risk. It is not a one-time diagram that guarantees security.

## 8. Case study F — Incident response for exposed credentials or data

A mobile security incident can involve a leaked credential, sensitive telemetry, vulnerable native dependency, or unauthorized data exposure. Prepare before release:

1. Define severity, incident commander/security contact, decision authority, and escalation channel.
2. Contain safely: revoke/rotate affected credentials, disable risky server behavior/feature flag, pause rollout, or block affected operations where appropriate.
3. Preserve relevant evidence with access controls and privacy-aware retention; avoid copying sensitive data into ad hoc channels.
4. Determine affected versions/users/data categories and whether access actually occurred, coordinating with backend/security teams.
5. Follow legal, contractual, and regulatory notification timelines with privacy/legal leadership; do not improvise public claims.
6. Deploy a compatible server-side mitigation first when possible; mobile binary updates may take time and rollback can be constrained.
7. Communicate approved user guidance and support steps.
8. Verify remediation, monitor recurrence, document root cause/contributing conditions, and track corrective actions with owners/dates.

Do not destroy evidence, expose additional user data while investigating, or promise that a released mobile binary can be instantly withdrawn from all devices.

## 9. Security and privacy test strategy

- Unit-test URI parsing, route allowlists, error mapping, session generation guards, and redaction policies.
- Test logout/account switch while requests/refresh/outbox operations are pending.
- Verify actual serialized telemetry contains only approved fields using representative sensitive input.
- Test deep links in signed-out, expired, unauthorized, malformed, and offline states on target platforms.
- Review permission declarations and dependency diffs in CI/release review.
- Use approved security review tools and scopes; test only systems the organization owns or has authorized.
- Test deletion/retention workflows across local data, cache, files, and backend records according to policy.
- Keep security tests defensive and regression-focused; client checks complement backend authorization tests.

## 10. Common security/privacy mistakes

- Treating route guards, obfuscation, or a client-side role check as authorization.
- Persisting refresh tokens or personal data in ordinary preferences without a threat-model decision.
- Allowing a late refresh/request from a previous account to update the current session.
- Accepting arbitrary external redirect URLs after sign-in.
- Putting sensitive values in URLs, analytics, crash breadcrumbs, or notification previews.
- Logging whole objects and hoping a generic redaction layer finds every secret.
- Keeping personal data indefinitely because deletion was not designed.
- Adding dependencies without reviewing transitive/native behavior and permissions.
- Assuming a successful scanner run proves the app is secure or privacy-compliant.
- Designing an incident process only after a production disclosure.

## 11. Interview questions with model answers

### Q1. Where should authorization happen in a Flutter application?

**Answer:** The backend must authorize each protected request/action. Client route guards and hidden controls improve UX but cannot be trusted as a security boundary. I validate inputs client-side too, but server-side identity, ownership, and policy remain authoritative.

### Q2. What do you do when a deep link targets protected content for a signed-out user?

**Answer:** I parse and validate the URI, retain only a safe internal route intent, complete sign-in, then fetch the resource through normal authorization. I handle expiry, denial, not-found, and offline outcomes without open redirects or redirect loops. A link is not a grant of access.

### Q3. How do you keep crash and analytics data private?

**Answer:** I design events from allowlisted fields, normalize endpoint names, redact before transmission, restrict access, set retention, and inspect actual emitted payloads including breadcrumbs and URLs. I avoid raw bodies and credentials by default.

### Q4. How do you handle logout during token refresh?

**Answer:** I invalidate a session generation, cancel/close account-scoped work, clear credentials/caches according to policy, and reject late completions from the old generation. A late refresh cannot reinstall a session after logout or switch accounts.

### Q5. How do you triage a vulnerable dependency?

**Answer:** I identify affected versions and code paths, impact and exploit preconditions, transitive/native scope, available fix, and rollout compatibility. I update and test when possible; otherwise record a mitigation, owner, and review/expiry date. I do not suppress it without a decision.

### Q6. What does a mobile incident plan need?

**Answer:** Clear roles/escalation, containment controls such as credential revocation/feature disable, evidence handling, impact assessment, privacy/legal notification decisions, compatible release/server mitigation, user communication, monitoring, and post-incident corrective ownership.

## 12. Exercises

1. Threat-model an order deep link from notification tap through auth redirect and backend fetch. List assets, boundaries, abuse/failure cases, controls, and residual risk.
2. Design session-generation behavior for logout while refresh and an offline command are in flight.
3. Create an allowlisted telemetry schema for checkout failures and test that credentials, addresses, and payment data are excluded.
4. Review a hypothetical new Flutter plugin: permissions, native code, network behavior, transitive dependencies, platform coverage, and maintenance risks.
5. Map one personal-data field across collection, use, storage, sharing, retention, and deletion; name an owner at each boundary.
6. Write an incident runbook outline for a credential rotation event or accidental sensitive log exposure, including safe containment and communications owners.

## Readiness checklist

- [ ] I can draw trust boundaries and data lifecycle for a mobile feature.
- [ ] I keep authorization server-side and treat client input/deep links as untrusted.
- [ ] I can explain secure-storage boundaries, token refresh, session invalidation, and account-switch races.
- [ ] I build telemetry from approved fields and inspect actual emitted payloads.
- [ ] I review transitive/native dependency behavior and manage security exceptions with ownership.
- [ ] I define collection purpose, retention, deletion, and user controls for sensitive data.
- [ ] I can describe a calm, authorized incident response and compatible mitigation plan.

## References

- [OWASP MASVS](https://mas.owasp.org/MASVS/)
- [OWASP Mobile Application Security Testing Guide](https://mas.owasp.org/MASTG/)
- [Flutter security and privacy foundations](../../12-security-and-privacy.md)
- [Android security best practices](https://developer.android.com/privacy-and-security/security-best-practices)
- [Apple security overview](https://support.apple.com/guide/security/welcome/web)
- [Dart pub package security](https://dart.dev/tools/pub/security)
- [Flutter deep linking](https://docs.flutter.dev/ui/navigation/deep-linking)

## Related material

- [Mobile production deep-dive series](README.md)
- [Security and privacy foundations](../../12-security-and-privacy.md)
- [Navigation and deep linking](../../06-navigation-and-deep-linking.md)
- [HTTP lifecycle and resilience](../networking/01-http-lifecycle-and-resilience.md)
- [Persistence and synchronization](../networking/06-persistence-and-sync-lab.md)
- [Platform channel and plugin integration](../networking/05-platform-channel-and-plugin-integration.md)
