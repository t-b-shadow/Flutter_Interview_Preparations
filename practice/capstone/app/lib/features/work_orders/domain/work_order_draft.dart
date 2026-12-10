enum WorkOrderSyncState {
  pendingSync,
  outcomeUnknown,
  accepted,
  needsAttention,
}

enum WorkOrderOperationType { saveNote, setChecklistItem }

enum WorkOrderOperationStatus {
  pending,
  outcomeUnknown,
  accepted,
  needsAttention,
}

class ChecklistAnswer {
  const ChecklistAnswer({
    required this.isComplete,
    required this.syncState,
    this.reasonCode,
    this.serverIsComplete,
  });

  final bool isComplete;
  final WorkOrderSyncState syncState;
  final String? reasonCode;
  final bool? serverIsComplete;

  @override
  bool operator ==(Object other) =>
      other is ChecklistAnswer &&
      other.isComplete == isComplete &&
      other.syncState == syncState &&
      other.reasonCode == reasonCode &&
      other.serverIsComplete == serverIsComplete;

  @override
  int get hashCode =>
      Object.hash(isComplete, syncState, reasonCode, serverIsComplete);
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
  final WorkOrderSyncState syncState;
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
    this.nextAttemptAt,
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
  final DateTime? nextAttemptAt;
  final String? note;
  final String? checklistItemId;
  final bool? isComplete;
}
