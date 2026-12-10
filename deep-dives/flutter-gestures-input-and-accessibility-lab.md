# Deep Dive — Flutter Gestures, Input, and Accessibility Lab

> **Goal:** Explain how pointer events become gestures, design predictable touch/keyboard/focus interactions, expose a useful semantics tree, and verify inclusive behavior with repeatable tests.
>
> **Stability note:** Gesture, focus, semantics, and text-scaling widgets are public APIs. The gesture arena is a useful model of current framework behavior, but exact recognizer ordering and platform accessibility announcements may vary by SDK and platform. Test on the Flutter version and devices you ship.

**Prerequisites:** [Flutter fundamentals](../03-flutter-fundamentals-and-widget-system.md), [platform integration and accessibility](../11-platform-integration-and-accessibility.md), [frames and reconciliation](flutter-frame-and-reconciliation.md), and [layout/rendering](flutter-layout-rendering-lab.md).

## 1. Input is a pipeline, not a callback

A touchscreen, mouse, stylus, or trackpad produces pointer events. Flutter hit-tests the rendered tree to find the targets under the pointer. Hit-tested render objects receive pointer events; gesture recognizers observe sequences and compete to interpret them. If a recognizer wins, its high-level callbacks run. Separately, keyboard events travel through focus and action handling, and assistive technologies interact through semantics actions.

```text
hardware/platform input
  -> pointer or key event
  -> hit test / focus routing
  -> recognizer or shortcut/action
  -> application intent
  -> state transition
  -> visual and semantic update
```

Keep these layers distinct while debugging. A missing tap could be a hit-test/overlay problem, a recognizer competition, disabled control state, or a callback/state bug. A control that works by touch but not a screen reader likely has a semantics/action issue, not a gesture issue.

## 2. Pointer events versus gestures

### Pointer events

Pointer events are low-level facts: a pointer went down, moved, or up at a position, or was canceled. They are appropriate for drawing, drag surfaces with custom sampling, hover inspection, or specialized input devices. They require you to handle pointer identity, event lifecycle, cancellation, device kind, and coordinate transforms yourself.

```dart
Listener(
  onPointerDown: (event) {
    debugPrint('pointer=${event.pointer} kind=${event.kind}');
  },
  onPointerMove: (event) {
    // Use event.localPosition for this listener's local coordinate space.
  },
  onPointerCancel: (event) {
    // Release any per-pointer resources or temporary state.
  },
  child: const CustomPaint(painter: DrawingSurfacePainter()),
)
```

Do not build an ordinary button from raw pointers. That would duplicate tap slop, cancellation, accessibility actions, keyboard activation, focus, hover, and platform conventions.

### Gestures

Gesture recognizers interpret pointer sequences: tap, double tap, long press, drag, scale, and related interactions. `GestureDetector` is usually the right abstraction for a custom gesture. For ordinary actions, prefer `IconButton`, `TextButton`, `FilledButton`, `InkWell`, or another semantic Material/Cupertino control; standard controls provide established interaction and semantics behavior.

```dart
GestureDetector(
  behavior: HitTestBehavior.opaque,
  onTap: onOpen,
  onLongPress: onShowActions,
  child: const SizedBox(
    width: 48,
    height: 48,
    child: Center(child: Icon(Icons.more_horiz)),
  ),
)
```

`HitTestBehavior` controls how a render target participates in hit testing. It does not make an ancestor and descendant both win the same gesture. `opaque` can make the detector's bounds hittable even when its child is visually transparent; `translucent` can allow targets behind it to also be hit-tested; `deferToChild` depends on a child hit. Verify the desired interaction with the actual stacking and parent/child structure.

## 3. Gesture arena and competing recognizers

When multiple recognizers observe a pointer sequence, they enter a gesture arena. The recognizers accept or reject based on the sequence; one interpretation generally wins for a given pointer/gesture contest. This is why a vertical scroll view can win over a row's horizontal drag, or why a parent tap may not fire after a child tap recognizer claims the sequence.

The arena is a reasoning tool, not a promise that callbacks race in arbitrary order. Ask:

1. Which render objects were hit?
2. Which recognizers entered the contest?
3. What movement/time threshold made one recognizer accept?
4. Is a scrollable intentionally taking precedence?
5. Does the UX need simultaneous recognition, a different axis, or a different control?

Example conflict: a horizontally draggable card inside a vertical feed. The vertical scroll recognizer should usually win vertical motion, while the card's horizontal recognizer should win sufficiently horizontal motion. Prefer `Dismissible` or an existing interaction widget if its behavior matches. For specialized simultaneous or coordinated gestures, inspect `GestureArenaTeam` and recognizer APIs for the target SDK; do not add raw-pointer workarounds before identifying the actual conflict.

