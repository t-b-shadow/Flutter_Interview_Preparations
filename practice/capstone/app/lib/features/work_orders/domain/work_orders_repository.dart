import 'work_order.dart';
import 'work_order_draft.dart';

abstract interface class WorkOrdersRepository {
  Future<List<WorkOrder>> getAssignedWorkOrders();

  Future<WorkOrderDraft?> getDraft(String workOrderId);

  Future<WorkOrderDraft> saveNoteDraft({
    required String workOrderId,
    required String note,
  });
}
