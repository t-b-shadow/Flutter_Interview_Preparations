enum WorkOrderStatus { assigned, inProgress, submitted }

class WorkOrder {
  const WorkOrder({
    required this.id,
    required this.title,
    required this.site,
    required this.status,
  });

  final String id;
  final String title;
  final String site;
  final WorkOrderStatus status;
}

const sampleWorkOrders = <WorkOrder>[
  WorkOrder(
    id: 'WO-1042',
    title: 'Inspect rooftop HVAC',
    site: 'North Tower · Floor 18',
    status: WorkOrderStatus.assigned,
  ),
  WorkOrder(
    id: 'WO-1043',
    title: 'Replace lobby sensor',
    site: 'West Campus · Main lobby',
    status: WorkOrderStatus.inProgress,
  ),
];
