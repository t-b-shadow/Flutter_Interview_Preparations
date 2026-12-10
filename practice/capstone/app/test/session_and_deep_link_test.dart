import 'package:field_ops_capstone/app.dart';
import 'package:field_ops_capstone/features/session/demo_session.dart';
import 'package:field_ops_capstone/features/work_orders/data/demo_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:field_ops_capstone/navigation/work_order_deep_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts only the app work-order route shape', () {
    expect(
      WorkOrderDeepLink.parseInitialRoute(
        'fieldops:/work-orders/WO-1042',
      )?.workOrderId,
      'WO-1042',
    );
    expect(
      WorkOrderDeepLink.parseInitialRoute('/work-orders/WO-1042')?.workOrderId,
      'WO-1042',
    );
    expect(
      WorkOrderDeepLink.parseInitialRoute(
        'https://example.test/work-orders/WO-1042',
      ),
      isNull,
    );
    expect(
      WorkOrderDeepLink.parseInitialRoute('/work-orders/../private'),
      isNull,
    );
    expect(
      WorkOrderDeepLink.parseInitialRoute('/work-orders/WO-1042?token=secret'),
      isNull,
    );
    expect(
      WorkOrderDeepLink.parseInitialRoute('//work-orders/WO-1042'),
      isNull,
    );
  });

  testWidgets('switching demo accounts replaces account-scoped services', (
    tester,
  ) async {
    final openedAccounts = <String>[];
    final disposedAccounts = <String>[];

    await tester.pumpWidget(
      DemoSessionShell(
        initialSession: DemoAccountSession.accounts.first,
        openSession: (session) async {
          openedAccounts.add(session.accountScopeId);
          final suffix = session.accountScopeId.endsWith('a') ? 'A' : 'B';
          return SessionAppServices(
            repository: DemoWorkOrdersRepository(
              workOrders: [
                WorkOrder(
                  id: 'WO-$suffix',
                  title: 'Account $suffix work order',
                  site: 'Synthetic site $suffix',
                  status: WorkOrderStatus.assigned,
                ),
              ],
            ),
            dispose: () async => disposedAccounts.add(session.accountScopeId),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Account A work order'), findsOneWidget);
    await tester.tap(find.byTooltip('Account: Demo technician A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch demo account / sign out'));
    await tester.pumpAndSettle();

    expect(find.text('Choose a demo account'), findsOneWidget);
    await tester.tap(find.text('Demo technician B'));
    await tester.pumpAndSettle();

    expect(openedAccounts, ['demo-account-a', 'demo-account-b']);
    expect(disposedAccounts, ['demo-account-a']);
    expect(find.text('Account A work order'), findsNothing);
    expect(find.text('Account B work order'), findsOneWidget);
    expect(find.byTooltip('Account: Demo technician B'), findsOneWidget);
  });

  testWidgets('opens an assigned work order from a safe initial link', (
    tester,
  ) async {
    await tester.pumpWidget(
      FieldOpsApp(
        repository: DemoWorkOrdersRepository(),
        initialRoute: 'fieldops:/work-orders/WO-1042',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Work order'), findsOneWidget);
    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);
  });

  testWidgets('does not reveal an unassigned work order through a link', (
    tester,
  ) async {
    await tester.pumpWidget(
      FieldOpsApp(
        repository: DemoWorkOrdersRepository(),
        initialRoute: '/work-orders/WO-NOT-ASSIGNED',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Work order unavailable.'), findsOneWidget);
    expect(find.text('Inspect rooftop HVAC'), findsNothing);
  });

  testWidgets('obscures app content while inactive and restores it on resume', (
    tester,
  ) async {
    await tester.pumpWidget(
      FieldOpsApp(repository: DemoWorkOrdersRepository()),
    );
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('FieldOps is inactive'), findsOneWidget);
    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('FieldOps is inactive'), findsNothing);
    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);
  });

  testWidgets('keeps the work-order list usable with large text scaling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: FieldOpsApp(repository: DemoWorkOrdersRepository()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Assigned work'), findsOneWidget);
    expect(find.text('Inspect rooftop HVAC'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
