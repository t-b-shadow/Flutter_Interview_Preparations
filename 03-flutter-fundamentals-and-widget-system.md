# 03 — Flutter Fundamentals and Widget System

> **Goal:** Explain how a Flutter app starts, how widget configuration becomes a rendered interface, and how common UI features fit into the framework lifecycle.

Examples use Flutter's built-in APIs and modern Dart syntax. Exact APIs and platform behavior may differ with the project's Flutter SDK; check the SDK constraint and official API docs.

## Why this matters

At senior level, “Flutter uses widgets” is not enough. You should understand how immutable widget descriptions are reconciled with persistent elements, how state survives rebuilds, how `BuildContext` relates to the element tree, and where layout, painting, and platform behavior enter the frame pipeline.

## 1. App startup and project anatomy

A Flutter app usually starts in `lib/main.dart`. The entry point configures any synchronous bootstrap, then calls `runApp` with the root widget.

```dart
import 'package:flutter/material.dart';

void main() {
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('Hello, Flutter')),
    );
  }
}
```

Common project areas include `lib/` for Dart code, `test/` for automated tests, `android/` and `ios/` for native projects, and `pubspec.yaml` for metadata, dependencies, assets, fonts, and SDK constraints. Projects can also target web and desktop. Platform folders are part of the app, not incidental generated output; changes there should be reviewed and maintained.

Keep `main` small. If startup needs asynchronous work, initialize the binding before using framework services and make bootstrap failure behavior explicit:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize only the services that must be ready before the first screen.
  runApp(const ExampleApp());
}
```

Do not delay the first frame for work that can safely happen after startup. The application should have deliberate loading, failure, and recovery behavior.

## 2. Widgets, elements, and render objects

The framework maintains related trees with different responsibilities:

- **Widget:** immutable configuration describing desired UI. Widgets are cheap descriptions and can be recreated during builds.
- **Element:** the persistent instantiated location in the tree. It connects widget configuration to the underlying state and is the object that participates in reconciliation.
- **RenderObject:** performs lower-level layout, painting, hit testing, and semantics work for render-object widgets.

Not every widget creates a render object. A widget can configure, compose, or provide data to descendants. A simplified update flow is:

1. A state change marks an element dirty.
2. Flutter calls `build` for dirty elements in the build phase.
3. New widget configurations are reconciled with existing elements, primarily using runtime type and key.
4. Changed render-object configuration can cause layout or paint work.
5. The frame is composited and presented by the engine/platform.

This is a useful model, not a claim that each state change rebuilds the entire app or that every widget maps one-to-one to a render object.

## 3. Stateless and stateful widgets

A `StatelessWidget` has no mutable framework-managed state of its own. Its output can still depend on inherited data and its constructor inputs.

A `StatefulWidget` is also immutable configuration. Its associated `State` object persists across compatible widget updates and is where mutable UI state and lifecycle methods live.

```dart
class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Count: $count'),
        FilledButton(
          onPressed: () => setState(() => count++),
          child: const Text('Increment'),
        ),
      ],
    );
  }
}
```

`setState` synchronously runs its callback and marks that state element for rebuilding. It does not immediately redraw pixels and should not contain asynchronous work. Update state inside its synchronous callback, and keep the callback small:

```dart
Future<void> refresh() async {
  final latest = await repository.loadCount();
  if (!mounted) return;
  setState(() => count = latest);
}
```

Prefer a declarative representation of state: build the UI from the current state rather than manually changing individual visual properties.

## 4. Stateful lifecycle and ownership

Important lifecycle methods include:

- `initState`: called once when the `State` is inserted. Initialize controllers/subscriptions that belong to this state; do not depend on inherited widgets here.
- `didChangeDependencies`: called after insertion and when an inherited dependency changes; appropriate for work that depends on inherited data, with care to avoid repeating expensive work unnecessarily.
- `build`: describe the UI for the current state/configuration. It may run frequently and should be free of side effects.
- `didUpdateWidget`: called when the same element receives a new widget configuration. Compare old and new inputs and update subscriptions/resources if needed.
- `deactivate`: element is removed temporarily from the tree; reinsertion may still occur.
- `dispose`: release resources owned by this state, such as `AnimationController`, `TextEditingController`, focus nodes, and stream subscriptions.

```dart
class SearchBox extends StatefulWidget {
  const SearchBox({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final TextEditingController controller;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant SearchBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If a callback/resource subscription depended on oldWidget.onChanged,
    // update that subscription here. No action is needed for this direct use.
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(controller: controller, onChanged: widget.onChanged);
  }
}
```

State belongs to the lowest common owner that needs to coordinate it, but should not be lifted farther than necessary. A controller should have a clear owner and disposal responsibility.

## 5. BuildContext and inherited data

`BuildContext` is an interface to an element's location in the widget tree. It is not a globally valid handle to the whole tree. APIs such as `Theme.of(context)`, `MediaQuery.of(context)`, and `Navigator.of(context)` look up information above the context's element.

This affects placement: a context cannot look up an ancestor that is below or identical to the element represented by that context. A `Builder` or a new widget can provide a descendant context when needed.

```dart
Scaffold(
  body: Builder(
    builder: (context) => FilledButton(
      onPressed: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved')),
        );
      },
      child: const Text('Save'),
    ),
  ),
)
```

Inherited widgets expose data down the tree and can notify dependent elements when values change. Framework APIs such as `Theme`, `MediaQuery`, and `Localizations` use this general pattern. When a dependent value changes, consumers that registered the dependency can rebuild.

Do not cache a context beyond its valid lifecycle or use it after an asynchronous gap without checking that the state is still mounted. Prefer passing the specific value or callback a function needs rather than retaining a context.

## 6. Reconciliation and keys

When the parent rebuilds, Flutter tries to update existing elements with new widgets. Matching generally depends on runtime type and key at a given location. Keys communicate identity when position alone is not enough.

- **No key:** matching primarily follows type and position.
- **`ValueKey<T>`:** identity is based on a value, such as a stable item ID.
- **`ObjectKey`:** identity follows an object instance.
- **`UniqueKey`:** always unique; often forces replacement and should not be added casually.
- **`GlobalKey`:** globally identifies an element/state and can support specific reparenting or state access cases, but has added constraints and cost.

For a reorderable list, use stable keys:

```dart
ListView(
  children: [
    for (final task in tasks)
      ListTile(
        key: ValueKey(task.id),
        title: Text(task.title),
      ),
  ],
)
```

Without stable identity, stateful row state can appear attached to the wrong item after insertion or reordering. Keys are not a general performance switch; they solve identity/reconciliation problems.

## 7. Forms, gestures, and focus

Flutter provides form and input primitives such as `Form`, `TextFormField`, `TextEditingController`, `FocusNode`, and validators. Give controllers and focus nodes a clear owner and dispose them when owned by a `State`.

```dart
final formKey = GlobalKey<FormState>();

