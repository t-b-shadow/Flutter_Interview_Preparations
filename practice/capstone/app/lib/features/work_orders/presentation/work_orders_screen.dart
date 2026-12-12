import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../attachments/attachment.dart';
import '../../attachments/attachment_service.dart';
import '../../attachments/resumable_attachment_upload.dart';
import '../application/work_order_sync_coordinator.dart';
import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
import '../domain/work_order_sync.dart';
import '../domain/work_orders_repository.dart';

class WorkOrdersScreen extends StatefulWidget {
  const WorkOrdersScreen({
    required this.repository,
    this.syncCoordinator,
    this.attachmentService,
    this.attachmentUploadCoordinator,
    this.refreshWorkOrders,
    this.accountLabel,
    this.onSignOut,
    this.signOutLabel = 'Switch demo account / sign out',
    super.key,
  });

  final WorkOrdersRepository repository;
  final WorkOrderSyncCoordinator? syncCoordinator;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;
  final Future<void> Function()? refreshWorkOrders;
  final String? accountLabel;
  final VoidCallback? onSignOut;
  final String signOutLabel;

  @override
  State<WorkOrdersScreen> createState() => _WorkOrdersScreenState();
}

class _WorkOrdersScreenState extends State<WorkOrdersScreen>
    with WidgetsBindingObserver {
  late Future<List<WorkOrder>> _workOrders;
  bool _isSyncing = false;
  bool _isRefreshing = false;
  bool _isForeground = true;
  Timer? _retryTimer;
  DateTime? _scheduledRetryAt;
  WorkOrderSyncRunReport? _lastSyncReport;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _isForeground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _loadWorkOrders();
    if (widget.refreshWorkOrders != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_refreshRemoteWorkOrders(showFeedback: false));
      });
    }
  }

  @override
  void didUpdateWidget(covariant WorkOrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _loadWorkOrders();
    }
    if (widget.refreshWorkOrders != oldWidget.refreshWorkOrders &&
        widget.refreshWorkOrders != null) {
      unawaited(_refreshRemoteWorkOrders(showFeedback: false));
    }
    if (widget.syncCoordinator != oldWidget.syncCoordinator) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _scheduledRetryAt = null;
    }
  }

  void _loadWorkOrders() {
    _workOrders = widget.repository.getAssignedWorkOrders();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (!_isForeground) {
      _retryTimer?.cancel();
      _retryTimer = null;
    } else if (_scheduledRetryAt != null) {
      _scheduleRetry(_scheduledRetryAt!);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    super.dispose();
  }

  void _retry() {
    setState(_loadWorkOrders);
  }

  Future<void> _refreshRemoteWorkOrders({bool showFeedback = true}) async {
    final refresh = widget.refreshWorkOrders;
    if (refresh == null || _isRefreshing) return;
    setState(() => _isRefreshing = true);
    var succeeded = false;
    try {
      await refresh();
      succeeded = true;
    } catch (_) {
      // The SQLite cache remains authoritative for display until a refresh works.
    }
    if (!mounted) return;
    setState(() {
      _isRefreshing = false;
      _loadWorkOrders();
    });
    if (showFeedback) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              succeeded
                  ? 'Work orders refreshed.'
                  : 'Could not refresh. Cached work orders remain available.',
            ),
          ),
        );
    }
  }

  Future<void> _syncPendingOperations({bool showFeedback = true}) async {
    final coordinator = widget.syncCoordinator;
    if (coordinator == null || _isSyncing) return;

    setState(() => _isSyncing = true);
    late final String message;
    try {
      _lastSyncReport = await coordinator.syncPendingOperations();
      message = _syncMessage(_lastSyncReport!);
    } catch (_) {
      _lastSyncReport = null;
      message = 'Could not sync changes. They remain saved on this device.';
    }

    if (!mounted) return;
    setState(() => _isSyncing = false);
    final report = _lastSyncReport;
    if (report?.nextAttemptAt case final retryAt?) {
      _scheduleRetry(retryAt);
    } else {
      _scheduledRetryAt = null;
      _retryTimer?.cancel();
      _retryTimer = null;
    }
    if (showFeedback) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _scheduleRetry(DateTime retryAt) {
    _scheduledRetryAt = retryAt;
    _retryTimer?.cancel();
    if (!_isForeground || !mounted) return;
    final delay = retryAt.difference(DateTime.now().toUtc());
    _retryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      _retryTimer = null;
      if (mounted && _isForeground) {
        unawaited(_syncPendingOperations(showFeedback: false));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final syncCoordinator = widget.syncCoordinator;
    return Scaffold(
      appBar: AppBar(
        title: const Text('FieldOps'),
        actions: [
          if (widget.refreshWorkOrders != null)
            IconButton(
              key: const ValueKey('refresh-work-orders'),
              tooltip: 'Refresh work orders',
              onPressed: _isRefreshing
                  ? null
                  : () => _refreshRemoteWorkOrders(),
              icon: _isRefreshing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          if (syncCoordinator != null)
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
          if (widget.onSignOut != null)
            PopupMenuButton<String>(
              tooltip: 'Account: ${widget.accountLabel ?? 'current account'}',
              icon: const Icon(Icons.account_circle_outlined),
              onSelected: (_) => widget.onSignOut?.call(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'switch-account',
                  child: Text(widget.signOutLabel),
                ),
              ],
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
            attachmentService: widget.attachmentService,
            attachmentUploadCoordinator: widget.attachmentUploadCoordinator,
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
  const _WorkOrdersList({
    required this.workOrders,
    required this.repository,
    this.attachmentService,
    this.attachmentUploadCoordinator,
  });

  final List<WorkOrder> workOrders;
  final WorkOrdersRepository repository;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;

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
          attachmentService: attachmentService,
          attachmentUploadCoordinator: attachmentUploadCoordinator,
        );
      },
    );
  }
}

class WorkOrderCard extends StatelessWidget {
  const WorkOrderCard({
    required this.workOrder,
    required this.repository,
    this.attachmentService,
    this.attachmentUploadCoordinator,
    super.key,
  });

  final WorkOrder workOrder;
  final WorkOrdersRepository repository;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;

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
                attachmentService: attachmentService,
                attachmentUploadCoordinator: attachmentUploadCoordinator,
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
    this.attachmentService,
    this.attachmentUploadCoordinator,
    super.key,
  });

  final WorkOrder workOrder;
  final WorkOrdersRepository repository;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;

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
  Map<String, ChecklistAnswer> _checklistAnswers = {};
  final Set<String> _savingChecklistItems = {};
  final Set<String> _failedChecklistItems = {};
  bool _isLoadingChecklist = true;
  bool _checklistLoadFailed = false;
  List<WorkOrderAttachment> _attachments = [];
  bool _isLoadingAttachments = false;
  bool _attachmentsLoadFailed = false;
  bool _isAddingAttachment = false;
  final Set<String> _uploadingAttachments = {};
  int _loadGeneration = 0;
  int _checklistGeneration = 0;
  int _attachmentGeneration = 0;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController();
    unawaited(_loadDraft());
    unawaited(_loadChecklist());
    if (widget.attachmentService != null) {
      unawaited(_loadAttachments());
    }
  }

  @override
  void didUpdateWidget(covariant WorkOrderDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.workOrder.id != oldWidget.workOrder.id ||
        widget.repository != oldWidget.repository ||
        widget.attachmentService != oldWidget.attachmentService) {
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
      _attachments = [];
      _isLoadingAttachments = widget.attachmentService != null;
      _attachmentsLoadFailed = false;
      _uploadingAttachments.clear();
      unawaited(_loadDraft());
      unawaited(_loadChecklist());
      if (widget.attachmentService != null) {
        unawaited(_loadAttachments());
      }
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _checklistGeneration++;
    _attachmentGeneration++;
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

  Future<void> _loadAttachments() async {
    final service = widget.attachmentService;
    if (service == null) return;
    final generation = ++_attachmentGeneration;
    try {
      final attachments = await service.getAttachments(widget.workOrder.id);
      if (!mounted || generation != _attachmentGeneration) return;
      setState(() {
        _attachments = attachments;
        _isLoadingAttachments = false;
        _attachmentsLoadFailed = false;
      });
    } catch (_) {
      if (!mounted || generation != _attachmentGeneration) return;
      setState(() {
        _isLoadingAttachments = false;
        _attachmentsLoadFailed = true;
      });
    }
  }

  Future<void> _promptAddPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from photo library'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _addPhoto(source);
  }

  Future<void> _addPhoto(ImageSource source) async {
    final service = widget.attachmentService;
    if (service == null) return;
    setState(() => _isAddingAttachment = true);
    try {
      final attachment = await service.pickAndAttach(
        workOrderId: widget.workOrder.id,
        source: source,
      );
      if (attachment != null && mounted) await _loadAttachments();
    } on AttachmentLimitException catch (error) {
      if (!mounted) return;
      final message = switch (error.reasonCode) {
        'attachment_limit_reached' =>
          'This work order already has five photos.',
        'image_size_not_supported' => 'Choose a non-empty photo up to 10 MB.',
        _ => 'Choose a supported JPG, PNG, WebP, or HEIC image.',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not add the photo. Check access and try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isAddingAttachment = false);
    }
  }

  Future<void> _removePhoto(WorkOrderAttachment attachment) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove photo?'),
        content: const Text(
          'This removes the local copy from this device. It does not delete a server copy if the photo was uploaded.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (shouldRemove != true || !mounted) return;
    try {
      await widget.attachmentService?.remove(attachment.id);
      if (mounted) await _loadAttachments();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not remove the local photo.')),
      );
    }
  }

  Future<void> _uploadPhoto(WorkOrderAttachment attachment) async {
    final coordinator = widget.attachmentUploadCoordinator;
    if (coordinator == null) return;
    setState(() => _uploadingAttachments.add(attachment.id));
    try {
      await coordinator.upload(attachment.id);
      if (mounted) await _loadAttachments();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Upload paused. The saved photo can be resumed later.'),
        ),
      );
      await _loadAttachments();
    } finally {
      if (mounted) {
        setState(() => _uploadingAttachments.remove(attachment.id));
      }
    }
  }

  Widget _buildAttachmentSection() {
    if (widget.attachmentService == null) return const SizedBox.shrink();
    final canAdd =
        _attachments.length <
        WorkOrderAttachmentService.maximumAttachmentsPerWorkOrder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text(
          'Photo attachments',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_isLoadingAttachments)
          const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Loading photo attachments',
            ),
          )
        else if (_attachmentsLoadFailed)
          Row(
            children: [
              const Expanded(child: Text('Could not load local photos.')),
              TextButton(
                onPressed: () {
                  setState(() {
                    _isLoadingAttachments = true;
                    _attachmentsLoadFailed = false;
                  });
                  unawaited(_loadAttachments());
                },
                child: const Text('Try again'),
              ),
            ],
          )
        else if (_attachments.isEmpty)
          const Text('No photos attached. Photos are stored locally first.'),
        for (var index = 0; index < _attachments.length; index++)
          _buildAttachmentTile(_attachments[index], index),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _isAddingAttachment || !canAdd ? null : _promptAddPhoto,
          icon: _isAddingAttachment
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_a_photo_outlined),
          label: Text(
            _isAddingAttachment
                ? 'Saving photo…'
                : canAdd
                ? 'Add photo'
                : 'Photo limit reached',
          ),
        ),
      ],
    );
  }

  Widget _buildAttachmentTile(WorkOrderAttachment attachment, int index) {
    final isUploading = _uploadingAttachments.contains(attachment.id);
    final stateLabel = switch (attachment.uploadState) {
      AttachmentUploadState.local => 'Saved on this device · waiting to upload',
      AttachmentUploadState.uploading => 'Upload paused · can resume',
      AttachmentUploadState.uploaded => 'Uploaded',
    };
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(
              File(attachment.localPath),
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const SizedBox(
                width: 56,
                height: 56,
                child: Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
          title: Text('Photo ${index + 1}'),
          subtitle: Text(
            '$stateLabel · ${_attachmentSizeLabel(attachment.sizeBytes)}',
          ),
          trailing: IconButton(
            tooltip: 'Remove photo ${index + 1}',
            onPressed: isUploading ? null : () => _removePhoto(attachment),
            icon: const Icon(Icons.delete_outline),
          ),
        ),
        if (widget.attachmentUploadCoordinator != null &&
            attachment.uploadState != AttachmentUploadState.uploaded)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: isUploading ? null : () => _uploadPhoto(attachment),
              icon: isUploading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(isUploading ? 'Uploading…' : 'Upload / resume'),
            ),
          ),
      ],
    );
  }

  Future<void> _setChecklistItem(String itemId, bool isComplete) async {
    final generation = _checklistGeneration;
    setState(() {
      _savingChecklistItems.add(itemId);
      _failedChecklistItems.remove(itemId);
    });

    try {
      final answer = await widget.repository.setChecklistItemCompletion(
        workOrderId: widget.workOrder.id,
        itemId: itemId,
        isComplete: isComplete,
      );
      if (!mounted || generation != _checklistGeneration) return;
      setState(() {
        _checklistAnswers[itemId] = answer;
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
      WorkOrderSyncState.pendingSync =>
        'Saved on this device · waiting to sync',
      WorkOrderSyncState.outcomeUnknown =>
        'Status unknown · will check safely on the next sync',
      WorkOrderSyncState.accepted => 'Accepted by server',
      WorkOrderSyncState.needsAttention =>
        'Saved on this device · needs attention',
    };
  }

  Future<void> _useServerChecklistValue(String itemId) async {
    final generation = _checklistGeneration;
    setState(() {
      _savingChecklistItems.add(itemId);
      _failedChecklistItems.remove(itemId);
    });
    try {
      final answer = await widget.repository.useServerChecklistValue(
        workOrderId: widget.workOrder.id,
        itemId: itemId,
      );
      if (!mounted || generation != _checklistGeneration) return;
      setState(() => _checklistAnswers[itemId] = answer);
    } catch (_) {
      if (!mounted || generation != _checklistGeneration) return;
      setState(() => _failedChecklistItems.add(itemId));
    } finally {
      if (mounted && generation == _checklistGeneration) {
        setState(() => _savingChecklistItems.remove(itemId));
      }
    }
  }

  Future<void> _confirmChecklistRetry(
    ChecklistItem item,
    ChecklistAnswer answer,
  ) async {
    final serverValue = answer.serverIsComplete;
    final shouldRetry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review checklist conflict'),
        content: Text(
          serverValue == null
              ? 'The server could not confirm this answer. Review the work order, then retry using the same local answer as a new operation.'
              : 'The server currently records this item as '
                    '${serverValue ? 'complete' : 'incomplete'}. Keep your local answer and submit it as a new operation?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              serverValue == null ? 'Retry after review' : 'Keep my answer',
            ),
          ),
        ],
      ),
    );
    if (shouldRetry == true && mounted) {
      await _setChecklistItem(item.id, answer.isComplete);
    }
  }

  String _checklistSyncStatusLabel(WorkOrderSyncState syncState) =>
      switch (syncState) {
        WorkOrderSyncState.pendingSync =>
          'Saved on this device · waiting to sync',
        WorkOrderSyncState.outcomeUnknown =>
          'Status unknown · will check safely on the next sync',
        WorkOrderSyncState.accepted => 'Accepted by server',
        WorkOrderSyncState.needsAttention =>
          'Saved on this device · needs attention',
      };

  Widget _buildChecklistItem(ChecklistItem item) {
    final isSaving = _savingChecklistItems.contains(item.id);
    final hasFailed = _failedChecklistItems.contains(item.id);
    final answer = _checklistAnswers[item.id];
    final isComplete = answer?.isComplete ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          key: ValueKey('checklist-item-${item.id}'),
          contentPadding: EdgeInsets.zero,
          value: isComplete,
          title: Text(item.label),
          subtitle: Text(
            isSaving
                ? 'Saving on this device…'
                : hasFailed
                ? 'Could not save. Try changing this item again.'
                : answer == null
                ? 'Not complete'
                : _checklistSyncStatusLabel(answer.syncState),
          ),
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: isSaving
              ? null
              : (value) {
                  if (value != null) {
                    unawaited(_setChecklistItem(item.id, value));
                  }
                },
        ),
        if (!isSaving &&
            answer?.syncState == WorkOrderSyncState.needsAttention) ...[
          Padding(
            padding: const EdgeInsets.only(left: 56, bottom: 4),
            child: Text(
              answer!.serverIsComplete == null
                  ? 'Review the work order before retrying.'
                  : 'Server value: ${answer.serverIsComplete! ? 'complete' : 'incomplete'}',
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 48, bottom: 8),
            child: Wrap(
              spacing: 8,
              children: [
                if (answer.serverIsComplete != null)
                  TextButton(
                    onPressed: () =>
                        unawaited(_useServerChecklistValue(item.id)),
                    child: const Text('Use server value'),
                  ),
                TextButton(
                  onPressed: () =>
                      unawaited(_confirmChecklistRetry(item, answer)),
                  child: Text(
                    answer.serverIsComplete == null
                        ? 'Review and retry'
                        : 'Keep my answer',
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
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
            helperText: 'Notes are saved locally and sync when configured.',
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
            '${widget.workOrder.checklist.where((item) => _checklistAnswers[item.id]?.isComplete ?? false).length} of ${widget.workOrder.checklist.length} complete',
            key: const ValueKey('checklist-progress'),
          ),
          const SizedBox(height: 4),
          for (final item in widget.workOrder.checklist)
            _buildChecklistItem(item),
        ],
        _buildAttachmentSection(),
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

String _attachmentSizeLabel(int sizeBytes) {
  if (sizeBytes < 1024 * 1024) {
    return '${(sizeBytes / 1024).ceil()} KB';
  }
  return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _statusLabel(WorkOrderStatus status) => switch (status) {
  WorkOrderStatus.assigned => 'Assigned',
  WorkOrderStatus.inProgress => 'In progress',
  WorkOrderStatus.submitted => 'Submitted',
};

class WorkOrderDeepLinkTarget extends StatefulWidget {
  const WorkOrderDeepLinkTarget({
    required this.workOrderId,
    required this.repository,
    this.attachmentService,
    this.attachmentUploadCoordinator,
    super.key,
  });

  final String workOrderId;
  final WorkOrdersRepository repository;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;

  @override
  State<WorkOrderDeepLinkTarget> createState() =>
      _WorkOrderDeepLinkTargetState();
}

class _WorkOrderDeepLinkTargetState extends State<WorkOrderDeepLinkTarget> {
  late Future<List<WorkOrder>> _workOrders;

  @override
  void initState() {
    super.initState();
    _workOrders = widget.repository.getAssignedWorkOrders();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<WorkOrder>>(
    future: _workOrders,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(
          body: Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Opening work order',
            ),
          ),
        );
      }
      final workOrders = snapshot.data;
      final workOrder = workOrders
          ?.where((item) => item.id == widget.workOrderId)
          .firstOrNull;
      if (snapshot.hasError || workOrder == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('Work order')),
          body: const Center(child: Text('Work order unavailable.')),
        );
      }
      return WorkOrderDetailScreen(
        workOrder: workOrder,
        repository: widget.repository,
        attachmentService: widget.attachmentService,
        attachmentUploadCoordinator: widget.attachmentUploadCoordinator,
      );
    },
  );
}

