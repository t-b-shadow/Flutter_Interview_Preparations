# 01 — Dart Fundamentals

> **Goal:** Build a reliable mental model of everyday Dart so you can read, write, test, and discuss Flutter application code. Examples target modern null-safe Dart. Features introduced in Dart 3 are labeled where relevant; verify the project's SDK constraint before using newer syntax.

## Why this matters

Flutter code is Dart code. Interviews commonly test whether you understand the consequences of null safety, mutability, asynchronous APIs, object contracts, and collection behavior—not just whether you remember syntax. These fundamentals also determine how safe and maintainable a production app is.

## 1. A small Dart program

```dart
void main() {
  final greeting = describeUser('Mina', yearsActive: 4);
  print(greeting);
}

String describeUser(String name, {required int yearsActive}) {
  return '$name has been active for $yearsActive years.';
}
```

- `main` is the program entry point.
- `String` is a static type; the compiler checks compatible uses before execution.
- Named parameters improve call-site clarity. `required` makes the named argument mandatory.
- String interpolation evaluates expressions inside `${...}`; the braces can be omitted for a simple identifier: `$name`.

## 2. Variables, types, and mutability

```dart
var count = 0;          // Inferred as int; the variable can be reassigned.
count += 1;

final startedAt = DateTime.now(); // Assigned once at runtime.
const retryLimit = 3;              // Compile-time constant.

Object value = 'hello';           // Any non-null object; inspect before narrowing.
Object? maybeValue;               // Object or null.
```

### `var`, `final`, and `const`

- `var` asks Dart to infer a static type. It does **not** mean dynamically typed. `var count = 1` is an `int` variable and cannot later receive a `String`.
- `final` means a variable can be assigned once. Its value need not be known at compile time.
- `const` requires a compile-time constant. A `const` object is deeply constant through its constant fields/structure, but `final` on a reference does not make the referenced object immutable.
- Prefer `final` when reassignment is unnecessary. It communicates intent and prevents accidental reassignment, but it does not guarantee deep immutability.

```dart
final names = <String>['Ada'];
names.add('Grace'); // Allowed: the reference is final, the list is mutable.

const fixedNames = <String>['Ada', 'Grace'];
// fixedNames.add('Lin'); // Error: constant list is unmodifiable.
```

### Numeric and common types

Dart's common built-in types include `int`, `double`, `num`, `String`, `bool`, `List`, `Set`, `Map`, `Record` (Dart 3+), `Function`, and `Object`. `dynamic` opts out of many static checks; use it only at genuinely dynamic boundaries and narrow/validate it promptly.

```dart
num measure = 3;  // Can hold an int or a double.
measure = 3.5;

Object input = '42';
if (input is String) {
  // `input` is promoted to String in this block.
  print(input.length);
}
```

Type inference improves readability when the initializer is clear. Explicit types are valuable for public APIs, ambiguous literals, and documenting intended contracts.

## 3. Null safety

A non-nullable type excludes null. Add `?` to make a type nullable:

```dart
String title = 'Profile';
String? subtitle;

final length = subtitle?.length; // int?; null if subtitle is null.
final label = subtitle ?? 'No subtitle';
```

Useful operators:

- `value?.member`: conditionally access a member.
- `left ?? fallback`: use the fallback only when `left` is null.
- `value!`: assert non-null; throws at runtime if that assertion is wrong.
- `target ??= value`: assign only if `target` is null.

```dart
String greeting(String? name) => 'Hello, ${name ?? 'there'}';
```

Use `!` only when a real invariant guarantees non-null, and make the invariant clear. Repeated bang operators often hide a missing validation or a model that represents states poorly.

### Nullable values are not the same as absent data

A nullable field can represent “known to be empty,” but APIs sometimes need to distinguish “not provided” from “provided as null.” Model that distinction explicitly (for example, with a dedicated update type or separate operation) rather than assuming nullable alone carries both meanings.

### `late`

`late` delays initialization or non-null checking until access:

```dart
late final String normalizedCode;

void initialize(String rawCode) {
  normalizedCode = rawCode.trim().toUpperCase();
}
```

It is useful when initialization is genuinely deferred and guaranteed before first use. Reading before assignment throws a `LateInitializationError`; `late` does not make unsafe initialization safe.

## 4. Control flow and pattern matching

Everyday control flow includes `if`, `for`, `while`, `switch`, and exceptions. `switch` statements must handle all possible cases or have a default path as required by the type and language version.

```dart
String displayStatus(int code) {
  return switch (code) {
    200 => 'success',
    >= 400 && < 500 => 'client error',
    >= 500 => 'server error',
    _ => 'other',
  };
}
```

The expression-style `switch` and patterns shown here require Dart 3+. Pattern matching can destructure records and object shapes and can make exhaustive state handling clearer; use it when it improves readability, not merely because it is available.

