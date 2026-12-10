import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
import '../domain/work_orders_repository.dart';

class DemoWorkOrdersRepository implements WorkOrdersRepository {
  DemoWorkOrdersRepository({this.workOrders = sampleWorkOrders});

  final List<WorkOrder> workOrders;
  final Map<String, WorkOrderDraft> _drafts = {};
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
      syncState: DraftSyncState.pendingSync,
      updatedAt: DateTime.now().toUtc(),
    );
    _drafts[workOrderId] = draft;
    return draft;
  }
}
