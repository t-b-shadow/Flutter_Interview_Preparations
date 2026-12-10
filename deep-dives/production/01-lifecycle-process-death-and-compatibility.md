# Deep Dive — Lifecycle, Process Death, and Platform Compatibility

> **Goal:** Design Flutter features that recover safely when an app is backgrounded, recreated, or killed; adapt to multiple windows and device sizes; and make support claims from an explicit platform matrix.
>
> **Stability note:** Lifecycle callbacks, task restoration, multi-window behavior, background execution, and OS policies vary by Flutter version, OS release, device vendor, and app configuration. The app may be terminated without a final callback. Treat callbacks as opportunities to save/pause, not guarantees; validate the supported matrix with current platform documentation and devices.

**Prerequisites:** [Platform integration and accessibility](../../11-platform-integration-and-accessibility.md), [navigation and deep linking](../../06-navigation-and-deep-linking.md), [persistence and offline-first](../../08-persistence-and-offline-first.md), and [platform channel lab](../networking/05-platform-channel-and-plugin-integration.md).

## 1. Model the lifecycle as interruptions, not a reliable sequence

A mobile app can move between foreground/background, become inactive during system UI interruptions, be recreated after configuration or process changes, and be terminated under memory/resource pressure. State can disappear without a clean app-shutdown callback. The precise state sequence is platform- and SDK-dependent; do not build correctness around one expected callback order.

Use lifecycle observation for best-effort resource policy:

- pause/resume camera, video, audio, sensors, or foreground-only streams when appropriate;
- stop expensive UI-only work while hidden/backgrounded;
- refresh stale data or resubscribe when active again;
- persist important progress before interruption where possible;
- release resources when their owning feature/session is genuinely disposed.

Do not make a lifecycle callback the only place that saves critical user work. Persist important mutations when they occur, or checkpoint explicitly. The OS may kill the process before a final “paused” callback can do additional asynchronous I/O.

## 2. Distinguish state, restoration, and durable persistence

These are related but different recovery mechanisms:

| Mechanism | Purpose | Examples | Durability/limits |
|---|---|---|---|
| In-memory UI/feature state | Current interactive state while process/owner exists | Expanded panel, current transient loading indicator | Lost on process death unless reconstructed |
| Flutter state restoration | Restore selected UI/navigation state when framework/platform restoration occurs | Route stack, selected tab, small form selection | Opt-in, serializable/restorable values, platform/framework support; not a database guarantee |
| Local durable persistence | Survive process death and support offline/product data | Draft, outbox, cached records, downloaded file metadata | Requires schema, migration, privacy, retention, and consistency policy |
| Server state | Canonical remote business data | Account profile, confirmed order status | Requires network/reconciliation; device may have stale cache |

Use the smallest recovery representation needed. Do not persist transient spinners, derived widgets, open socket objects, or credentials in a restoration bundle. Store stable identifiers and user intent; reconstruct services and fetch/observe canonical data after restore.

Flutter restoration APIs (such as restoration IDs and restorable properties) are version-sensitive in detail. Use them for supported UI restoration semantics, while a local database remains the right place for durable drafts/offline operations.

## 3. Save minimal, safe recovery state

For each flow, identify:

- what the user would consider lost work (draft text, selected item, pending operation);
- what can be re-derived from a stable identifier;
- what is sensitive and must not be written into restoration state/logs;
- how the state is versioned/migrated;
- how stale or invalid restored data is rejected;
- whether the server is authoritative and how to reconcile local progress.

A recovery record might contain `draftId`, `routeId`, a schema version, and a small edit buffer. It should not contain a serialized controller, native handle, access token, or entire unbounded object graph. Persist durable user intent transactionally if losing it would violate product expectations.

### Recovery algorithm

```text
startup / route restore
  -> parse minimal restored identifiers and schema version
  -> verify account/session ownership and data validity
  -> reconstruct feature dependencies in current scopes
  -> load durable local state if available
  -> render recoverable local state
  -> reconcile with server when connectivity/policy allows
  -> discard or migrate invalid/obsolete restoration data safely
```

Do not trust restored route parameters, notification payloads, or deep links as authorization. Validate identifiers, check current account access, and fetch canonical data through authorized APIs.

## 4. Lifecycle-aware resource ownership

Every long-lived resource should have a clear owner and policy by lifecycle state. `WidgetsBindingObserver` and newer lifecycle listener APIs can observe app state; exact APIs and state handling depend on the Flutter SDK. Avoid registering duplicate observers during rebuilds, and unregister/dispose the observer with its owner.

| Resource | Possible policy | Recovery after interruption |
|---|---|---|
| Video/camera preview | Pause/release when route/app not active; respect permissions | Reacquire capability, handle permission/hardware failure |
| WebSocket/live feed | Close or suspend when background policy requires; avoid assuming it survives | Reauthenticate/resubscribe and replay cursor/refetch |
| Upload | Use platform-supported background transfer when required; persist operation identity/progress | Resume/reconcile with server; handle expired task/credentials |
| Animation/timer | Stop/mute if not user-visible or necessary | Recompute from current state; do not replay stale transient motion |
| Database/client | App/session scope; close only with owner lifecycle | Reopen and run migration/recovery checks |
| Form draft | Feature/user-data policy determines persistence | Restore validated draft and detect server version conflict |

