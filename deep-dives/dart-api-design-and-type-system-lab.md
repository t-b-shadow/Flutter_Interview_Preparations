# Deep Dive — Dart API Design and Type-System Lab

> **Goal:** Move from recognizing Dart syntax to designing APIs that make invalid states difficult to represent, preserve useful static guarantees, and can evolve safely for package consumers.

> **Version note:** Examples use modern null-safe Dart and Dart 3 language features. Extension types are version-sensitive; verify the minimum SDK supported by your package/app before adopting them. No single modifier or modeling style is right for every public API.

> **Prerequisites:** [Dart fundamentals](../01-dart-fundamentals.md) and [Advanced Dart](../02-dart-advanced-and-concurrency.md).

## 1. API design starts with the contract

Before choosing classes or modifiers, write down:

- What values are valid, and who validates them?
- Which operations can fail, and are failures expected domain outcomes or programming errors?
- Who owns mutable data and resources?
- Can callers extend, implement, or construct these types?
- Which changes should remain source-compatible for downstream users?
- Does the API model a closed set of outcomes or an open extension point?

A senior-level API favors explicit semantics over clever type tricks. Types help communicate and enforce a contract, but they do not replace runtime validation at untrusted boundaries, documentation of lifecycle, or compatibility tests.

## 2. Choose an extension policy with class modifiers

Dart 3 modifiers control how consumers may subtype or implement a declaration. Use them to express intent; do not add modifiers by habit.

| Declaration style | Intended boundary | Typical use |
| --- | --- | --- |
| `abstract interface class` | Consumers may implement the contract; they do not inherit implementation outside the library | Repository, clock, service boundary |
| `abstract base class` | Library authors provide inheritable implementation; external implementations are restricted | Framework-controlled base behavior |
| `final class` | Consumers may construct/use it but may not subtype it outside its library | Stable value/model implementation |
| `sealed class` | Closed subtype family within one library; enables exhaustive handling | Finite domain/UI outcomes |
| `mixin` / `mixin class` | Reusable behavior with mixin/class usage rules | Focused behavior shared across types |

Exact modifier combinations and subclassing rules are defined by the Dart language and can depend on library boundaries. Check the language reference for the SDK you target, especially when exporting a public library.

```dart
abstract interface class Clock {
  DateTime now();
}

final class SystemClock implements Clock {
  @override
  DateTime now() => DateTime.now();
}

sealed class PaymentOutcome {
  const PaymentOutcome();
}

final class PaymentAccepted extends PaymentOutcome {
  const PaymentAccepted(this.receiptId);
  final String receiptId;
}

final class PaymentDeclined extends PaymentOutcome {
  const PaymentDeclined(this.reasonCode);
  final String reasonCode;
}
```

### Closed hierarchy or open interface?

Choose a **sealed** hierarchy when the library owns a finite set of variants and callers should handle every case. Choose an **interface** when downstream users are expected to provide new implementations. A sealed result makes internal switches exhaustive, but it also prevents an external package from adding a subtype; that is a real extension-policy decision.

A public API's extension policy affects future releases. Making an API open can limit implementation changes; making it closed can make callers easier to reason about but less extensible. Document the intended policy.

## 3. Represent alternatives as alternatives

Independent nullable fields often permit impossible combinations:

```dart
// Weak model: all four combinations are representable.
class WeakResult<T> {
  const WeakResult({this.value, this.error});
  final T? value;
  final Object? error;
}
```

Prefer a closed result model when success and failure are exclusive:

```dart
sealed class Result<T> {
  const Result();
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.failure);
  final AppFailure failure;
}

class AppFailure {
  const AppFailure(this.code);
  final String code;
}

String resultLabel(Result<String> result) => switch (result) {
      Ok(value: final value) => 'Success: $value',
      Err(failure: final failure) => 'Failure: ${failure.code}',
    };
```

