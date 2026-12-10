import 'package:flutter/material.dart';

import 'features/attachments/attachment_service.dart';
import 'features/work_orders/application/work_order_sync_coordinator.dart';
import 'features/work_orders/domain/work_orders_repository.dart';
import 'features/work_orders/presentation/work_orders_screen.dart';

class FieldOpsApp extends StatelessWidget {
  const FieldOpsApp({
    required this.repository,
    this.syncCoordinator,
    this.attachmentService,
    super.key,
  });

  final WorkOrdersRepository repository;
  final WorkOrderSyncCoordinator? syncCoordinator;
  final WorkOrderAttachmentService? attachmentService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FieldOps',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
        useMaterial3: true,
      ),
      home: WorkOrdersScreen(
        repository: repository,
        syncCoordinator: syncCoordinator,
        attachmentService: attachmentService,
      ),
    );
  }
}
