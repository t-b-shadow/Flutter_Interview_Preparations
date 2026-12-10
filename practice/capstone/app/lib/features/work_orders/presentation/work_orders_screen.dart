import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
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

          return _WorkOrdersList(
            workOrders: snapshot.data ?? const [],
            repository: widget.repository,
          );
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
  const _WorkOrdersList({required this.workOrders, required this.repository});

  final List<WorkOrder> workOrders;
  final WorkOrdersRepository repository;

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
        return WorkOrderCard(
          key: ValueKey(workOrder.id),
          workOrder: workOrder,
          repository: repository,
        );
      },
    );
  }
}

class WorkOrderCard extends StatelessWidget {
  const WorkOrderCard({
    required this.workOrder,
    required this.repository,
    super.key,
  });

  final WorkOrder workOrder;
  final WorkOrdersRepository repository;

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
              builder: (context) => WorkOrderDetailScreen(
                workOrder: workOrder,
                repository: repository,
              ),
            ),
          );
        },
      ),
    );
  }
}

class WorkOrderDetailScreen extends StatefulWidget {
  const WorkOrderDetailScreen({
    required this.workOrder,
    required this.repository,
    super.key,
  });

  final WorkOrder workOrder;
  final WorkOrdersRepository repository;

  @override
  State<WorkOrderDetailScreen> createState() => _WorkOrderDetailScreenState();
}

class _WorkOrderDetailScreenState extends State<WorkOrderDetailScreen> {
  late final TextEditingController _noteController;
  WorkOrderDraft? _draft;
  bool _isLoadingDraft = true;
  bool _isSaving = false;
  bool _loadFailed = false;
  bool _saveFailed = false;
  bool _isDirty = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController();
    unawaited(_loadDraft());
  }

  @override
  void didUpdateWidget(covariant WorkOrderDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.workOrder.id != oldWidget.workOrder.id ||
        widget.repository != oldWidget.repository) {
      _noteController.clear();
      _draft = null;
      _isLoadingDraft = true;
      _loadFailed = false;
      _saveFailed = false;
      _isDirty = false;
      unawaited(_loadDraft());
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    final generation = ++_loadGeneration;
    try {
      final draft = await widget.repository.getDraft(widget.workOrder.id);
      if (!mounted || generation != _loadGeneration) return;
      _noteController.text = draft?.note ?? '';
      setState(() {
        _draft = draft;
        _isDirty = false;
        _isLoadingDraft = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoadingDraft = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _saveDraft() async {
    setState(() {
      _isSaving = true;
      _saveFailed = false;
    });

    try {
      final draft = await widget.repository.saveNoteDraft(
        workOrderId: widget.workOrder.id,
        note: _noteController.text,
      );
      if (!mounted) return;
      setState(() {
        _draft = draft;
        _isDirty = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _saveFailed = true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _retryLoadDraft() {
    setState(() {
      _isLoadingDraft = true;
      _loadFailed = false;
    });
    unawaited(_loadDraft());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Work order')),
      body: _isLoadingDraft
          ? const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading work-order draft',
              ),
            )
          : _loadFailed
          ? _DraftLoadError(onRetry: _retryLoadDraft)
          : _buildDetails(context),
    );
  }

  Widget _buildDetails(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          widget.workOrder.title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          widget.workOrder.id,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.location_on_outlined),
          title: const Text('Site'),
          subtitle: Text(widget.workOrder.site),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.assignment_outlined),
          title: const Text('Status'),
          subtitle: Text(_statusLabel(widget.workOrder.status)),
        ),
        const SizedBox(height: 24),
        Text('Work notes', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          key: ValueKey('work-order-note-${widget.workOrder.id}'),
          controller: _noteController,
          enabled: !_isSaving,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) {
            if (!_isDirty) setState(() => _isDirty = true);
          },
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Add notes for this work order',
            helperText: 'Notes are stored on this device until sync is added.',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _isDirty
              ? _draft == null
                    ? 'This note has not been saved yet.'
                    : 'Changes have not been saved yet.'
              : _draft == null
              ? 'This note has not been saved yet.'
              : 'Saved on this device · waiting to sync',
          key: const ValueKey('draft-sync-status'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (_saveFailed) ...[
          const SizedBox(height: 8),
          const Text('Could not save the note. Please try again.'),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _isSaving ? null : _saveDraft,
          icon: _isSaving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_isSaving ? 'Saving…' : 'Save draft'),
        ),
        const SizedBox(height: 24),
        const Text(
          'Checklist and submission will be added in later milestones.',
        ),
      ],
    );
  }
}

class _DraftLoadError extends StatelessWidget {
  const _DraftLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load this work-order draft.'),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

String _statusLabel(WorkOrderStatus status) => switch (status) {
  WorkOrderStatus.assigned => 'Assigned',
  WorkOrderStatus.inProgress => 'In progress',
  WorkOrderStatus.submitted => 'Submitted',
};
