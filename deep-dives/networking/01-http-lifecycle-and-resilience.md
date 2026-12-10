# Deep Dive — HTTP Lifecycle and Resilience

> **Goal:** Design a testable request boundary that remains correct through timeouts, cancellation, retries, token expiry, concurrent requests, malformed responses, and partial failure.
>
> **Scope note:** This chapter teaches transport-independent HTTP and application-boundary concepts. It does not prescribe Dio, `http`, Retrofit, or another client. Interceptors, cancellation handles, and adapter setup differ by package version; wrap the chosen client behind the same policies and verify its current API.

**Prerequisites:** [Networking, serialization, and caching](../../07-networking-serialization-and-caching.md), [server-state and query caching](../state-management/05-server-state-and-query-caching.md), and [security and privacy](../../12-security-and-privacy.md).

## 1. Model the full request lifecycle

A production request is more than `send()` followed by `jsonDecode()`. Define the behavior at each boundary:

```text
user intent
  -> repository/query operation
  -> request construction (method, path, headers, body, identity)
  -> transport (timeout, cancellation, connection/TLS)
  -> response classification
  -> parse and validate wire payload
  -> map to domain result or typed failure
  -> update cache/state
  -> render a localized, recoverable UI state
```

The same lifecycle must have a clear owner for cancellation, authentication, retry policy, telemetry, and cache effects. Avoid hiding product behavior in a global interceptor that retries or mutates any request without knowing its semantics.

A practical boundary split is:

- **Transport/client:** serialize bytes, perform HTTP, surface transport-level response/exception.
- **API service:** define endpoint paths, methods, request/response DTOs.
- **Repository:** translate transport/data results into app-facing behavior, coordinate local/remote sources where needed.
- **Feature/state layer:** decide loading, stale-data, retry affordance, and user-visible outcomes.

Small applications may combine API service and repository, but widgets should not own URL construction, auth headers, decoding, or retry loops.

## 2. Typed failures: classify before presenting

HTTP status alone is not a complete failure model. The request might be canceled, time out before a response, lose connectivity, fail TLS, receive a rate limit, return malformed JSON, or return a valid payload that violates application invariants.

```dart
sealed class ApiFailure implements Exception {
  const ApiFailure();
}

final class NetworkUnavailable extends ApiFailure {
  const NetworkUnavailable();
}

final class RequestTimedOut extends ApiFailure {
  const RequestTimedOut();
}

final class RequestCancelled extends ApiFailure {
  const RequestCancelled();
}

final class AuthenticationRequired extends ApiFailure {
  const AuthenticationRequired();
}

final class AccessDenied extends ApiFailure {
  const AccessDenied();
}

final class RateLimited extends ApiFailure {
  const RateLimited(this.retryAfter);
  final Duration? retryAfter;
}

final class InvalidPayload extends ApiFailure {
  const InvalidPayload(this.cause);
  final Object cause; // Keep raw cause out of user-visible messages.
}

final class UnexpectedServerFailure extends ApiFailure {
  const UnexpectedServerFailure(this.statusCode, this.requestId);
  final int statusCode;
  final String? requestId;
}
```

A production model may also distinguish validation errors, conflict, not found, unavailable, and unexpected programming failures. Preserve safe diagnostic context (endpoint template, status category, correlation ID) without retaining credentials or personal payloads unnecessarily. Cancellation is often expected control flow; do not show it as a user error or report every cancellation as a crash.

### Map at the boundary

Do not let widgets parse transport-specific exceptions. Convert expected transport and protocol outcomes once, then let the feature decide how to present them. Keep enough cause/context for observability, but do not expose server stack traces, raw exception strings, or unredacted bodies to users.

A response can also be an application-level failure with HTTP 200 (or a success status with invalid required fields). Check both transport/protocol semantics and the endpoint contract.

## 3. Middleware/interceptors: useful but dangerous when implicit

Middleware is a reasonable place for cross-cutting behavior such as adding a request ID, attaching current credentials, mapping transport errors, or recording sanitized duration/status. Use a narrow, documented pipeline with a predictable order.

Example conceptual order:

1. Resolve base URL and environment configuration.
2. Add stable request metadata and current auth token.
3. Apply transport/connect/send/receive timeouts and cancellation.
4. Send once and classify response.
5. Perform an explicitly permitted authentication recovery or retry.
6. Parse at an API/data boundary and emit redacted telemetry.

Avoid:

