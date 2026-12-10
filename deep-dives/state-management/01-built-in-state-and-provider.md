# State Management Deep Dive 01 — Flutter Primitives and Provider

> **Prerequisite:** [State modeling and ownership](00-state-modeling-and-ownership.md). This chapter targets modern Flutter and the Provider package. The package is a dependency, not part of the Flutter SDK; check the version and API in your project's lockfile and documentation.

## 1. Pick the smallest mechanism that fits

Flutter already supplies several state/dependency mechanisms. Add a package when it improves a real coordination, lifecycle, test, or team-consistency problem—not because `setState` is considered unfashionable.

| Mechanism | Best fit | Main limitation / cost |
| --- | --- | --- |
| `setState` | Local transient state owned by one `State` object | Sharing state among distant consumers becomes awkward; scope is the widget subtree. |
| `ValueNotifier<T>` / `ValueListenableBuilder<T>` | One value or compact immutable state snapshot | Mutable value changes may not notify; manual composition can spread across features. |
| `InheritedWidget` | Custom immutable configuration/dependency propagated down a subtree | Manual notification/dependency implementation; more boilerplate than a package for common cases. |
| `InheritedNotifier<T>` | Inherited access to a `Listenable` | Still requires clear owner/lifetime and careful rebuild scope. |
| `ChangeNotifier` + `ListenableBuilder` | Small observable model/controller using Flutter primitives | Mutable transitions; `notifyListeners` notifies registered listeners and can become broad. |
| Provider package | Tree-scoped dependency exposure and listening, often with `ChangeNotifier` | Context/tree-based lookup; package conventions and scope must be understood. |

`Provider` is built on Flutter's inherited-widget mechanisms. It helps expose and listen to dependencies; it does not by itself decide the correct server cache, offline sync, or domain architecture.

## 2. `setState`: local state with explicit ownership

Use `setState` when a value is local to a widget or a small subtree. It runs a synchronous mutation callback and marks that `State` element dirty for a future build. It does not synchronously paint the screen.

```dart
class PasswordField extends StatefulWidget {
  const PasswordField({super.key});

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextField(
      obscureText: _obscure,
      decoration: InputDecoration(
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Show password' : 'Hide password',
          onPressed: () => setState(() => _obscure = !_obscure),
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
        ),
      ),
    );
  }
}
```

This is a good `setState` use: the state is transient, local, and has one owner. A global state package would add indirection without solving a real problem.

Do not put asynchronous work inside the `setState` callback. Await first, validate lifecycle/request identity, then update state synchronously. See [state modeling](00-state-modeling-and-ownership.md) for race policies.

## 3. `ValueNotifier` and immutable snapshots

`ValueNotifier<T>` notifies listeners when its `value` is replaced with a value that compares unequal using `==`. Mutating an object already stored in `value` usually does not invoke the setter and does not notify.

```dart
final names = ValueNotifier<List<String>>(<String>[]);

// This mutation does not assign a new value, so listeners are not notified:
names.value.add('Ada');

// Replace the snapshot instead:
names.value = [...names.value, 'Ada'];
```

For value-like state, prefer immutable snapshots and assign a new value. This makes change detection and testing simpler. A `ValueListenableBuilder` can rebuild only the subtree listening to that value and accepts a `child` for content independent of the value.

```dart
ValueListenableBuilder<int>(
  valueListenable: unreadCount,
  builder: (context, count, child) => Badge(
    label: Text('$count'),
    child: child,
  ),
  child: const Icon(Icons.inbox),
)
```

Dispose a `ValueNotifier` when its owner is done with it. A notifier placed at application scope should not be created ad hoc on each `build`.

## 4. `InheritedWidget` and inherited dependencies

An `InheritedWidget` lets descendants obtain a value from above in the widget tree and rebuild when that dependency changes. A minimal immutable example:

```dart
class FeatureConfig extends InheritedWidget {
  const FeatureConfig({
    super.key,
    required this.apiBaseUrl,
    required super.child,
  });

  final Uri apiBaseUrl;

  static FeatureConfig of(BuildContext context) {
    final result = context.dependOnInheritedWidgetOfExactType<FeatureConfig>();
    assert(result != null, 'FeatureConfig not found above this context');
    return result!;
  }

  @override
  bool updateShouldNotify(FeatureConfig oldWidget) =>
      apiBaseUrl != oldWidget.apiBaseUrl;
}
```

A descendant that calls `dependOnInheritedWidgetOfExactType` registers a dependency; `updateShouldNotify` decides whether dependent elements should be notified after a new widget configuration is installed. Use `getElementForInheritedWidgetOfExactType` only for a lookup that must not register a rebuild dependency, and be deliberate about that behavior.

In production apps, do not use an inherited widget as an ad hoc secret store or expose mutable global state without ownership. Provider and other frameworks package common inherited patterns with creation/listening helpers.

## 5. `ChangeNotifier`: a small observable model

`ChangeNotifier` is a Flutter foundation class implementing `Listenable`. A model can mutate private state and notify listeners when observable state changes.

