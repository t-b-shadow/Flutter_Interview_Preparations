import 'dart:math';

import '../../observability/privacy_safe_diagnostics.dart';
import '../domain/work_order_sync.dart';

/// Sends durable operations in repository order and records every result.
///
/// A non-accepted result stops the batch so a later command cannot overtake an
/// earlier operation whose server outcome is unresolved or rejected. The
/// coordinator uses both an instance guard and a durable store lease. The lease
/// must outlive the transport's maximum request duration.
class WorkOrderSyncCoordinator {
  WorkOrderSyncCoordinator({
    required this.store,
    required this.transport,
    RetryBackoffPolicy? retryPolicy,
    DateTime Function()? clock,
    String? leaseOwnerId,
    this.leaseDuration = const Duration(minutes: 2),
    this.diagnostics = const PrivacySafeDiagnostics(),
  }) : retryPolicy = retryPolicy ?? RetryBackoffPolicy(),
       _clock = clock ?? DateTime.now,
       _leaseOwnerId = leaseOwnerId ?? _newLeaseOwnerId() {
    if (leaseDuration <= Duration.zero) {
      throw ArgumentError.value(leaseDuration, 'leaseDuration');
    }
    if (_leaseOwnerId.trim().isEmpty) {
      throw ArgumentError.value(_leaseOwnerId, 'leaseOwnerId');
    }
  }

  final WorkOrderSyncStore store;
  final WorkOrderSyncTransport transport;
  final RetryBackoffPolicy retryPolicy;
  final Duration leaseDuration;
  final PrivacySafeDiagnostics diagnostics;
  final DateTime Function() _clock;
  final String _leaseOwnerId;
  bool _isRunning = false;

  Future<WorkOrderSyncRunReport> syncPendingOperations() async {
    try {
      final report = await _runSyncPendingOperations();
      diagnostics.recordSyncRun(report);
      return report;
    } catch (_) {
      diagnostics.recordSyncFailure();
      rethrow;
    }
  }

  Future<WorkOrderSyncRunReport> _runSyncPendingOperations() async {
    if (_isRunning) {
      return const WorkOrderSyncRunReport(
        attemptedCount: 0,
        acceptedCount: 0,
        skippedBecauseAlreadyRunning: true,
      );
    }

    _isRunning = true;
    var leaseAcquired = false;
    try {
      final now = _clock().toUtc();
      leaseAcquired = await store.acquireSyncLease(
        ownerId: _leaseOwnerId,
        now: now,
        expiresAt: now.add(leaseDuration),
      );
      if (!leaseAcquired) {
        return const WorkOrderSyncRunReport(
          attemptedCount: 0,
          acceptedCount: 0,
          skippedBecauseAnotherWorker: true,
        );
      }

      final operations = await store.getPendingOperations();
      var attemptedCount = 0;
      var acceptedCount = 0;

      for (final operation in operations) {
        final attemptTime = _clock().toUtc();
        final nextAttemptAt = operation.nextAttemptAt?.toUtc();
        if (nextAttemptAt != null && nextAttemptAt.isAfter(attemptTime)) {
          return WorkOrderSyncRunReport(
            attemptedCount: attemptedCount,
            acceptedCount: acceptedCount,
            nextAttemptAt: nextAttemptAt,
          );
        }

        final leaseRenewed = await store.acquireSyncLease(
          ownerId: _leaseOwnerId,
          now: attemptTime,
          expiresAt: attemptTime.add(leaseDuration),
        );
        if (!leaseRenewed) {
          return WorkOrderSyncRunReport(
            attemptedCount: attemptedCount,
            acceptedCount: acceptedCount,
            skippedBecauseAnotherWorker: true,
          );
        }

        await store.recordAttemptStarted(
          operation.operationId,
          now: attemptTime,
        );
        attemptedCount++;

        WorkOrderSyncResponse response;
        try {
          response = await transport.submit(
            operation,
            idempotencyKey: operation.operationId,
          );
        } catch (_) {
          // The request may have reached the server before the exception. A
          // later attempt must reconcile using the same operation identity.
          response = const WorkOrderSyncResponse.unknown(
            reasonCode: 'transport_exception',
          );
        }

        final shouldRetry =
            response.outcome == WorkOrderSyncOutcome.retryableFailure ||
            response.outcome == WorkOrderSyncOutcome.outcomeUnknown;
        final retryAt = shouldRetry
            ? _clock().toUtc().add(
                retryPolicy.delayForAttempt(operation.attemptCount + 1),
              )
            : null;
        await store.recordOutcome(
          operation.operationId,
          response,
          retryAt: retryAt,
        );
        if (response.outcome == WorkOrderSyncOutcome.accepted) {
          acceptedCount++;
          continue;
        }

        return WorkOrderSyncRunReport(
          attemptedCount: attemptedCount,
          acceptedCount: acceptedCount,
          stoppedOperationId: operation.operationId,
          stoppingOutcome: response.outcome,
          nextAttemptAt: retryAt,
        );
      }

      return WorkOrderSyncRunReport(
        attemptedCount: attemptedCount,
        acceptedCount: acceptedCount,
      );
    } finally {
      if (leaseAcquired) {
        try {
          await store.releaseSyncLease(_leaseOwnerId);
        } catch (_) {
          // The lease is bounded by expiry if a best-effort release fails.
        }
      }
      _isRunning = false;
    }
  }

  static String _newLeaseOwnerId() {
    final random = Random.secure();
    return 'sync-${DateTime.now().microsecondsSinceEpoch}-'
        '${random.nextInt(1 << 32)}';
  }
}

/// Exponential retry delay with equal jitter and a hard maximum.
class RetryBackoffPolicy {
  RetryBackoffPolicy({
    this.initialDelay = const Duration(seconds: 2),
    this.maximumDelay = const Duration(minutes: 5),
    double Function()? randomFraction,
  }) : _randomFraction = randomFraction ?? Random().nextDouble {
    if (initialDelay.inMilliseconds < 1 ||
        maximumDelay.inMilliseconds < initialDelay.inMilliseconds) {
      throw ArgumentError('Retry delays must be positive and ordered.');
    }
  }

  final Duration initialDelay;
  final Duration maximumDelay;
  final double Function() _randomFraction;

  Duration delayForAttempt(int attempt) {
    if (attempt < 1) throw ArgumentError.value(attempt, 'attempt');

    final maximumMilliseconds = maximumDelay.inMilliseconds;
    var delayMilliseconds = initialDelay.inMilliseconds;
    for (var index = 1; index < attempt; index++) {
      if (delayMilliseconds >= maximumMilliseconds ~/ 2) {
        delayMilliseconds = maximumMilliseconds;
        break;
      }
      delayMilliseconds *= 2;
    }
    if (delayMilliseconds > maximumMilliseconds) {
      delayMilliseconds = maximumMilliseconds;
    }

    final fraction = _randomFraction();
    if (fraction < 0 || fraction > 1) {
      throw StateError(
        'The retry jitter source must return a value in [0, 1].',
      );
    }
    final jitterMultiplier = 0.5 + (fraction * 0.5);
    final jitteredMilliseconds = (delayMilliseconds * jitterMultiplier).round();
    return Duration(milliseconds: max(1, jitteredMilliseconds));
  }
}