Because `Result` is sealed, the switch can be exhaustive within the library. If a new subtype is added, affected exhaustive switches become visible to the compiler. Do not catch every unexpected exception and convert it to `Err`; define which failures are expected outcomes and let programming errors reach the application's error-reporting boundary.

### Preserve information in error types

A string message is convenient for a demo but often too weak for a product API. Consider stable error categories/codes, safe structured metadata, and a separately localized presentation mapping. Do not expose transport response bodies, secrets, or backend implementation details as a public domain contract.

```dart
sealed class AppFailure {
  const AppFailure();
}

final class OfflineFailure extends AppFailure {
  const OfflineFailure();
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure(this.fieldCodes);
  final Map<String, String> fieldCodes;
}

final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure(this.correlationId);
  final String correlationId;
}
```

If `fieldCodes` is retained from untrusted mutable input, defensively copy/expose it as unmodifiable. Whether a failure is a sealed domain type or an open interface depends on whether external packages must add failure kinds.

## 4. Generics, constraints, and variance in API design

Generics preserve type information across reusable abstractions. A bound grants access to the members promised by that bound:

```dart
abstract interface class Identified {
  String get id;
}

T findById<T extends Identified>(Iterable<T> values, String id) {
  return values.firstWhere((value) => value.id == id);
}
```

Dart's generic type parameters are covariant. This can be convenient for reading but can surprise APIs that accept mutable generic collections. For example, a `List<Cat>` can be viewed through a `List<Animal>` reference; attempting to insert a `Dog` through that wider reference is rejected by a runtime type check because the original list can only contain cats.

```dart
class Animal {}
class Cat extends Animal {}
class Dog extends Animal {}

void appendDog(List<Animal> animals) => animals.add(Dog());

void varianceExample() {
  final cats = <Cat>[Cat()];
  // Dart permits the covariant view, but this call fails at runtime:
  // appendDog(cats);
}
```

### API strategy

- Accept the narrowest capability required. If a function only reads values, take `Iterable<T>` rather than a mutable `List<T>`.
- If a function writes values, make the intended element type and ownership obvious; do not expose a broader mutable alias and assume it is safe.
- Use type bounds for required behavior, not to overconstrain callers unnecessarily.
- Avoid `dynamic` as an escape hatch for generic design problems; it removes guarantees at the boundary where errors become harder to locate.
- Consider variance when designing callback/provider/collection APIs and when widening/narrowing generic type arguments.

A read-only interface limits available operations but does not guarantee the underlying object is immutable. Document whether the caller may retain or mutate the original collection.

## 5. Records, named classes, and patterns

Records are immutable product values useful for small, local tuples. Named classes are usually clearer when a value has domain meaning, invariants, behavior, documentation, or a public API that must remain stable.

```dart
({String displayName, bool isVerified}) userBadge(User user) => (
      displayName: user.name,
      isVerified: user.isVerified,
    );

final badge = userBadge(user);
print(badge.displayName);
```

A record return is concise, but a named type communicates a reusable concept better:

```dart
final class UserBadge {
  const UserBadge({required this.displayName, required this.isVerified});

  final String displayName;
  final bool isVerified;
}
```

Patterns are especially useful when destructuring records or handling closed state variants:

```dart
String describeBadge(({String displayName, bool isVerified}) badge) {
  final (:displayName, :isVerified) = badge;
  return isVerified ? '$displayName (verified)' : displayName;
}
```

Avoid making public positional record shapes a long-lived package contract unless the shape is intentionally stable. Adding/changing record fields can break consumers' destructuring and equality assumptions; a named model can offer a more controlled evolution path.

## 6. Extension types: semantic wrappers without ordinary allocation guarantees

An extension type can give an existing representation a distinct static API type while using that representation at runtime. For example, `UserId` and `OrderId` can both be represented by `String` but should not be casually interchanged.

