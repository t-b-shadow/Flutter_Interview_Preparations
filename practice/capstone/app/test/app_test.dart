import 'dart:async';
import 'dart:io';

import 'package:field_ops_capstone/app.dart';
import 'package:field_ops_capstone/features/work_orders/data/demo_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/data/sqlite_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_draft.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/presentation/work_orders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('shows work orders and opens a detail screen', (tester) async {
    await tester.pumpWidget(
      FieldOpsApp(repository: DemoWorkOrdersRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Assigned work'), findsOneWidget);
    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);
    expect(
      find.textContaining('WO-1042 · North Tower · Floor 18'),
      findsOneWidget,
    );

    await tester.tap(find.text('Inspect rooftop HVAC'));
    await tester.pumpAndSettle();

    expect(find.text('Work order'), findsOneWidget);
    expect(
      find.text('Checklist and submission will be added in later milestones.'),
      findsOneWidget,
    );
  });

  testWidgets('saves a note draft and shows its pending state', (tester) async {
    final repository = _FakeWorkOrdersRepository([
      () async => sampleWorkOrders,
    ]);
    await tester.pumpWidget(_screen(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Inspect rooftop HVAC'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('work-order-note-WO-1042')),
      'Filter replacement is required.',
    );
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();

    expect(find.text('Saved on this device · waiting to sync'), findsOneWidget);
    expect(
      repository.drafts['WO-1042']?.note,
      'Filter replacement is required.',
    );
  });

  testWidgets('shows loading while the repository is waiting', (tester) async {
    final response = Completer<List<WorkOrder>>();
    final repository = _FakeWorkOrdersRepository([() => response.future]);

    await tester.pumpWidget(_screen(repository));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    response.complete(sampleWorkOrders);
    await tester.pumpAndSettle();

    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);
  });

  testWidgets('shows an explicit empty state', (tester) async {
    final repository = _FakeWorkOrdersRepository([
      () async => const <WorkOrder>[],
    ]);

    await tester.pumpWidget(_screen(repository));
    await tester.pumpAndSettle();

    expect(find.text('0 work orders'), findsOneWidget);
    expect(find.text('No work orders are available.'), findsOneWidget);
  });

  testWidgets('shows a safe error and retry reloads the repository', (
    tester,
  ) async {
    final repository = _FakeWorkOrdersRepository([
      () => Future<List<WorkOrder>>.error(StateError('internal detail')),
      () async => sampleWorkOrders,
    ]);

    await tester.pumpWidget(_screen(repository));
    await tester.pumpAndSettle();

    expect(find.text('Could not load work orders'), findsOneWidget);
    expect(find.text('internal detail'), findsNothing);
    expect(repository.requestCount, 1);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 2);
    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);
  });

  test('persists cached work orders and isolates account scopes', () async {
    final directory = await Directory.systemTemp.createTemp('field_ops_test_');
    final path = '${directory.path}${Platform.pathSeparator}cache.db';
    addTearDown(() => directory.delete(recursive: true));

    final accountA = await _openRepository(path, accountScopeId: 'account-a');
    await accountA.replaceCachedWorkOrders(sampleWorkOrders);
    await accountA.saveNoteDraft(
      workOrderId: 'WO-1042',
      note: 'Account A private draft',
    );
    await accountA.close();

    final accountB = await _openRepository(path, accountScopeId: 'account-b');
    try {
      expect(await accountB.getAssignedWorkOrders(), isEmpty);
      expect(await accountB.getDraft('WO-1042'), isNull);
      expect(await accountB.getPendingOperations(), isEmpty);
    } finally {
      await accountB.close();
    }

    final reopenedAccountA = await _openRepository(
      path,
      accountScopeId: 'account-a',
    );
    addTearDown(reopenedAccountA.close);
    expect(await reopenedAccountA.getAssignedWorkOrders(), sampleWorkOrders);
    expect(
      (await reopenedAccountA.getDraft('WO-1042'))?.note,
      'Account A private draft',
    );
    expect(await reopenedAccountA.getPendingOperations(), hasLength(1));
  });

  test('saves and coalesces a note outbox operation across restarts', () async {
    final directory = await Directory.systemTemp.createTemp('field_ops_draft_');
    final path = '${directory.path}${Platform.pathSeparator}cache.db';
    addTearDown(() => directory.delete(recursive: true));

    final repository = await _openRepository(
      path,
      accountScopeId: 'account-a',
      operationIdFactory: () => 'operation-1',
    );
    final firstDraft = await repository.saveNoteDraft(
      workOrderId: 'WO-1042',
      note: 'Initial note',
    );
    final updatedDraft = await repository.saveNoteDraft(
      workOrderId: 'WO-1042',
      note: 'Updated note',
    );

    expect(updatedDraft.operationId, firstDraft.operationId);
    final pending = await repository.getPendingOperations();
    expect(pending, hasLength(1));
    expect(pending.single.operationId, firstDraft.operationId);
    expect(pending.single.note, 'Updated note');
    await repository.close();

    final reopened = await _openRepository(path, accountScopeId: 'account-a');
    addTearDown(reopened.close);
    final restoredDraft = await reopened.getDraft('WO-1042');
    expect(restoredDraft?.note, 'Updated note');
    expect(restoredDraft?.operationId, firstDraft.operationId);
    expect((await reopened.getPendingOperations()), hasLength(1));
  });

  test('migrates schema version 1 and retains cached records', () async {
    final directory = await Directory.systemTemp.createTemp(
      'field_ops_migration_',
    );
    final path = '${directory.path}${Platform.pathSeparator}cache.db';
    addTearDown(() => directory.delete(recursive: true));

    final versionOneDatabase = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE work_orders (
              account_scope_id TEXT NOT NULL,
              id TEXT NOT NULL,
              title TEXT NOT NULL,
              site TEXT NOT NULL,
              status TEXT NOT NULL,
              position INTEGER NOT NULL,
              PRIMARY KEY (account_scope_id, id)
            )
          ''');
          await database.insert('work_orders', {
            'account_scope_id': 'account-a',
            'id': 'WO-OLD',
            'title': 'Legacy work order',
            'site': 'West Campus',
            'status': 'assigned',
            'position': 0,
          });
        },
      ),
    );
    await versionOneDatabase.close();

    final repository = await _openRepository(path, accountScopeId: 'account-a');
    addTearDown(repository.close);

    expect(await repository.getAssignedWorkOrders(), const [
      WorkOrder(
        id: 'WO-OLD',
        title: 'Legacy work order',
        site: 'West Campus',
        status: WorkOrderStatus.assigned,
      ),
    ]);
    expect(await repository.getDraft('WO-OLD'), isNull);
    expect(await repository.getPendingOperations(), isEmpty);
    expect(await repository.getDraft('WO-OLD'), isNull);
    expect(await repository.getPendingOperations(), isEmpty);
  });
}

Widget _screen(WorkOrdersRepository repository) {
  return MaterialApp(home: WorkOrdersScreen(repository: repository));
}

Future<SqliteWorkOrdersRepository> _openRepository(
  String path, {
  required String accountScopeId,
  String Function()? operationIdFactory,
}) {
  return SqliteWorkOrdersRepository.open(
    accountScopeId: accountScopeId,
    databasePath: path,
    databaseFactory: databaseFactoryFfi,
    operationIdFactory: operationIdFactory,
  );
}

class _FakeWorkOrdersRepository implements WorkOrdersRepository {
  _FakeWorkOrdersRepository(this._responses);

  final List<Future<List<WorkOrder>> Function()> _responses;
  final Map<String, WorkOrderDraft> drafts = {};
  int requestCount = 0;
  int _nextOperationId = 0;

  @override
  Future<List<WorkOrder>> getAssignedWorkOrders() {
    final response = _responses[requestCount];
    requestCount++;
    return response();
  }

  @override
  Future<WorkOrderDraft?> getDraft(String workOrderId) async =>
      drafts[workOrderId];

  @override
  Future<WorkOrderDraft> saveNoteDraft({
    required String workOrderId,
    required String note,
  }) async {
    final existing = drafts[workOrderId];
    final draft = WorkOrderDraft(
      workOrderId: workOrderId,
      note: note,
      operationId:
          existing?.operationId ?? 'test-operation-${++_nextOperationId}',
      syncState: DraftSyncState.pendingSync,
      updatedAt: DateTime.now().toUtc(),
    );
    drafts[workOrderId] = draft;
    return draft;
  }
}
