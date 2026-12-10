# 11 — Platform Integration and Accessibility

> **Goal:** Integrate Flutter with operating-system capabilities while respecting platform lifecycle, permissions, accessibility, and cross-device interaction.

## 1. Platform boundaries

Flutter provides a shared UI framework, but mobile apps still run inside Android and iOS application lifecycles and can also target desktop/web. Native capabilities include camera, biometrics, notifications, files, sensors, and background execution. Prefer a maintained plugin when it meets requirements; verify supported platforms, lifecycle behavior, permission handling, and maintenance status.

A platform boundary should have a clear Dart-facing contract and explicit failure behavior. Keep platform-specific assumptions out of domain logic so they can be tested and adapted.

## 2. Platform channels and plugins

Flutter platform channels exchange messages between Dart and platform code. Common channel types include method calls, event streams, and message channels. Messages use codecs and are generally asynchronous; payloads must be supported by the channel codec or transformed to supported values.

- Use an existing plugin when it is maintained and fits the need.
- Use a channel when the app needs a platform feature not exposed by an appropriate plugin.
- Define message names, payload schema, error codes, and version compatibility deliberately.
- Handle platform exceptions and missing plugin implementations; do not assume every platform has the feature.
- Avoid blocking platform/UI threads; expensive native work must follow platform threading requirements.
- Keep native implementations and Dart wrappers behind a small, testable API.

For larger channel APIs, generated bindings (for example, Pigeon where suitable) can reduce handwritten schema mismatches. Generation adds toolchain steps, which should be documented and checked in CI.

## 3. Permissions and privacy UX

Request a permission when the user reaches a feature that needs it and explain the value in context. Handle granted, denied, permanently denied/restricted, limited, and unavailable cases where applicable. Provide a graceful alternative or recovery path; do not repeatedly prompt without user intent.

Permissions differ across platforms and OS versions. Configure platform manifests/entitlements and runtime requests consistently, request only what the feature needs, and verify policy/store requirements. A permission grant is not a substitute for data authorization or server-side checks.

## 4. Lifecycle, background work, and notifications

Apps may be paused, resumed, detached, terminated, or recreated. Persist only the state required for recovery; do not assume in-memory work will finish after backgrounding. Observe lifecycle changes when a feature requires it and release resources appropriately.

Background execution is controlled by each operating system and can be deferred, constrained, or terminated. Use platform-supported scheduling for durable work, make jobs idempotent, and design retry and expiration behavior. Do not promise exact execution time. Push notifications also depend on permission, connectivity, platform delivery policy, and user settings; they are a signal, not a guaranteed transaction channel.

## 5. Accessibility as a feature requirement

Build for screen-reader users, keyboard/pointer users, users with motor or cognitive disabilities, and people who use large text or contrast settings.

- Prefer semantic controls and meaningful labels, values, hints, and states.
- Group or exclude semantics only when the resulting spoken structure remains useful.
- Preserve logical focus order and visible focus indication for keyboard input.
- Support text scaling and avoid fixed-height text containers that clip content.
- Do not use color as the only state signal; provide text, iconography, or another cue.
- Provide adequate contrast and sufficiently large, well-spaced targets.
- Respect reduced motion and avoid unnecessary time-limited interactions.
- Localize accessible labels and ensure right-to-left layouts work.

Flutter's `Semantics` widget can add or adjust semantic information, but should not be used to paper over poor control structure. Validate with accessibility guidelines, automated checks, and manual screen-reader/keyboard testing on target platforms.

## 6. Adaptive and inclusive interaction

Responsive UI considers available width, orientation, split-screen/resizable windows, safe areas, text scale, and platform input. Desktop/web may need keyboard shortcuts, hover/focus states, pointer behavior, and window resizing. Avoid user-agent or device-name assumptions where layout constraints or platform capability checks are more appropriate.

Localization includes translated strings, formatting, plurals, text direction, and expansion. Avoid concatenating sentence fragments and test long strings. Provide fallback behavior for unavailable locale/platform features.

## 7. Testing platform behavior

Use unit/widget tests for Dart-side contracts and state. Use integration tests or platform-specific tests for plugin behavior, permissions, lifecycle, and native UI. Test both success and denial/failure paths on representative OS versions. Mocking a platform channel can test Dart handling but does not prove native integration works.

## 8. Interview questions

### Q1. When do you write a platform channel instead of using a plugin?

**Answer:** I first look for a maintained plugin that supports the required platforms and lifecycle. I use a custom channel when requirements are not met, keeping the API narrow, typed where possible, versioned, and testable. I plan native error and unsupported-platform behavior as part of the contract.

### Q2. How should a permission be requested?

**Answer:** At the point of need with a contextual explanation and a graceful denied/restricted path. I request the minimum permission, follow current OS/store requirements, and never treat permission as authorization to access backend data.

### Q3. How do you approach accessibility in Flutter?

**Answer:** I treat semantics, text scaling, contrast, focus, input alternatives, and localization as product requirements. I use semantic controls by default, add labels where needed, then test with screen readers and keyboard navigation in addition to automated checks.

### Q4. Can you rely on a background job running at an exact time?

**Answer:** No. Mobile OS scheduling is best-effort and constrained. I design durable, idempotent work that can resume or retry and use the platform mechanism appropriate to the requirement.

## 9. Exercises and checklist

1. Design a camera feature with permission denial, missing hardware, cancellation, and upload failure states.
2. Audit one screen for screen-reader labels, keyboard focus, large text, contrast, and localization expansion.
3. Define a channel contract for a native capability and list unsupported-platform/error cases.
4. [ ] Respect lifecycle and OS scheduling. [ ] Request only necessary permissions. [ ] Provide accessible alternatives. [ ] Test native behavior on devices.

## Related material

- [Flutter fundamentals and widget system](03-flutter-fundamentals-and-widget-system.md)
- [Security and privacy](12-security-and-privacy.md)
- [Build, release, and DevOps](13-build-release-and-devops.md)
- [Tagged platform and accessibility interview questions](practice/interviews/08-platform-and-accessibility.md)
