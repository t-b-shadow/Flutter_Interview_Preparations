# Interview Collection 09 — Security and Privacy

> **Practice rule:** Describe the asset, trust boundary, likely failure or misuse, control, and residual risk. A Flutter client runs on a user-controlled device; client safeguards are defense in depth, while authorization and trusted decisions must be enforced by backend systems. Use approved, defensive practices for applications you own or are authorized to assess.

## SEC-001 — Threat-model a Flutter feature

**Tags:** `security` `threat-modeling` `beginner`
**Expected depth:** 4 minutes
**Related:** [Security and privacy foundations](../../12-security-and-privacy.md), [security/privacy case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** How do you begin a security review for a new mobile feature?

**Concise answer:** Identify assets and data flows, actors, trust boundaries, likely failure/abuse scenarios, impact and likelihood, then select proportionate controls and record residual risks and owners. Include the device, backend, network, local storage, plugins/SDKs, logs, CI, and support workflows—not just the widget code.

**Example:** For profile photo upload, map the image from picker/camera through local temp storage, upload transport, backend processing, CDN/cache, telemetry, and deletion lifecycle; consider account authorization, unintended exposure, retention, and failed-upload cleanup.

**Trade-off / misconception:** Threat modeling is not a one-time checklist or proof that an app is secure. Revisit it when data, trust boundaries, dependencies, or business impact change.

**Follow-up:** How would you prioritize mitigations when delivery time is constrained?

## SEC-002 — What can and cannot be trusted in a mobile client?

**Tags:** `security` `client-boundary` `beginner`
**Expected depth:** 3 minutes
**Related:** [Threat modeling](../../12-security-and-privacy.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** Why is a Flutter client considered a user-controlled environment?

**Concise answer:** The binary and runtime operate on a device the app team does not control. Users can inspect app contents, alter local state, change the environment, or run older versions. Client validation and obfuscation can improve resilience but cannot be the sole enforcement for secrets, authorization, payment decisions, or business rules.

**Example:** Hide an admin action in the UI for usability, but have the backend independently verify the caller's role for every admin endpoint.

**Trade-off / misconception:** “It is written in Dart” or “the app is obfuscated” does not make embedded values secret or client checks authoritative.

**Follow-up:** Which checks are still valuable on the client even though they are not security boundaries?

## SEC-003 — Can an API key or secret be hidden in a Flutter app?

**Tags:** `security` `secrets` `beginner`
**Expected depth:** 3 minutes
**Related:** [Secrets and configuration](../../12-security-and-privacy.md), [dependency and security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** How do you handle credentials or keys required by a distributed mobile client?

**Concise answer:** Do not embed privileged server credentials, private signing keys, or long-lived unrestricted secrets. Client configuration is extractable. Use a backend for privileged operations or issue scoped, short-lived credentials designed for a public client, with rotation and abuse monitoring as appropriate.

**Example:** The app calls an authenticated backend endpoint to perform a privileged operation; the backend checks user/session authorization and uses its server-side credential without exposing that credential in the binary.

**Trade-off / misconception:** Build-time defines, assets, obfuscation, and native constants are not secret storage. Some public identifiers are expected in clients, but their permissions and abuse controls must reflect that.

**Follow-up:** What would you do if a vendor SDK requires an application identifier in the client?

## SEC-004 — Authentication versus authorization

**Tags:** `security` `identity` `beginner`
**Expected depth:** 3 minutes
**Related:** [Authentication and authorization](../../12-security-and-privacy.md)

**Question:** Explain authentication and authorization in a mobile architecture.

**Concise answer:** Authentication establishes an identity/session; authorization determines whether that identity may access a resource or perform an action. The client can guide navigation and hide unavailable actions, but a trusted backend must enforce authorization on every protected operation.

**Example:** A route guard redirects signed-out users to sign-in; the order API still verifies the active user can access the requested order ID before returning data.

**Trade-off / misconception:** Knowing a record ID, passing a client-side role check, or reaching a hidden route does not establish permission.

**Follow-up:** How should the app respond if the UI believes the session is valid but the server denies the operation?

## SEC-005 — Secure token and session lifecycle

**Tags:** `security` `sessions` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Sessions and token handling](../../12-security-and-privacy.md), [authentication case study](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What should a production mobile session design account for?

**Concise answer:** Use established identity protocols/SDKs, define access and refresh lifetimes, rotation and revocation, failed-refresh behavior, sign-out, account switching, device migration, and recovery. Persist only credentials that need to survive process death and protect them with an appropriate platform-backed mechanism.

**Example:** Keep short-lived access credentials in memory where feasible; persist a refresh credential only if the architecture requires it; on refresh rejection, clear session state and stop account-scoped work.

**Trade-off / misconception:** Secure storage reduces exposure but cannot protect a credential from every compromised/unlocked device scenario. Session policy must also be enforced by the server.

**Follow-up:** What happens to queued writes and cached data when a refresh token is revoked?

## SEC-006 — Handle refresh races, logout, and account switching

**Tags:** `security` `concurrency` `senior`
**Expected depth:** 5 minutes
**Related:** [Session concurrency case study](../../deep-dives/production/02-security-and-privacy-case-studies.md), [HTTP resilience](../../deep-dives/networking/01-http-lifecycle-and-resilience.md)

**Question:** How do you prevent concurrent refresh or late responses from crossing a logout/account switch?

**Concise answer:** Coordinate refresh as a single in-flight operation per session, bind work to an account/session generation, replay only eligible operations at most once, and invalidate old generations on logout/switch. Clear or partition user-specific caches and pending operations so old work cannot publish or send under a new identity.

**Example:** A request captures `sessionGeneration = 12`; logout increments the generation to 13. A late response or refresh from generation 12 is discarded and cannot restore the previous account.

**Trade-off / misconception:** Clearing visible screen state alone does not stop a shared cache, background worker, or outbox from retaining old-account data.

**Follow-up:** How would you handle an operation that was queued offline by account A but retries after account B signs in?

## SEC-007 — Choose secure storage carefully

**Tags:** `security` `storage` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Data at rest](../../12-security-and-privacy.md), [secure-storage review](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What belongs in platform-backed secure storage, and what does not?

**Concise answer:** It is generally intended for small secrets or keys, subject to platform/plugin behavior and threat model. General application records belong in an appropriate database/file storage design. Verify backup, migration, access-control, device-lock, key invalidation, and supported-target semantics.

**Example:** A small refresh credential may use a platform-backed secure store; a large message history should use an appropriately protected database with account, retention, and deletion policy.

**Trade-off / misconception:** A package called secure storage does not guarantee the same protection, backup behavior, or availability across every platform. Encryption alone does not solve key management or authorization.

**Follow-up:** What should the app do if a secure-storage key becomes unavailable after device or OS changes?

## SEC-008 — TLS, certificate validation, and pinning

**Tags:** `security` `transport` `advanced`
**Expected depth:** 4 minutes
**Related:** [Data in transit](../../12-security-and-privacy.md), [networking security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What is the baseline for protecting network traffic, and when might certificate pinning be considered?

**Concise answer:** Use TLS with platform certificate validation and never disable validation to resolve connectivity problems. Consider pinning only when the threat model justifies its operational risk; design key rotation, backup pins, monitoring, emergency recovery, and outage mitigation before deployment.

**Example:** A regulated high-risk app may evaluate pinning as one defense-in-depth layer, while keeping a tested rotation plan and a way to restore connectivity if a certificate/key changes unexpectedly.

**Trade-off / misconception:** Pinning is not automatically safer. A stale or incorrect pin can block legitimate clients, and pinning does not replace server authorization or secure endpoint design.

**Follow-up:** What would your incident and release plan be if a pin update caused widespread connection failures?

## SEC-009 — Validate deep links and return destinations

**Tags:** `security` `deep-links` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Untrusted links and routing](../../deep-dives/production/02-security-and-privacy-case-studies.md), [navigation and deep linking](../../06-navigation-and-deep-linking.md)

**Question:** What security checks belong in deep-link handling?

**Concise answer:** Parse with a URI parser, allowlist schemes/hosts/routes, validate typed parameters and size/range, avoid arbitrary redirect destinations, and require normal authentication/authorization before fetching protected data or executing actions. A verified app link establishes route association, not record permission.

**Example:** Accept an allowlisted HTTPS order route and a bounded order ID, then fetch the order through an authorized API; reject unexpected hosts/schemes and route malformed input to a safe screen.

**Trade-off / misconception:** Treating any link opened by the app as trusted enables unexpected navigation or unsafe state transitions. Never perform an irreversible action solely because a link was opened.

**Follow-up:** How would you preserve a post-login destination without accepting an arbitrary external redirect?

## SEC-010 — Secure WebView boundaries

**Tags:** `security` `webview` `advanced`
**Expected depth:** 4 minutes
**Related:** [Input, URLs, and WebViews](../../12-security-and-privacy.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What security considerations apply when embedding web content in a Flutter app?

**Concise answer:** Treat a WebView as a separate browser/content trust boundary. Restrict navigation to required origins, minimize JavaScript/native bridge capabilities, validate messages and URLs, avoid sensitive actions in arbitrary remote content, and keep platform configuration and policies current.

**Example:** A trusted payment flow may allow only documented provider origins and a narrow callback contract; unrelated links open in a system browser or are rejected according to product policy.

**Trade-off / misconception:** A native bridge can expose app capabilities to loaded content. Domain checks, bridge methods, redirects, and platform-specific behavior need explicit review and testing.

**Follow-up:** How should the app handle a redirect to an unrecognized host during a sensitive flow?

## SEC-011 — Data minimization and privacy by design

**Tags:** `privacy` `data-lifecycle` `beginner`
**Expected depth:** 4 minutes
**Related:** [Privacy by design](../../12-security-and-privacy.md), [privacy lifecycle case study](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What does data minimization mean in a mobile product?

**Concise answer:** Collect, use, transmit, and retain only the data needed for a stated purpose. For each data item, define purpose, source, recipients, storage, access, retention, deletion, user choice/consent where required, and an accountable owner. Involve privacy/legal specialists for regulated or sensitive data.

**Example:** If an analytics question needs a feature outcome and duration, send a bounded event rather than a full user profile or request body.

**Trade-off / misconception:** “We may need it later” creates risk, cost, and deletion obligations. Privacy is part of design and operations, not only a policy screen.

**Follow-up:** How do purpose limitation and retention affect telemetry schema design?

## SEC-012 — Local data retention and deletion

**Tags:** `privacy` `storage` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Data lifecycle](../../deep-dives/production/02-security-and-privacy-case-studies.md), [persistence and offline-first](../../08-persistence-and-offline-first.md)

**Question:** How should a mobile app handle data retention and deletion?

**Concise answer:** Define retention by data category and purpose, support applicable user deletion/account-close flows, clean caches and queued work appropriately, and understand backups/sync/third-party copies. Make deletion idempotent and observable while respecting legal or product retention constraints.

**Example:** Account deletion can revoke credentials, stop session workers, remove local account-scoped cache and outbox data, request server deletion, and surface completion/pending status according to the backend contract.

**Trade-off / misconception:** Deleting a screen's state or local row does not prove data is erased from backups, logs, analytics vendors, or server replicas. Map the full lifecycle and communicate limits accurately.

**Follow-up:** How would you handle deletion while the device is offline and has pending sync operations?

## SEC-013 — Privacy-safe telemetry and logging

**Tags:** `privacy` `observability` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Secure logging](../../12-security-and-privacy.md), [telemetry privacy case study](../../deep-dives/production/02-security-and-privacy-case-studies.md), [observability lab](../../deep-dives/production/04-observability-and-incident-operations.md)

**Question:** How do you make mobile telemetry useful without collecting sensitive data unnecessarily?

**Concise answer:** Build events from an allowlist of bounded, approved fields; minimize data, redact before it leaves the process, restrict access, sample where appropriate, set retention, and audit crash breadcrumbs, URLs, auto-capture, screenshots, and support exports. Test actual emitted payloads with sensitive canary values.

**Example:** Send normalized operation name, result category, duration, app version, and an approved short-lived correlation ID—not full authorization headers, message bodies, or arbitrary query strings.

**Trade-off / misconception:** Pseudonymous identifiers can still be personal data. Redacting one logger does not automatically protect crash SDK breadcrumbs or HTTP debug output.

**Follow-up:** What event fields would you reject during a privacy review even if they help debugging?

## SEC-014 — Crash reports and breadcrumbs

**Tags:** `privacy` `crash-reporting` `advanced`
**Expected depth:** 4 minutes
**Related:** [Privacy-safe dashboards and access](../../deep-dives/production/04-observability-and-incident-operations.md), [secure logging](../../12-security-and-privacy.md)

**Question:** Why can crash reporting leak information even if application code never logs a password?

**Concise answer:** SDKs may attach breadcrumbs, URLs, request metadata, view hierarchies, screenshots, exception messages, and object snapshots. Review auto-capture settings, sanitize at source, restrict access/retention, and verify emitted crash payloads and symbol files under the organization's policy.

**Example:** An HTTP breadcrumb containing a full URL may reveal an email or account identifier in the query string; normalize the endpoint and remove sensitive parameters before recording it.

**Trade-off / misconception:** A dashboard mask applied after ingestion may be too late; data has already left the device and entered vendor storage. Minimize and redact before transmission.

**Follow-up:** How do you balance symbolication and diagnostic context with restricted access to production artifacts?

## SEC-015 — Permissions, privacy, and authorization

**Tags:** `security` `permissions` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Permission and privacy UX](../../11-platform-integration-and-accessibility.md), [security foundations](../../12-security-and-privacy.md)

**Question:** How are device permissions related to privacy and security, and what do they not grant?

**Concise answer:** Request the minimum device capability in context and explain its use; handle denial, limited access, and revocation. A device permission does not authorize server-side access or justify collecting more data than needed; backend authorization and privacy purpose remain separate controls.

**Example:** Photo-library permission gives access to selected/local media according to platform rules; uploading it to a workspace still requires authenticated authorization and user intent.

**Trade-off / misconception:** Permission granted is not blanket consent to unrelated analytics, retention, or sharing. Requesting permissions at startup can erode trust and reduce conversion.

**Follow-up:** How would you re-check capability state after a user changes settings outside the app?

## SEC-016 — Notifications, screenshots, clipboard, and app previews

**Tags:** `privacy` `platform` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Data at rest and platform exposure](../../12-security-and-privacy.md), [notification privacy case study](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** Which platform surfaces can unintentionally expose sensitive app data?

**Concise answer:** Consider lock-screen notification content, app-switcher snapshots, screenshots/screen recording, clipboard, backups, share sheets, accessibility output, and support/debug exports. Choose mitigations based on data sensitivity, user expectations, platform capability, and accessibility/usability needs.

**Example:** A banking-style app can use a generic notification preview and conceal sensitive content in an app-switcher snapshot, while still providing accessible in-app information after authentication.

**Trade-off / misconception:** Hiding screenshots or previews is not a substitute for secure storage or authorization, and aggressive restrictions can harm assistive technology or legitimate user workflows.

**Follow-up:** How would you decide whether clipboard protection is appropriate for a particular field?

## SEC-017 — Validate all untrusted inputs

**Tags:** `security` `input-validation` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Input and URL validation](../../12-security-and-privacy.md), [deep-link security case study](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** Which inputs should be treated as untrusted in a mobile app?

**Concise answer:** User input, API responses, deep links, notification payloads, local files, restored state, clipboard/share content, and plugin/native messages can all be malformed or stale. Parse and validate at boundaries with size, type, format, and range limits; enforce security-sensitive rules again on trusted services.

**Example:** Validate a deep-link ID before routing and validate it again through the authenticated API; validate file size/type/content policy on both client and server as required.

**Trade-off / misconception:** Client validation improves UX and reduces accidental bad data but cannot replace server-side validation. Avoid assuming a source is trustworthy because it came from your own backend/plugin.

**Follow-up:** How do you avoid duplicating validation rules in ways that drift between client and server?

## SEC-018 — Secure database and file storage

**Tags:** `security` `data-at-rest` `advanced`
**Expected depth:** 4 minutes
**Related:** [Data at rest](../../12-security-and-privacy.md), [persistence synchronization lab](../../deep-dives/networking/06-persistence-and-sync-lab.md)

**Question:** How do you decide whether local data needs encryption or additional protection?

**Concise answer:** Classify sensitivity and threat model, minimize what is stored, apply platform/database/file protections proportionate to risk, control key lifecycle and access, and account for backups, device migration, shared-device access, and deletion. Encryption is one layer, not a complete access-control design.

**Example:** A local cache of public catalog data may not need the same controls as health records; sensitive account records may require encryption and short retention, with keys protected by a platform-backed mechanism where supported.

**Trade-off / misconception:** “Encrypted database” does not answer where keys live, what happens on backup/restore, or whether a compromised unlocked process can read data.

**Follow-up:** How would you handle key rotation or invalidation without silently losing important user data?

## SEC-019 — TLS certificate pinning trade-offs

**Tags:** `security` `transport` `senior`
**Expected depth:** 4 minutes
**Related:** [TLS and pinning](../../12-security-and-privacy.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** Would you enable certificate pinning for every Flutter application?

**Concise answer:** No. Standard TLS certificate validation is the baseline. Pinning is a threat-model-driven defense-in-depth choice with operational costs: key/certificate rotation, backup pins, release timing, disaster recovery, observability, and compatibility. Design those before rollout and verify the chosen client/platform behavior.

**Example:** A high-risk service could pilot pins with a staged rollout and prepared backup/recovery path, while monitoring failures without weakening ordinary certificate validation.

**Trade-off / misconception:** Pinning can cause a self-inflicted outage when certificates or infrastructure rotate. Disabling validation or accepting any certificate is not an acceptable workaround.

**Follow-up:** What rollout, rollback, and emergency mitigation options exist if pinned clients cannot connect?

## SEC-020 — WebView and native bridge risk

**Tags:** `security` `webview` `advanced`
**Expected depth:** 4 minutes
**Related:** [WebView security](../../12-security-and-privacy.md), [platform channel integration](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** How do you limit risk when a WebView can communicate with native app capabilities?

**Concise answer:** Minimize the bridge surface, allowlist trusted content/navigation, validate every message and origin context, avoid exposing privileged methods to untrusted content, and separate browser/session state from native authorization. Keep platform settings and navigation policies aligned with the use case.

**Example:** A content viewer gets no native bridge; a narrowly scoped authenticated flow exposes only a validated completion callback and does not accept arbitrary file or account operations from page content.

**Trade-off / misconception:** A trusted initial URL can redirect elsewhere. Origin validation and navigation handling must account for redirects and new windows, not only the first load.

**Follow-up:** How would you review a request to add a JavaScript bridge method that returns account data?

## SEC-021 — Review dependencies and supply-chain exposure

**Tags:** `security` `dependencies` `senior`
**Expected depth:** 5 minutes
**Related:** [Supply-chain security](../../12-security-and-privacy.md), [dependency review case study](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** What do you review before adding or upgrading a Flutter plugin/dependency?

**Concise answer:** Assess necessity, maintenance and license, supported SDK/platforms, transitive/native dependencies, permissions, network/data behavior, known advisories, update history, build scripts, and owner response plan. Pin and review through approved tooling; triage findings by affected versions, reachability, impact, fix availability, and rollout risk.

**Example:** A media plugin may add native SDKs, permissions, and telemetry; document why it is needed, restrict permissions, test targets, and assign an owner for upgrades/advisories.

**Trade-off / misconception:** More dependencies increase maintenance and supply-chain surface, but copying unmanaged code internally does not remove that risk. Avoid both blind trust and indiscriminate upgrades without compatibility tests.

**Follow-up:** How should a team handle an advisory when the fixed version requires a breaking platform upgrade?

## SEC-022 — Protect CI, signing, and build credentials

**Tags:** `security` `ci` `advanced`
**Expected depth:** 4 minutes
**Related:** [Secrets and CI security](../../12-security-and-privacy.md), [build/release lab](../../deep-dives/production/03-build-release-and-rollout-lab.md)

**Question:** How do you protect signing material and service credentials in a mobile delivery pipeline?

**Concise answer:** Keep secrets out of source and client bundles; store signing/CI credentials in approved protected systems with least privilege, audited access, rotation, and short-lived credentials where feasible. Separate untrusted PR jobs from release-signing jobs and control artifact provenance and access.

**Example:** Pull requests can run tests without access to production signing keys; a protected release workflow signs a reviewed artifact in a restricted environment and records who/what initiated it.

**Trade-off / misconception:** Encrypting a long-lived secret inside the repository does not eliminate exposure if the decryption key is available to the same untrusted job.

**Follow-up:** What should happen if a signing key or CI credential is suspected to be exposed?

## SEC-023 — Cryptography and secure protocol choices

**Tags:** `security` `cryptography` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Secure data handling](../../12-security-and-privacy.md)

**Question:** Should a mobile team invent its own encryption or token protocol?

**Concise answer:** No. Use established, reviewed protocols and platform/identity-provider guidance, with vetted libraries and correct key management. Define the security requirement first and involve specialists for novel or high-risk cryptographic needs.

**Example:** Use standard TLS and an established OAuth/OIDC flow rather than encrypting credentials with a hard-coded key embedded in the app.

**Trade-off / misconception:** Calling a custom encoding or obfuscation “encryption” does not provide confidentiality. Selecting a strong algorithm without protecting keys or validating protocol use is insufficient.

**Follow-up:** What would you do if a product requirement appears to demand custom cryptography?

## SEC-024 — Privacy across analytics and third-party SDKs

**Tags:** `privacy` `third-party` `advanced`
**Expected depth:** 4 minutes
**Related:** [Telemetry privacy](../../deep-dives/production/02-security-and-privacy-case-studies.md), [privacy by design](../../12-security-and-privacy.md)

**Question:** How do you assess privacy implications of a third-party analytics or crash SDK?

**Concise answer:** Review data collected automatically and explicitly, identifiers, endpoints/regions, consent and user-choice behavior, retention, access controls, subprocessors, deletion support, and platform/store requirements. Disable unnecessary capture, document purpose/ownership, and verify real payloads and configuration with privacy specialists where appropriate.

**Example:** Before enabling session replay, assess whether it captures text fields, screens, or sensitive routes; mask/disable collection for protected surfaces and verify the SDK honors it.

**Trade-off / misconception:** A vendor's “privacy compliant” claim does not replace the product's purpose, configuration, notice, access, and retention obligations.

**Follow-up:** What evidence would you request from a vendor and validate in your own app?

## SEC-025 — Jurisdictional and regulatory privacy requirements

**Tags:** `privacy` `compliance` `senior`
**Expected depth:** 4 minutes
**Related:** [Privacy by design](../../12-security-and-privacy.md), [privacy lifecycle case study](../../deep-dives/production/02-security-and-privacy-case-studies.md)

**Question:** How should a senior mobile engineer handle privacy requirements that vary by region or data category?

**Concise answer:** Map data flows and user choices with product, privacy, legal, and security partners; implement requirements through explicit consent/purpose/retention controls and technical deletion/access pathways; document regional differences and validate release behavior. Do not independently make legal interpretations.

**Example:** A region-specific analytics choice should gate collection consistently across startup, background tasks, third-party SDKs, and queued telemetry—not just hide a settings toggle.

**Trade-off / misconception:** Compliance is not achieved by a checkbox or a generic privacy-policy link. Requirements depend on jurisdiction, product, data, and processing context.

**Follow-up:** How would you ensure a user's changed consent preference also affects queued events already stored on device?

## SEC-026 — Defensive security testing

**Tags:** `security` `testing` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Security review and testing](../../12-security-and-privacy.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md), [testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** What defensive tests would you add for authentication, deep links, and telemetry?

**Concise answer:** Test authorization-dependent UI states while recognizing backend enforcement is authoritative; validate allowed/rejected link parsing and post-login routing; verify logout/account-switch cleanup and stale-result suppression; assert sensitive canary values are absent from emitted logs/events. Use approved security review and scoped test environments for broader assessment.

**Example:** A test sends a malformed/untrusted route into the parser and expects a safe invalid-link result; a telemetry test injects a token-like value and asserts it is redacted before transport.

**Trade-off / misconception:** A passing client unit test does not prove backend authorization or vendor-side data handling. Match each test to the boundary it can actually establish.

**Follow-up:** Which security claims require backend, platform, or release-pipeline validation?

## SEC-027 — Handle a dependency or credential incident

**Tags:** `security` `incident-response` `senior`
**Expected depth:** 5 minutes
**Related:** [Release and incident readiness](../../12-security-and-privacy.md), [security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md), [incident operations](../../deep-dives/production/04-observability-and-incident-operations.md)

**Question:** A dependency advisory or exposed credential affects a released mobile app. What is your response?

**Concise answer:** Follow the incident process: confirm scope and exposure through approved channels, contain/revoke credentials or disable affected server behavior where possible, assess affected versions/data, coordinate security/product/legal/operations, prepare a compatible fix and staged rollout, monitor impact, and document remediation/verification. Preserve evidence and avoid speculative public claims.

**Example:** Revoke a compromised server credential and move privileged work behind a server-mediated path while releasing a client update; because installed binaries cannot be instantly rolled back, maintain server-side mitigations and compatible APIs.

**Trade-off / misconception:** Shipping a client hotfix alone may not neutralize a still-valid credential or exposed backend endpoint. Mobile response planning must include server controls and slow update adoption.

**Follow-up:** What information can telemetry safely provide to determine which app versions are affected?

## SEC-028 — Security review and residual risk communication

**Tags:** `security` `communication` `senior`
**Expected depth:** 4 minutes
**Related:** [Threat modeling](../../deep-dives/production/02-security-and-privacy-case-studies.md), [senior engineering](../../16-senior-engineering-and-leadership.md)

**Question:** How do you communicate a security trade-off when a mitigation is incomplete or costly?

**Concise answer:** State the asset, threat assumptions, impact, proposed control, alternatives, user/operational costs, residual risk, owner, and revisit trigger. Escalate decisions to the appropriate security/product/legal owners; do not imply a control eliminates risks outside its boundary.

**Example:** Explain that secure storage protects a refresh token at rest under certain device conditions but cannot prevent use by a compromised active process; pair it with short lifetime, revocation, server authorization, and monitoring.

**Trade-off / misconception:** “We are secure because we use encryption” hides threat assumptions and key/runtime exposure. Security decisions should be explicit and proportionate.

**Follow-up:** How would you handle disagreement between a feature deadline and a high-impact unresolved risk?

## SEC-029 — Security and privacy in code review

**Tags:** `security` `code-review` `senior`
**Expected depth:** 4 minutes
**Related:** [Secure code review](../../deep-dives/architecture/05-code-quality-review-and-ci.md), [security foundations](../../12-security-and-privacy.md)

**Question:** What security/privacy questions do you include in a Flutter pull-request review?

**Concise answer:** Check trust boundaries and validation, authorization assumptions, secret handling, data retention/logging, permissions, deep links/redirects, session/account lifecycle, dependency/platform changes, accessibility/privacy UX, and tests for denial/failure paths. Focus on concrete risk and be clear about blocking issues versus follow-up improvements.

**Example:** A PR adds a query parameter containing an email to a telemetry URL; ask whether the field is needed, propose a bounded event field, and request a payload test proving it is not emitted.

**Trade-off / misconception:** A checklist helps coverage but cannot replace contextual threat analysis or specialist review for high-risk changes.

**Follow-up:** Which changes should trigger a dedicated security/privacy review rather than ordinary code review alone?

## SEC-030 — Senior case: authenticated offline app

**Tags:** `security` `case-study` `senior`
**Expected depth:** 6 minutes
**Related:** [Security case studies](../../deep-dives/production/02-security-and-privacy-case-studies.md), [offline-first design](../../08-persistence-and-offline-first.md), [mobile system design](../../15-scalability-and-system-design.md)

**Question:** Design defensive security and privacy controls for an app that stores sensitive records offline and supports queued edits.

**Concise answer:** Clarify sensitivity, offline requirements, account/device sharing, threat model, retention, and revocation. Minimize stored data, define local protection/key lifecycle and backup policy, partition data/outbox by account, use stable idempotent operations and conflict rules, enforce server authorization, protect session credentials, make logout/deletion behavior explicit, and minimize telemetry. Test account switches, process death, revoked sessions, sync conflicts, and data deletion.

**Example:** A queued edit stores an account ID, operation ID, base revision, and minimal payload; sync only runs under the matching authenticated account; a logout policy either securely retains user-owned encrypted data or deletes it, with clear product/privacy requirements.

**Trade-off / misconception:** “Encrypt the database” is not the full design: key management, backups, active-process access, server enforcement, telemetry, deletion, and shared-device UX remain relevant.

**Follow-up:** How would the policy differ for a managed enterprise device versus a personally owned device?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record evidence such as a threat model, privacy-reviewed telemetry schema, tested account-switch flow, or incident exercise.

| ID | Score | Evidence / next action |
|---|---:|---|
| SEC-001–008 |  |  |
| SEC-009–016 |  |  |
| SEC-017–024 |  |  |
| SEC-025–030 |  |  |