### Parent and child taps

A parent `GestureDetector` does not automatically receive a tap after a nested child detector handles it. Avoid treating bubbling as a web DOM-style event model. If both actions are required, redesign the interaction boundaries or intentionally coordinate callbacks/state. A clickable card with a nested favorite button should give each action a clear, separate target.

## 4. Dragging and coordinate correctness

Gesture callbacks report positions and deltas in coordinate spaces. `DragUpdateDetails.delta` is incremental movement; `primaryDelta` is the delta for the recognizer's primary axis when applicable. Local positions are relative to the receiving render object, while global positions are in the screen's coordinate space. Use local coordinates for drawing in a widget's canvas and global coordinates only when the use case truly needs screen-level positions.

Important edge cases:

- A gesture can be canceled; reset transient interaction state on cancel/end.
- Do not assume one pointer. Multi-touch changes scale/rotation and pointer lifecycle.
- A pointer can leave the original bounds during a drag. Decide whether the operation tracks it, cancels, or uses a drag target.
- Transform widgets affect coordinate interpretation; use the event's local/global values deliberately.
- For long-running streams, avoid allocating or rebuilding excessively on every move; batch or throttle work if it is safe for the interaction.

## 5. Keyboard, focus, shortcuts, and actions

Keyboard support matters on desktop/web, for external keyboards on tablets, and for users who navigate without touch. Focus indicates which control receives key input. `Focus`/`FocusNode` manage focus; `FocusTraversalGroup` and traversal policies manage order; `Shortcuts` map key combinations to intents; `Actions` invoke behavior for those intents.

```dart
class SaveIntent extends Intent {
  const SaveIntent();
}

class SaveShortcut extends StatelessWidget {
  const SaveShortcut({required this.child, required this.onSave, super.key});

  final Widget child;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyS, control: true): SaveIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          SaveIntent: CallbackAction<SaveIntent>(
            onInvoke: (intent) {
              onSave();
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}
```

Import `package:flutter/services.dart` for keyboard key types where needed. Platform shortcut conventions differ (for example, command versus control); choose activators intentionally or provide platform-appropriate mappings. Use `Focus` for custom key handling and manage/dispose a manually owned `FocusNode`; do not create a new node in every build. Avoid stealing focus unexpectedly, trapping users, or relying on hidden focus with no visible indication.

For standard controls, preserve expected activation keys and focus behavior. Ensure `Tab` traversal follows a logical reading/interaction order, and provide visible focus styling for custom controls. Shortcuts should not override text editing or OS-level commands in a surprising way.

## 6. Semantics: the accessibility-facing contract

The semantics tree communicates labels, values, roles, state, and available actions to screen readers and other assistive technology. It is not identical to the widget tree or render tree. A visually obvious icon can be semantically unnamed; a complex visual can be represented as one concise accessible control.

Use semantic controls first. Add `Semantics` when the default semantic meaning is missing or needs a deliberate adjustment. Localize labels and hints just like visible strings.

```dart
Semantics(
  button: true,
  label: localizedPlayLabel,
  value: isPlaying ? localizedPlayingValue : localizedPausedValue,
  onTap: onTogglePlayback,
  child: IconButton(
    tooltip: localizedPlayLabel,
    icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
    onPressed: onTogglePlayback,
  ),
)
```

This example illustrates semantic properties, but wrapping a standard button may duplicate or merge information depending on the tree. Inspect the resulting semantics and prefer setting a control's existing label/tooltip when that is sufficient. Do not expose implementation details or announce a label that contradicts the action.

### Merge, exclude, and live regions

- `MergeSemantics` can combine related descendants into one semantic unit, such as a short piece of text with an associated value. Use it only when one combined announcement is clearer.
- `ExcludeSemantics` removes descendant semantic nodes when they are redundant or decorative. Never exclude the only usable name/action for a control.
- `Semantics(container: true, ...)` can establish a semantic boundary; use grouping intentionally.
- Live-region behavior can announce changing content, but frequent updates become noisy. Announce meaningful status changes, not every progress tick.
- Decorative images should generally be excluded from semantics; informative images need concise alternative text.

A screen reader user must be able to discover the control, understand its purpose/state, and perform the same core action. A label alone does not add a usable action to an arbitrary visual. Where custom semantics actions are necessary, ensure they call the same domain intent as touch/keyboard input.

## 7. Text scaling and responsive content

Use the platform's text scaling rather than assuming a fixed accessibility font scale. Current Flutter APIs expose a `TextScaler` through `MediaQuery`; avoid hard-coded text scale multipliers and old APIs when targeting a newer SDK. Design layouts that can grow, wrap, and scroll instead of clipping at large text settings.