```dart
extension type UserId(String value) implements String {}
extension type OrderId(String value) implements String {}

UserId loadUser(UserId id) => id;

void useIds(UserId userId, OrderId orderId) {
  loadUser(userId);
  // loadUser(orderId); // Static type mismatch.
}
```

This example adds semantic distinction, not runtime validation: callers can still construct an empty `UserId` unless the API adds validation through an appropriate factory/wrapper design. Extension types have version-sensitive rules and representation semantics; verify language documentation and benchmark assumptions rather than promising that every wrapper is always allocation-free in every context.

Use them when a lightweight nominal distinction materially prevents category errors and callers understand the feature. A normal immutable class is often clearer when runtime invariants, multiple fields, identity, behavior, serialization, or debugging representation matter.

## 7. Equality, hashing, and value semantics

If two objects with the same logical identity should compare equal, implement `==` and `hashCode` consistently. Equal objects must have equal hash codes. Keep fields that participate in hashing immutable while the value is used as a `Map` key or `Set` member.

```dart
final class ProductId {
  const ProductId(this.value);
  final String value;

  @override
  bool operator ==(Object other) =>
      other is ProductId && other.value == value;

  @override
  int get hashCode => value.hashCode;
}
```

A value object's equality contract is different from an entity's identity contract. Two user entities with the same database ID may be the same entity while having different current field snapshots; decide whether equality means same ID or equal full value. Collections and state-management libraries depend on these semantics for lookup, deduplication, selectors, and change detection.

For multiple fields, use a consistent structural equality implementation or a reviewed code generator. Avoid hand-written equality that omits a field unintentionally. Test equality, inequality, hash-based lookup, and mutation safety.

## 8. Immutability is an ownership contract

`final` fields prevent reassignment of references; they do not make referenced lists/maps immutable. A constructor can take a defensive snapshot when callers must not mutate model state through the original collection:

```dart
final class SearchPage<T> {
  SearchPage({required Iterable<T> items, required this.nextCursor})
      : items = List<T>.unmodifiable(items);

  final List<T> items;
  final String? nextCursor;
}
```

This protects the collection structure, but not mutable elements inside it. Deep immutability requires immutable elements or a deliberate deep-copy policy. Copying has time/memory cost; use it at ownership boundaries where correctness requires it, not reflexively on every layer.

When designing `copyWith`, consider nullable fields carefully. A nullable parameter such as `String? nickname` cannot distinguish “leave unchanged” from “set nickname to null.” Use an explicit sentinel/update type or a separate operation when that distinction matters.

```dart
sealed class FieldUpdate<T> {
  const FieldUpdate();
}

final class Keep<T> extends FieldUpdate<T> {
  const Keep();
}

final class SetTo<T> extends FieldUpdate<T> {
  const SetTo(this.value);
  final T? value;
}
```

This is more explicit, but may be too much ceremony for a small local model. Use a sentinel or field-specific patch type only when “unchanged versus clear” is a real API requirement.

## 9. Public package API evolution

For a published package, public declarations are contracts. Keep implementation details private with library-private identifiers (`_name`) and expose the smallest useful surface. In a Dart library, a library may span files using `part`/`part of`; library boundaries affect privacy and some class-modifier rules. Choose boundaries deliberately and avoid turning a large package into one inseparable library just to share private members.

### Generally safer changes (still review behavior)

- Add a new public declaration without changing existing behavior.
- Add a new optional named parameter with a compatible default, if the default truly preserves prior semantics.
- Add a new method to a concrete class only after considering implementers, mocks, and `implements` consumers.

### Commonly breaking changes

- Remove or rename a public symbol, constructor, parameter, or enum value.
- Add a required named parameter or change the type/nullability of an existing parameter/return value.
- Change equality, ordering, default behavior, or error semantics relied on by callers.
- Add a new case to an enum/sealed result when downstream exhaustive switches must be updated.
- Tighten an extension/implementation policy or make a formerly constructible type abstract/final.
- Add an abstract member to an interface implemented by consumers.

