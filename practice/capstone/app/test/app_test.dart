import 'dart:async';

import 'package:field_ops_capstone/app.dart';
import 'package:field_ops_capstone/features/work_orders/data/demo_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/presentation/work_orders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}

Widget _screen(WorkOrdersRepository repository) {
  return MaterialApp(home: WorkOrdersScreen(repository: repository));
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
