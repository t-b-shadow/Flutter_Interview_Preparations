# 12 — Security and Privacy

> **Goal:** Protect user data and application integrity through defensive design, secure boundaries, privacy-aware operations, and a repeatable review process.

This chapter focuses on building and operating applications you own. Mobile security is a system property: client-side controls help, but the backend must enforce authorization and trust decisions.

## 1. Threat modeling

Before choosing controls, identify:

- assets: credentials, personal data, payment actions, account state, and business rules;
- trust boundaries: device/app, network, backend, third-party SDKs, local storage, and logs;
- actors and failure cases: lost device, compromised account, malicious input, misconfiguration, dependency compromise, and accidental data exposure;
- impact and likelihood, then proportionate mitigations and residual risk.

A client app runs on a user-controlled device. Do not rely on the client to keep a permanent secret, enforce authorization, or guarantee that local checks cannot be changed. Sensitive decisions belong on trusted services.

## 2. Authentication, sessions, and authorization

Use established identity protocols and vetted SDKs/services where appropriate rather than inventing password/token protocols. Keep access credentials short-lived where the architecture supports it, rotate/refresh securely, handle revocation and sign-out, and define what happens when refresh fails. Store sensitive tokens using platform-backed secure storage when persistence is required; account for backup, device migration, and platform limitations.

Authorization must be checked by the backend on every protected operation. UI route guards improve user experience but are not a security boundary. Handle account switching by partitioning or clearing user-specific caches and pending operations according to policy.

## 3. Data at rest and in transit

- Use TLS with platform certificate validation for network traffic; do not disable validation to “fix” connectivity.
- Consider certificate/public-key pinning only when the threat model justifies its operational cost. Pin rotation, backup pins, incident response, and certificate renewal must be designed before deployment; incorrect pinning can lock out legitimate users.
- Store only data required by the feature and define retention/deletion behavior.
- Use secure storage for small secrets, not general app preferences or logs.
- Apply database/file protections appropriate to the sensitivity and platform. Encryption alone does not solve key management or access-control issues.
- Avoid exposing sensitive content in notifications, clipboard, screenshots, backups, or app-switcher previews when requirements call for protection.

## 4. Input, URLs, and WebViews

Treat API responses, deep-link parameters, local files, and user input as untrusted. Parse and validate at boundaries, enforce length/range/format rules, and use parameterized database operations through trusted libraries. Keep URL routing and post-auth return destinations allowlisted and internal; reject unexpected schemes/hosts.

WebViews introduce a separate browser/security boundary. Restrict navigation and JavaScript bridges to the required origins/capabilities, avoid exposing privileged native methods to untrusted content, and keep platform policies current. Do not load sensitive actions from arbitrary remote content.

## 5. Secrets, configuration, and supply chain

Build-time defines and assets are extractable from a distributed client; they are configuration, not secure secret storage. Never embed server master credentials, private signing keys, or long-lived privileged API keys in the app. Use server-mediated credentials with scoped access and rotation.

Pin and review dependencies through the project's package workflow, monitor advisories, minimize unnecessary plugins, and understand transitive/native code. Secure CI credentials and signing material with restricted access, short-lived credentials where possible, audit trails, and rotation procedures. Do not commit secrets to source control.

## 6. Privacy by design

Collect the minimum data needed, explain collection and use clearly, obtain consent where required, honor user choices, and define retention/deletion. Data protection requirements vary by jurisdiction and product; involve privacy/legal specialists for regulated or sensitive products.

Telemetry should be purposeful and minimized. Redact tokens, personal data, message contents, payment data, and precise locations unless explicitly necessary and appropriately protected. Use stable pseudonymous identifiers only when justified, restrict access, and set retention periods. A crash report can still contain sensitive data through breadcrumbs, URLs, or object snapshots.

## 7. Secure error handling and logging

Show user-safe messages and keep detailed diagnostics in approved, access-controlled telemetry. Never log credentials or unredacted request/response bodies by default. Sanitize untrusted values to avoid log injection and ensure support exports do not disclose private data. Errors should not reveal internal secrets or environment details to end users.

## 8. Release and incident readiness

Maintain separate development/staging/production environments, secure release signing, review permission changes, and keep dependencies/platform SDKs updated. Define how to revoke credentials, disable risky server behavior, roll out a fix, and communicate an incident. A mobile binary cannot always be rolled back immediately, so server-side mitigations and compatible API changes matter.

Security testing should be defensive and authorized: review architecture, dependencies, data flows, configuration, and platform behavior using approved tools and scope. Record findings, severity, owner, remediation, and verification.

## 9. Interview questions

### Q1. Can an API key embedded in a Flutter app be kept secret?

**Answer:** No. A distributed client is inspectable and runs on a user-controlled device. I avoid embedding privileged secrets and move sensitive authorization to a backend or use scoped, short-lived credentials designed for clients.

### Q2. Is local route protection enough for authorization?

**Answer:** No. It controls navigation UX, but the backend must authorize every protected data/action request. Client state can be stale or modified.

### Q3. Is certificate pinning always safer?

**Answer:** Not automatically. It can reduce some trust risks but creates certificate rotation and outage hazards. I use it only when the threat model supports it and plan safe key rotation and recovery before release.

### Q4. How do you keep telemetry privacy-safe?

**Answer:** Define allowed fields, minimize collection, redact identifiers/secrets and sensitive content, restrict access, set retention, and review crash breadcrumbs/URLs. I verify the actual emitted payloads, not just the logging API call sites.

## 10. Exercises and checklist

1. Threat-model a sign-in and profile feature: assets, trust boundaries, abuse/failure cases, controls, and residual risks.
2. Review a sample telemetry event and remove unnecessary personal or credential data.
3. Design sign-out/account-switch cleanup for secure storage, caches, and queued offline writes.
4. [ ] Enforce authorization server-side. [ ] Avoid embedded privileged secrets. [ ] Validate untrusted inputs. [ ] Minimize and redact data. [ ] Plan key rotation and incident response.

## Related material

- [Networking, serialization, and caching](07-networking-serialization-and-caching.md)
- [Persistence and offline-first](08-persistence-and-offline-first.md)
- [Build, release, and DevOps](13-build-release-and-devops.md)
- [Tagged security and privacy interview questions](practice/interviews/09-security-and-privacy.md)
