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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkOrder &&
          id == other.id &&
          title == other.title &&
          site == other.site &&
          status == other.status;

  @override
  int get hashCode => Object.hash(id, title, site, status);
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
