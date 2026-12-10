import 'work_order_draft.dart';

/// A transport must only report [accepted] after the server confirms durable
/// acceptance. Keep [reasonCode] machine-readable and free of user content.
enum WorkOrderSyncOutcome {
  accepted,
  retryableFailure,
  outcomeUnknown,
  needsAttention,
}

class WorkOrderSyncResponse {
  const WorkOrderSyncResponse._({required this.outcome, this.reasonCode});

  const WorkOrderSyncResponse.accepted()
    : this._(outcome: WorkOrderSyncOutcome.accepted);

  const WorkOrderSyncResponse.retryable({required String reasonCode})
    : this._(
        outcome: WorkOrderSyncOutcome.retryableFailure,
        reasonCode: reasonCode,
      );

  const WorkOrderSyncResponse.unknown({required String reasonCode})
    : this._(
        outcome: WorkOrderSyncOutcome.outcomeUnknown,
        reasonCode: reasonCode,
      );

  const WorkOrderSyncResponse.needsAttention({required String reasonCode})
    : this._(
        outcome: WorkOrderSyncOutcome.needsAttention,
        reasonCode: reasonCode,
      );

  final WorkOrderSyncOutcome outcome;
  final String? reasonCode;
}

/// The transport is responsible for mapping protocol-specific responses into
/// these outcomes. It must send [idempotencyKey] unchanged on every retry.
abstract interface class WorkOrderSyncTransport {
  Future<WorkOrderSyncResponse> submit(
    PendingWorkOrderOperation operation, {
    required String idempotencyKey,
  });
}

/// Durable boundary required by the sync coordinator. Return pending and
/// outcome-unknown operations in creation order; exclude accepted and
/// needs-attention operations. Outcome recording must update the operation and
/// its local draft/answer atomically where applicable.
abstract interface class WorkOrderSyncStore {
  Future<List<PendingWorkOrderOperation>> getPendingOperations();

  Future<void> recordAttemptStarted(String operationId);

  Future<void> recordOutcome(
    String operationId,
    WorkOrderSyncResponse response,
  );
}

class WorkOrderSyncRunReport {
  const WorkOrderSyncRunReport({
    required this.attemptedCount,
    required this.acceptedCount,
    this.stoppedOperationId,
    this.stoppingOutcome,
    this.skippedBecauseAlreadyRunning = false,
  });

  final int attemptedCount;
  final int acceptedCount;
  final String? stoppedOperationId;
  final WorkOrderSyncOutcome? stoppingOutcome;
  final bool skippedBecauseAlreadyRunning;
}
