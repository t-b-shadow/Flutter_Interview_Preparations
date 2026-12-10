import 'work_order.dart';
import 'work_order_draft.dart';

abstract interface class WorkOrdersRepository {
  Future<List<WorkOrder>> getAssignedWorkOrders();

  Future<WorkOrderDraft?> getDraft(String workOrderId);

  Future<WorkOrderDraft> saveNoteDraft({
    required String workOrderId,
    required String note,
  });

  Future<Map<String, bool>> getChecklistAnswers(String workOrderId);

  Future<void> setChecklistItemCompletion({
    required String workOrderId,
    required String itemId,
    required bool isComplete,
  });
}
