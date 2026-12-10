import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'features/attachments/attachment_picker.dart';
import 'features/attachments/attachment_service.dart';
import 'features/work_orders/data/sqlite_work_orders_repository.dart';
import 'features/work_orders/domain/work_order.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repository = await SqliteWorkOrdersRepository.open(
    accountScopeId: 'demo-account',
  );
  await repository.seedDemoDataIfEmpty(sampleWorkOrders);
  final supportDirectory = await getApplicationSupportDirectory();
  final attachmentService = WorkOrderAttachmentService(
    store: repository,
    storage: PrivateAttachmentStorage(
      applicationSupportDirectory: supportDirectory,
      accountScopeId: 'demo-account',
    ),
    picker: ImagePickerAttachmentPicker(),
  );
  await attachmentService.removeOrphanFiles();

  runApp(
    FieldOpsApp(repository: repository, attachmentService: attachmentService),
  );
}
