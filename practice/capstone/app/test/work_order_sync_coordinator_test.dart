import 'dart:async';
import 'dart:io';

import 'package:field_ops_capstone/features/observability/privacy_safe_diagnostics.dart';
import 'package:field_ops_capstone/features/work_orders/application/work_order_sync_coordinator.dart';
import 'package:field_ops_capstone/features/work_orders/data/sqlite_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_draft.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  test('submits in order and records confirmed acceptance', () async {
    final store = _FakeSyncStore([_operation('first'), _operation('second')]);
    final transport = _FakeSyncTransport([
      const WorkOrderSyncResponse.accepted(),
      const WorkOrderSyncResponse.accepted(),
    ]);
    final diagnosticSink = _RecordingDiagnosticSink();
    final coordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: transport,
      diagnostics: PrivacySafeDiagnostics(sink: diagnosticSink),
    );

    final report = await coordinator.syncPendingOperations();

    expect(diagnosticSink.events, hasLength(1));
    expect(diagnosticSink.events.single.type, DiagnosticEventType.syncRun);
    expect(diagnosticSink.events.single.outcome, DiagnosticOutcome.completed);
    expect(
      diagnosticSink.events.single.attemptedCount,
      DiagnosticCountBucket.twoToFive,
    );
    expect(report.attemptedCount, 2);
    expect(report.acceptedCount, 2);
    expect(report.stoppingOutcome, isNull);
    expect(transport.submittedIds, ['first', 'second']);
    expect(transport.idempotencyKeys, ['first', 'second']);
    expect(store.events, [
      'attempt:first',
      'outcome:first:accepted',
      'attempt:second',
      'outcome:second:accepted',
    ]);
  });

  test(
    'stops at first retryable failure so later work cannot overtake',
    () async {
      final store = _FakeSyncStore([_operation('first'), _operation('second')]);
      final transport = _FakeSyncTransport([
        const WorkOrderSyncResponse.retryable(
          reasonCode: 'temporarily_unavailable',
        ),
        const WorkOrderSyncResponse.accepted(),
      ]);
      final coordinator = WorkOrderSyncCoordinator(
        store: store,
        transport: transport,
      );

      final report = await coordinator.syncPendingOperations();

      expect(report.attemptedCount, 1);
      expect(report.acceptedCount, 0);
      expect(report.stoppedOperationId, 'first');
      expect(report.stoppingOutcome, WorkOrderSyncOutcome.retryableFailure);
      expect(transport.submittedIds, ['first']);
    },
  );

  test('persists exponential backoff and does not retry early', () async {
    final store = _FakeSyncStore([_operation('backoff-operation')]);
    final transport = _FakeSyncTransport([
      const WorkOrderSyncResponse.retryable(
        reasonCode: 'temporarily_unavailable',
      ),
      const WorkOrderSyncResponse.accepted(),
    ]);
    var now = DateTime.utc(2026, 4, 1);
    final coordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: transport,
      clock: () => now,
      retryPolicy: RetryBackoffPolicy(
        initialDelay: const Duration(seconds: 2),
        maximumDelay: const Duration(seconds: 8),
        randomFraction: () => 1,
      ),
      leaseOwnerId: 'backoff-worker',
    );

    final firstRun = await coordinator.syncPendingOperations();
    expect(firstRun.stoppingOutcome, WorkOrderSyncOutcome.retryableFailure);
    expect(firstRun.nextAttemptAt, now.add(const Duration(seconds: 2)));

    final earlyRun = await coordinator.syncPendingOperations();
    expect(earlyRun.attemptedCount, 0);
    expect(earlyRun.nextAttemptAt, now.add(const Duration(seconds: 2)));
    expect(transport.submittedIds, ['backoff-operation']);

    now = now.add(const Duration(seconds: 2));
    final dueRun = await coordinator.syncPendingOperations();
    expect(dueRun.acceptedCount, 1);
    expect(transport.submittedIds, ['backoff-operation', 'backoff-operation']);
    expect(transport.idempotencyKeys, [
      'backoff-operation',
      'backoff-operation',
    ]);
  });

  test(
    'stops and preserves the reason code for a rejected operation',
    () async {
      final store = _FakeSyncStore([
        _operation('rejected'),
        _operation('later'),
      ]);
      final transport = _FakeSyncTransport([
        const WorkOrderSyncResponse.needsAttention(
          reasonCode: 'assignment_changed',
        ),
      ]);
      final coordinator = WorkOrderSyncCoordinator(
        store: store,
        transport: transport,
      );

      final report = await coordinator.syncPendingOperations();

      expect(report.stoppingOutcome, WorkOrderSyncOutcome.needsAttention);
      expect(report.stoppedOperationId, 'rejected');
      expect(transport.submittedIds, ['rejected']);
      expect(store.recordedResponses.single.reasonCode, 'assignment_changed');
    },
  );

  test(
    'retries an unknown outcome with the original idempotency key',
    () async {
      final store = _FakeSyncStore([_operation('stable-operation')]);
      final transport = _FakeSyncTransport([
        const WorkOrderSyncResponse.unknown(reasonCode: 'response_timeout'),
        const WorkOrderSyncResponse.accepted(),
      ]);
      var now = DateTime.utc(2026, 4, 1);
      final coordinator = WorkOrderSyncCoordinator(
        store: store,
        transport: transport,
        clock: () => now,
        retryPolicy: RetryBackoffPolicy(
          initialDelay: const Duration(seconds: 1),
          maximumDelay: const Duration(seconds: 4),
          randomFraction: () => 1,
        ),
      );

      final firstReport = await coordinator.syncPendingOperations();
      now = now.add(const Duration(seconds: 1));
      final secondReport = await coordinator.syncPendingOperations();

      expect(firstReport.stoppingOutcome, WorkOrderSyncOutcome.outcomeUnknown);
      expect(secondReport.acceptedCount, 1);
      expect(transport.submittedIds, ['stable-operation', 'stable-operation']);
      expect(transport.idempotencyKeys, [
        'stable-operation',
        'stable-operation',
      ]);
    },
  );

  test('maps unexpected transport exceptions to unknown outcome', () async {
    final store = _FakeSyncStore([_operation('possibly-sent')]);
    final transport = _ThrowingSyncTransport();
    final coordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: transport,
    );

    final report = await coordinator.syncPendingOperations();

    expect(report.stoppingOutcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(store.recordedResponses.single.reasonCode, 'transport_exception');
  });

  test(
    'persists unknown outcome and reconciles after repository restart',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'field_ops_sync_',
      );
      final path = '${directory.path}${Platform.pathSeparator}sync.db';
      addTearDown(() => directory.delete(recursive: true));

      var now = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().millisecondsSinceEpoch,
        isUtc: true,
      );
      final repository = await _openSyncRepository(path);
      final draft = await repository.saveNoteDraft(
        workOrderId: 'WO-1042',
        note: 'Synthetic sync test note',
      );
      final retryableCoordinator = WorkOrderSyncCoordinator(
        store: repository,
        clock: () => now,
        retryPolicy: RetryBackoffPolicy(
          initialDelay: const Duration(seconds: 1),
          maximumDelay: const Duration(seconds: 4),
          randomFraction: () => 1,
        ),
        transport: _FakeSyncTransport([
          const WorkOrderSyncResponse.retryable(
            reasonCode: 'temporarily_unavailable',
          ),
        ]),
      );

      final retryableReport = await retryableCoordinator
          .syncPendingOperations();
      expect(
        retryableReport.stoppingOutcome,
        WorkOrderSyncOutcome.retryableFailure,
      );
      final retryableOperation =
          (await repository.getPendingOperations()).single;
      expect(retryableOperation.operationId, draft.operationId);
      expect(retryableOperation.attemptCount, 1);
      expect(retryableOperation.status, WorkOrderOperationStatus.pending);
      expect(retryableOperation.reasonCode, 'temporarily_unavailable');
      expect(
        retryableOperation.nextAttemptAt,
        now.add(const Duration(seconds: 1)),
      );
      expect(
        (await repository.getDraft('WO-1042'))?.syncState,
        WorkOrderSyncState.pendingSync,
      );

      now = now.add(const Duration(seconds: 1));
      final unknownCoordinator = WorkOrderSyncCoordinator(
        store: repository,
        clock: () => now,
        retryPolicy: RetryBackoffPolicy(
          initialDelay: const Duration(seconds: 1),
          maximumDelay: const Duration(seconds: 4),
          randomFraction: () => 1,
        ),
        transport: _FakeSyncTransport([
          const WorkOrderSyncResponse.unknown(reasonCode: 'response_timeout'),
        ]),
      );
      final unknownReport = await unknownCoordinator.syncPendingOperations();
      expect(
        unknownReport.stoppingOutcome,
        WorkOrderSyncOutcome.outcomeUnknown,
      );
      final unknownOperation = (await repository.getPendingOperations()).single;
      expect(unknownOperation.operationId, draft.operationId);
      expect(unknownOperation.attemptCount, 2);
      expect(unknownOperation.status, WorkOrderOperationStatus.outcomeUnknown);
      expect(unknownOperation.reasonCode, 'response_timeout');
      expect(
        unknownOperation.nextAttemptAt,
        now.add(const Duration(seconds: 2)),
      );
      final unknownRetryAt = unknownOperation.nextAttemptAt!;
      expect(
        (await repository.getDraft('WO-1042'))?.syncState,
        WorkOrderSyncState.outcomeUnknown,
      );
      await repository.close();

      now = unknownRetryAt;
      final reopened = await _openSyncRepository(path);
      addTearDown(reopened.close);
      expect(
        (await reopened.getPendingOperations()).single.nextAttemptAt,
        unknownRetryAt,
      );
      final acceptedTransport = _FakeSyncTransport([
        const WorkOrderSyncResponse.accepted(),
      ]);
      final retryCoordinator = WorkOrderSyncCoordinator(
        store: reopened,
        clock: () => now,
        transport: acceptedTransport,
      );

      final retryReport = await retryCoordinator.syncPendingOperations();

      expect(retryReport.acceptedCount, 1);
      expect(acceptedTransport.submittedIds, [draft.operationId]);
      expect(acceptedTransport.idempotencyKeys, [draft.operationId]);
      expect(await reopened.getPendingOperations(), isEmpty);
      expect(
        (await reopened.getDraft('WO-1042'))?.note,
        'Synthetic sync test note',
      );
      expect(
        (await reopened.getDraft('WO-1042'))?.syncState,
        WorkOrderSyncState.accepted,
      );
    },
  );

  test('recovers a sending operation after its worker lease expires', () async {
    final directory = await Directory.systemTemp.createTemp(
      'field_ops_interrupted_worker_',
    );
    final path = '${directory.path}${Platform.pathSeparator}sync.db';
    addTearDown(() => directory.delete(recursive: true));
    var nextId = 0;
    final now = DateTime.now().toUtc();
    final leaseExpiresAt = now.add(const Duration(minutes: 1));

    final crashedWorker = await SqliteWorkOrdersRepository.open(
      accountScopeId: 'sync-account',
      databasePath: path,
      databaseFactory: databaseFactoryFfi,
      operationIdFactory: () => 'interrupted-${++nextId}',
    );
    final draft = await crashedWorker.saveNoteDraft(
      workOrderId: 'WO-1042',
      note: 'Recover this in-flight note',
    );
    expect(
      await crashedWorker.acquireSyncLease(
        ownerId: 'crashed-worker',
        now: now,
        expiresAt: leaseExpiresAt,
      ),
      isTrue,
    );
    await crashedWorker.recordAttemptStarted(draft.operationId, now: now);
    expect(await crashedWorker.getPendingOperations(), isEmpty);
    await crashedWorker.close();

    final resumedWorker = await _openSyncRepository(path);
    addTearDown(resumedWorker.close);
    expect(
      await resumedWorker.acquireSyncLease(
        ownerId: 'resumed-worker',
        now: leaseExpiresAt,
        expiresAt: leaseExpiresAt.add(const Duration(minutes: 2)),
      ),
      isTrue,
    );
    final recovered = await resumedWorker.getPendingOperations();
    expect(recovered, hasLength(1));
    expect(recovered.single.operationId, draft.operationId);
    expect(recovered.single.status, WorkOrderOperationStatus.outcomeUnknown);
    expect(recovered.single.reasonCode, 'worker_interrupted');
  });

  test(
    'does not mark a newer checklist answer accepted by an old response',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'field_ops_inflight_edit_',
      );
      final path = '${directory.path}${Platform.pathSeparator}sync.db';
      addTearDown(() => directory.delete(recursive: true));
      var nextId = 0;
      final repository = await SqliteWorkOrdersRepository.open(
        accountScopeId: 'sync-account',
        databasePath: path,
        databaseFactory: databaseFactoryFfi,
        operationIdFactory: () => 'checklist-${++nextId}',
      );
      addTearDown(repository.close);
      await repository.setChecklistItemCompletion(
        workOrderId: 'WO-1042',
        itemId: 'visual-inspection',
        isComplete: true,
      );
      final firstOperation = (await repository.getPendingOperations()).single;
      final response = Completer<WorkOrderSyncResponse>();
      final submitted = Completer<void>();
      final transport = _BlockingSyncTransport(
        response.future,
        onSubmit: submitted.complete,
      );
      final coordinator = WorkOrderSyncCoordinator(
        store: repository,
        transport: transport,
        leaseOwnerId: 'edit-race-worker',
      );

      final running = coordinator.syncPendingOperations();
      await submitted.future;
      await repository.setChecklistItemCompletion(
        workOrderId: 'WO-1042',
        itemId: 'visual-inspection',
        isComplete: false,
      );
      final queued = (await repository.getPendingOperations()).single;
      expect(queued.operationId, isNot(firstOperation.operationId));
      expect(queued.isComplete, isFalse);

      response.complete(const WorkOrderSyncResponse.accepted());
      expect((await running).acceptedCount, 1);
      expect(
        (await repository.getChecklistAnswers('WO-1042'))['visual-inspection'],
        const ChecklistAnswer(
          isComplete: false,
          syncState: WorkOrderSyncState.pendingSync,
        ),
      );
      expect(
        (await repository.getPendingOperations()).single.operationId,
        queued.operationId,
      );
    },
  );

  test('persists needs-attention while preserving the local note', () async {
    final directory = await Directory.systemTemp.createTemp(
      'field_ops_sync_rejected_',
    );
    final path = '${directory.path}${Platform.pathSeparator}sync.db';
    addTearDown(() => directory.delete(recursive: true));

    final repository = await _openSyncRepository(path);
    addTearDown(repository.close);
    await repository.saveNoteDraft(
      workOrderId: 'WO-1042',
      note: 'Keep this draft for review',
    );
    final coordinator = WorkOrderSyncCoordinator(
      store: repository,
      transport: _FakeSyncTransport([
        const WorkOrderSyncResponse.needsAttention(
          reasonCode: 'assignment_changed',
        ),
      ]),
    );

    await coordinator.syncPendingOperations();

    final draft = await repository.getDraft('WO-1042');
    expect(draft?.note, 'Keep this draft for review');
    expect(draft?.syncState, WorkOrderSyncState.needsAttention);
    expect(await repository.getPendingOperations(), isEmpty);
  });

  test('durable lease prevents a second coordinator from sending', () async {
    final store = _FakeSyncStore([_operation('leased-operation')]);
    final response = Completer<WorkOrderSyncResponse>();
    final firstTransport = _BlockingSyncTransport(response.future);
    final secondTransport = _FakeSyncTransport([
      const WorkOrderSyncResponse.accepted(),
    ]);
    final firstCoordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: firstTransport,
      leaseOwnerId: 'worker-a',
    );
    final secondCoordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: secondTransport,
      leaseOwnerId: 'worker-b',
    );

    final running = firstCoordinator.syncPendingOperations();
    await Future<void>.delayed(Duration.zero);
    final overlapping = await secondCoordinator.syncPendingOperations();

    expect(overlapping.skippedBecauseAnotherWorker, isTrue);
    expect(secondTransport.submittedIds, isEmpty);
    response.complete(const WorkOrderSyncResponse.accepted());
    expect((await running).acceptedCount, 1);
    expect(firstTransport.callCount, 1);
  });

  test('serializes overlapping calls on one coordinator instance', () async {
    final store = _FakeSyncStore([_operation('operation')]);
    final response = Completer<WorkOrderSyncResponse>();
    final transport = _BlockingSyncTransport(response.future);
    final coordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: transport,
    );

    final running = coordinator.syncPendingOperations();
    await Future<void>.delayed(Duration.zero);
    final overlap = await coordinator.syncPendingOperations();

    expect(overlap.skippedBecauseAlreadyRunning, isTrue);
    response.complete(const WorkOrderSyncResponse.accepted());
    final completed = await running;
    expect(completed.acceptedCount, 1);
    expect(transport.callCount, 1);
  });
}

