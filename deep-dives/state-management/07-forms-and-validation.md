# State Management Deep Dive 07 — Forms and Validation

> **Purpose:** Design forms that remain correct under editing, asynchronous validation, network failures, accessibility needs, and process/lifecycle changes. Flutter's `Form` is a useful UI primitive; it is not by itself a complete form architecture or a substitute for server-side validation.

> **Prerequisites:** [State modeling and ownership](00-state-modeling-and-ownership.md), [Flutter primitives and Provider](01-built-in-state-and-provider.md), [State-management comparison lab](06-state-management-comparison-lab.md), and [Networking, serialization, and caching](../../07-networking-serialization-and-caching.md).

## 1. What makes forms a state-management problem?

A form is more than a collection of text fields. It may contain:

- a draft with default values, dirty/touched fields, and conditional sections;
- synchronous field validation and cross-field business rules;
- asynchronous checks such as username availability;
- submission lifecycle, duplicate-submit prevention, and server field errors;
- focus order, keyboard behavior, accessibility announcements, and localization;
- draft restoration or persistence, with privacy constraints;
- retries and idempotency for requests that create or change data.

The first senior-level decision is ownership. Keep a tiny, short-lived form local. Give a multi-step, shared, restorable, or server-validated workflow an explicit feature-level owner. Do not move every keystroke into app-global state by default.

## 2. Vocabulary and validation layers

| Term                   | Meaning                                                                | Example                                                                           |
| ---------------------- | ---------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Raw input              | What the user currently entered                                        | `"  ada@example.com "`                                                            |
| Normalization          | A deliberate canonical form for a specific comparison/storage contract | Trim leading/trailing whitespace from an email if the backend contract permits it |
| Syntactic validation   | Is the input structurally acceptable?                                  | Required field, format, length                                                    |
| Cross-field validation | Do multiple values agree?                                              | Confirmation matches password                                                     |
| Domain validation      | Does the value satisfy product/business rules?                         | Account type is eligible for a feature                                            |
| Async preflight        | An optional remote check to improve feedback                           | Username appears available                                                        |
| Server validation      | Authoritative validation during the write                              | Email already used, policy rejected                                               |
| Sanitization/escaping  | Context-specific safe handling at system boundaries                    | Output encoding for a particular renderer/query                                   |

Client validation improves usability; the backend must enforce security and business invariants. Client checks can be bypassed, can become stale, and may disagree with server data. Avoid silently changing input when the transformation changes user intent. Normalize only according to a documented product/API contract and retain the entered value when correction is needed.

## 3. Decide who owns each piece of form state

A practical default for one route:

| State                                                              | Likely owner                                                                      |
| ------------------------------------------------------------------ | --------------------------------------------------------------------------------- |
| Cursor, selection, composing text, focus                           | `TextEditingController` / `FocusNode` owned by the widget or form component       |
| Small local draft and validation display timing                    | Widget `State` + Flutter `Form` primitives                                        |
| Multi-field workflow, async checks, save/restore, shared consumers | Feature controller/notifier/Cubit                                                 |
| Authentication/session or app-wide settings                        | Session/settings owner, only when truly shared                                    |
| Draft that must survive process death                              | Explicit persistence boundary with privacy and expiry policy                      |
| Existing/remote entity being edited                                | Repository/cache boundary plus a local edit draft; define conflict/save semantics |

Avoid multiple mutable copies of the same form value in controllers, global state, repository, and database without a documented direction of synchronization. Controllers are UI adapters; they should not automatically become the canonical domain model.

## 4. Flutter built-in `Form` for a simple synchronous form

`Form` and `TextFormField` offer a concise path for route-local fields. `FormState.validate()` triggers field validators; validators return a user-visible error string or `null`. Use a `GlobalKey<FormState>` to reach that form's state.

