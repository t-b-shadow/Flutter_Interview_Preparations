import '../domain/work_order_sync.dart';

/// Sends durable operations in repository order and records every result.
///
/// A non-accepted result stops the batch so a later command cannot overtake an
/// earlier operation whose server outcome is unresolved or rejected. The
/// coordinator serializes calls made through this instance; cross-instance
/// exclusion belongs in the durable store/worker lease.
class WorkOrderSyncCoordinator {
  WorkOrderSyncCoordinator({required this.store, required this.transport});

  final WorkOrderSyncStore store;
  final WorkOrderSyncTransport transport;
  bool _isRunning = false;

  Future<WorkOrderSyncRunReport> syncPendingOperations() async {
    if (_isRunning) {
      return const WorkOrderSyncRunReport(
        attemptedCount: 0,
        acceptedCount: 0,
        skippedBecauseAlreadyRunning: true,
      );
    }

    _isRunning = true;
    try {
      final operations = await store.getPendingOperations();
      var attemptedCount = 0;
      var acceptedCount = 0;

      for (final operation in operations) {
        await store.recordAttemptStarted(operation.operationId);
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

        await store.recordOutcome(operation.operationId, response);
        if (response.outcome == WorkOrderSyncOutcome.accepted) {
          acceptedCount++;
          continue;
        }

        return WorkOrderSyncRunReport(
          attemptedCount: attemptedCount,
          acceptedCount: acceptedCount,
          stoppedOperationId: operation.operationId,
          stoppingOutcome: response.outcome,
        );
      }

      return WorkOrderSyncRunReport(
        attemptedCount: attemptedCount,
        acceptedCount: acceptedCount,
      );
    } finally {
      _isRunning = false;
    }
  }
}
