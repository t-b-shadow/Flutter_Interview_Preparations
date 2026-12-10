import 'dart:async';
import 'dart:io';

import 'package:field_ops_capstone/app.dart';
import 'package:field_ops_capstone/features/work_orders/data/demo_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/data/sqlite_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/presentation/work_orders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('shows work orders and opens a detail screen', (tester) async {
    await tester.pumpWidget(
      const FieldOpsApp(repository: DemoWorkOrdersRepository()),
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
      find.text(
        'Checklist and offline submission will be added in later milestones.',
      ),
      findsOneWidget,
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
    await accountA.close();

    final accountB = await _openRepository(path, accountScopeId: 'account-b');
    try {
      expect(await accountB.getAssignedWorkOrders(), isEmpty);
    } finally {
      await accountB.close();
    }

    final reopenedAccountA = await _openRepository(
      path,
      accountScopeId: 'account-a',
    );
    addTearDown(reopenedAccountA.close);
    expect(await reopenedAccountA.getAssignedWorkOrders(), sampleWorkOrders);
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
  });
}

Widget _screen(WorkOrdersRepository repository) {
  return MaterialApp(home: WorkOrdersScreen(repository: repository));
}

Future<SqliteWorkOrdersRepository> _openRepository(
  String path, {
  required String accountScopeId,
}) {
  return SqliteWorkOrdersRepository.open(
    accountScopeId: accountScopeId,
    databasePath: path,
    databaseFactory: databaseFactoryFfi,
  );
}

class _FakeWorkOrdersRepository implements WorkOrdersRepository {
  _FakeWorkOrdersRepository(this._responses);

  final List<Future<List<WorkOrder>> Function()> _responses;
  int requestCount = 0;

  @override
  Future<List<WorkOrder>> getAssignedWorkOrders() {
    final response = _responses[requestCount];
    requestCount++;
    return response();
  }
}