```dart
class ContactForm extends StatefulWidget {
  const ContactForm({super.key, required this.onSubmit});

  final Future<void> Function(ContactDraft) onSubmit;

  @override
  State<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<ContactForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.onSubmit(
        ContactDraft(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'Enter your name' : null,
          ),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return 'Enter your email';
              if (!looksLikeEmail(email)) return 'Enter a valid email';
              return null;
            },
            onFieldSubmitted: (_) => _submit(),
          ),
          FilledButton(
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const CircularProgressIndicator()
                : const Text('Send'),
          ),
        ],
      ),
    );
  }
}

class ContactDraft {
  const ContactDraft({required this.name, required this.email});
  final String name;
  final String email;
}

bool looksLikeEmail(String value) {
  // Intentionally illustrative; use product/backend-compatible validation.
  return value.contains('@') && value.split('@').last.contains('.');
}
```

The async callback keeps the button pending until submission finishes. In a real form, map expected server failures into visible state and route unexpected exceptions through the application's error policy; this small example focuses on controller ownership and built-in field validation.

### Validation display policy

`AutovalidateMode` controls when validators are evaluated/displayed. A common policy is:

- no error before interaction, unless the user submits;
- show a field's error after it has been touched/edited;
- on submit, validate every relevant field and focus the first invalid field;
- do not make the user clear and retype the whole form after a server failure.

`AutovalidateMode.onUserInteraction` is convenient, but field interactions and cross-field dependencies require care. For example, when a password changes, confirmation validity may also change. Trigger the relevant dependent validation deliberately, or use a form model that derives both errors from the current values.

Do not mix `TextFormField.initialValue` and a `TextEditingController` for the same field. Controllers and focus nodes have owners and must be disposed by that owner. If the parent replaces a draft or switches records, define how controller text is synchronized instead of assuming a new `initialValue` resets an existing field.

## 5. Pure validation rules and typed errors

Keep reusable rules out of widget callbacks when they encode product behavior or need direct unit tests. Return typed issues/codes; map them to localized copy at the presentation boundary.

```dart
enum RegistrationIssue {
  emailRequired,
  emailFormat,
  passwordRequired,
  passwordTooShort,
  passwordConfirmationMismatch,
}

RegistrationIssue? validateEmail(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return RegistrationIssue.emailRequired;
  if (!looksLikeEmail(value)) return RegistrationIssue.emailFormat;
  return null;
}

RegistrationIssue? validatePassword(String value) {
  if (value.isEmpty) return RegistrationIssue.passwordRequired;
  if (value.length < 12) return RegistrationIssue.passwordTooShort;
  return null;
}

RegistrationIssue? validatePasswordConfirmation({
  required String password,
  required String confirmation,
}) {
  if (confirmation != password) {
    return RegistrationIssue.passwordConfirmationMismatch;
  }
  return null;
}
```

The exact password rules should come from security/product requirements; arbitrary complexity rules can harm usability and do not replace secure authentication design. Passwords should not be logged or persisted as ordinary drafts.

### Validation order strategy

For a form with dependencies, a predictable evaluation strategy is:

1. Read a coherent snapshot of all raw values.
2. Apply documented normalization for each field.
3. Run independent synchronous field rules.
4. Run cross-field and domain rules against that same snapshot.
5. Display issues based on touched/submit policy.
6. If client-valid, send the request; the server remains authoritative.
7. Map server validation codes to fields/form-level messages without discarding the draft.

This avoids validating one field against a stale copy of another field. For large forms, recompute only dependent validations when practical, but correctness is more important than premature incremental-validation optimization.

## 6. Model a complex form as a feature state machine

For multi-field or server-backed workflows, keep form data and submission status explicit. Do not infer submission state from a button spinner or use several booleans that permit contradictory combinations.