```dart
import 'package:flutter/foundation.dart';

class CartModel extends ChangeNotifier {
  final Map<String, int> _quantities = {};

  int get itemCount => _quantities.values.fold(0, (sum, value) => sum + value);
  int quantityFor(String productId) => _quantities[productId] ?? 0;

  void addOne(String productId) {
    _quantities.update(productId, (quantity) => quantity + 1,
        ifAbsent: () => 1);
    notifyListeners();
  }

  void removeOne(String productId) {
    final quantity = quantityFor(productId);
    if (quantity == 0) return;
    if (quantity == 1) {
      _quantities.remove(productId);
    } else {
      _quantities[productId] = quantity - 1;
    }
    notifyListeners();
  }
}
```

`notifyListeners()` communicates “something observable changed,” not exactly which property changed. Keep mutation methods meaningful and avoid notifying for no-op transitions. The API documentation describes listener registration/removal and dispatch costs; a notifier with broad high-frequency updates may become a bottleneck or create confusing coupling. Split ownership by feature or expose narrower listenables when profiling/design indicates it.

Dispose notifiers at their ownership boundary. Do not call `notifyListeners` after disposal or mutate a notifier from `build`. Do not expose the mutable backing map directly.

### Test the model without widgets

```dart
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cart notifies once when an item is added', () {
    final cart = CartModel();
    var notifications = 0;
    cart.addListener(() => notifications++);

    cart.addOne('p-1');

    expect(cart.quantityFor('p-1'), 1);
    expect(cart.itemCount, 1);
    expect(notifications, 1);
    cart.dispose();
  });
}
```

Also test no-op behavior, removal of the last item, and independent product IDs. Prefer testing observable state over private map implementation.

## 6. Provider package: dependency exposure and listening

Add the `provider` package using the package workflow for the project, then expose a model near the subtree that owns its lifecycle.

```dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class CartFeature extends StatelessWidget {
  const CartFeature({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CartModel>(
      create: (_) => CartModel(),
      child: const CartPage(),
    );
  }
}

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    final itemCount = context.select<CartModel, int>(
      (cart) => cart.itemCount,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Cart ($itemCount)')),
      body: Center(
        child: FilledButton(
          onPressed: () => context.read<CartModel>().addOne('p-1'),
          child: const Text('Add sample item'),
        ),
      ),
    );
  }
}
```

The provider is created above the consumers. `create` is appropriate when the provider creates and owns a new notifier; Provider manages its disposal when that provider leaves the tree.

### `watch`, `read`, `select`

- `context.watch<T>()`: read and subscribe during build; the calling widget rebuilds when the provided value notifies/changes according to the provider.
- `context.read<T>()`: obtain a value without listening, commonly inside callbacks. Do not use it as a way to avoid a required UI dependency.
- `context.select<T, R>((value) => ...)`: subscribe to a selected projection; rebuild when the selected value changes according to equality behavior.

Keep selection pure and cheap. Selecting a freshly allocated object can cause extra updates depending on equality. Prefer immutable value objects with meaningful equality or select a primitive/stable projection.

For `ChangeNotifierProvider`, listeners notified by `notifyListeners` can cause consumers to rebuild. `context.select`/`Selector` narrows what a particular consumer cares about, but does not eliminate notifier dispatch. For high-frequency/large models, consider narrower ownership or another approach, then profile.

## 7. Provider ownership and lifecycle

- `ChangeNotifierProvider(create: ...)` creates and owns the notifier; it disposes it when removed.
- `ChangeNotifierProvider.value(value: existing)` exposes an already-created notifier whose lifecycle is owned elsewhere; Provider does not treat it as a newly created instance to dispose.
- Do not use `.value` to create a fresh notifier in `build`; do not use `create` to re-expose a notifier that another owner already created.
- Use a new feature-scoped provider when a route owns feature state; use a higher scope only if state genuinely needs to survive that route.
- When dependencies change, ensure the provided model is recreated or updated intentionally. Avoid stale constructor captures.
- Dispose resources held by a notifier (subscriptions/controllers) in its `dispose`, then call `super.dispose()`.

A `MultiProvider` can reduce nesting in setup; it does not change the dependency/lifecycle model. `ProxyProvider` variants can derive a dependency from another provided value, but use them only when the dependency relationship is real and update behavior is clear.

## 8. Rebuild scope and performance strategy

Think in layers:

1. A model changes and dispatches a notification.
2. Listening dependents are marked to rebuild.
3. Rebuilt widgets may produce updated descendants; Flutter reconciles and performs layout/paint work only when required.

A rebuild is not automatically expensive. Start with correct ownership. If profiling identifies excess work:

- narrow listening with `context.select`/`Selector`;
- split unrelated state into cohesive models;
- keep local state local;
- use immutable selected values/equality;
- avoid expensive synchronous computation in `build`;
- measure notification fan-out and frame performance.

Do not call `notifyListeners` for unrelated fields via one global app model on every keystroke. Conversely, do not create dozens of tiny models without an ownership need.

## 9. Provider testing patterns

### Unit test the model