```dart
MediaQuery.withClampedTextScaling(
  minScaleFactor: 1.0,
  maxScaleFactor: 1.4,
  child: const CompactMetricLabel(),
)
```

Clamping text scaling should be rare and justified by a genuine layout constraint; it reduces user control. First try flexible layout, wrapping, scrolling, and alternate responsive composition. Test the largest supported accessibility text sizes, narrow widths, landscape, split-screen/resizable windows, and translated strings that expand. Avoid fixed-height cards around text unless overflow behavior is explicitly handled.

## 8. Localization, directionality, and accessible language

Localization is more than replacing strings. It includes plural/select rules, date/number/currency formatting, right-to-left layout, locale-aware fonts, translated accessibility names, and text expansion. Use generated localization resources (commonly Flutter's `gen-l10n`) rather than assembling sentence fragments or scattering untranslated constants.

- Put localized text in labels, tooltips, hints, validation errors, and status announcements.
- Avoid concatenating fragments whose grammar/order changes by locale.
- Use directional layout concepts (`start`/`end`) instead of assuming left/right when the meaning is logical direction.
- Verify icon direction only where the icon expresses direction; not every icon should be mirrored.
- Test RTL and pseudo/long translations to reveal clipping and hard-coded spacing.
- Give errors and status messages actionable wording, not only color or an unexplained icon.

## 9. Testing the interaction contract

### Widget tests

Widget tests are effective for callback behavior, visual state, keyboard traversal, and semantics. They do not reproduce every native screen reader or device input behavior.

```dart
testWidgets('accessible favorite control toggles from tap and keyboard', (tester) async {
  var favorite = false;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => IconButton(
            tooltip: favorite ? 'Remove favorite' : 'Add favorite',
            icon: Icon(favorite ? Icons.favorite : Icons.favorite_border),
            onPressed: () => setState(() => favorite = !favorite),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.byTooltip('Add favorite'));
  await tester.pump();
  expect(favorite, isTrue);

  final semantics = tester.ensureSemantics();
  expect(
    find.bySemanticsLabel('Remove favorite'),
    findsOneWidget,
  );
  semantics.dispose();
});
```

The above verifies a local semantic label and tap-driven state change. Add a separate focus/keyboard test for custom keyboard behavior, and use semantics actions (`tester.ensureSemantics`, `SemanticsTester`, or the current test API) to verify actions/flags when those are part of the contract. Exact helper APIs can vary; check the target SDK's `flutter_test` docs. Always dispose test semantics handles when required.

### Test matrix

| Dimension | Cases to include |
|---|---|
| Pointer | tap, long press, drag, cancel, overlapping targets, mouse hover where supported |
| Keyboard | traversal order, visible focus, activation, shortcut, text-field interaction |
| Semantics | localized label, role, enabled/selected/checked state, action, grouping |
| Text/layout | large text, narrow width, landscape/resizable window, long translation |
| Platform | at least representative target devices and screen reader/keyboard tools |

Automated accessibility guideline checks are useful signals, not a certification. Manual testing catches announcement order, practical discoverability, focus traps, and platform-specific behavior.

## 10. Debugging workflow

1. Reproduce with the exact input mode: touch, mouse, keyboard, or screen reader.
2. For pointer issues, inspect bounds, overlays, `IgnorePointer`/`AbsorbPointer`, hit-test behavior, and competing recognizers.
3. For keyboard issues, inspect current focus, traversal order, shortcut/action mapping, and whether the control is enabled.
4. For screen-reader issues, inspect the semantics tree and confirm label, role, value, state, and action are coherent.
5. For clipped text, test scale, constraints, fixed heights, localization, and scroll behavior.
6. Add a regression test at the appropriate layer, then verify manually on the target platform for native accessibility behavior.

Do not fix an interaction bug by adding `Semantics` blindly or setting every hit-test behavior to `opaque`. Identify the layer that fails and correct its contract.

## 11. Common mistakes and trade-offs

- **Using `GestureDetector` for every control:** bespoke controls miss platform conventions. Use built-in controls unless customization has a clear value.
- **Treating hit testing as gesture resolution:** getting a pointer event does not mean a recognizer wins the arena.
- **Using parent/child tap callbacks as event bubbling:** Flutter gesture recognizers compete; design interaction boundaries explicitly.
- **Hard-coding hit areas around a small icon:** use an adequately sized control target and test the actual interactive bounds.
- **Adding duplicate semantics wrappers:** can produce repeated or confusing announcements. Inspect the final tree.
- **Color-only status:** include text, icon, or semantic state.
- **Disabling text scaling to preserve a design:** adapt the layout before restricting user settings.
- **Testing only with `tester.tap`:** touch success says nothing about focus, keyboard, screen-reader usability, or native behavior.
- **Forgetting cancellation/disposal:** pointer and focus resources must have clear lifecycle ownership.

## 12. Interview questions with model answers

### Q1. Explain the difference between a pointer event and a gesture.

**Answer:** A pointer event is a low-level down/move/up/cancel fact. A gesture is an interpretation such as tap or drag produced by recognizers from an event sequence. I use high-level gesture or semantic controls for common interaction and raw pointer events only when I need specialized input handling.

### Q2. Why does a child's tap prevent a parent's tap?

**Answer:** Flutter does not use general DOM-style bubbling for gesture callbacks. Parent and child recognizers can both enter the gesture arena, and one recognizer generally wins the contest. I would clarify the desired interaction and make targets/actions explicit rather than relying on both callbacks firing.

### Q3. How do you debug a drag that conflicts with scrolling?

**Answer:** I identify the hit-tested widgets and competing recognizers, confirm axes and thresholds, and decide which interaction should win in each direction. I first use a standard widget if it matches; specialized recognizer coordination is introduced only when the UX requires it and is covered by tests.

### Q4. What makes a custom control accessible?

**Answer:** It has a discoverable localized name, the right role and current state, an action that works with assistive technology, keyboard/focus support where applicable, visible state/focus feedback, and a sufficiently usable target. I verify the semantics tree and manually try target screen readers rather than assuming visual design communicates meaning.

### Q5. How do semantics and the widget tree differ?

**Answer:** The widget tree configures UI; the semantics tree is a separate accessibility representation describing meaningful controls, labels, state, and actions. It can merge or omit visual nodes. I inspect the resulting tree because source-level widget nesting does not guarantee useful announcements.

### Q6. How do you support large text without breaking a screen?

**Answer:** I use flexible constraints and layouts, allow wrapping/scrolling, avoid fixed heights around copy, and test large text at narrow widths and translated locales. I clamp scaling only for a demonstrated exceptional requirement and preserve an accessible alternative.

### Q7. What can widget tests prove about accessibility?

**Answer:** They can assert semantic labels/flags/actions and verify Dart-side interaction and keyboard handling. They cannot fully prove platform screen-reader announcement quality or native focus behavior, so I combine automated checks with manual testing on representative devices and platforms.

## 13. Exercises

1. Build a custom play/pause control. Write down its visual states, keyboard activation, semantic role/label/value/action, and tests before coding.
2. Place a horizontal swipe action inside a vertical list. Reproduce the conflict, explain which recognizer wins for each movement, and choose a maintainable resolution.
3. Audit a screen at large text scale and in an RTL locale. Record every clipped string, incorrect directional assumption, and unnamed control; fix and test them.
4. Add keyboard traversal and visible focus to a custom desktop toolbar. Ensure shortcuts do not interfere with text entry.
5. For each control in a feature, create a table mapping input method (touch, keyboard, assistive action) to the same app intent.

## Readiness checklist

- [ ] I can explain pointer hit testing, gesture recognition, and the gesture arena without treating them as the same stage.
- [ ] I can diagnose parent/child and scroll/drag conflicts with evidence.
- [ ] I use semantic platform controls by default and can explain when a custom gesture is justified.
- [ ] I can design focus order, keyboard activation, and shortcuts without focus traps.
- [ ] I can inspect and test accessible labels, roles, values, states, and actions.
- [ ] I support large text, localization expansion, and RTL layouts without relying on fixed dimensions.
- [ ] I know which behaviors require manual assistive-technology testing beyond widget tests.

## References

- [Flutter accessibility documentation](https://docs.flutter.dev/ui/accessibility)
- [Flutter gestures documentation](https://docs.flutter.dev/ui/interactivity/gestures)
- [Flutter focus and keyboard documentation](https://docs.flutter.dev/ui/interactivity/focus)
- [Flutter internationalization documentation](https://docs.flutter.dev/ui/internationalization)
- [Flutter testing documentation](https://docs.flutter.dev/testing)
- [Flutter API: Semantics](https://api.flutter.dev/flutter/widgets/Semantics-class.html)
- [Flutter API: GestureDetector](https://api.flutter.dev/flutter/widgets/GestureDetector-class.html)
- [Flutter API: TextScaler](https://api.flutter.dev/flutter/painting/TextScaler-class.html)

## Related material

- [Platform integration and accessibility](../11-platform-integration-and-accessibility.md)
- [Layout and rendering lab](flutter-layout-rendering-lab.md)
- [Frames and widget reconciliation](flutter-frame-and-reconciliation.md)
- [Testing and quality engineering](../10-testing-and-quality-engineering.md)