```dart
class RegistrationDraft {
  const RegistrationDraft({
    this.email = '',
    this.password = '',
    this.confirmPassword = '',
  });

  final String email;
  final String password;
  final String confirmPassword;

  RegistrationDraft copyWith({
    String? email,
    String? password,
    String? confirmPassword,
  }) => RegistrationDraft(
        email: email ?? this.email,
        password: password ?? this.password,
        confirmPassword: confirmPassword ?? this.confirmPassword,
      );
}

sealed class RegistrationStatus {
  const RegistrationStatus();
}

final class Editing extends RegistrationStatus {
  const Editing();
}

final class Submitting extends RegistrationStatus {
  const Submitting();
}

final class SubmitSucceeded extends RegistrationStatus {
  const SubmitSucceeded();
}

final class SubmitFailed extends RegistrationStatus {
  const SubmitFailed(this.failure);
  final RegistrationFailure failure;
}

class RegistrationFailure {
  RegistrationFailure({
    this.formCode,
    Map<String, String> fieldCodes = const {},
  }) : fieldCodes = Map.unmodifiable(fieldCodes);

  final String? formCode;
  final Map<String, String> fieldCodes;
}

class RegistrationState {
  RegistrationState({
    required this.draft,
    required this.status,
    Map<String, RegistrationIssue> clientIssues = const {},
    this.serverFailure,
  }) : clientIssues = Map.unmodifiable(clientIssues);

  final RegistrationDraft draft;
  final RegistrationStatus status;
  final Map<String, RegistrationIssue> clientIssues;
  final RegistrationFailure? serverFailure;
}
```

This separates draft from the mutually exclusive submission status. The sample intentionally omits touched/dirty metadata; a production form needs a deliberate display policy. Keep backend error codes distinct from localized strings. An error should be associated with the submitted value/version so editing that field can clear or invalidate the stale server message.

### Controller example: prevent duplicate submission

```dart
abstract interface class RegistrationRepository {
  Future<void> register(RegistrationDraft draft);
}

class RegistrationController extends ChangeNotifier {
  RegistrationController(this._repository, this._reportUnexpectedError);

  final RegistrationRepository _repository;
  final void Function(Object, StackTrace) _reportUnexpectedError;
  RegistrationState _state = RegistrationState(
    draft: RegistrationDraft(),
    status: const Editing(),
  );
  RegistrationState get state => _state;
  int _submitGeneration = 0;
  bool _disposed = false;

  void updateEmail(String value) => _updateDraft(
        _state.draft.copyWith(email: value),
      );

  void updatePassword(String value) => _updateDraft(
        _state.draft.copyWith(password: value),
      );

  void updateConfirmation(String value) => _updateDraft(
        _state.draft.copyWith(confirmPassword: value),
      );

  void _updateDraft(RegistrationDraft draft) {
    if (_disposed || _state.status is Submitting) return;
    // Editing invalidates prior field/form errors tied to an older draft.
    _state = RegistrationState(draft: draft, status: const Editing());
    notifyListeners();
  }

  Map<String, RegistrationIssue> validate(RegistrationDraft draft) {
    final issues = <String, RegistrationIssue>{};
    final emailIssue = validateEmail(draft.email);
    if (emailIssue != null) issues['email'] = emailIssue;

    final passwordIssue = validatePassword(draft.password);
    if (passwordIssue != null) issues['password'] = passwordIssue;

    final confirmationIssue = validatePasswordConfirmation(
      password: draft.password,
      confirmation: draft.confirmPassword,
    );
    if (confirmationIssue != null) {
      issues['confirmPassword'] = confirmationIssue;
    }
    return issues;
  }

  Future<bool> submit() async {
    if (_disposed || _state.status is Submitting) return false;
    final draft = _state.draft;
    final issues = validate(draft);
    if (issues.isNotEmpty) {
      _state = RegistrationState(
        draft: draft,
        status: const Editing(),
        clientIssues: issues,
      );
      notifyListeners();
      return false;
    }

    final requestId = ++_submitGeneration;
    _state = RegistrationState(draft: draft, status: const Submitting());
    notifyListeners();
    try {
      await _repository.register(draft);
      if (_disposed || requestId != _submitGeneration) return false;
      // Clear credential material from feature state after successful submit.
      _state = RegistrationState(
        draft: RegistrationDraft(email: draft.email),
        status: const SubmitSucceeded(),
      );
      notifyListeners();
      return true;
    } on RegistrationValidationException catch (error) {
      if (_disposed || requestId != _submitGeneration) return false;
      _state = RegistrationState(
        draft: draft,
        status: SubmitFailed(error.failure),
        serverFailure: error.failure,
      );
      notifyListeners();
      return false;
    } on RegistrationServiceException catch (error) {
      if (_disposed || requestId != _submitGeneration) return false;
      final failure = RegistrationFailure(formCode: error.code);
      _state = RegistrationState(
        draft: draft,
        status: SubmitFailed(failure),
        serverFailure: failure,
      );
      notifyListeners();
      return false;
    } catch (error, stackTrace) {
      if (_disposed || requestId != _submitGeneration) return false;
      _reportUnexpectedError(error, stackTrace);
      final failure = RegistrationFailure(formCode: 'unexpected');
      _state = RegistrationState(
        draft: draft,
        status: SubmitFailed(failure),
        serverFailure: failure,
      );
      notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _submitGeneration++;
    super.dispose();
  }
}

class RegistrationValidationException implements Exception {
  const RegistrationValidationException(this.failure);
  final RegistrationFailure failure;
}

class RegistrationServiceException implements Exception {
  const RegistrationServiceException(this.code);
  final String code;
}
```