- logging full URLs when query parameters may contain secrets or personal data;
- logging `Authorization`, cookies, refresh tokens, sensitive request/response bodies;
- retrying all methods/statuses in a generic interceptor;
- refreshing tokens recursively on the refresh endpoint itself;
- changing request bodies in a way that cannot be replayed;
- allowing a retry interceptor and repository retry loop to multiply attempts;
- sharing mutable headers/options across concurrent requests.

Document ordering and retry count across layers. If both a client and a repository can retry, define one total attempt budget.

## 4. Timeouts and cancellation have different meanings

A timeout limits how long the caller waits for a phase or whole operation. Cancellation means the work is no longer wanted (for example, search query changed or a screen disappeared). A timed-out operation might still have reached the server; a canceled write may have committed remotely even if the client never received the response.

Set finite, operation-appropriate timeouts. Account for upload/download duration and payload size. Some clients distinguish connection, send, receive, and total timeouts; check the selected package and platform behavior.

Cancellation ownership should match request ownership:

- A search request can be canceled when a newer query supersedes it.
- A screen-scoped read can stop when the screen is disposed if no other consumer needs it.
- A shared query/cache request should not be canceled just because one observer disappears if other observers still rely on it.
- A payment-like command must not be assumed undone because the client canceled or timed out.

Even when transport cancellation is unsupported or best-effort, prevent a stale completion from overwriting newer state. Use a request generation, query identity, or operation token. Cancellation is an optimization; correctness needs stale-result protection as well.

## 5. Retry policy: safety first, then backoff

A retry is another attempt at an operation, not a generic response to failure. First define whether replay is safe.

- HTTP **safe** methods are intended not to change server state (for example, GET/HEAD in common APIs).
- **Idempotent** operations have the same intended effect after repeating them (PUT/DELETE are defined as idempotent by HTTP semantics, though real APIs must honor the contract).
- POST is not generally idempotent. A server-supported idempotency key can make a particular operation safely repeatable if the backend stores and reuses the result.

Retry only failures likely to be transient, such as selected network failures, timeouts, or retryable 5xx/429 responses, and only if replay is safe. Do not blindly retry validation/auth/permission errors. Honor `Retry-After` when provided and within product bounds. Cap attempts and total elapsed time.

A common bounded exponential full-jitter delay is:

```text
cap(attempt) = min(maxDelay, baseDelay * 2^attempt)
delay        = random(0, cap(attempt))
```

Jitter prevents many clients from retrying in lockstep after a shared outage. The policy should be injectable so tests can use a deterministic random source and fake clock.

```dart
Duration fullJitterDelay({
  required int retryIndex,
  required Duration baseDelay,
  required Duration maxDelay,
  required double randomUnit, // Expected range: [0, 1).
}) {
  if (retryIndex < 0 || retryIndex > 20) {
    throw RangeError.range(retryIndex, 0, 20, 'retryIndex');
  }
  final exponentialMs = baseDelay.inMilliseconds * (1 << retryIndex);
  final ceilingMs = exponentialMs < maxDelay.inMilliseconds
      ? exponentialMs
      : maxDelay.inMilliseconds;
  final boundedRandom = randomUnit.clamp(0.0, 0.999999);
  return Duration(milliseconds: (boundedRandom * ceilingMs).floor());
}
```

This is a scheduling helper, not a complete retry loop. Validate positive delays and inject the random source in production code. A full loop must also check cancellation before sleeping and before each attempt, stop on non-retryable results, honor server delay policy, and enforce a total deadline.

### Retry decision table

| Outcome | Typical decision | Why / caution |
|---|---|---|
| Validation/400 | Do not retry unchanged | Request must change |
| 401 | At most one coordinated auth recovery when contract supports it | Prevent recursive refresh loops |
| 403 | Do not retry automatically | User/session lacks authorization |
| 404 | Usually no retry | Resource/route is absent; product may have eventual consistency exceptions |
| 429 | Retry only within budget; honor `Retry-After` | Avoid amplifying rate limiting |
| 5xx | Maybe retry safe/replayable operation with bounded backoff | Server may be overloaded; body may not be replayable |
| Connection reset/timeout | Maybe retry if operation is idempotent/replay-safe | Server may already have processed the request |
| Cancelled | Do not retry | Caller explicitly no longer wants the work |
| Invalid payload | Usually no automatic retry | Often contract/version bug; repeated fetch may only hide it |

## 6. Coordinate token refresh across concurrent requests

A naive auth interceptor can create a refresh storm: several requests receive 401 at once, each refreshes, and refresh-token rotation invalidates all but one. It can also replay a request forever if a refreshed credential is rejected.

A safer algorithm:

