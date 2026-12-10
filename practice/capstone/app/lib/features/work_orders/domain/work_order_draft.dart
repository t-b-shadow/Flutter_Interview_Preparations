enum DraftSyncState { pendingSync }

enum WorkOrderOperationType { saveNote, setChecklistItem }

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
    this.note,
    this.checklistItemId,
    this.isComplete,
  });

  final String operationId;
  final String workOrderId;
  final WorkOrderOperationType operationType;
  final int attemptCount;
  final DateTime createdAt;
  final String? note;
  final String? checklistItemId;
  final bool? isComplete;
}