Dart's class modifiers can help limit external implementers, but do not assume all consumers use the API exactly as intended. Review semver policy, changelog, migration guide, deprecation period, and analyzer/package compatibility. Additive syntax can still be behaviorally breaking if it changes defaults or invariants.

### API review checklist

- Is the public name and call site clear without reading implementation?
- Are nullability, ownership, ordering, failure, and lifecycle documented?
- Can callers represent invalid combinations?
- Is the type open or closed intentionally?
- Are mutable inputs copied or explicitly borrowed?
- Are equality and hash semantics stable?
- Does the API expose `dynamic` or implementation-only details unnecessarily?
- What source-breaking changes would be needed if requirements change?
- Are tests checking behavior and analyzer-visible contracts?

## 10. Mini design lab: a paginated repository API

Consider this weak shape:

```dart
class WeakPage<T> {
  const WeakPage({this.items, this.error, this.nextPage});
  final List<T>? items;
  final Object? error;
  final int? nextPage;
}
```

It permits ambiguous states: both `items` and `error`, neither, and unclear ownership/mutability. Improve it by clarifying the contract:

- A successful empty page is valid and distinct from failure.
- Cursor absence means there is no next page.
- Items are a stable snapshot owned by the result.
- Expected transport/domain failures are represented separately from programming errors.
- The repository doesn't expose mutable backend JSON maps.

One possible design:

```dart
sealed class PageResult<T> {
  const PageResult();
}

final class PageSuccess<T> extends PageResult<T> {
  PageSuccess({required Iterable<T> items, required this.nextCursor})
      : items = List<T>.unmodifiable(items);

  final List<T> items;
  final String? nextCursor;
}

final class PageFailure<T> extends PageResult<T> {
  const PageFailure(this.failure);
  final AppFailure failure;
}
```

This design makes success/failure exclusive and distinguishes empty success from no result. It does not dictate pagination caching, request deduplication, retry, or cursor invalidation; those belong to an explicit repository/server-state policy.

### Lab tasks

1. Write a public `PageResult<T>` API using your team's Dart SDK and analyzer.
2. Add equality/value semantics appropriate for the result and document collection ownership.
3. Add exhaustive rendering/mapping for success and failure.
4. Write tests for empty success, non-empty success, expected failure, equality, and attempts to mutate returned items.
5. Propose a compatible way to add a `PageLoading` or `PageRateLimited` state later. Would you change a sealed result, use a separate state machine, or add a new result variant? Explain package-version consequences.
6. Review a `copyWith` for nullable `nextCursor`; demonstrate clear versus unchanged.

## 11. Common API-design mistakes

1. Modeling mutually exclusive outcomes with unrelated nullable fields/booleans.
2. Making every public type `sealed` or `final` without considering extension/testing needs.
3. Exposing mutable collections and assuming `final` means immutable.
4. Forgetting equality/hash consistency or mutating map keys after insertion.
5. Using records as an undocumented public schema that consumers destructure everywhere.
6. Treating extension types as runtime validators or making unconditional allocation guarantees.
7. Returning `dynamic` from a boundary where a typed model/error is possible.
8. Adding a new abstract member to a public interface without considering external implementers.
9. Catching unexpected errors into ordinary domain failures and hiding programming defects.
10. Creating a generic abstraction with no concrete second use case or clear ownership boundary.
11. Exposing localized strings in domain errors, making localization and API compatibility harder.
12. Assuming a source-compatible change is behaviorally compatible.

## 12. Interview questions and model answers

### Q1. When do you choose a sealed class over an interface?

**Answer:** A sealed class fits a closed set of outcomes controlled by one library and allows exhaustive handling. An interface fits an extension point where consumers need to provide implementations. The choice affects testing, downstream extensibility, and future API evolution, so I state that policy rather than selecting a modifier mechanically.