1. Attach the access token used by this request and send it once.
2. On an auth-expired response (not every 403), check whether this request has already been replayed.
3. Compare the rejected token with the current token. If another request already refreshed it, use the newer token instead of refreshing again.
4. Otherwise join one shared in-flight refresh future (single-flight).
5. If refresh succeeds, persist the new credential pair atomically according to the token-storage contract and replay this request **at most once**.
6. If refresh fails or is rejected, clear session state consistently and surface an authentication outcome; do not recursively refresh the refresh request.
7. Never replay a non-replayable body or non-idempotent command unless server/API semantics make it safe.

Conceptual single-flight helper:

```dart
class SingleFlight<T> {
  Future<T>? _inFlight;

  Future<T> run(Future<T> Function() action) {
    final existing = _inFlight;
    if (existing != null) return existing;

    final task = Future<T>.sync(action);
    _inFlight = task;
    return task.whenComplete(() {
      if (identical(_inFlight, task)) _inFlight = null;
    });
  }
}
```

The helper shares one operation among callers; it does not solve token comparison, secure persistence, logout races, request replay, or error mapping by itself. Protect account boundaries: if logout/account switch occurs during refresh, a late refresh must not reinstall credentials for the previous session. Associate refresh results with a session generation or equivalent ownership check.

Token refresh is a security-sensitive flow. Keep secrets out of logs and ordinary preferences; coordinate with the authentication/session design and server contract.

## 7. Request and response body replayability

A retry or auth replay needs to reproduce the request. Small immutable JSON bodies can often be recreated from a value. A file stream, one-shot stream, or large upload may not be replayable without reopening/seeking the source. Model request-body creation as a factory when each attempt needs a fresh stream, and close/dispose resources on every success, failure, or cancellation path.

For uploads/downloads, consider:

- progress reporting that does not rebuild a huge UI tree for every byte;
- cancellation and cleanup of temporary files;
- content type, size limits, checksum/integrity requirements, and server validation;
- resumable/chunked protocol support for large files instead of restarting blindly;
- idempotency or upload-session IDs to recover from uncertain completion;
- permission, lifecycle, and background execution limits on mobile platforms.

A completed upload response should be validated before the app reports success. A timeout after sending the final chunk is an uncertain outcome, not proof of failure.

## 8. Pagination and out-of-order completion

Page requests are stateful operations. Prevent duplicate loads for the same cursor, avoid advancing from stale filter/sort state, deduplicate overlapping items by stable identity, and define behavior for refresh during an in-flight next-page request.

Cursor/continuation APIs are often more resilient to inserts than offset pagination, but they depend on the server's contract. Do not invent cursors on the client. Keep query identity (filters, sort, account, page size as relevant) attached to the result so a late page from an old query cannot append into the new feed.

A safe UI state model commonly separates:

- initial load;
- loaded data with next-page availability;
- refresh while retaining current content;
- next-page loading while retaining prior items;
- recoverable page error with retry cursor;
- terminal empty/end-of-list state.

Use a request generation or query cache identity, plus in-flight deduplication, to stop stale results. A simple `isLoading` boolean alone cannot represent simultaneous refresh and append operations.

## 9. Observability without leaking data

Useful request telemetry can include method, normalized endpoint template, status class, duration, retry attempt, timeout/cancellation category, app version, and correlation/request ID. Avoid recording raw tokens, secrets, full sensitive query values, personal payloads, or unrestricted server bodies.

Choose metrics that help diagnose user impact: failure rate by operation, latency percentiles, retry rate, refresh failure rate, and cancellation rate. Apply sampling and retention policies. A retry can make a final request succeed while masking an unhealthy first-attempt rate, so record both first-attempt and final outcomes when useful.

## 10. Testing the boundary and failure matrix

Use an injected transport fake and deterministic clock/random source. Do not test retry timing with real sleeps. A valuable suite covers:

- success and typed mapping for expected status codes;
- malformed JSON, missing required fields, unknown enum values;
- timeout, cancellation, network failure, and server failure;
- retry eligibility, attempt limit, jitter bounds, and `Retry-After`;
- two or more simultaneous 401 responses causing one refresh;
- refresh failure, refresh endpoint rejection, and no retry loop;
- logout/account switching during refresh;
- a stale response arriving after a newer query;
- pagination duplicate requests and overlapping page items;
- request body replayability and upload cleanup;
- redaction in logs/telemetry.

For token refresh concurrency, use a `Completer` in a fake auth service: start several protected requests, hold refresh unresolved, verify only one refresh call, then complete it and assert each eligible request replays once with the new token. Also test refresh failure and ensure no request recursively retries.

