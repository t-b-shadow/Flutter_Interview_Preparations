import '../domain/work_order.dart';
import '../domain/work_orders_repository.dart';

class DemoWorkOrdersRepository implements WorkOrdersRepository {
  const DemoWorkOrdersRepository({this.workOrders = sampleWorkOrders});

  final List<WorkOrder> workOrders;

  @override
  Future<List<WorkOrder>> getAssignedWorkOrders() async => workOrders;
}