Future<SqliteWorkOrdersRepository> _openSyncRepository(String path) =>
    SqliteWorkOrdersRepository.open(
      accountScopeId: 'sync-account',
      databasePath: path,
      databaseFactory: databaseFactoryFfi,
    );

PendingWorkOrderOperation _operation(String id) => PendingWorkOrderOperation(
  operationId: id,
  workOrderId: 'WO-1042',
  operationType: WorkOrderOperationType.saveNote,
  attemptCount: 0,
  createdAt: DateTime.utc(2026),
  note: 'Synthetic note',
);

class _RecordingDiagnosticSink implements SafeDiagnosticSink {
  final events = <SafeDiagnosticEvent>[];

  @override
  void record(SafeDiagnosticEvent event) => events.add(event);
}

class _FakeSyncStore implements WorkOrderSyncStore {
  _FakeSyncStore(this.operations);

  final List<PendingWorkOrderOperation> operations;
  final List<String> events = [];
  final List<WorkOrderSyncResponse> recordedResponses = [];
  String? _leaseOwnerId;

  @override
  Future<bool> acquireSyncLease({
    required String ownerId,
    required DateTime now,
    required DateTime expiresAt,
  }) async {
    if (_leaseOwnerId != null && _leaseOwnerId != ownerId) return false;
    _leaseOwnerId = ownerId;
    return true;
  }

