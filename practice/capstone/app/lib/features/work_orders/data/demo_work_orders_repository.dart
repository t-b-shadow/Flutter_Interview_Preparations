import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
import '../domain/work_orders_repository.dart';

class DemoWorkOrdersRepository implements WorkOrdersRepository {
  DemoWorkOrdersRepository({this.workOrders = sampleWorkOrders});

  final List<WorkOrder> workOrders;
  final Map<String, WorkOrderDraft> _drafts = {};
  final Map<String, Map<String, ChecklistAnswer>> _checklistAnswers = {};
  int _nextOperationId = 0;

  @override
  Future<List<WorkOrder>> getAssignedWorkOrders() async => workOrders;

  @override
  Future<WorkOrderDraft?> getDraft(String workOrderId) async =>
      _drafts[workOrderId];

  @override
  Future<WorkOrderDraft> saveNoteDraft({
    required String workOrderId,
    required String note,
  }) async {
    final previousDraft = _drafts[workOrderId];
    final draft = WorkOrderDraft(
      workOrderId: workOrderId,
      note: note,
      operationId:
          previousDraft?.operationId ?? 'demo-operation-${++_nextOperationId}',
      syncState: WorkOrderSyncState.pendingSync,
      updatedAt: DateTime.now().toUtc(),
    );
    _drafts[workOrderId] = draft;
    return draft;
  }

  @override
  Future<Map<String, ChecklistAnswer>> getChecklistAnswers(
    String workOrderId,
  ) async => Map.unmodifiable(_checklistAnswers[workOrderId] ?? const {});

  @override
  Future<ChecklistAnswer> setChecklistItemCompletion({
    required String workOrderId,
    required String itemId,
    required bool isComplete,
  }) async {
    final answer = ChecklistAnswer(
      isComplete: isComplete,
      syncState: WorkOrderSyncState.pendingSync,
    );
    final answers = _checklistAnswers.putIfAbsent(workOrderId, () => {});
    answers[itemId] = answer;
    return answer;
  }

  @override
  Future<ChecklistAnswer> useServerChecklistValue({
    required String workOrderId,
    required String itemId,
  }) async {
    final answers = _checklistAnswers[workOrderId];
    final current = answers?[itemId];
    final serverValue = current?.serverIsComplete;
    if (current == null || serverValue == null) {
      throw StateError('No server checklist value is available to use.');
    }
    final resolved = ChecklistAnswer(
      isComplete: serverValue,
      syncState: WorkOrderSyncState.accepted,
      serverIsComplete: serverValue,
    );
    answers![itemId] = resolved;
    return resolved;
  }
}