This controller disables editing during submission and uses a generation to ignore late completions after disposal. It clears all prior server errors on any edit; a larger form may instead clear only errors associated with the changed field/value. Value equality and the reporter's implementation are omitted. For create/payment-like operations, client-side button disabling is not a substitute for server-supported idempotency.

## 7. Cross-field validation and dependency graphs

Cross-field rules create dependencies. Examples:

- confirm password depends on password;
- end date depends on start date;
- country selection changes required postal-code rules;
- account type reveals and validates additional fields;
- a total depends on quantity, tax, and discount inputs.

Document the graph rather than sprinkling callbacks throughout widgets. On a source-field change, re-evaluate dependent rules; on submit, evaluate all rules from one draft snapshot. Do not store redundant derived values such as both `password` and `passwordsMatch` unless there is a measured reason and a clear invalidation rule.

If rules become large, model them as small pure functions grouped by dependency. Field-level display may use only a subset of all computed issues, but submit-time validation should be comprehensive and deterministic.

## 8. Async validation: availability checks, debounce, and stale responses

An availability endpoint can improve feedback, but it has race, privacy, rate-limit, and enumeration implications. Do not treat “available” as a reservation; the final submit must handle a conflict from the server.

A safe async-check strategy:

1. Run cheap synchronous checks first; do not send malformed input.
2. Wait until a meaningful trigger (blur, submit, or debounced input after a minimum length).
3. Increment a request generation and cancel a pending debounce timer.
4. Start the check with the normalized value and generation.
5. Apply the response only if the generation and current field value still match.
6. Clear/replace stale remote feedback when the value changes.
7. Cancel owned timers/subscriptions on disposal; use transport cancellation when available, but still guard late results.

```dart
class AvailabilityChecker {
  AvailabilityChecker(this._repository, this._reportUnexpectedError);

  final AccountRepository _repository;
  final void Function(Object, StackTrace) _reportUnexpectedError;
  Timer? _timer;
  int _generation = 0;

  void checkDebounced(
    String rawValue,
    void Function(AvailabilityState) onState,
  ) {
    final value = rawValue.trim();
    _timer?.cancel();
    final generation = ++_generation;

    if (!isValidUsernameSyntax(value)) {
      onState(const AvailabilityNotChecked());
      return;
    }

    onState(const AvailabilityChecking());
    _timer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final available = await _repository.isUsernameAvailable(value);
        if (generation != _generation) return;
        onState(AvailabilityChecked(available));
      } on AccountLookupException catch (error) {
        if (generation != _generation) return;
        onState(AvailabilityCheckFailed(error.code));
      } catch (error, stackTrace) {
        if (generation != _generation) return;
        _reportUnexpectedError(error, stackTrace);
        onState(const AvailabilityCheckFailed('unexpected'));
      }
    });
  }

  void dispose() {
    _generation++;
    _timer?.cancel();
  }
}
```

