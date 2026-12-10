enum DraftSyncState { pendingSync, outcomeUnknown, accepted, needsAttention }

enum WorkOrderOperationType { saveNote, setChecklistItem }

enum WorkOrderOperationStatus {
  pending,
  outcomeUnknown,
  accepted,
  needsAttention,
}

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
    required this.operationType,
    required this.attemptCount,
    required this.createdAt,
    this.status = WorkOrderOperationStatus.pending,
    this.reasonCode,
    this.note,
    this.checklistItemId,
    this.isComplete,
  });

  final String operationId;
  final String workOrderId;
  final WorkOrderOperationType operationType;
  final int attemptCount;
  final DateTime createdAt;
  final WorkOrderOperationStatus status;
  final String? reasonCode;
  final String? note;
  final String? checklistItemId;
  final bool? isComplete;
}