Test state transitions and notification counts with `flutter_test`, as above. Inject repositories/clocks instead of calling real services.

### Widget test with a provided dependency

For a test-owned instance, expose it using `.value`, pump the subtree, interact, assert visible output, then dispose the instance in test cleanup. Be explicit about lifecycle so the test does not leak listeners.

```dart
testWidgets('cart page reflects an added item', (tester) async {
  final cart = CartModel();
  addTearDown(cart.dispose);

  await tester.pumpWidget(
    ChangeNotifierProvider<CartModel>.value(
      value: cart,
      child: const MaterialApp(home: CartPage()),
    ),
  );

  await tester.tap(find.text('Add sample item'));
  await tester.pump();

  expect(find.text('Cart (1)'), findsOneWidget);
});
```

Use a fake repository or test-specific provider override at the composition boundary for async cases. Test loading/error/retry behavior and provider scope errors, not only a happy-path count.

## 10. Common mistakes

- Putting one tiny boolean in a global `ChangeNotifier` when `setState` is enough.
- Mutating a collection inside `ValueNotifier.value` and expecting an automatic notification.
- Calling `context.watch` from an event callback instead of build; use a non-listening read for the action.
- Reading a provider above where it is installed or using the wrong `BuildContext`.
- Creating/discarding a notifier on every build or choosing the wrong Provider ownership constructor.
- Calling `notifyListeners` during `build` or after disposal.
- Using one global notifier for unrelated, high-frequency state.
- Treating Provider as a server-state cache or a replacement for persistence/repository policy.
- Optimizing with selectors before measuring, or assuming selectors remove notifier dispatch costs.

## 11. Comparison: which primitive should I choose?

| Requirement | Practical first choice | Why / when to move up |
| --- | --- | --- |
| One widget-local toggle | `setState` | Lift only when multiple consumers coordinate it. |
| One scalar shared with a few descendants | `ValueNotifier` + listenable | Move to a feature controller when transitions/dependencies grow. |
| Immutable configuration down a tree | `InheritedWidget` or Provider `Provider<T>` | Provider is convenient; a custom inherited widget is useful for a narrow framework-level API. |
| Several feature fields and async transitions | Feature-scoped `ChangeNotifier` with Provider can be pragmatic | Consider Riverpod/BLoC if explicit transitions, provider graph, event traceability, or team conventions are needed. |
| Remote cache with invalidation/deduplication/offline rules | Repository/query-cache policy | Provider exposes state but does not define all remote-data semantics; see [server-state chapter](05-server-state-and-query-caching.md). |

## 12. Interview questions and model answers

### Q1. When is `setState` the right answer in a large app?

**Answer:** When state is still local and short-lived, such as an input visibility toggle. App size alone does not require a global package. I move ownership only when sharing, lifecycle, testing, or coordination requirements justify it.

### Q2. What is the difference between `watch`, `read`, and `select` in Provider?

**Answer:** `watch` establishes a build dependency, `read` obtains a value without listening (often for callbacks), and `select` listens to a projection. I choose based on whether the UI must rebuild and keep selectors pure with stable equality semantics.

### Q3. Why can mutating a `ValueNotifier<List<T>>` fail to update the UI?

**Answer:** `ValueNotifier` observes assignment to `value` and equality, not arbitrary internal mutation. I replace the list with an immutable updated copy or use an explicit notifier/controller whose mutation methods notify listeners.

### Q4. What is the difference between `ChangeNotifierProvider.create` and `.value`?

**Answer:** `create` is for creating/owning a new notifier and Provider disposes it with its scope. `.value` exposes an existing instance whose lifecycle belongs elsewhere. Using the wrong constructor can cause leaks or premature disposal.

### Q5. Does a Provider selector make every update O(1)?

**Answer:** No. Selection can narrow dependent widget rebuilds, but `ChangeNotifier` still dispatches to registered listeners, and selector equality/recomputation has costs. I measure before tuning and partition state around real ownership boundaries.

### Q6. Does Provider solve server-state caching?

**Answer:** It can expose a controller or repository to widgets, but it does not automatically define query identity, freshness, invalidation, optimistic concurrency, or offline persistence. Those policies belong in a deliberate server-state/data design.

## 13. Exercises

1. Implement a favorite toggle with `setState`; explain what change would justify lifting it to shared feature state.
2. Use `ValueNotifier<List<String>>` correctly with immutable replacement; write a widget test proving the update.
3. Build a `ChangeNotifier` for a form with clean/dirty, validation, submitting, and failure behavior. Decide whether a sealed state model is clearer.
4. Expose one model with Provider, compare `watch` versus `select`, and observe which widgets rebuild using DevTools or instrumentation.
5. Test `create` and `.value` ownership with route removal and ensure exactly one disposal owner.
6. Compare Provider + repository against a dedicated query cache for a paginated feed; list behaviors that Provider alone does not supply.

## Related material

- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [Server state and query caching](05-server-state-and-query-caching.md)
- [Core state-management overview](../../05-state-management-and-data-flow.md)
- [Official references](../../references.md)
