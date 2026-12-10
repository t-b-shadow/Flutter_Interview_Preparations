# Interview Collection 08 — Platform and Accessibility

> **Practice rule:** Flutter shares a UI framework, not every operating-system capability or policy. Explain the Dart/native boundary, resource owner, unsupported/denied behavior, lifecycle recovery, and inclusive interaction. Verify platform- and SDK-specific guarantees against the targets the product actually supports.

## PLATFORM-001 — How do you choose a plugin or custom platform channel?

**Tags:** `platform` `plugins` `beginner`
**Expected depth:** 4 minutes
**Related:** [Platform integration foundations](../../11-platform-integration-and-accessibility.md), [platform-channel lab](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** When do you use an existing plugin, and when do you write a platform channel?

**Concise answer:** First verify whether a maintained plugin meets the feature, platform, lifecycle, permission, and support requirements. Use a custom channel when there is a concrete gap, and keep its Dart-facing API narrow, typed, documented, and independently testable.

**Example:** A maintained camera plugin may satisfy capture and permission needs across targets. A proprietary native SDK feature not exposed by the plugin may justify a small wrapper/channel rather than mirroring the entire SDK.

**Trade-off / misconception:** “Plugin” does not mean maintenance-free; “custom channel” does not mean more control for free. Evaluate ownership of native code, releases, compatibility, CI, and incident debugging.

**Follow-up:** What evidence do you gather about a plugin before adopting it in a long-lived product?

## PLATFORM-002 — Compare MethodChannel, EventChannel, and BasicMessageChannel

**Tags:** `platform` `channels` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Channel types and communication patterns](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** Which platform channel type fits a one-shot call, native event stream, or message protocol?

**Concise answer:** `MethodChannel` fits Dart-initiated method calls with a result; `EventChannel` exposes a native-to-Dart event stream; `BasicMessageChannel` supports message exchange with a chosen codec. Select by communication pattern, then define schema, errors, cancellation, ownership, and compatibility explicitly.

**Example:** Read a one-time battery value through a method call; observe sensor samples through an event stream whose subscription starts on listen and releases native resources on cancel.

**Trade-off / misconception:** Channel type does not provide application-level durability, ordering guarantees, or automatic schema evolution. Those are part of the contract and implementation.

**Follow-up:** How would you correlate request and response messages in a custom message protocol?

## PLATFORM-003 — Design a Dart/native contract

**Tags:** `platform` `api-design` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Define the channel contract](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** What should be specified before implementing a new native channel API?

**Concise answer:** Define operation/event names, argument and result schema, units/nullability, supported platforms, error codes, version compatibility, threading, cancellation, resource lifetime, timeout behavior, and unsupported-platform behavior. Make validation and ownership explicit.

**Example:** A location operation specifies coordinate units, accuracy, permission-denied/restricted outcomes, whether the call is one-shot or streamed, and how native sampling stops when Dart cancels.

**Trade-off / misconception:** A `Map<String, Object?>` payload is not a contract by itself. String keys and undocumented null/default conventions are easy to drift across Dart and native implementations.

**Follow-up:** When would generated bindings such as Pigeon be worth adding, and what workflow do they create?

## PLATFORM-004 — Handle platform errors and missing implementations

**Tags:** `platform` `errors` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Typed Dart wrappers and failures](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md), [platform foundations](../../11-platform-integration-and-accessibility.md)

**Question:** How should a Dart feature respond to `PlatformException`, unsupported capabilities, or a missing plugin implementation?

**Concise answer:** Translate expected native error codes into stable app-level outcomes at one adapter boundary. Distinguish user denial, unavailable hardware, unsupported platform, cancellation, and unexpected integration defects; expose an alternative/recovery path where appropriate.

**Example:** Camera denied can offer a settings/help action; camera hardware unavailable can offer upload-from-files; `MissingPluginException` in production may indicate a packaging/registration defect and should be diagnosable.

**Trade-off / misconception:** Converting every platform exception into “feature unavailable” hides bugs such as incorrect channel names or incomplete registration.

**Follow-up:** Which failures should be shown to the user, retried, logged, or treated as developer errors?

## PLATFORM-005 — Platform threads and large channel payloads

**Tags:** `platform` `performance` `advanced`
**Expected depth:** 4 minutes
**Related:** [Native threading and message transfer](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md), [Flutter performance](../../04-layout-rendering-and-performance.md)

