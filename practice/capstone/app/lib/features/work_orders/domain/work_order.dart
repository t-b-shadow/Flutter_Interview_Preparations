enum WorkOrderStatus { assigned, inProgress, submitted }

class ChecklistItem {
  const ChecklistItem({required this.id, required this.label});

  final String id;
  final String label;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChecklistItem && id == other.id && label == other.label;

  @override
  int get hashCode => Object.hash(id, label);
}

class WorkOrder {
  const WorkOrder({
    required this.id,
    required this.title,
    required this.site,
    required this.status,
    this.checklist = const [],
  });

  final String id;
  final String title;
  final String site;
  final WorkOrderStatus status;
  final List<ChecklistItem> checklist;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkOrder &&
          id == other.id &&
          title == other.title &&
          site == other.site &&
          status == other.status &&
          _listEquals(checklist, other.checklist);

  @override
  int get hashCode =>
      Object.hash(id, title, site, status, Object.hashAll(checklist));
}

bool _listEquals<T>(List<T> left, List<T> right) {
  if (identical(left, right)) return true;
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

const sampleWorkOrders = <WorkOrder>[
  WorkOrder(
    id: 'WO-1042',
    title: 'Inspect rooftop HVAC',
    site: 'North Tower · Floor 18',
    status: WorkOrderStatus.assigned,
    checklist: [
      ChecklistItem(
        id: 'visual-inspection',
        label: 'Complete visual inspection',
      ),
      ChecklistItem(id: 'record-pressure', label: 'Record operating pressure'),
    ],
  ),
  WorkOrder(
    id: 'WO-1043',
    title: 'Replace lobby sensor',
    site: 'West Campus · Main lobby',
    status: WorkOrderStatus.inProgress,
    checklist: [
      ChecklistItem(id: 'isolate-power', label: 'Confirm power is isolated'),
      ChecklistItem(id: 'test-sensor', label: 'Test sensor response'),
    ],
  ),
];