Unit tests validate Dart policy. A fake transport does not prove TLS, native connectivity behavior, or a real backend contract; add integration/contract tests at the appropriate boundary.

## 11. Common mistakes

- Retrying every request regardless of method or server-side side effects.
- Treating a client timeout/cancel as proof the server did not commit a command.
- Refreshing once per simultaneous 401 instead of coordinating a single flight.
- Replaying a request more than once or refreshing the refresh endpoint recursively.
- Canceling a shared query because one UI observer went away.
- Assuming transport cancellation guarantees late results cannot reach app state.
- Allowing several layers to retry independently and exceed the intended attempt budget.
- Logging authorization headers or raw request/response bodies.
- Retrying invalid payloads and hiding a contract regression.
- Using `isLoading` as the only pagination concurrency state.

## 12. Interview questions with model answers

### Q1. What is your retry strategy for mobile networking?

**Answer:** I classify the failure, check whether the operation and body are replay-safe, apply a bounded attempt/deadline budget, use exponential backoff with jitter, and honor server retry guidance. I exclude cancellation and permanent client errors. For a non-idempotent command, I need server-supported idempotency or I do not retry blindly.

### Q2. How do you prevent a refresh-token storm?

**Answer:** I use a single-flight refresh operation and compare the rejected token with the latest stored session so requests that failed with an old token can reuse the already-refreshed one. Each request replays at most once. I handle logout/account changes and refresh rotation as concurrency cases, not just storage details.

### Q3. Why isn't cancellation sufficient to prevent stale UI data?

**Answer:** Cancellation may be best-effort or unsupported after a request reaches the transport/server. I still validate result ownership with a query key, generation, or operation identity before mutating state. Cancellation saves work; stale-result checks preserve correctness.

### Q4. A POST timed out. Is it safe to retry?

**Answer:** Not by default. The server may have committed the operation and the response may have been lost. I need an idempotency key or an endpoint contract that safely deduplicates/reconciles the command, otherwise I surface an uncertain result and query/recover rather than duplicating the side effect.

### Q5. Where do interceptors belong?

**Answer:** They are useful for cross-cutting transport concerns like metadata, auth attachment, and sanitized telemetry. Domain-sensitive policy—whether a command can retry, how errors affect a feature, cache invalidation—must remain explicit and testable. I document interceptor ordering and total retry budgets.

### Q6. How do you test backoff and retries reliably?

**Answer:** Inject clock/sleep and randomness, then test retry classification, attempt count, delay bounds, server guidance, and cancellation without real waiting. I test the operation-level behavior separately from the HTTP adapter.

## 13. Exercises

1. Define a typed failure model for an authenticated profile request and map timeout, cancellation, 401, 403, 404, 429, 5xx, and invalid payload separately.
2. Implement a retry policy that takes operation replay-safety, failure category, `Retry-After`, attempt budget, fake clock, and deterministic randomness as inputs.
3. Write a concurrency test where ten requests receive 401 together. Assert one refresh, one replay per safe request, and no refresh recursion.
4. Model logout during an in-flight refresh and prove the old session cannot be restored by a late completion.
5. Test pagination when filter A's page returns after filter B has already loaded.
6. Define an upload recovery contract for timeout after the server may have accepted the final chunk.

## Readiness checklist

- [ ] I can explain a request from UI intent through transport, parsing, error mapping, and state update.
- [ ] I can distinguish timeout, cancellation, transport failure, HTTP failure, and invalid payload.
- [ ] I can justify a retry based on replay safety, bounded budgets, backoff/jitter, and server guidance.
- [ ] I can design single-flight token refresh and protect against logout/account-switch races.
- [ ] I can prevent stale query/page results from corrupting current state.
- [ ] I can describe upload/body replayability and uncertain command outcomes.
- [ ] I can test time, randomness, concurrency, and redaction without real delays or secrets.

## References

- [HTTP Semantics (RFC 9110)](https://www.rfc-editor.org/rfc/rfc9110)
- [HTTP Retry-After semantics](https://www.rfc-editor.org/rfc/rfc9110#section-10.2.3)
- [Flutter networking cookbook](https://docs.flutter.dev/cookbook/networking)
- [Dart `http` package](https://pub.dev/packages/http)
- [Dio package](https://pub.dev/packages/dio)
- [OWASP Mobile Application Security](https://mas.owasp.org/)

## Related material

- [Networking, serialization, and caching](../../07-networking-serialization-and-caching.md)
- [Server state and query caching](../state-management/05-server-state-and-query-caching.md)
- [Persistence and offline-first](../../08-persistence-and-offline-first.md)
- [Security and privacy](../../12-security-and-privacy.md)