String _syncMessage(WorkOrderSyncRunReport report) {
  if (report.skippedBecauseAlreadyRunning) return 'Sync is already running.';
  if (report.skippedBecauseAnotherWorker) {
    return 'Another worker is syncing changes. They remain saved on this device.';
  }
  if (report.nextAttemptAt != null && report.attemptedCount == 0) {
    final retryTime = report.nextAttemptAt!.toLocal();
    final hour = retryTime.hour.toString().padLeft(2, '0');
    final minute = retryTime.minute.toString().padLeft(2, '0');
    return 'Retry is scheduled after $hour:$minute. Changes remain saved.';
  }

  final acceptedPrefix = report.acceptedCount == 0
      ? ''
      : 'Synced ${report.acceptedCount} '
            'operation${report.acceptedCount == 1 ? '' : 's'}. ';
  final retrySuffix = report.nextAttemptAt == null
      ? ''
      : ' Retry after ${report.nextAttemptAt!.toLocal().hour.toString().padLeft(2, '0')}:'
            '${report.nextAttemptAt!.toLocal().minute.toString().padLeft(2, '0')}.';
  return switch (report.stoppingOutcome) {
    null when report.attemptedCount == 0 => 'No pending changes to sync.',
    null => acceptedPrefix.trim(),
    WorkOrderSyncOutcome.accepted => acceptedPrefix.trim(),
    WorkOrderSyncOutcome.retryableFailure =>
      '${acceptedPrefix}Sync paused. Changes remain saved on this device.$retrySuffix',
    WorkOrderSyncOutcome.outcomeUnknown =>
      '${acceptedPrefix}Sync status is unknown; it will be checked safely again.$retrySuffix',
    WorkOrderSyncOutcome.needsAttention =>
      '${acceptedPrefix}Sync needs attention. Local changes are preserved.',
  };
}