App lifecycle is not the same as route visibility: a screen can be covered while the app remains resumed, and nested navigation/retained tabs can keep widgets alive. Scope subscriptions and expensive work to the feature's actual visibility/ownership contract.

## 5. Foregrounding and background execution

When foregrounding, do not blindly restart every request/stream. Decide which data becomes stale, coalesce duplicate refresh triggers, and use cache freshness/session identity. A connectivity notification is a hint; make real requests with bounded error handling.

Background work is controlled by OS scheduling and may be deferred, throttled, or terminated. A Dart `Future` in a suspended process is not a durable job. For durable uploads/sync/notifications, use OS-supported background APIs/plugins, persist operation state, make jobs idempotent, and design expiration/retry/reconciliation. Never promise that work executes at an exact time or that silent push always wakes the app.

If the app comes back with a background task completed, verify the task belongs to the active account and reconcile its server result before updating UI. Handle task expiration and partial output.

## 6. Multi-window, resizable layouts, and adaptive behavior

Large phones, foldables, tablets, desktop windows, web resizing, split-screen, and external displays change available space and input modes. Avoid assuming a single fixed width, orientation, or one global screen route. Use constraints and capability/input information to adapt the composition.

- Use `LayoutBuilder`/available constraints to select layout composition at meaningful breakpoints.
- Account for safe areas, keyboard insets, fold/hinge display features where platform APIs expose them, and window resizing.
- Let text wrap/scroll under large text scaling and localization expansion.
- Support keyboard, pointer, hover, and focus behavior on desktop/web/tablet where required.
- Avoid keeping view-specific mutable state in a process-global singleton if multiple windows may need independent navigation/selection.
- Define shared-vs-window-local state: authenticated account may be shared, while selected tab, draft, and window layout may not be.
- Test narrow, medium, and expanded constraints rather than hard-coding device names.

Responsive design changes the layout to fit space; adaptive behavior also considers platform conventions, input, and capability. Both should be driven by product needs and supported behavior—not brittle device-model checks.

## 7. Platform-specific design and API boundaries

Flutter's shared code does not erase platform differences. Use platform-aware controls/flows when they materially improve user expectations, accessibility, or OS integration (permissions, pickers, notifications, back navigation). Keep business rules shared when semantics are shared; isolate platform-specific UI/capability behind adapters when behavior genuinely differs.

Before using a platform-specific API, verify:

- minimum OS and deployment/target SDK requirements;
- plugin implementation support and known lifecycle limitations;
- permission declarations, entitlements, and store policy;
- behavior on older versions and vendor/custom OS distributions;
- unsupported-platform fallback and error presentation;
- CI/device test availability and owner for regressions.

Do not fork entire screens merely because of platform identity if a shared adaptive component can meet needs; equally, do not force one interaction when platform conventions materially differ.

## 8. Build a compatibility matrix

A compatibility matrix should reflect actual users and risk, not every theoretical combination. Record:

| Dimension | Example coverage decisions |
|---|---|
| Flutter/Dart | Pinned toolchain for build/release; upgrade candidate tested separately |
| Android | Minimum supported API, current target API, representative vendor/device, permission/background behavior |
| iOS | Minimum supported version, latest supported version, scene/lifecycle/permission behavior |
| Web/desktop | Included only if shipped; browser/OS, keyboard/pointer, resizing, plugin support |
| Device class | Small screen, large text, tablet/foldable/resizable, lower-memory/performance tier |
| Plugin/native SDK | Pinned version and native implementation platforms; upgrade compatibility |
| Account/data state | Fresh install, restored session, migration, offline/pending sync, account switch |

Prioritize combinations by user share, feature criticality, change frequency, platform divergence, and past defect history. Every claimed supported target should have at least build coverage and an appropriate smoke/integration strategy. Add targeted manual checks for behavior automation cannot prove.

Update the matrix when minimum OS, Flutter SDK, plugin, permission policy, or platform behavior changes. A compatibility promise without an owner/test plan becomes accidental support debt.

## 9. Case study: interrupted media upload

**Requirement:** Users select a large video, start upload, background the app, and expect progress/recovery. The OS may kill the process; network may drop; user may log out or switch accounts.

**Design questions and decisions:**

1. Store a durable upload operation ID, account ID, file metadata/managed URI, server upload-session ID, and state in local storage.
2. Use a platform-supported background transfer mechanism if the product requires continued upload while backgrounded; ordinary Dart work is not enough.
3. Make upload chunks/commands idempotent or queryable by stable operation ID; a timeout after server acceptance is uncertain.
4. Handle temporary picker URI/permission expiration by copying or retaining access according to platform policy.
5. Persist progress checkpoints and clean partial files on cancellation/expiry; do not store access tokens in the recovery bundle.
6. On foreground/resume, reconcile local task state with server; verify account ownership before applying completion.
7. On logout, cancel or quarantine the account-bound operation according to product policy, never retry under another account.
8. Test process termination, duplicate completion, partial upload, permission loss, and account switch on representative platforms.

