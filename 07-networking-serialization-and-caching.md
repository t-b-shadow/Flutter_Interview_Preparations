# 07 — Networking, Serialization, and Caching

> **Goal:** Build a maintainable boundary between an app and remote services, with explicit models, predictable failures, efficient requests, and deliberate cache semantics.

## 1. Keep networking behind a boundary

Widgets should not own raw HTTP details. A typical flow is UI/controller → repository → API client → transport. A small app may use fewer layers, but isolate transport and serialization enough to test behavior and replace implementation.

```dart
abstract interface class ProductRepository {
  Future<List<Product>> fetchProducts({required int page});
}
```

The repository can coordinate network and local data while the API client focuses on request/response details. This separation keeps URLs, headers, status handling, and JSON parsing out of UI code.

## 2. HTTP request fundamentals

Use an established HTTP client package supported by the project rather than writing a transport stack from scratch. Configure base URLs per environment, timeouts, headers, request IDs, and logging policies centrally. Never log credentials, authorization headers, or sensitive bodies.

A request policy should define:

- method and endpoint semantics,
- authentication and token refresh behavior,
- connect/send/receive timeout choices where supported,
- cancellation ownership,
- retry eligibility and limits,
- response-size limits if applicable,
- mapping of HTTP and transport errors into app-level failures.

HTTP status codes are not the entire error model. A request can fail before receiving a response, be canceled, time out, return malformed JSON, or return a valid response that violates the app's contract.

## 3. Serialization and model boundaries

JSON decoding gives dynamic values; validate types at the boundary and convert them to typed models. For a small model, manual parsing is clear:

```dart
class Product {
  const Product({required this.id, required this.name});

  final String id;
  final String name;

  factory Product.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final name = json['name'];
    if (id is! String || name is! String) {
      throw const FormatException('Invalid product payload');
    }
    return Product(id: id, name: name);
  }
}
```

Use generated serialization for large schemas or consistent conventions when it meaningfully reduces error-prone boilerplate. Generated code still needs validation, tests, and a clear regeneration workflow. Avoid passing unvalidated `Map<String, dynamic>` values deep into the app.

Consider versioning and compatibility: backend fields can be added, removed, or change nullability. Decide which fields are required, which have safe defaults, and what should happen when parsing fails. Do not silently turn malformed required data into plausible but incorrect values.

## 4. Error mapping

Translate low-level failures into a small set of meaningful domain/application errors while preserving diagnostic context for logs. Examples include unauthenticated, forbidden, not found, rate limited, validation failure, unavailable, timeout, canceled, and invalid payload.

User-facing messages should be localized and actionable; do not display server stack traces or raw exception text. Keep error details safe for telemetry and redact sensitive data. Distinguish expected outcomes from programming errors so unexpected faults remain observable.

## 5. Retries, timeouts, and idempotency

Retries can improve resilience but can also duplicate side effects or amplify an outage. Retry only operations that are safe under the API's semantics, use bounded attempts and backoff with jitter, respect server guidance such as `Retry-After`, and avoid retrying validation/auth failures blindly. For non-idempotent operations, use server-supported idempotency keys where appropriate.

Timeouts should reflect user/product needs and the operation, not be infinite. Define what the UI does when a request times out and whether the user can retry. Cancellation should be propagated when supported and meaningful.

## 6. Pagination and request coordination

Choose pagination based on the API contract (page/offset, cursor, or continuation token). Prevent duplicate concurrent page loads, handle empty/end-of-list states, and deduplicate overlapping items if pages may overlap. Reset pagination when filters or sort order change. Be explicit about refresh and stale-result policies.

For search-as-you-type, debounce if it fits the UX, cancel or ignore obsolete requests, and avoid allowing a late older response to replace newer results. For dependent requests, sequence them; for independent requests, run concurrently while defining partial failure behavior.

## 7. HTTP caching

Caching requires a freshness policy, not just storing a response. Decide:

- whether the data is public or user-specific,
- where it is cached (HTTP client, repository, database),
- freshness and stale behavior,
- invalidation on mutation, logout, or account change,
- memory/disk limits,
- validators such as ETag/Last-Modified when supported,
- whether stale data may be shown while revalidating.

Respect server cache headers where applicable. Do not cache sensitive responses in shared storage without a deliberate security policy. A cache is not automatically authoritative: document which layer wins when local and remote values differ.

## 8. Observability and security basics

Record useful non-sensitive metadata: endpoint template (not necessarily full query), method, duration, status category, retry count, and correlation ID where available. Redact secrets and personal data. Avoid logging arbitrary response bodies in production. See [Security and privacy](12-security-and-privacy.md) for broader guidance.

## 9. Interview questions

### Q1. Where should JSON parsing happen?

**Answer:** At a data boundary such as an API client/DTO mapper, where untyped payloads are validated and converted to typed models. UI and domain code should not depend on arbitrary JSON maps. I test malformed and version-skewed payloads explicitly.

### Q2. Should every failed request be retried?

**Answer:** No. I retry only when the failure is transient and the operation is safe to repeat, with bounded backoff and server guidance. A payment or create operation may need idempotency support; validation failures should not be retried unchanged.

### Q3. How do you prevent stale search results?

**Answer:** Define latest-query-wins behavior, then debounce and cancel when possible or tag requests with generations and ignore obsolete responses. I test requests completing out of order.

### Q4. How do you decide a cache policy?

**Answer:** Consider data sensitivity, freshness requirements, offline behavior, mutation invalidation, account boundaries, and server caching semantics. Then define source-of-truth and stale-data rules and measure cache effectiveness.

## 10. Exercises and checklist

1. Design an API client response/error model for timeout, 401, 403, 404, 429, 5xx, invalid JSON, and cancellation.
2. Write a parser for a payload with optional fields and verify malformed required fields fail safely.
3. Design cursor pagination with duplicate prevention, refresh, and changing filters.
4. Specify retry rules for a read request and a payment-like write request.
5. [ ] Keep HTTP concerns outside widgets. [ ] Validate payloads. [ ] Map failures. [ ] Define retries/timeouts/cancellation. [ ] Document cache freshness and invalidation. [ ] Redact sensitive telemetry.

## Related material

- [State management and data flow](05-state-management-and-data-flow.md)
- [Persistence and offline-first](08-persistence-and-offline-first.md)
- [Architecture and modularization](09-architecture-and-modularization.md)
