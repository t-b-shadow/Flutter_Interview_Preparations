# 06 — Navigation and Deep Linking

> **Goal:** Design route flows that work for in-app navigation, external links, authentication, nested navigation, and state restoration.

## 1. Navigation model

Navigation is application state: the route stack or route configuration determines what content is visible. Consider whether the app is a simple stack-based flow, has independent tabs/stacks, needs browser URLs, or must support complex redirects and restoration.

Flutter offers imperative navigation with `Navigator` and declarative routing with `Router`. Many production apps use a routing package (such as `go_router`) to organize declarative routes and deep links. Evaluate package maintenance, nested-navigation support, URL behavior, testability, and team familiarity instead of assuming a package is mandatory.

### Imperative navigation

```dart
Navigator.of(context).push<void>(
  MaterialPageRoute<void>(builder: (_) => const ItemPage()),
);
```

Return values allow a route to report a result:

```dart
final selected = await Navigator.of(context).push<String>(
  MaterialPageRoute<String>(builder: (_) => const PickerPage()),
);
if (!context.mounted) return;
if (selected != null) setState(() => currentSelection = selected);
```

Imperative navigation is direct and suitable for many local flows. As route graphs, browser URLs, deep links, nested navigators, and auth redirects grow, centralizing route policy can improve consistency.

## 2. Declarative routing and route state

A declarative router maps a location/configuration to a page stack. This can make it easier to represent deep links, browser history, and redirects. The exact API depends on the chosen router and version; keep route definitions and navigation policy in a clear module rather than scattering string paths throughout widgets.

A route should parse and validate parameters at the boundary. Treat external URL values as untrusted input: validate IDs, enum values, optional query parameters, and authorization on the server. A deep link is not proof that a user may access the linked resource.

## 3. Deep links and app links

A deep link connects a URI to an in-app destination. Mobile platforms distinguish custom URI schemes from verified web links (for example, Android App Links and iOS Universal Links). Platform association files, entitlements, manifest configuration, and domain verification are part of the feature—not just Dart routing code.

A robust flow should:

1. Parse the URI and reject malformed or unsupported paths.
2. Resolve required identifiers and query values.
3. Check whether the user has an active session.
4. Preserve the intended destination through sign-in if policy allows.
5. Verify authorization and fetch current data after authentication.
6. Show a recoverable unavailable/not-found state when needed.

Avoid putting secrets or sensitive personal data in URLs, which can be logged or shared. Do not assume the app is already initialized or online when a link arrives.

## 4. Authentication redirects

Routing can enforce navigation policy, but it must not replace data-layer/backend authorization. Keep unauthenticated destinations explicit and avoid redirect loops. When a user signs in, return to a validated safe destination; do not accept arbitrary external redirect URLs without strict allowlisting.

Decide what happens on sign-out: clear protected route state, dismiss sensitive screens, and ensure cached protected data follows the app's security policy. Coordinate auth-state changes with the router rather than making every screen independently guess what to do.

## 5. Nested navigation and tabs

Tabs may require independent navigation stacks so switching tabs preserves each tab's place. Nested navigators can model this, but introduce route ownership and back-button complexity. Decide:

- which navigator owns each route,
- what back means at the root of each tab,
- how a deep link selects a tab and nested destination,
- what state should be restored after process recreation.

Test Android system back, iOS navigation gestures, browser back/forward where relevant, and keyboard navigation on desktop/web.

## 6. State restoration

A route stack and a widget's transient state are different restoration concerns. Restoration may include route location, selected tab, scroll position, or form state, subject to privacy and product requirements. Do not persist secrets or sensitive form content merely for convenience. Restoration APIs and router support vary; define expected behavior on process death and test it on each target platform.

## 7. Navigation side effects and UI lifecycle

Do not navigate from `build`; it can execute more than once. Trigger navigation from an explicit user action or a controlled effect after a state transition. After awaiting a route or other future, check `context.mounted` before using the context or state. Avoid using `GlobalKey<NavigatorState>` as a universal escape hatch; central navigation access can be justified, but should have clear ownership and test seams.

## 8. Interview questions

### Q1. When would you choose `Navigator` versus a declarative router?

**Answer:** For a small local stack flow, imperative `Navigator` APIs are often clear. For URL-addressable routes, deep links, nested stacks, browser history, or centralized redirects, declarative routing can make route state and policy more explicit. I weigh complexity, platform requirements, and team familiarity.

### Q2. How do you secure a deep link?

**Answer:** I validate and parse its structure, treat parameters as untrusted, require normal authentication, and verify authorization through the trusted data/backend boundary. I avoid secrets in URLs and validate any post-login return destination to prevent open redirects.

### Q3. How would you support a protected deep link for a signed-out user?

**Answer:** Parse and retain a validated internal destination, send the user through sign-in, then re-check session and authorization and navigate to the destination or a safe error state. I also ensure auth redirects cannot loop and that sign-out clears protected navigation/data appropriately.

### Q4. What makes nested navigation hard?

**Answer:** Back behavior, stack ownership, deep-link mapping, and restoration must be defined across navigators. I model the expected user flows first, then choose nested navigators only where independent stacks are required.

## 9. Exercises and checklist

1. Sketch route behavior for home, item detail, sign-in, and a deep link to a protected item.
2. Define malformed, unauthorized, offline, and not-found outcomes for a link.
3. Design tab navigation with independent stacks and document back behavior.
4. [ ] Validate external route input. [ ] Avoid navigation in `build`. [ ] Handle auth redirects without loops. [ ] Consider restoration/privacy. [ ] Test platform back behavior.

## Related material

- [State management and data flow](05-state-management-and-data-flow.md)
- [Persistence and offline-first](08-persistence-and-offline-first.md)
- [Security and privacy](12-security-and-privacy.md)