**Question:** What performance concerns apply to platform channels?

**Concise answer:** Channel messages have serialization/transfer costs; expensive native work should follow platform threading requirements and must not block the UI thread. Avoid repeated large payload copies or high-rate unbounded event streams; use an intentional file/URI or streaming strategy when appropriate.

**Example:** Return a file reference and metadata for a large recording rather than copying a huge byte array over a method channel. Throttle/batch sensor samples if the consumer does not need every event.

**Trade-off / misconception:** Moving computation to native code is not automatically faster if serialization, copies, context switches, or synchronization dominate. Profile representative devices and payloads.

**Follow-up:** How would you measure whether the bottleneck is Dart work, channel transfer, or native processing?

## PLATFORM-006 — Native event-stream ownership

**Tags:** `platform` `lifecycle` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Event streams and resource ownership](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** Who owns native resources behind an `EventChannel` stream?

**Concise answer:** Define the subscription owner and make listen/cancel start and stop native work consistently. Handle multiple subscribers, stream errors, app lifecycle, permission changes, and disposal; do not leave sensors or callbacks running after their feature no longer needs them.

**Example:** A route-owned sensor stream starts when the route becomes active and cancels when the route is removed; if the sensor service is shared across routes, a higher-level owner coordinates reference-counted or shared subscription policy.

**Trade-off / misconception:** A Dart subscription being canceled only releases native resources if the plugin/channel implementation wires cancellation correctly. Test the lifecycle at the adapter and device boundaries.

**Follow-up:** How should a shared stream behave when one of several consumers cancels?

## PLATFORM-007 — Plugin platform support and version compatibility

**Tags:** `platform` `compatibility` `senior`
**Expected depth:** 4 minutes
**Related:** [Plugin selection](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md), [platform compatibility](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** How do you establish that a plugin is safe for the product's platform matrix?

**Concise answer:** Check maintenance and license, supported platforms/OS versions, embedding and SDK constraints, permission behavior, lifecycle/background support, known issues, native dependency conflicts, and test/build coverage. Confirm required behavior on actual targets and define a fallback when unsupported.

**Example:** A plugin may support Android and iOS but not web or desktop; the app should capability-gate the feature rather than fail at runtime or infer support from a device name.

**Trade-off / misconception:** “It compiles” on the developer's platform does not prove it is registered or supported across the product matrix. Reassess dependencies during SDK/OS upgrades.

**Follow-up:** What would you do if a plugin is critical but its maintainer is inactive?

## PLATFORM-008 — Ask for permissions in context

**Tags:** `permissions` `ux` `beginner`
**Expected depth:** 3 minutes
**Related:** [Permission UX and privacy](../../11-platform-integration-and-accessibility.md), [permission integration lab](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** When and how should an app request a runtime permission?

**Concise answer:** Request the minimum permission when the user reaches the feature that needs it, explain the value in context, and handle denial gracefully. Align platform manifests/entitlements with runtime requests and current OS/store policy; avoid prompting repeatedly without user intent.

**Example:** Ask for camera access after the user chooses “Take a photo,” not at app startup before they understand why. If denied, preserve the flow and offer an allowed alternative where possible.

**Trade-off / misconception:** A pre-permission education screen cannot guarantee the OS prompt will be granted. Do not gate unrelated features behind a permission.

**Follow-up:** How would you avoid losing the user's action when the permission prompt interrupts the app?

## PLATFORM-009 — Model permission states beyond granted/denied

**Tags:** `permissions` `state-modeling` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Permission outcomes](../../11-platform-integration-and-accessibility.md), [platform channel lab](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** Which permission outcomes may need distinct handling?

**Concise answer:** Depending on platform and permission, distinguish granted, denied but requestable, permanently denied/restricted, limited access, not applicable/unavailable, and request cancellation. Map platform-specific values into a feature-level state and make the user recovery path clear.

**Example:** Limited photo-library selection should let the user proceed with selected items; permanent denial may require a settings explanation; unavailable hardware may require a different workflow entirely.

**Trade-off / misconception:** Permission APIs differ across OS releases and plugins. Do not assume a single universal Boolean maps every platform's consent model.

**Follow-up:** How should the UI respond if permission is revoked in Settings while the app is backgrounded?

## PLATFORM-010 — Permission is not authorization

**Tags:** `permissions` `security` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Permissions and authorization](../../11-platform-integration-and-accessibility.md), [security and privacy](../../12-security-and-privacy.md)

**Question:** Does a granted device permission authorize access to the user's server-side data?

**Concise answer:** No. Device permission controls access to a local platform capability; authentication and server-side authorization control access to remote resources. Enforce authorization on the server and validate current account/session for every protected action.

**Example:** Camera permission lets the app capture an image; it does not authorize uploading that image to another user's workspace or accessing a protected account endpoint.

**Trade-off / misconception:** Hiding a button or checking a permission on the client is not a security boundary for backend data.

**Follow-up:** What should happen if device permission is granted but the authenticated user lacks feature authorization?

## PLATFORM-011 — Background execution guarantees

**Tags:** `platform` `background-work` `senior`
**Expected depth:** 4 minutes
**Related:** [Background work foundations](../../11-platform-integration-and-accessibility.md), [lifecycle and process death](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** Can you guarantee a Dart future, timer, or scheduled background task will execute at an exact time?

**Concise answer:** No. Operating systems can defer, constrain, suspend, or terminate background work. Use platform-supported scheduling for durable work, persist operation state, make jobs idempotent and resumable, and design for expiration, retry, and reconciliation without promising exact execution times.

**Example:** Persist upload identity and progress, use a supported background transfer mechanism when requirements demand it, then reconcile server status on foreground resume.

**Trade-off / misconception:** A background isolate or periodic Dart timer does not bypass OS lifecycle policy. Push delivery is also best-effort, not a durable transaction channel.

**Follow-up:** What product requirement might justify a foreground service or equivalent platform mechanism, and what user-visible costs come with it?

## PLATFORM-012 — Lifecycle callbacks and process death

**Tags:** `lifecycle` `reliability` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Lifecycle interruptions](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md), [platform foundations](../../11-platform-integration-and-accessibility.md)

**Question:** Why should critical persistence not depend only on an app lifecycle callback?

**Concise answer:** The OS may kill the process without a final callback, and callback sequences vary by platform/version. Treat lifecycle notifications as opportunities to pause/release/reconcile, but persist important user intent when it occurs or checkpoint it explicitly.

**Example:** Save a draft transactionally when the user edits or submits; use background/resume callbacks to pause camera work and refresh stale data, not as the only time the draft is saved.

**Trade-off / misconception:** “We save on pause” does not cover crashes, force-quit, process death, or interrupted asynchronous writes.

**Follow-up:** How would you test recovery when the app is terminated during a multi-step flow?

## PLATFORM-013 — Restoration versus durable persistence

**Tags:** `lifecycle` `state` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Restoration and persistence](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** Compare in-memory state, Flutter restoration, local durable storage, and server state.

**Concise answer:** In-memory state supports the current process; restoration supports selected small UI/navigation state when the platform/framework restoration flow is available; local storage preserves durable drafts/offline operations; server state is canonical remote business data and may require reconciliation. Pick the smallest recovery mechanism that meets the product contract.

**Example:** Restore the selected tab or route ID, load a durable draft from a database, reconstruct controllers, then revalidate the record with the server when appropriate.

**Trade-off / misconception:** A restoration bundle is not a database and should not contain controllers, open sockets, credentials, or an unbounded object graph. Durable local data needs privacy, schema, and migration policy.

**Follow-up:** What information is safe and sufficient to restore a route after process death?

## PLATFORM-014 — Resume from background safely

**Tags:** `lifecycle` `networking` `senior`
**Expected depth:** 4 minutes
**Related:** [Foreground/background policy](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md), [realtime recovery](../../deep-dives/networking/02-realtime-communication-and-sync.md)

**Question:** What should a feature do when the app returns to the foreground?

**Concise answer:** Reassess which data/resources are stale or unavailable, coalesce duplicate refresh triggers, verify session/account identity, and reacquire/reconnect only what the feature needs. Reconcile missed events or background task results from durable cursors/operation IDs.

**Example:** A live feed reauthenticates and resumes from its last cursor, fetches missed items, then updates the cache. A camera route reacquires permission and hardware before resuming preview.

**Trade-off / misconception:** Reissuing every request on every resume can cause request storms and stale response races. Connectivity status is only a hint; handle actual request outcomes.

**Follow-up:** How do you distinguish app lifecycle from route visibility or a retained tab becoming visible?

## PLATFORM-015 — Recover after process death

**Tags:** `lifecycle` `recovery` `advanced`
**Expected depth:** 5 minutes
**Related:** [Recovery algorithm](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** Describe a safe restoration/recovery sequence after process death.

**Concise answer:** Parse minimal versioned identifiers, validate account/session ownership and inputs, reconstruct current dependencies in correct scopes, load durable local state, render recoverable state, then reconcile with canonical remote data. Discard or migrate invalid/obsolete recovery data safely.

**Example:** Restore `draftId` and route ID, check the active account, load the draft, rebuild its controller, display local edits, and sync using a durable operation ID.

**Trade-off / misconception:** Do not serialize a live controller or trust a restored route/deep-link payload as authorization. Reconstruct services and validate data at boundaries.

**Follow-up:** Which recovery steps must remain safe if the process dies again halfway through startup?

## PLATFORM-016 — Push notification and deep-link handling

**Tags:** `platform` `navigation` `security` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Navigation and deep linking](../../06-navigation-and-deep-linking.md), [lifecycle recovery](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** How should a Flutter app handle a notification tap that opens protected content?

**Concise answer:** Treat the notification as a navigation hint, validate its payload and route, wait for required app/session initialization, verify current authentication and authorization, then fetch canonical content through the normal data boundary. Handle expired, malformed, or unauthorized targets with a safe fallback.

**Example:** A notification can carry an opaque order ID; after sign-in, the app verifies access to that order before rendering details rather than trusting embedded order data.

**Trade-off / misconception:** Push delivery can be delayed, duplicated, or dropped, and the payload is not proof of authorization. Avoid sensitive content in lock-screen-visible payloads unless product/privacy policy allows it.

**Follow-up:** How do you avoid navigating twice when the same notification intent is delivered through multiple startup callbacks?

## PLATFORM-017 — What is the semantics tree?

**Tags:** `accessibility` `semantics` `beginner`
**Expected depth:** 3 minutes
**Related:** [Accessibility foundations](../../11-platform-integration-and-accessibility.md), [semantics lab](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** What does Flutter's semantics tree provide?

**Concise answer:** It exposes accessible labels, values, roles, states, and actions to platform accessibility services. It is related to but distinct from the widget/render trees; visual presence alone does not ensure a control is understandable or actionable to assistive technology.

**Example:** An icon-only favorite button needs a meaningful localized label, button role/action, and state such as selected/favorited, not just a decorative star glyph.

**Trade-off / misconception:** Adding `Semantics` everywhere can produce duplicate or confusing announcements. Prefer standard semantic controls and only adjust/group/exclude semantics with a tested reason.

**Follow-up:** How do you represent a changing progress value accessibly?

## PLATFORM-018 — Label, value, hint, state, and action

**Tags:** `accessibility` `semantics` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Semantics contract](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md), [accessibility foundations](../../11-platform-integration-and-accessibility.md)

**Question:** What should an accessible custom control communicate?

**Concise answer:** Provide a concise localized label, meaningful role, current value/state, and available action. A hint can clarify a non-obvious result but should not repeat the label. Ensure the accessible action triggers the same behavior as touch/keyboard interaction.

**Example:** A custom toggle announces “Notifications, on” and exposes a toggle action; updating it changes the semantic value as well as the visual switch.

**Trade-off / misconception:** A label alone does not communicate checked/selected/disabled state. Avoid embedding all information into one long string if structured semantics are available.

**Follow-up:** How would you test that visual and semantic state remain synchronized?

## PLATFORM-019 — Group, merge, or exclude semantics

**Tags:** `accessibility` `semantics` `advanced`
**Expected depth:** 4 minutes
**Related:** [Semantics composition](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** When should related widgets be merged into one semantic node or excluded from semantics?

**Concise answer:** Group when several visual parts form one understandable accessible unit; exclude decorative/redundant descendants when they add noise. Preserve useful navigation, labels, values, and independent actions. Inspect the resulting semantics tree rather than choosing based only on visual grouping.

**Example:** A product card may expose one combined summary label, while its “Add to cart” and “Favorite” controls remain separately navigable actions.

**Trade-off / misconception:** Merging an entire interactive card can hide nested actions or make focus order confusing; excluding semantics can make meaningful content disappear to screen readers.

**Follow-up:** How would you design semantics for a card with both navigation and a nested favorite button?

## PLATFORM-020 — Screen-reader testing

**Tags:** `accessibility` `testing` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Accessibility testing](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md), [platform testing](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** How do automated semantics tests and manual screen-reader testing complement each other?

**Concise answer:** Automated tests catch regressions in exposed labels, roles, values, actions, and state. Manual VoiceOver/TalkBack testing validates announcement clarity/order, focus movement, gesture conventions, dynamic updates, and platform behavior that the widget test binding does not fully reproduce.

**Example:** A test asserts that a submit control has an accessible label and is disabled while submitting; a device test checks the spoken announcement and whether focus returns sensibly after an error dialog.

**Trade-off / misconception:** A passing semantics-tree assertion is necessary evidence for many controls but not proof of a usable end-to-end assistive experience.

**Follow-up:** Which part of a live region or asynchronous status announcement would you verify manually?

## PLATFORM-021 — Touch, pointer, and gesture behavior

**Tags:** `accessibility` `input` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Input and gesture pipeline](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** Why should an ordinary action use a semantic button instead of a raw pointer listener?

**Concise answer:** Standard button controls provide established tap behavior, focus/keyboard activation, semantics/actions, enabled state, and platform interaction conventions. Raw pointer handling is appropriate for specialized input such as drawing or custom sampling, where the app intentionally implements pointer lifecycle and cancellation.

**Example:** Use an `IconButton` for favorite; use a `Listener` for a drawing canvas where pointer IDs, movement coordinates, and cancel/up events are part of the feature.

**Trade-off / misconception:** Making a `GestureDetector` visually respond to touch does not automatically give it a useful semantic role, keyboard activation, or focus indication.

**Follow-up:** What layers would you inspect when a tap works visually but screen-reader activation does nothing?

## PLATFORM-022 — Gesture arena and nested interactions

**Tags:** `flutter` `gestures` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Gesture arena](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** Explain the gesture arena and how it helps debug a nested scroll/drag conflict.

**Concise answer:** Hit-tested recognizers observe pointer sequences and compete to interpret them; a recognizer accepts/rejects based on movement/time rules, and a winner generally owns that gesture contest. Identify hit targets, recognizers, axes, and intended UX before changing hit-test behavior or adding raw-pointer workarounds.

**Example:** A horizontal card dismiss gesture inside a vertical feed should generally let vertical motion scroll the feed while sufficiently horizontal motion dismisses the card.

**Trade-off / misconception:** `HitTestBehavior.opaque` changes hit testing but does not make parent and child recognizers both win the same gesture. Nested taps do not behave like DOM event bubbling.

**Follow-up:** How would you redesign a card with a tap action and a separate nested favorite action?

## PLATFORM-023 — Keyboard, focus, shortcuts, and actions

**Tags:** `accessibility` `keyboard` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Keyboard and focus](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** What is required for a Flutter feature to work well with keyboard and external input?

**Concise answer:** Provide logical focus traversal and visible focus indication, expected activation keys for standard controls, intentional shortcuts/actions, and support for pointer/hover behavior where required. Manage manually owned focus nodes and avoid stealing or trapping focus.

**Example:** A desktop form groups focus traversal, maps a platform-appropriate save shortcut to an intent/action, and keeps Tab order aligned with visual/reading order.

**Trade-off / misconception:** Touch-only UI may be inaccessible on desktop/web or tablets with external keyboards. A shortcut should not unexpectedly override text editing or OS commands.

**Follow-up:** How do you test focus order and shortcut behavior without relying on a physical keyboard for every test?

## PLATFORM-024 — Text scaling and localization

**Tags:** `accessibility` `i18n` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Accessible text and localization](../../11-platform-integration-and-accessibility.md), [responsive input lab](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** How do text scaling and localization affect layout and accessibility?

**Concise answer:** Text can grow, translate, wrap differently, and change direction. Avoid fixed-height text assumptions and clipped layouts; use localized complete messages, support right-to-left direction, test long strings and large text scale, and preserve readable hierarchy and reachable actions.

**Example:** A dialog with a long translated confirmation message should wrap and scroll at large text scale rather than clipping or placing its primary action off-screen.

**Trade-off / misconception:** Testing only the default locale and standard font scale misses real-world overflow. Do not concatenate sentence fragments that translators cannot reorder naturally.

**Follow-up:** How would you test a narrow screen, long German-like strings, RTL text, and maximum supported scaling?

## PLATFORM-025 — Contrast, color, target size, and reduced motion

**Tags:** `accessibility` `inclusive-design` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Inclusive interaction](../../11-platform-integration-and-accessibility.md), [accessibility lab](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md)

**Question:** What inclusive interaction requirements are easy to miss in a visually polished screen?

**Concise answer:** Do not use color as the sole state cue; maintain sufficient contrast, adequate and separated targets, readable scaling, reduced-motion preferences where relevant, and alternatives to time-limited interactions. Validate across themes and input modes.

**Example:** A selected filter uses a checkmark and text/state in addition to color; a small visual icon sits inside a larger tappable button with clear spacing from adjacent controls.

**Trade-off / misconception:** A beautiful default-size screenshot does not prove usability at high contrast, large text, reduced motion, or one-handed/touch input.

**Follow-up:** How would you prioritize accessibility fixes when several WCAG-related issues exist in one release?

## PLATFORM-026 — Responsive versus adaptive design

**Tags:** `flutter` `adaptive-ui` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Adaptive behavior](../../11-platform-integration-and-accessibility.md), [multi-window and resizable layouts](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** Compare responsive layout with adaptive behavior in Flutter.

**Concise answer:** Responsive layout fits available constraints; adaptive behavior may change composition or interaction based on available space, input capabilities, or platform conventions. Use constraints/capabilities rather than brittle device-name checks, and preserve task flow and accessibility across breakpoints.

**Example:** A catalog can show a single-column list at narrow widths and a master-detail layout when space permits; keyboard focus and navigation adapt when pointer/keyboard input is available.

**Trade-off / misconception:** A tablet is not simply a stretched phone, and platform-specific appearance is not always required. Adapt to product needs and supported interaction conventions rather than user-agent guesses.

**Follow-up:** Which state should be window-local versus shared across multiple windows?

## PLATFORM-027 — Multi-window, foldable, and resizable layouts

**Tags:** `adaptive-ui` `lifecycle` `advanced`
**Expected depth:** 5 minutes
**Related:** [Multi-window and adaptive behavior](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md)

**Question:** What architectural assumptions break when an app supports multiple windows or resizable layouts?

**Concise answer:** A single global navigation/selection state may no longer represent multiple independent windows. Separate shared session/account state from window-local route, selection, and draft state; respond to changing constraints/safe areas/insets and test meaningful compact/medium/expanded layouts.

**Example:** Two desktop windows can share authentication and repository data but have independent selected documents and navigation stacks.

**Trade-off / misconception:** Hard-coded device categories/orientation locks do not address actual window size, split-screen, fold hinges, or user resizing. Exact platform capabilities must be verified on target OS versions.

**Follow-up:** How would you prevent a resize from losing in-progress form state?

## PLATFORM-028 — Capability detection and unsupported targets

**Tags:** `platform` `compatibility` `intermediate`
**Expected depth:** 3 minutes
**Related:** [Platform compatibility foundations](../../11-platform-integration-and-accessibility.md), [platform capability matrix](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** How should a cross-platform feature handle a capability that is unavailable on one target?

**Concise answer:** Model capability/support as an explicit boundary and provide a deliberate fallback or disabled explanation. Use constraints, platform APIs, or plugin capability results as appropriate; avoid assuming that device name or operating system alone proves hardware/service availability.

**Example:** If biometrics are unavailable or not enrolled, offer the supported account-authentication fallback while preserving equivalent security requirements.

**Trade-off / misconception:** Conditional imports/build flags can choose an implementation, but runtime support, hardware, permission, and service availability may still differ.

**Follow-up:** How would you keep capability checks from leaking through every widget and domain rule?

## PLATFORM-029 — Test platform channels and native integrations

**Tags:** `testing` `platform` `senior`
**Expected depth:** 5 minutes
**Related:** [Platform integration tests](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md), [testing strategy](../../deep-dives/architecture/04-testing-strategy-and-deterministic-systems.md)

**Question:** What claims can a mocked method channel prove, and what requires a device integration test?

**Concise answer:** A mock channel can test the Dart wrapper's message mapping, result parsing, and error handling. It cannot prove native registration, plugin implementation behavior, OS permission UI, lifecycle integration, hardware availability, or target-specific threading; use native/device tests for those claims.

**Example:** Unit-test a platform adapter's mapping for `PERMISSION_DENIED`; on representative Android/iOS devices, test plugin registration and denial/regrant behavior through actual OS flows.

**Trade-off / misconception:** Testing only real devices makes feedback slow and hard to reproduce; testing only mocked channels leaves the native boundary unverified. Layer the tests around claims.

**Follow-up:** What artifacts would you collect when a plugin test fails on only one OS version?

## PLATFORM-030 — Test permission denial and recovery

**Tags:** `testing` `permissions` `intermediate`
**Expected depth:** 4 minutes
**Related:** [Permission handling](../../11-platform-integration-and-accessibility.md), [platform testing lab](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** How would you test both granted and denied permission paths?

**Concise answer:** Unit/widget-test the app-level permission state machine through an injected permission adapter, including requestable denial, restricted/permanent denial, limited access, cancellation, and unavailable capability where applicable. Add device tests for actual OS prompts/settings behavior on the supported matrix.

**Example:** Test that a denied camera permission preserves the selected workflow and offers a file-picker alternative; a device test verifies the OS denial and subsequent settings regrant path.

**Trade-off / misconception:** Permission prompts can be one-time or OS-managed and may not appear as expected on every test run. Reset device/app permission state explicitly and avoid assuming prompts are deterministic without setup.

**Follow-up:** How should the app behave if permission changes while it is backgrounded?

## PLATFORM-031 — Build a platform support matrix

**Tags:** `platform` `delivery` `senior`
**Expected depth:** 5 minutes
**Related:** [Platform compatibility](../../deep-dives/production/01-lifecycle-process-death-and-compatibility.md), [plugin integration](../../deep-dives/networking/05-platform-channel-and-plugin-integration.md)

**Question:** How do you define and maintain a support matrix for a Flutter product?

**Concise answer:** List target platforms, minimum/current OS/SDK versions, device/input classes, required capabilities, plugin/native dependencies, lifecycle/background expectations, and test/build coverage. Assign ownership for updates and validate claims in CI and on representative devices as dependencies/OS versions change.

**Example:** Document that a capture feature is supported on Android/iOS, degrades to file import on web, and is unavailable on a target lacking the required hardware; specify which OS versions receive release tests.

**Trade-off / misconception:** “Flutter supports this platform” does not mean every plugin or app feature does. A broad support claim without build, test, and operational evidence creates release risk.

**Follow-up:** How would you safely drop support for an older OS version used by a small but important customer segment?

## PLATFORM-032 — Senior accessibility and platform review

**Tags:** `accessibility` `case-study` `senior`
**Expected depth:** 6 minutes
**Related:** [Platform integration and accessibility](../../11-platform-integration-and-accessibility.md), [gestures/input/accessibility lab](../../deep-dives/flutter-gestures-input-and-accessibility-lab.md), [senior engineering](../../16-senior-engineering-and-leadership.md)

**Question:** A feature works on touch phones but is difficult with screen readers, large text, keyboard input, and desktop windows. How do you lead the improvement?

**Concise answer:** Reproduce with affected input modes and users where possible; audit semantic roles/actions, focus order, scaling/localization, contrast/targets, constraints, and state transitions. Prioritize blockers by user impact, agree acceptance criteria with design/product/accessibility partners, implement in reusable controls where appropriate, and validate automated plus manual/device behavior across supported targets.

**Example:** Replace custom icon-only tap targets with semantic controls, expose selected/disabled state, support keyboard activation and visible focus, remove fixed-height text clipping, and add widget semantics plus representative VoiceOver/TalkBack/keyboard checks.

**Trade-off / misconception:** A one-off `Semantics` wrapper or screenshot audit is not a complete accessibility strategy. Fix the interaction model and shared component patterns; track residual platform-specific gaps honestly.

**Follow-up:** What evidence would you present to show the change improved access rather than merely passing a checklist?

## Self-score and practice log

Score each question **0–3** using the [practice index](README.md). Record evidence such as a channel contract, permission matrix, accessibility audit, device test, or mock-interview feedback.

| ID | Score | Evidence / next action |
|---|---:|---|
| PLATFORM-001–008 |  |  |
| PLATFORM-009–016 |  |  |
| PLATFORM-017–024 |  |  |
| PLATFORM-025–032 |  |  |
