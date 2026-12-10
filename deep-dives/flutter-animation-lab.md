# Deep Dive — Flutter Animation Lab

> **Goal:** Choose the right animation abstraction, own tickers and controllers safely, compose motion from reusable values, respect accessibility and lifecycle, and profile/test behavior instead of guessing.
>
> **Stability note:** Flutter animation, ticker, transition, and physics APIs are public contracts. Frame scheduling details and actual smoothness depend on SDK, device, platform, load, refresh rate, and rendering path. Measure on representative targets; never treat a particular frame-time observation as universal.

**Prerequisites:** [Flutter fundamentals](../03-flutter-fundamentals-and-widget-system.md), [frames and widget reconciliation](flutter-frame-and-reconciliation.md), [layout/rendering lab](flutter-layout-rendering-lab.md), and [gestures/input/accessibility lab](flutter-gestures-input-and-accessibility-lab.md).

## 1. Start with the job the motion must do

Animation is a time-varying value mapped to visual or behavioral output. First ask what the motion communicates: state change, spatial continuity, focus, progress, or direct manipulation. Then choose the smallest abstraction that provides the required control.

A useful decision sequence:

1. Is this a simple property change over a duration/curve? Start with an implicit animation.
2. Does the animation need explicit start/stop/reverse/repeat, synchronization, gesture control, or a custom timeline? Use an `AnimationController`.
3. Is the main task entering/leaving/replacing a child or route? Prefer a transition widget, `AnimatedSwitcher`, `AnimatedList`, or route transition.
4. Does motion need spring-like settling or drag-driven physics? Consider simulations/physics after the interaction and accessibility contract is clear.
5. Does it add user value and stay within performance/accessibility budgets? If not, remove it.

Animation should not delay essential tasks, conceal meaningful state changes, or be the only way to understand a state. Provide reduced-motion behavior and preserve semantic meaning.

## 2. Implicit animations: animate changed configuration

Implicitly animated widgets own the controller/ticker internally. You provide a target value, duration, and optionally a curve; when the target changes, Flutter interpolates from the current visual value toward the new one.

```dart
AnimatedContainer(
  duration: const Duration(milliseconds: 220),
  curve: Curves.easeOutCubic,
  width: expanded ? 240 : 120,
  height: 56,
  decoration: BoxDecoration(
    color: selected ? Colors.indigo : Colors.grey,
    borderRadius: BorderRadius.circular(expanded ? 20 : 10),
  ),
  child: child,
)
```

Other common choices include `AnimatedOpacity`, `AnimatedPadding`, `AnimatedAlign`, `AnimatedPositioned`, `AnimatedDefaultTextStyle`, `AnimatedPhysicalModel`, and `TweenAnimationBuilder`. Check each widget's supported properties and layout implications.

### TweenAnimationBuilder

Use `TweenAnimationBuilder<T>` when a value needs interpolation but a dedicated implicit widget does not cover it. It manages its animation lifecycle; update the tween's target rather than manually owning a controller.

```dart
TweenAnimationBuilder<double>(
  tween: Tween<double>(begin: 0, end: progress),
  duration: const Duration(milliseconds: 300),
  curve: Curves.easeOut,
  builder: (context, value, child) => CustomPaint(
    painter: ProgressPainter(value: value),
    child: child,
  ),
  child: const Icon(Icons.cloud_upload),
)
```

The `child` parameter is useful for passing an invariant subtree that need not be rebuilt by each animation tick. Verify how retargeting behaves for the selected tween and framework version.

### Strengths and limits

- **Good fit:** simple, local, configuration-driven transitions.
- **Less boilerplate:** lifecycle is owned by the widget.
- **Less control:** manually sequencing, pausing, scrubbing, or synchronizing several values can become awkward.
- **Not free:** animated layout properties can trigger layout every frame; opacity, clips, shadows, and transforms have their own paint/compositing costs.

Use implicit animation because it expresses the required behavior, not because it is assumed to be automatically cheap.

## 3. Explicit animations: controller, value, and builder

An `AnimationController` produces values over time. A `Tween` maps the controller's range to a domain range; a `Curve` changes timing; an `AnimatedBuilder` (or `addListener` plus a carefully scoped `setState`) rebuilds the part that consumes the value.