**Trade-off:** A simple foreground upload is cheaper and safer if the user can resume manually. Background transfer is justified only by product expectations and must accept native integration, OS constraints, and operational complexity.

## 10. Testing lifecycle and recovery

### Automated tests

- unit-test restoration payload parsing, version migration, account validation, and recovery decisions;
- widget-test restored route/form state under controlled restoration data where supported;
- test duplicate lifecycle events and ensure refresh/resource start is idempotent;
- test stale async results after logout/disposal using controlled completers;
- test background task IDs/expiration/reconciliation through fakes;
- test adaptive layouts with varied viewport, text scale, locale, and window constraints;
- verify unsupported-platform and permission-denied paths.

### Device/emulator tests

Exercise representative lifecycle transitions, configuration changes, process recreation where practical, app-switch/background, notification cold/warm start, permissions changed in Settings, hardware absence, and plugin behavior. Platform-specific facilities may be required to force process death; a normal widget test cannot prove OS lifecycle delivery.

Do not use a single `AppLifecycleState` unit test as proof that background work survives termination. That requires platform-level validation and server-side recovery semantics.

## 11. Interview questions with model answers

### Q1. Can you rely on `paused`/background callback to save all state?

**Answer:** No. The OS can terminate the process without a final callback, and async work may not finish. I persist important user intent as it happens or checkpoint before risky transitions, then restore a minimal validated representation and reconcile durable data on startup.

### Q2. What is the difference between state restoration and persistence?

**Answer:** Restoration helps rebuild selected UI/navigation state when supported; a database persists durable product data/offline work with migrations and privacy policy. I restore identifiers and small transient state, not controllers, credentials, or a full object graph.

### Q3. How do you handle live connections when backgrounded?

**Answer:** I do not assume a socket remains available. I close/suspend according to platform and product policy, persist a cursor/identity, then authenticate/resubscribe and replay or refetch when foregrounded. Push is a best-effort hint, not guaranteed synchronization.

### Q4. How do you design for multi-window?

**Answer:** I separate shared session/domain state from window/route-local selection and drafts, derive layouts from constraints, and avoid single-global-view assumptions. I validate lifecycle and input behavior on the platforms where multi-window is supported.

### Q5. How do you build a platform compatibility matrix?

**Answer:** I map shipped platforms, minimum/current OS ranges, SDK/plugins, device classes, and high-risk capability/lifecycle paths. I prioritize by user impact and divergence, require builds for every supported target, and add automated/device coverage matched to the behavior.

### Q6. How would you recover a background upload after process death?

**Answer:** I persist a stable account-bound operation and server upload-session identity, rely on a supported background transfer mechanism if required, and reconcile task/server state on resume. I make retries idempotent, handle expired file access/credentials, and never equate a lost callback with server failure.

## 12. Exercises

1. List every state value in one feature and classify it as in-memory, restorable UI state, local durable data, or server state.
2. Design startup recovery after process death for a checkout draft; validate account ownership and avoid repeating a charge.
3. Build a platform/device compatibility matrix for an app using camera, notifications, and background upload.
4. Audit a screen for split-screen, narrow desktop window, large text, keyboard, and fold/hinge behavior.
5. Write tests for an old-session request completing after account switch and for duplicate foreground lifecycle notifications.
6. Define a process-death recovery strategy for a media upload with partial server commit and temporary file access.

## Readiness checklist

- [ ] I do not rely on a final lifecycle callback for critical persistence.
- [ ] I distinguish in-memory state, framework restoration, durable local data, and server state.
- [ ] I can reconstruct resources from minimal validated IDs instead of serializing live objects.
- [ ] I handle app foregrounding, background limits, process death, and late async results explicitly.
- [ ] I design window-local versus session-shared state and constraint-driven layouts.
- [ ] I maintain a risk-based compatibility matrix for supported Flutter, OS, plugins, and device classes.
- [ ] I can explain how native/device tests complement lifecycle unit/widget tests.

## References

- [Flutter app lifecycle](https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html)
- [Flutter state restoration](https://docs.flutter.dev/platform-integration/android/restore-state-android)
- [Flutter adaptive and responsive design](https://docs.flutter.dev/ui/adaptive-responsive)
- [Android activity lifecycle](https://developer.android.com/guide/components/activities/activity-lifecycle)
- [Android save UI states](https://developer.android.com/topic/libraries/architecture/saving-states)
- [Apple app and scene life cycle](https://developer.apple.com/documentation/uikit/app_and_environment/responding_to_the_launch_of_your_app)
- [Flutter background processes](https://docs.flutter.dev/packages-and-plugins/background-processes)

## Related material

- [Mobile production deep-dive series](README.md)
- [Platform integration and accessibility](../../11-platform-integration-and-accessibility.md)
- [Navigation and deep linking](../../06-navigation-and-deep-linking.md)
- [Persistence and offline-first](../../08-persistence-and-offline-first.md)
- [Platform channel and plugin integration](../networking/05-platform-channel-and-plugin-integration.md)
- [Security and privacy](../../12-security-and-privacy.md)
