enum DraftSyncState { pendingSync }

class WorkOrderDraft {
  const WorkOrderDraft({
    required this.workOrderId,
    required this.note,
    required this.operationId,
    required this.syncState,
    required this.updatedAt,
  });

  final String workOrderId;
  final String note;
  final String operationId;
  final DraftSyncState syncState;
  final DateTime updatedAt;
}

class PendingWorkOrderOperation {
  const PendingWorkOrderOperation({
    required this.operationId,
    required this.workOrderId,
    required this.note,
    required this.attemptCount,
    required this.createdAt,
  });

  final String operationId;
  final String workOrderId;
  final String note;
  final int attemptCount;
  final DateTime createdAt;
}