`AccountRepository`, `AvailabilityState` variants, `isValidUsernameSyntax`, and the error reporter are domain placeholders. The owner must call `dispose`. If you put this logic in Riverpod/BLoC/etc., preserve the generation check there; a package's debounce/cancel helper does not automatically cancel the underlying request or ensure the current value still matches.

Do not query on every keystroke for highly sensitive identifiers without a privacy review. Availability checks can disclose user intent and enable account enumeration; rate-limit and design endpoint responses accordingly.

## 9. Map server errors without losing the draft

Client validation cannot guarantee that a submission succeeds. The server may reject a value due to concurrent changes, policy, authorization, or a rule unknown to an older client.

A robust mapping boundary should:

- decode a stable server error code into domain/application failure types;
- map recognized field errors to the corresponding fields;
- show unknown/unmapped validation failures as a form-level message;
- preserve the user's draft unless the operation succeeded or product rules require clearing it;
- clear a field's server error when that field changes, or attach the error to the submitted value so stale errors disappear safely;
- avoid exposing raw response bodies, stack traces, or internal identifiers;
- handle expired sessions separately from invalid field values;
- make retry safe, particularly for non-idempotent create/payment operations.

Server validation errors are not always safely retryable. Ask the user to correct a field when appropriate; refresh credentials or retry transient transport failures according to a separate network policy.

## 10. Multi-step forms and draft persistence

For a wizard, model the current step and draft as feature state, but do not validate future steps as if they were already submitted unless the product requires it. Decide whether back navigation preserves entered values and errors, and whether a completed step can become invalid when an earlier choice changes.

Draft restoration is a product/privacy decision:

- Persist only fields required to resume the workflow.
- Avoid storing passwords, payment security codes, access tokens, or unnecessary sensitive data.
- Define expiry, account isolation, logout cleanup, schema migration, and encryption/storage requirements.
- Distinguish local draft authority from server state and define merge/conflict behavior for edits to an existing record.
- Test process death, route recreation, account switching, and interrupted submission.

Flutter restoration APIs can restore selected UI state, but they do not automatically define a secure persistence policy for a business form. See [navigation and deep linking](../../06-navigation-and-deep-linking.md) and [persistence/offline-first design](../../08-persistence-and-offline-first.md).

## 11. Accessibility, localization, and interaction quality

Treat validation as part of the user interaction design:

- Give fields persistent labels; do not rely on placeholder-only identification.
- Provide useful instructions before an error occurs when the rule may surprise the user.
- Associate error text with the field and expose it through semantics so assistive technology can discover it.
- Do not communicate validity using color alone; provide text/icon or other non-color cues.
- On submit failure, focus or announce the first invalid field or a concise error summary; avoid overwhelming screen-reader users with every message at once.
- Respect text scaling, large text, keyboard navigation, focus order, and platform autofill expectations.
- Use correct keyboard types, input actions, obscured password entry, and autofill hints where appropriate.
- Localize labels, helper text, errors, plurals, and server error mappings. Keep error codes separate from translated strings.
- Do not clear fields after a recoverable network or server validation failure.
- Disable or otherwise guard repeated submission while pending, but expose progress and preserve a usable navigation/back path.

Test accessibility behavior with Flutter semantics/widget tests and, where possible, real platform screen readers. Automated semantics assertions cannot replace manual assistive-technology evaluation.

## 12. Built-in form vs. feature state vs. form packages

