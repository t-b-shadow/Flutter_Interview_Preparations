import 'dart:async';
import 'dart:io';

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
    final coordinator = WorkOrderSyncCoordinator(
      store: store,
      transport: transport,
    );

    final report = await coordinator.syncPendingOperations();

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
      final coordinator = WorkOrderSyncCoordinator(
        store: store,
        transport: transport,
      );

      final firstReport = await coordinator.syncPendingOperations();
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

      final repository = await _openSyncRepository(path);
      final draft = await repository.saveNoteDraft(
        workOrderId: 'WO-1042',
        note: 'Synthetic sync test note',
      );
      final retryableCoordinator = WorkOrderSyncCoordinator(
        store: repository,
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
        (await repository.getDraft('WO-1042'))?.syncState,
        DraftSyncState.pendingSync,
      );

      final unknownCoordinator = WorkOrderSyncCoordinator(
        store: repository,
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
        (await repository.getDraft('WO-1042'))?.syncState,
        DraftSyncState.outcomeUnknown,
      );
      await repository.close();

      final reopened = await _openSyncRepository(path);
      addTearDown(reopened.close);
      final acceptedTransport = _FakeSyncTransport([
        const WorkOrderSyncResponse.accepted(),
      ]);
      final retryCoordinator = WorkOrderSyncCoordinator(
        store: reopened,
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
        DraftSyncState.accepted,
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
    expect(draft?.syncState, DraftSyncState.needsAttention);
    expect(await repository.getPendingOperations(), isEmpty);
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

class _FakeSyncStore implements WorkOrderSyncStore {
  _FakeSyncStore(this.operations);

  final List<PendingWorkOrderOperation> operations;
  final List<String> events = [];
  final List<WorkOrderSyncResponse> recordedResponses = [];

  @override
  Future<List<PendingWorkOrderOperation>> getPendingOperations() async =>
      List.unmodifiable(operations);

  @override
  Future<void> recordAttemptStarted(String operationId) async {
    events.add('attempt:$operationId');
  }

  @override
  Future<void> recordOutcome(
    String operationId,
    WorkOrderSyncResponse response,
  ) async {
    events.add('outcome:$operationId:${response.outcome.name}');
    recordedResponses.add(response);
    if (response.outcome == WorkOrderSyncOutcome.accepted ||
        response.outcome == WorkOrderSyncOutcome.needsAttention) {
      operations.removeWhere(
        (operation) => operation.operationId == operationId,
      );
    }
  }
}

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
  _BlockingSyncTransport(this.response);

  final Future<WorkOrderSyncResponse> response;
  int callCount = 0;

  @override
  Future<WorkOrderSyncResponse> submit(
    PendingWorkOrderOperation operation, {
    required String idempotencyKey,
  }) {
    callCount++;
    return response;
  }
}