Collection control flow can build a collection conditionally:

```dart
final menu = <String>[
  'Home',
  if (isSignedIn) 'Account',
  for (final item in extraItems) item,
];
```

## 5. Collections

### Lists, sets, and maps

```dart
final List<String> ordered = ['red', 'blue'];
final Set<String> unique = {'red', 'blue'};
final Map<String, int> scores = {'Mina': 10};

ordered.add('green');
unique.add('red'); // No duplicate is introduced.
scores['Mina'] = 11;
```

- A `List` is ordered and allows indexed access; whether it can change depends on its implementation.
- A `Set` models unique elements. Equality and `hashCode` determine whether two values count as duplicates.
- A `Map` associates keys with values. Keys should have stable equality and hash behavior while in the map.
- Literals infer types from context or contents; use explicit type arguments where inference is unclear or an empty literal needs a type.

### Transforming collections

```dart
final activeNames = users
    .where((user) => user.isActive)
    .map((user) => user.name)
    .toList(growable: false);
```

Iterable transformations such as `where` and `map` are generally lazy until consumed. If the source changes before iteration, a lazy pipeline can observe the changed source. Materialize with `toList`/`toSet` when you need a snapshot or repeated traversal.

### Immutability at boundaries

Returning a mutable internal list lets callers change an object's state unexpectedly. Prefer immutable value models or defensive read-only views/copies when callers should not mutate internal state. Remember that an unmodifiable outer collection does not automatically make its elements immutable.

## 6. Functions and parameters

Dart functions can have positional, optional positional, and named parameters. Named parameters are commonly used for readable APIs.

```dart
String formatAmount(
  double amount, {
  String currency = 'USD',
  int fractionDigits = 2,
}) {
  return '$currency ${amount.toStringAsFixed(fractionDigits)}';
}
```

A function is a value and can be passed to another function:

```dart
final values = [1, 2, 3];
final doubled = values.map((value) => value * 2).toList();
```

Closures capture variables from their surrounding lexical scope. Be aware of captured mutable state in callbacks, especially when callbacks execute later.

Prefer small functions with clear inputs and outputs. For public or widely used functions, types and parameter names are part of the API contract.

## 7. Classes and object-oriented programming

```dart
class User {
  const User({required this.id, required this.name});

  final String id;
  final String name;

  String get displayName => name.trim();
}

final user = User(id: 'u-1', name: 'Mina');
```

- Instance fields store state; getters can expose derived values.
- A `const` constructor permits compile-time instances when all arguments are constant.
- `final` fields cannot be reassigned after initialization, but objects referenced by fields may still be mutable.
- Constructors may be generative, named, redirecting, or factory constructors.

### Named and factory constructors

```dart
class ColorValue {
  const ColorValue(this.red, this.green, this.blue);

  const ColorValue.black() : this(0, 0, 0);

  final int red;
  final int green;
  final int blue;

  factory ColorValue.fromHex(String text) {
    final value = int.parse(text.replaceFirst('#', ''), radix: 16);
    return ColorValue((value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff);
  }
}
```

A factory constructor need not create a new instance of its class on every call. It can validate, delegate, or return a cached/subtype instance. Use it when construction requires logic; keep simple construction obvious.

### Inheritance, interfaces, and composition

Dart uses single class inheritance (`extends`), while a class can implement multiple interfaces (`implements`). Every class implicitly defines an interface consisting of its instance members.

```dart
abstract interface class Clock {
  DateTime now();
}

class SystemClock implements Clock {
  @override
  DateTime now() => DateTime.now();
}
```

Use inheritance when there is a genuine substitutable “is-a” relationship and shared behavior. Prefer composition when behavior can be assembled or injected independently. `implements` requires the implementer to provide the interface's members; it does not inherit implementation.

### Mixins

A mixin reuses behavior across classes without making them subclasses of one another:

```dart
mixin Timestamped {
  DateTime get createdAt;
}

class AuditRecord with Timestamped {
  AuditRecord(this.action) : createdAt = DateTime.now();

  final String action;
  @override
  final DateTime createdAt;
}
```

Avoid using mixins as an unstructured place for unrelated behavior. Be explicit about their requirements and the coupling they introduce.

## 8. Enums, extensions, and equality

### Enums

```dart
enum RequestState { idle, loading, success, failure }
```

Enums model a closed set. Enhanced enums can have fields and methods. A closed set can make state handling exhaustive; use a richer sealed hierarchy when variants carry substantially different data.

### Extensions

```dart
extension StringChecks on String {
  bool get isBlank => trim().isEmpty;
}
```

Extensions add statically resolved helpers without changing the original type. They cannot add instance storage and may not be appropriate if a helper obscures important behavior or collides with another extension.

### Equality and `hashCode`