| Strategy                                                                        | Good fit                                            | Costs / cautions                                                                                                          |
| ------------------------------------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `Form` + `TextFormField` + local `State`                                        | Small route-local synchronous form                  | Complex cross-field and async flows can scatter logic; controller/focus ownership remains manual                          |
| `Form` UI + feature controller/notifier/Cubit                                   | Server-backed, multi-field or multi-step flow       | Must define a single draft owner, validation timing, mapping, lifecycle, and equality                                     |
| Pure validation functions + custom fields                                       | Highly domain-specific rules, easy unit testing     | UI integration/error display and touched state are your responsibility                                                    |
| Form package (for example `flutter_form_builder`, `reactive_forms`, or `formz`) | Repeated complex forms or team-standard conventions | Adds dependency/API learning; check current support, accessibility, generated-code needs, integration, and migration cost |

These packages solve different problems; they are not interchangeable merely because they contain “form” or “validation” in their names. Some focus on Flutter field composition, some on reactive form models, and some on typed validation state integrated with another state-management approach. Review current docs and package maintenance for the SDK you target. Do not adopt a package for one required field if the built-in API already provides clear, testable behavior.

## 13. Testing strategy

Test rules, state transitions, async ordering, and the user-visible widget separately:

### Pure validation tests

- required/blank/whitespace boundaries;
- minimum/maximum length and Unicode/input edge cases relevant to the product;
- normalized versus raw value policy;
- cross-field dependencies (change source field, confirm dependent error updates);
- localization mapping separately from rule result codes.

### Controller/notifier tests

- submission blocked for invalid data;
- double submit produces one repository call;
- validation/server failure preserves the draft;
- field-specific errors clear or become stale when their submitted value changes;
- async availability ignores out-of-order responses;
- disposal invalidates callbacks and cancels timers/subscriptions;
- success transition and post-success navigation effect are not replayed accidentally.

### Widget tests

- labels, keyboard types, input actions, masking/autofill configuration;
- validation timing (not too early, visible on submit);
- focus moves to/announces the first invalid field;
- errors are exposed in semantics and remain readable at large text sizes;
- submit disables or guards duplicate taps and shows progress;
- server errors display without erasing input;
- keyboard submit and button submit invoke the same operation.

Use fake repositories and controllable `Completer`s; use fake time for debounce. Avoid live services and arbitrary `Future.delayed` in tests. Add integration tests for critical workflows such as registration, checkout, or account recovery, including platform keyboard and autofill behavior where relevant.

## 14. Common mistakes

1. Treating client validation as a security boundary or source of truth.
2. Duplicating the same validation rule in widget callbacks, controller, and repository with inconsistent behavior.
3. Storing localized error strings in domain state instead of stable error codes/types.
4. Validating cross-field values from stale snapshots.
5. Showing errors before the user has context, or only after submit when immediate feedback is needed.
6. Triggering remote validation on every keystroke without debounce, cancellation, generation checks, or privacy review.
7. Clearing the draft after a recoverable server error.
8. Allowing repeated submits to create duplicate records; disabling a button alone does not guarantee server idempotency.
9. Forgetting controller/focus/timer disposal or assuming `initialValue` resets an existing field.
10. Persisting credentials or sensitive form data merely to support restoration.
11. Testing only pure validators and never testing focus, semantics, async state, or server errors.
12. Building a generic form framework before multiple real forms establish stable shared requirements.

## 15. Interview questions and model answers

### Q1. When would you use Flutter's built-in `Form` versus a state-management solution?

**Answer:** For a short, route-local form with synchronous validation, `Form` and `TextFormField` are usually sufficient. If the workflow has remote validation, server field errors, multiple steps, draft restoration, shared consumers, or complex submission state, I put the draft and transitions behind a feature owner while keeping controllers/focus at the UI boundary where practical. The framework choice should follow lifecycle and test needs.

### Q2. Is client-side validation authoritative?

**Answer:** No. It provides fast feedback and prevents avoidable requests, but clients can be modified and data can change after validation. The server validates the submitted operation and returns stable errors; the client maps those errors safely and preserves the draft.

### Q3. How do you handle a username availability race?

**Answer:** Debounce the request, associate it with a generation and input value, and apply the result only if both still match the current field value. Cancel pending timers and requests when possible, but retain the identity check because cancellation may not stop already-completed work. The final submit still handles a conflict.

### Q4. Where should validation rules live?

