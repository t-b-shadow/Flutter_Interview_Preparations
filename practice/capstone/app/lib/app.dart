import 'package:flutter/material.dart';

import 'features/work_orders/domain/work_order.dart';
import 'features/work_orders/presentation/work_orders_screen.dart';

class FieldOpsApp extends StatelessWidget {
  const FieldOpsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FieldOps',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
        useMaterial3: true,
      ),
      home: WorkOrdersScreen(workOrders: sampleWorkOrders),
    );
  }
}
