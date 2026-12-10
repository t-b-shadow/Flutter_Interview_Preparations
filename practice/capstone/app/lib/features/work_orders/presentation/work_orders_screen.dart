import 'dart:async';

import 'package:flutter/material.dart';

import '../application/work_order_sync_coordinator.dart';
import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
import '../domain/work_order_sync.dart';
import '../domain/work_orders_repository.dart';

class WorkOrdersScreen extends StatefulWidget {
  const WorkOrdersScreen({
    required this.repository,
    this.syncCoordinator,
    super.key,
  });

  final WorkOrdersRepository repository;
  final WorkOrderSyncCoordinator? syncCoordinator;

  @override
  State<WorkOrdersScreen> createState() => _WorkOrdersScreenState();
}

class _WorkOrdersScreenState extends State<WorkOrdersScreen> {
  late Future<List<WorkOrder>> _workOrders;
  bool _isSyncing = false;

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

  Future<void> _syncPendingOperations() async {
    final coordinator = widget.syncCoordinator;
    if (coordinator == null || _isSyncing) return;

    setState(() => _isSyncing = true);
    late final String message;
    try {
      message = _syncMessage(await coordinator.syncPendingOperations());
    } catch (_) {
      message = 'Could not sync changes. They remain saved on this device.';
    }

    if (!mounted) return;
    setState(() => _isSyncing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final syncCoordinator = widget.syncCoordinator;
    return Scaffold(
      appBar: AppBar(
        title: const Text('FieldOps'),
        actions: syncCoordinator == null
            ? null
            : [
                IconButton(
                  key: const ValueKey('sync-pending-operations'),
                  tooltip: 'Sync pending changes',
                  onPressed: _isSyncing ? null : _syncPendingOperations,
                  icon: _isSyncing
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                ),
              ],
      ),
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
  Map<String, bool> _checklistAnswers = {};
  final Set<String> _savingChecklistItems = {};
  final Set<String> _failedChecklistItems = {};
  bool _isLoadingChecklist = true;
  bool _checklistLoadFailed = false;
  int _loadGeneration = 0;
  int _checklistGeneration = 0;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController();
    unawaited(_loadDraft());
    unawaited(_loadChecklist());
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
      _checklistAnswers = {};
      _savingChecklistItems.clear();
      _failedChecklistItems.clear();
      _isLoadingChecklist = true;
      _checklistLoadFailed = false;
      unawaited(_loadDraft());
      unawaited(_loadChecklist());
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _checklistGeneration++;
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

  Future<void> _loadChecklist() async {
    final generation = ++_checklistGeneration;
    try {
      final answers = await widget.repository.getChecklistAnswers(
        widget.workOrder.id,
      );
      if (!mounted || generation != _checklistGeneration) return;
      setState(() {
        _checklistAnswers = Map.of(answers);
        _isLoadingChecklist = false;
        _checklistLoadFailed = false;
      });
    } catch (_) {
      if (!mounted || generation != _checklistGeneration) return;
      setState(() {
        _isLoadingChecklist = false;
        _checklistLoadFailed = true;
      });
    }
  }

  void _retryLoadChecklist() {
    setState(() {
      _isLoadingChecklist = true;
      _checklistLoadFailed = false;
    });
    unawaited(_loadChecklist());
  }

  Future<void> _setChecklistItem(String itemId, bool isComplete) async {
    final generation = _checklistGeneration;
    setState(() {
      _savingChecklistItems.add(itemId);
      _failedChecklistItems.remove(itemId);
    });

    try {
      await widget.repository.setChecklistItemCompletion(
        workOrderId: widget.workOrder.id,
        itemId: itemId,
        isComplete: isComplete,
      );
      if (!mounted || generation != _checklistGeneration) return;
      setState(() {
        _checklistAnswers[itemId] = isComplete;
        _failedChecklistItems.remove(itemId);
      });
    } catch (_) {
      if (!mounted || generation != _checklistGeneration) return;
      setState(() => _failedChecklistItems.add(itemId));
    } finally {
      if (mounted && generation == _checklistGeneration) {
        setState(() => _savingChecklistItems.remove(itemId));
      }
    }
  }

  String _noteSyncStatusLabel() {
    if (_isDirty) {
      return _draft == null
          ? 'This note has not been saved yet.'
          : 'Changes have not been saved yet.';
    }

    final draft = _draft;
    if (draft == null) return 'This note has not been saved yet.';

    return switch (draft.syncState) {
      DraftSyncState.pendingSync => 'Saved on this device · waiting to sync',
      DraftSyncState.outcomeUnknown =>
        'Status unknown · will check safely on the next sync',
      DraftSyncState.accepted => 'Accepted by server',
      DraftSyncState.needsAttention => 'Saved on this device · needs attention',
    };
  }

  Widget _buildChecklistItem(ChecklistItem item) {
    final isSaving = _savingChecklistItems.contains(item.id);
    final hasFailed = _failedChecklistItems.contains(item.id);
    final isComplete = _checklistAnswers[item.id] ?? false;

    return CheckboxListTile(
      key: ValueKey('checklist-item-${item.id}'),
      contentPadding: EdgeInsets.zero,
      value: isComplete,
      title: Text(item.label),
      subtitle: Text(
        isSaving
            ? 'Saving on this device…'
            : hasFailed
            ? 'Could not save. Try changing this item again.'
            : _checklistAnswers.containsKey(item.id)
            ? 'Saved on this device · waiting to sync'
            : 'Not complete',
      ),
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: isSaving
          ? null
          : (value) {
              if (value != null) {
                unawaited(_setChecklistItem(item.id, value));
              }
            },
    );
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
          _noteSyncStatusLabel(),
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
        Text('Checklist', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_isLoadingChecklist)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading checklist',
              ),
            ),
          )
        else if (_checklistLoadFailed)
          Row(
            children: [
              const Expanded(child: Text('Could not load the checklist.')),
              TextButton(
                onPressed: _retryLoadChecklist,
                child: const Text('Try again'),
              ),
            ],
          )
        else if (widget.workOrder.checklist.isEmpty)
          const Text('No checklist items are available.')
        else ...[
          Text(
            '${widget.workOrder.checklist.where((item) => _checklistAnswers[item.id] ?? false).length} of ${widget.workOrder.checklist.length} complete',
            key: const ValueKey('checklist-progress'),
          ),
          const SizedBox(height: 4),
          for (final item in widget.workOrder.checklist)
            _buildChecklistItem(item),
        ],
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

String _syncMessage(WorkOrderSyncRunReport report) {
  if (report.skippedBecauseAlreadyRunning) return 'Sync is already running.';

  final acceptedPrefix = report.acceptedCount == 0
      ? ''
      : 'Synced ${report.acceptedCount} '
            'operation${report.acceptedCount == 1 ? '' : 's'}. ';
  return switch (report.stoppingOutcome) {
    null when report.attemptedCount == 0 => 'No pending changes to sync.',
    null => acceptedPrefix.trim(),
    WorkOrderSyncOutcome.accepted => acceptedPrefix.trim(),
    WorkOrderSyncOutcome.retryableFailure =>
      '${acceptedPrefix}Sync paused. Changes remain saved on this device.',
    WorkOrderSyncOutcome.outcomeUnknown =>
      '${acceptedPrefix}Sync status is unknown; it will be checked safely again.',
    WorkOrderSyncOutcome.needsAttention =>
      '${acceptedPrefix}Sync needs attention. Local changes are preserved.',
  };
}
