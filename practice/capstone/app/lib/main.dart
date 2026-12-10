import 'package:flutter/material.dart';

import 'app.dart';
import 'features/work_orders/data/sqlite_work_orders_repository.dart';
import 'features/work_orders/domain/work_order.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repository = await SqliteWorkOrdersRepository.open(
    accountScopeId: 'demo-account',
  );
  await repository.seedDemoDataIfEmpty(sampleWorkOrders);

  runApp(FieldOpsApp(repository: repository));
}