Form(
  key: formKey,
  child: Column(
    children: [
      TextFormField(
        validator: (value) =>
            value == null || value.trim().isEmpty ? 'Required' : null,
      ),
      FilledButton(
        onPressed: () {
          if (formKey.currentState?.validate() ?? false) {
            // Submit validated input through the app's data flow.
          }
        },
        child: const Text('Continue'),
      ),
    ],
  ),
)
```

Gesture widgets participate in the gesture arena: competing recognizers may observe pointer events, and the arena resolves which recognizer wins. Choose semantic controls (`Button`, `InkWell`, etc.) when their semantics and interaction model fit rather than using a low-level gesture detector for every tap.

Focus and keyboard behavior matter for text entry, desktop, and web. Ensure focus order and actions are sensible, and do not rely on touch-only interaction.

## 8. Animation fundamentals

Use implicit animations for simple transitions between values; they manage the controller internally. Use explicit animations when you need precise control, sequencing, gestures, or a custom animation lifecycle.

```dart
AnimatedContainer(
  duration: const Duration(milliseconds: 250),
  curve: Curves.easeInOut,
  width: selected ? 180 : 120,
  height: 48,
  color: selected ? Colors.indigo : Colors.grey,
)
```

An explicit `AnimationController` typically requires a ticker provider and must be disposed. Keep animation work lightweight and profile complex effects. Respect reduced-motion/accessibility expectations and avoid motion that blocks essential tasks.

## 9. Themes, localization, and adaptive UI

- **Theme:** centralizes visual design tokens and component defaults. Prefer theme values over hard-coded styles when the design should respond consistently to brand or dark/light mode.
- **Localization:** user-facing text, formats, directionality, and accessibility labels should be localizable. Avoid building translated sentences by concatenating fragments.
- **Adaptive/responsive UI:** adapt to available space and platform interaction conventions. Use constraints and capabilities rather than assuming a specific phone size or platform.

```dart
LayoutBuilder(
  builder: (context, constraints) {
    final compact = constraints.maxWidth < 600;
    return compact
        ? const CompactDashboard()
        : const WideDashboard();
  },
)
```

The breakpoint is a product/design decision, not a universal Flutter constant. Prefer local constraints for component layout; use `MediaQuery` for whole-window properties such as text scaling or display features where appropriate.

## 10. Accessibility fundamentals

Accessibility is part of correct UI behavior, not post-release polish. Use semantic controls, meaningful labels, sufficient contrast, support text scaling, preserve logical focus/order, and provide non-color cues for important states. Test with platform screen readers and large text settings where possible. A control that looks clear visually may still have no useful spoken label or keyboard interaction.

## 11. Common interview questions and model answers

### Q1. What is the difference between a widget, an element, and a render object?

**Answer:** A widget is immutable configuration. An element is the persistent instance in the tree that reconciles updated widgets and connects them to state. A render object performs lower-level layout, painting, and hit testing. Many widgets compose other widgets or provide data without owning a render object.

### Q2. What does `setState` do?

**Answer:** It runs a synchronous state mutation callback and marks the associated state element dirty so Flutter can call `build` in a later frame. It does not synchronously paint pixels, and it should not wrap asynchronous work. I keep the changed state as local as practical to limit unnecessary work.

### Q3. Why might `didChangeDependencies` run more than once?

**Answer:** It runs after insertion and when inherited dependencies used by the state change. Any work there must tolerate repeated calls. If work is expensive, I compare the relevant dependency or move it to a better-owned layer rather than blindly repeating it.

### Q4. Why does a `BuildContext` placement matter?

**Answer:** Context represents a particular element's location. Ancestor lookups can only see ancestors above that element. If a lookup needs a descendant context, I introduce a widget boundary or `Builder`; after an async gap, I also ensure the associated state is still mounted before using it.

### Q5. When do you add a key?

**Answer:** When identity needs to be preserved or distinguished across a subtree update—commonly stateful list items that can reorder or be inserted. I use stable value keys based on domain identity. I do not add `UniqueKey` by default because that can force replacement and discard state.

### Q6. What should be disposed in a `State` object?

**Answer:** Resources that the state created and owns and that have explicit lifecycles: controllers, focus nodes, animation controllers, and subscriptions are common examples. Ownership matters; I don't dispose an object owned by a parent or another layer.

## 12. Exercises

1. Build a counter with a `StatefulWidget`. Explain what changes after pressing the button and which tree layers are involved.
2. Create a reorderable list of stateful rows. Demonstrate the effect of stable keys when items move.
3. Write a small form with validation, keyboard focus, and an explicit submission state. Decide who owns each controller.
4. Create a responsive two-column layout that becomes one column at a narrow width. Base the decision on constraints rather than device names.
5. Add an implicit animation and then identify what requirements would justify an explicit controller.

## 13. Summary checklist

- [ ] Explain Flutter startup and project structure.
- [ ] Distinguish widget, element, and render-object responsibilities.
- [ ] Describe state lifecycle and resource ownership.
- [ ] Explain `BuildContext`, inherited dependencies, and async lifecycle safety.
- [ ] Use stable keys to communicate identity when needed.
- [ ] Choose form, gesture, focus, and animation APIs appropriate to the interaction.
- [ ] Consider themes, localization, responsive layout, and accessibility from the start.

## Related material

- [Dart fundamentals](01-dart-fundamentals.md)
- [Layout, rendering, and performance](04-layout-rendering-and-performance.md)
- [Interview roadmap](00-interview-roadmap.md)
