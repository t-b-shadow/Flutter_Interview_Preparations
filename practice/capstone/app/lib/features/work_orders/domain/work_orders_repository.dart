import 'work_order.dart';

abstract interface class WorkOrdersRepository {
  Future<List<WorkOrder>> getAssignedWorkOrders();
}