```dart
class PulseIcon extends StatefulWidget {
  const PulseIcon({super.key});

  @override
  State<PulseIcon> createState() => _PulseIconState();
}

class _PulseIconState extends State<PulseIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  bool? _animationsDisabled;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _scale = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.of(context).disableAnimations;
    if (disabled == _animationsDisabled) return;
    _animationsDisabled = disabled;

    if (disabled) {
      _controller.stop();
      _controller.value = 0;
    } else {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_animationsDisabled == true) {
      return const Icon(Icons.favorite, size: 32);
    }

    return AnimatedBuilder(
      animation: _scale,
      child: const Icon(Icons.favorite, size: 32),
      builder: (context, child) => Transform.scale(
        scale: _scale.value,
        child: child,
      ),
    );
  }
}
```

This illustrates one approach to the `MediaQueryData.disableAnimations` preference; product behavior may instead shorten, simplify, or replace motion. The preference should be honored thoughtfully. A repeating pulse is intentionally not settled, so avoid waiting for it with `pumpAndSettle` in tests.

### Controller ownership rules

- Create a controller in `initState` and dispose it in `dispose` when the `State` owns it.
- Use `SingleTickerProviderStateMixin` for one ticker from that `State`; use `TickerProviderStateMixin` when the state needs multiple controllers over its lifetime.
- Pass `vsync` to coordinate ticks with the widget tree and avoid unnecessary ticking when not appropriate.
- Do not create a controller in `build`; builds can happen repeatedly.
- If duration, bounds, or an animation target changes, update the controller/tween deliberately and test retargeting.
- `TickerMode` can mute ticker callbacks in a subtree; it is not a substitute for disposing resources or deciding whether an animation should logically continue.
- Guard asynchronous callbacks that can outlive the owning widget; do not call `setState` or use a disposed controller after disposal.

## 4. Curves and animation composition

### Curves

A curve maps normalized time to another normalized progression. Linear motion has constant parameter speed; ease curves change acceleration/deceleration. Curves apply to the animation timeline, not directly to physical position in every case. Choose motion that communicates intent and does not cause disorienting overshoot or abruptness.

### Multiple intervals on one timeline

A single controller can drive coordinated stages. `Interval` maps a section of controller progress to 0–1; `TweenSequence` can build weighted segments. This can keep a multi-part entrance synchronized, but do not make unrelated features share a controller just to reduce controller count.

```dart
late final Animation<double> _fade;
late final Animation<Offset> _slide;

void configureAnimations(AnimationController controller) {
  _fade = CurvedAnimation(
    parent: controller,
    curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
  );
  _slide = Tween<Offset>(
    begin: const Offset(0, 0.12),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(
      parent: controller,
      curve: const Interval(0.15, 1.0, curve: Curves.easeOutCubic),
    ),
  );
}
```

An `Animation<double>` can feed several properties. `AnimatedBuilder` can compose widgets; `AnimatedWidget` is useful for a small reusable widget tied to one animation. Prefer a stable subtree via `child` when it does not depend on the changing value.

## 5. Transitions and identity

Transition widgets apply animated values to a child:

- `FadeTransition` for opacity changes.
- `ScaleTransition` for scale changes.
- `SlideTransition` for position changes, often relative to child size.
- `RotationTransition` for rotation.
- `SizeTransition` for a size factor.
- `DecoratedBoxTransition` for animated decoration.

`AnimatedSwitcher` transitions between children when their type/key identity changes. If two children have the same runtime type and key, it may update the existing child rather than treat it as a replacement. Use meaningful keys where replacement identity matters; avoid assigning a new random key on every build.

```dart
AnimatedSwitcher(
  duration: const Duration(milliseconds: 180),
  transitionBuilder: (child, animation) => FadeTransition(
    opacity: animation,
    child: child,
  ),
  child: Text(
    '$count',
    key: ValueKey<int>(count),
    style: Theme.of(context).textTheme.headlineMedium,
  ),
)
```

Routes can animate with built-in transitions or a custom route transition when product behavior calls for it. `Hero` provides a coordinated transition between matching tagged elements across routes; tags must be unique in the relevant route subtree and content/layout should tolerate the in-flight transition. Keep route animations consistent with navigation semantics and reduced-motion needs.

## 6. User-driven motion and physics

For a drag-driven interaction, pointer/gesture input may directly update a visual value; on release, a simulation can settle toward a destination. Flutter's physics library includes simulations such as springs and friction. Use physics when behavior needs velocity, momentum, or a natural settling response—not simply to make an ordinary state change look fancy.

Conceptual spring example (the concrete target, units, bounds, and interruption behavior depend on the interaction):

```dart
final spring = SpringDescription(
  mass: 1.0,
  stiffness: 400.0,
  damping: 28.0,
);
final simulation = SpringSimulation(
  spring,
  currentPosition,
  destination,
  releaseVelocity,
);
_controller.animateWith(simulation);
```