By default, ordinary Dart objects use identity equality unless they override `==`. If a class overrides `==`, it must implement a compatible `hashCode`; equal objects must have equal hash codes. This matters for `Set`, `Map` keys, deduplication, and tests.

```dart
class UserId {
  const UserId(this.value);
  final String value;

  @override
  bool operator ==(Object other) =>
      other is UserId && other.value == value;

  @override
  int get hashCode => value.hashCode;
}
```

For larger immutable value objects, a code-generation package may reduce boilerplate, but it adds a dependency and generated-code workflow. The design principle applies either way.

## 9. Errors and exceptions

Use exceptions for exceptional failures and typed results/state for expected outcomes when that better expresses the domain. Catch errors at a boundary where you can recover, translate, add useful context, or report them. Avoid swallowing failures with empty catch blocks.

```dart
Future<String> loadProfileName(ProfileRepository repository) async {
  try {
    final profile = await repository.loadProfile();
    return profile.name;
  } on NetworkException catch (error, stackTrace) {
    // Translate/log at a boundary with enough context; do not expose secrets.
    Error.throwWithStackTrace(
      ProfileLoadException('Could not load profile', error),
      stackTrace,
    );
  }
}
```

Do not catch every `Object` indiscriminately unless the boundary has a deliberate policy for unknown failures. Preserve stack traces when rethrowing or translating. More asynchronous error handling is covered in [Advanced Dart and concurrency](02-dart-advanced-and-concurrency.md).

## 10. Practical style and API design

- Prefer explicit, meaningful names over abbreviations.
- Keep public APIs typed and small; expose the behavior callers need, not implementation details.
- Use `final` by default for local variables that are not reassigned.
- Avoid `dynamic` and `!` as routine escape hatches.
- Keep models and domain rules independent from UI where practical.
- Make invalid states hard to represent; use enums/sealed variants rather than unrelated booleans where states are mutually exclusive.
- Run `dart format` and `dart analyze`; follow the repository's configured lints rather than introducing conflicting conventions.

## 11. Common interview questions and model answers

### Q1. What is the difference between `final` and `const`?

**Answer:** Both prevent reassignment of the variable, but `const` requires a compile-time constant value, while `final` can be initialized at runtime. A final reference can still point to a mutable object; a constant collection/object has constant contents according to its constant structure.

**Example:** `final createdAt = DateTime.now()` is valid; `const createdAt = DateTime.now()` is not.

### Q2. What does null safety guarantee?

**Answer:** Sound null safety makes nullability part of the static type system. A non-nullable value cannot be null through safe, statically checked code. Nullable values must be checked or handled. It reduces a class of null-reference failures, but cannot eliminate errors from incorrect assertions, unsafe interop, or bad domain assumptions.

### Q3. Why does overriding `==` require overriding `hashCode`?

**Answer:** Hash-based collections first use a hash to find a bucket and then equality to compare candidates. If equal values have different hashes, sets and maps may fail to find or deduplicate them correctly.

### Q4. When would you use `implements` instead of `extends`?

**Answer:** I use `implements` when I want to satisfy a contract without inheriting its implementation, often for an adapter or test fake. I use `extends` when the subtype truly is substitutable for the base class and shared implementation is appropriate. I also consider composition to avoid a fragile inheritance hierarchy.

### Q5. Is `final List<T>` immutable?

**Answer:** No. `final` prevents assigning a different list to the variable, but the list's contents can still change. I would expose an immutable model or unmodifiable copy/view when callers must not mutate it.

### Q6. When is `late` appropriate?

**Answer:** When initialization is intentionally deferred but guaranteed to happen before use. It shifts a check to runtime, so I avoid it when constructor injection or a nullable/explicit state would represent the lifecycle more safely.

## 12. Exercises

1. Define a `Money` value object with amount and currency. Decide what equality means and explain any rounding policy.
2. Write a function that accepts a nullable display name and returns a safe greeting. Avoid `!`.
3. Model an upload lifecycle with states that can carry progress or an error. Explain why independent booleans may create invalid combinations.
4. Given a list of users, return an immutable snapshot of unique active users by ID. State how you handle duplicate IDs.
5. Design a `Clock` abstraction and a production implementation. Explain how a fake clock helps deterministic tests.

## 13. Summary checklist

- [ ] Explain type inference, `dynamic`, and nullability.
- [ ] Distinguish reassignment safety from object immutability.
- [ ] Use collections with appropriate ordering and equality semantics.
- [ ] Design clear function and class APIs.
- [ ] Explain `extends`, `implements`, mixins, and composition.
- [ ] Keep `==` and `hashCode` consistent.
- [ ] Handle errors at boundaries without hiding useful diagnostics.
- [ ] Use Dart tooling and the SDK constraints configured by the project.

## Related material

- [Advanced Dart and concurrency](02-dart-advanced-and-concurrency.md)
- [Interview roadmap](00-interview-roadmap.md)
- [Official references](references.md)
