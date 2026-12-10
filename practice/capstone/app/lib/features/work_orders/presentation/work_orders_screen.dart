import 'package:flutter/material.dart';

import '../domain/work_order.dart';
import '../domain/work_orders_repository.dart';

class WorkOrdersScreen extends StatefulWidget {
  const WorkOrdersScreen({required this.repository, super.key});

  final WorkOrdersRepository repository;

  @override
  State<WorkOrdersScreen> createState() => _WorkOrdersScreenState();
}

class _WorkOrdersScreenState extends State<WorkOrdersScreen> {
  late Future<List<WorkOrder>> _workOrders;

  @override
  void initState() {
    super.initState();
    _loadWorkOrders();
  }

  @override
  void didUpdateWidget(covariant WorkOrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _loadWorkOrders();
    }
  }

  void _loadWorkOrders() {
    _workOrders = widget.repository.getAssignedWorkOrders();
  }

  void _retry() {
    setState(_loadWorkOrders);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('FieldOps')),
      body: FutureBuilder<List<WorkOrder>>(
        future: _workOrders,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading work orders',
              ),
            );
          }

          if (snapshot.hasError) {
            return _WorkOrdersErrorState(onRetry: _retry);
          }

          return _WorkOrdersList(workOrders: snapshot.data ?? const []);
        },
      ),
    );
  }
}

class _WorkOrdersErrorState extends StatelessWidget {
  const _WorkOrdersErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 40),
            const SizedBox(height: 12),
            Text(
              'Could not load work orders',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Please try again. If the problem continues, contact support.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkOrdersList extends StatelessWidget {
  const _WorkOrdersList({required this.workOrders});

  final List<WorkOrder> workOrders;

  @override
  Widget build(BuildContext context) {
    final itemCount = workOrders.isEmpty ? 2 : workOrders.length + 1;

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Assigned work',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text('${workOrders.length} work orders'),
              ],
            ),
          );
        }

        if (workOrders.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No work orders are available.'),
            ),
          );
        }

        final workOrder = workOrders[index - 1];
        return WorkOrderCard(key: ValueKey(workOrder.id), workOrder: workOrder);
      },
    );
  }
}

class WorkOrderCard extends StatelessWidget {
  const WorkOrderCard({required this.workOrder, super.key});

  final WorkOrder workOrder;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: Text(workOrder.title),
        subtitle: Text(
          '${workOrder.id} · ${workOrder.site}\n${_statusLabel(workOrder.status)}',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (context) => WorkOrderDetailScreen(workOrder: workOrder),
            ),
          );
        },
      ),
    );
  }
}

class WorkOrderDetailScreen extends StatelessWidget {
  const WorkOrderDetailScreen({required this.workOrder, super.key});

  final WorkOrder workOrder;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Work order')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            workOrder.title,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(workOrder.id, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.location_on_outlined),
            title: const Text('Site'),
            subtitle: Text(workOrder.site),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.assignment_outlined),
            title: const Text('Status'),
            subtitle: Text(_statusLabel(workOrder.status)),
          ),
          const SizedBox(height: 24),
          const Text(
            'Checklist and offline submission will be added in later milestones.',
          ),
        ],
      ),
    );
  }
}

String _statusLabel(WorkOrderStatus status) => switch (status) {
  WorkOrderStatus.assigned => 'Assigned',
  WorkOrderStatus.inProgress => 'In progress',
  WorkOrderStatus.submitted => 'Submitted',
};