  @override
  Future<void> releaseSyncLease(String ownerId) async {
    if (_leaseOwnerId == ownerId) _leaseOwnerId = null;
  }

  @override
  Future<List<PendingWorkOrderOperation>> getPendingOperations() async =>
      List.unmodifiable(operations);

  @override
  Future<void> recordAttemptStarted(String operationId, {DateTime? now}) async {
    events.add('attempt:$operationId');
    final index = operations.indexWhere(
      (operation) => operation.operationId == operationId,
    );
    if (index >= 0) {
      operations[index] = _copyOperation(
        operations[index],
        attemptCount: operations[index].attemptCount + 1,
      );
    }
  }

  @override
  Future<void> recordOutcome(
    String operationId,
    WorkOrderSyncResponse response, {
    DateTime? retryAt,
  }) async {
    events.add('outcome:$operationId:${response.outcome.name}');
    recordedResponses.add(response);
    final index = operations.indexWhere(
      (operation) => operation.operationId == operationId,
    );
    if (index < 0) return;
    if (response.outcome == WorkOrderSyncOutcome.accepted ||
        response.outcome == WorkOrderSyncOutcome.needsAttention) {
      operations.removeAt(index);
      return;
    }
    operations[index] = _copyOperation(
      operations[index],
      status: response.outcome == WorkOrderSyncOutcome.outcomeUnknown
          ? WorkOrderOperationStatus.outcomeUnknown
          : WorkOrderOperationStatus.pending,
      reasonCode: response.reasonCode,
      nextAttemptAt: retryAt,
    );
  }
}