Production handling must also consider controller bounds, cancellation, a new drag arriving during settling, reduced motion, and accessibility actions that do not require dragging. A swipe-only operation should have an alternative action (for example, a menu/button) when the operation is important.

## 7. Lifecycle, offscreen work, and state changes

An animation controller is a resource with a clear owner. Dispose it with that owner. If a widget's identity changes or it leaves the tree, its state lifecycle determines whether motion continues. Route transitions, tab retention, overlays, and kept-alive list children can change whether a state remains mounted.

- Stop or reset motion when the feature no longer needs it; do not rely only on visibility.
- Consider `TickerMode` for subtrees whose tickers should be muted when inactive.
- Avoid globally disabling animations to mask performance problems; fix unnecessary work and preserve essential feedback.
- Ensure interaction state remains correct if the animation is interrupted or a target changes mid-flight.
- Avoid animations that continue forever without a user/product need; repeating animations consume resources and may distract.

## 8. Performance and profiling

Animation value updates can trigger build, layout, paint, compositing, and raster work. The expensive stage depends on the animated property and subtree. Transform and opacity transitions may avoid relayout in some cases, but can require layers or expensive rasterization; this is a measured trade-off, not a guarantee.

Practical approach:

1. Profile in profile/release-like conditions on representative hardware; debug-mode timing is not a reliable user-performance measure.
2. Use Flutter DevTools' frame chart/performance tools to identify UI-thread vs raster-thread pressure and inspect janky frames.
3. Ask which subtree rebuilds or repaints on each tick. Keep invariant children out of the builder or isolate repaint work only when measurement supports it.
4. Avoid heavy synchronous work, image decoding, expensive shaders/effects, or large repeated layout inside frame callbacks.
5. Test on lower-end devices and high-refresh-rate devices where the frame budget can be tighter.
6. Compare the animation enabled and reduced-motion/static variants where relevant.

`RepaintBoundary` can isolate repaint propagation but may add layers and memory cost; it is not a universal speed switch. `const` helps when a subtree is invariant, but does not eliminate work in dependent ancestors or rasterization. Measure before and after.

## 9. Testing animation behavior

Widget tests use a fake clock controlled by `pump`/`pumpAndSettle`. Prefer asserting meaningful state at controlled points rather than asserting exact visual frame timing. Verify start/end, interruption, reverse, retarget, disposal-sensitive behavior, and reduced-motion behavior when those are product requirements.

```dart
testWidgets('implicit panel reaches expanded layout', (tester) async {
  var expanded = false;
  await tester.pumpWidget(
    MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => Center(
          child: Column(
            children: [
              ElevatedButton(
                onPressed: () => setState(() => expanded = true),
                child: const Text('Expand'),
              ),
              AnimatedContainer(
                key: const ValueKey('panel'),
                duration: const Duration(milliseconds: 200),
                width: expanded ? 200 : 80,
                height: 40,
                color: Colors.blue,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Expand'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));

  final size = tester.getSize(find.byKey(const ValueKey('panel')));
  expect(size.width, 200);
});
```

`pumpAndSettle` is useful for finite transitions, but it can time out on repeating animations, indeterminate progress, or physics that never reaches the test's settling threshold. Pump a known duration or assert the expected intermediate state instead. Golden tests can verify chosen visual states, but should not be the only test of animation semantics or lifecycle.

## 10. Common failure modes

| Symptom | Likely issue | Investigation |
|---|---|---|
| `Ticker was used after being disposed` | Callback/controller ownership outlived `State` | Find who owns it, stop async callbacks, dispose once |
| `Ticker was active... disposed` | Active controller not stopped/disposed correctly | Review lifecycle and route/subtree ownership |
| No animation after first build | Target never changes, controller never started, or ticker muted | Verify state transition and `TickerMode` |
| Animation jumps on rebuild | Controller/tween recreated or target identity/configuration wrong | Keep ownership stable; test retargeting |
| Test hangs in `pumpAndSettle` | Infinite/repeating animation or unresolved frame source | Pump finite time and assert intentionally |
| Jank only on device | Layout/paint/raster work, image/shader cost, or release-vs-debug difference | Profile on target hardware; inspect frame stages |
| Motion is hard to follow | Excessive duration, compounded motion, poor curve, or no reduced-motion strategy | Simplify and test with users/accessibility settings |

## 11. Interview questions with model answers

### Q1. When do you use implicit versus explicit animation?