**Answer:** Simple presentation-only required checks can live in a field validator. Reusable domain/business rules should be pure functions or a domain/application validation boundary with typed issues. The UI decides when to display them and how to localize them. Server validation remains authoritative.

### Q5. How would you keep a draft after server rejection?

**Answer:** Separate the draft from submission status and server failure. Map stable server field codes to field errors and a form-level fallback, keep entered values, and clear a field error when its associated value changes. Treat session expiry and transient transport failures differently from invalid fields.

### Q6. How do you stop duplicate form submissions?

**Answer:** Guard the client transition so a pending submission cannot be started twice and disable/progress the UI appropriately. For a non-idempotent operation, also use backend idempotency semantics; two clients or retries can bypass a local button guard.

### Q7. What does accessible validation look like?

**Answer:** Persistent labels and instructions, text errors associated with fields, semantic announcements, logical focus movement to the first invalid item, non-color cues, and support for large text and keyboard/screen-reader navigation. I test semantics and manually verify important flows with platform assistive technology.

## 16. Exercises

1. Build a profile-edit form with a local draft, synchronous validation, server field errors, retry, and draft-preserving failure. Write the state transition table before coding.
2. Add a confirmation field and implement a dependency rule so changing the source value revalidates the dependent field.
3. Implement a username availability check with injected clock/fake time and reverse-order `Completer` responses. Prove a stale response cannot overwrite the current result.
4. Design a checkout form. Separate syntactic, domain, server, and payment-provider errors; explain retry/idempotency and sensitive-data retention.
5. Design a multi-step application form that survives process death. Specify persisted fields, expiry, migration, logout cleanup, and which values must never be stored.
6. Write widget tests for semantics, first-invalid focus, keyboard submission, large text, pending state, and server errors.
7. Compare built-in `Form`, one team-standard state approach, and a form package for a particular feature. Record migration and reversal signals.
8. Review an existing form for duplicate validation, error-code/localization mixing, stale async checks, unclear controller ownership, and privacy risks.

## Readiness checklist

- [ ] Classify each field and form-level state by owner and lifetime.
- [ ] Distinguish raw values, normalization, client rules, server rules, and sanitization.
- [ ] Explain touched/dirty/submit validation timing.
- [ ] Model submission and field/form server errors without losing the draft.
- [ ] Guard duplicate submissions and define idempotency for non-repeatable operations.
- [ ] Prevent stale async validation responses from changing current UI.
- [ ] Dispose controllers, focus nodes, timers, and subscriptions at the correct boundary.
- [ ] Include accessibility, localization, privacy, restoration, and tests in the design.
- [ ] Choose built-in primitives, feature state, or a form package based on demonstrated requirements.

## References

- [Flutter: Build a form with validation](https://docs.flutter.dev/cookbook/forms/validation)
- [Flutter `Form` API](https://api.flutter.dev/flutter/widgets/Form-class.html)
- [Flutter `FormField` API](https://api.flutter.dev/flutter/widgets/FormField-class.html)
- [Flutter `TextFormField` API](https://api.flutter.dev/flutter/material/TextFormField-class.html)
- [Flutter accessibility and testing](https://docs.flutter.dev/ui/accessibility)
- [Flutter `AutovalidateMode` API](https://api.flutter.dev/flutter/widgets/AutovalidateMode.html)
- [Flutter `TextEditingController` API](https://api.flutter.dev/flutter/widgets/TextEditingController-class.html)

## Related material

- [Flutter fundamentals: forms, gestures, and focus](../../03-flutter-fundamentals-and-widget-system.md)
- [State modeling and ownership](00-state-modeling-and-ownership.md)
- [State-management comparison lab](06-state-management-comparison-lab.md)
- [Networking, serialization, and caching](../../07-networking-serialization-and-caching.md)
- [Persistence and offline-first design](../../08-persistence-and-offline-first.md)
- [Security and privacy](../../12-security-and-privacy.md)
- [Expansion roadmap](../../plan.md)