PendingWorkOrderOperation _copyOperation(
  PendingWorkOrderOperation operation, {
  int? attemptCount,
  WorkOrderOperationStatus? status,
  String? reasonCode,
  DateTime? nextAttemptAt,
}) => PendingWorkOrderOperation(
  operationId: operation.operationId,
  workOrderId: operation.workOrderId,
  operationType: operation.operationType,
  attemptCount: attemptCount ?? operation.attemptCount,
  createdAt: operation.createdAt,
  status: status ?? operation.status,
  reasonCode: reasonCode ?? operation.reasonCode,
  nextAttemptAt: nextAttemptAt ?? operation.nextAttemptAt,
  note: operation.note,
  checklistItemId: operation.checklistItemId,
  isComplete: operation.isComplete,
);

class _FakeSyncTransport implements WorkOrderSyncTransport {
  _FakeSyncTransport(this.responses);

  final List<WorkOrderSyncResponse> responses;
  final List<String> submittedIds = [];
  final List<String> idempotencyKeys = [];
  int _responseIndex = 0;

  @override
  Future<WorkOrderSyncResponse> submit(
    PendingWorkOrderOperation operation, {
    required String idempotencyKey,
  }) async {
    submittedIds.add(operation.operationId);
    idempotencyKeys.add(idempotencyKey);
    return responses[_responseIndex++];
  }
}

class _ThrowingSyncTransport implements WorkOrderSyncTransport {
  @override
  Future<WorkOrderSyncResponse> submit(
    PendingWorkOrderOperation operation, {
    required String idempotencyKey,
  }) => Future.error(StateError('transport implementation detail'));
}

class _BlockingSyncTransport implements WorkOrderSyncTransport {
  _BlockingSyncTransport(this.response, {this.onSubmit});

  final Future<WorkOrderSyncResponse> response;
  final void Function()? onSubmit;
  int callCount = 0;

  @override
  Future<WorkOrderSyncResponse> submit(
    PendingWorkOrderOperation operation, {
    required String idempotencyKey,
  }) {
    callCount++;
    onSubmit?.call();
    return response;
  }
}