**Answer:** I use an implicit widget for a local property that should animate when configuration changes. I use a controller when I need lifecycle control, sequencing, synchronization, gesture-driven progress, repeat/reverse, or physics. The choice is about required control and clarity, not a blanket performance ranking.

### Q2. What does `vsync` do, and why must controllers be disposed?

**Answer:** `vsync` connects the controller's ticker to a ticker provider associated with the widget lifecycle, allowing frame callbacks to be coordinated and muted appropriately. The owner disposes the controller so it releases ticker resources and cannot keep scheduling work after the feature leaves the tree.

### Q3. How would you animate several values in a sequence?

**Answer:** I start with one controller and map its progress through `CurvedAnimation`/`Interval` or `TweenSequence` when the pieces are one coordinated timeline. I separate controllers if parts need independent lifecycle or user control. I keep builders small and test interruption and retargeting.

### Q4. Does `RepaintBoundary` make animations fast?

**Answer:** Not automatically. It can limit repaint propagation but can add layers and memory, and it does not fix expensive layout or raster work within the boundary. I profile the actual janky frames, make a targeted change, and measure again.

### Q5. How do you respect reduced motion?

**Answer:** I inspect the platform accessibility preference and choose a meaningful static, shortened, or less spatially intense alternative. Core status and actions remain perceivable without animation. I test both configurations and avoid infinite decorative animation where it provides no value.

### Q6. Why might `pumpAndSettle` fail?

**Answer:** It waits for scheduled frames to settle, so a repeating animation, indeterminate indicator, or non-settling simulation can keep it active. I pump controlled durations and assert a known state for those cases.

### Q7. What is your process for diagnosing animation jank?

**Answer:** I reproduce on representative hardware in a profile/release-like mode, identify whether UI or raster work misses frame deadlines, inspect rebuild/layout/paint and effects, make one measured change, and compare. I also check image/shader costs, device range, and reduced-motion behavior.

## 12. Exercises

1. Implement the same selected-card transition with `AnimatedContainer` and an explicit controller. Compare ownership, interruption, and test complexity.
2. Create a staged entrance using `Interval`; then modify it so a state change during the entrance retargets safely.
3. Build a drag-to-dismiss interaction with a spring settle and an alternate accessible action. Handle a second drag while settling.
4. Add a reduced-motion mode to a repeating decorative animation. Verify it stops and does not block the feature's main action.
5. Profile a screen with several animated cards. Record the actual bottleneck before adding `RepaintBoundary` or changing architecture.
6. Write a widget test for an intermediate animation value and explain why `pumpAndSettle` is or is not suitable.

## Readiness checklist

- [ ] I can select an implicit, explicit, transition, or physics-based approach from requirements.
- [ ] I can explain ticker ownership, `vsync`, `TickerMode`, and controller disposal.
- [ ] I can compose curves/tweens and handle retargeting or interruption.
- [ ] I can explain layout, paint, compositing, and raster costs without assuming a widget is always cheap.
- [ ] I can respect reduced motion while preserving meaningful state and actions.
- [ ] I can test finite, repeating, interrupted, and intermediate animation states appropriately.
- [ ] I profile on representative devices and measure a targeted change before claiming a performance improvement.

## References

- [Flutter animation overview](https://docs.flutter.dev/ui/animations)
- [Animations tutorial](https://docs.flutter.dev/ui/animations/tutorial)
- [Animation and motion widgets catalog](https://docs.flutter.dev/ui/widgets/animation)
- [Flutter API: AnimationController](https://api.flutter.dev/flutter/animation/AnimationController-class.html)
- [Flutter API: AnimatedBuilder](https://api.flutter.dev/flutter/widgets/AnimatedBuilder-class.html)
- [Flutter API: TickerMode](https://api.flutter.dev/flutter/widgets/TickerMode-class.html)
- [Flutter API: SpringSimulation](https://api.flutter.dev/flutter/physics/SpringSimulation-class.html)
- [Flutter DevTools performance view](https://docs.flutter.dev/tools/devtools/performance)
- [Accessibility and motion](https://docs.flutter.dev/ui/accessibility)

## Related material

- [Flutter fundamentals and widget system](../03-flutter-fundamentals-and-widget-system.md)
- [Frames and widget reconciliation](flutter-frame-and-reconciliation.md)
- [Layout and rendering lab](flutter-layout-rendering-lab.md)
- [Gestures, input, and accessibility lab](flutter-gestures-input-and-accessibility-lab.md)
- [Testing and quality engineering](../10-testing-and-quality-engineering.md)
