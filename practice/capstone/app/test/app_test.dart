import 'package:field_ops_capstone/app.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:field_ops_capstone/features/work_orders/presentation/work_orders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows sample work orders and opens a detail screen', (
    tester,
  ) async {
    await tester.pumpWidget(const FieldOpsApp());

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

  testWidgets('shows an explicit empty state when there are no work orders', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: WorkOrdersScreen(workOrders: <WorkOrder>[])),
    );

    expect(find.text('0 work orders'), findsOneWidget);
    expect(find.text('No work orders are available.'), findsOneWidget);
  });
}