### Q2. What does Dart generic covariance mean for mutable APIs?

**Answer:** A generic subtype can be viewed through a wider generic type, but writes through the wider view can violate the original object's element type. Dart's runtime checks reject unsafe writes. For APIs, I accept the narrowest capability needed and avoid exposing a widened mutable collection when callers should only read.

### Q3. When would you use a record instead of a class?

**Answer:** A record is concise for a small local product of values without domain behavior or a stable independently evolving API. A named class is clearer when the value has invariants, behavior, documentation, identity, or needs controlled source-compatible evolution.

### Q4. Is a final list immutable?

**Answer:** No. `final` prevents rebinding the reference; the list can still be mutated. If the model owns a snapshot, copy and expose an unmodifiable collection, while remembering that this does not deep-freeze mutable elements.

### Q5. Why must `==` and `hashCode` agree?

**Answer:** Hash collections use the hash to choose a lookup location and equality to confirm a key. Equal values must have equal hashes or lookups/deduplication can fail. Fields participating in equality/hash should remain stable while stored in a set or map.

### Q6. What makes a public Dart API breaking?

**Answer:** Source-level breaks include removing symbols, changing types/nullability, adding required parameters, and changing interface obligations. Behavioral breaks include changed defaults, equality, ordering, failure semantics, or newly added exhaustive variants that force consumer updates. I review semver, migration path, and actual downstream usage.

### Q7. Are extension types just zero-cost validated wrappers?

**Answer:** No. They give a distinct static type around a representation, but do not automatically validate values at runtime. Representation/runtime behavior is language-defined and version-sensitive; I verify the SDK docs and use ordinary classes when runtime invariants or richer semantics are needed.

## 13. Exercises

1. Refactor a nullable-field API result into an exhaustive sealed hierarchy. Add an unknown/unexpected error policy.
2. Design a `Money` API: decide currency equality, arithmetic rules, scale/rounding, serialization, and invalid cross-currency operations.
3. Create semantically distinct `UserId` and `OrderId` types using either immutable classes or extension types; compare validation and interoperability.
4. Make an immutable model from a caller-owned mutable list. Test whether later caller mutation changes the model.
5. Implement equality/hash for a composite key and test `Set`/`Map` lookup, then identify what happens if a participating field can mutate.
6. Review a public abstract interface class and propose a compatible evolution plan for a new operation.
7. Compare a record and named class for a public package return type; list consumer changes required by adding a field.
8. Audit a package's exported API and identify one item that should remain private, one extension point, and one closed state family.

## Readiness checklist

- [ ] Choose open vs. closed type families deliberately.
- [ ] Use generics/constraints to preserve useful information without overconstraining.
- [ ] Explain covariance risks for mutable generic collections.
- [ ] Choose records vs. named types based on semantics and evolution needs.
- [ ] Distinguish extension-type static separation from runtime validation.
- [ ] Implement/test equality and hash consistently.
- [ ] Define mutable collection ownership and copy costs.
- [ ] Model nullable patch fields without ambiguity when clear-vs-unchanged matters.
- [ ] Identify source and behavioral breaking changes in a public API.

## References

- [Dart language: class modifiers](https://dart.dev/language/class-modifiers)
- [Dart language: generics](https://dart.dev/language/generics)
- [Dart language: records](https://dart.dev/language/records)
- [Dart language: patterns](https://dart.dev/language/patterns)
- [Dart language: extension types](https://dart.dev/language/extension-types)
- [Dart API documentation conventions](https://dart.dev/effective-dart/design)
- [Dart package versioning](https://dart.dev/tools/pub/versioning)

## Related material

- [Dart fundamentals](../01-dart-fundamentals.md)
- [Advanced Dart and concurrency](../02-dart-advanced-and-concurrency.md)
- [Algorithms and data structures](algorithms-and-data-structures.md)
- [Expansion roadmap](../plan.md)
