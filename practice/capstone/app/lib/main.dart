import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'features/attachments/attachment_picker.dart';
import 'features/attachments/attachment_service.dart';
import 'features/session/demo_session.dart';
import 'features/work_orders/data/sqlite_work_orders_repository.dart';
import 'features/work_orders/domain/work_order.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final supportDirectory = await getApplicationSupportDirectory();

  runApp(
    DemoSessionShell(
      initialSession: DemoAccountSession.accounts.first,
      openSession: (session) async {
        final repository = await SqliteWorkOrdersRepository.open(
          accountScopeId: session.accountScopeId,
        );
        try {
          await repository.seedDemoDataIfEmpty(sampleWorkOrders);
          final attachmentService = WorkOrderAttachmentService(
            store: repository,
            storage: PrivateAttachmentStorage(
              applicationSupportDirectory: supportDirectory,
              accountScopeId: session.accountScopeId,
            ),
            picker: ImagePickerAttachmentPicker(),
          );
          await attachmentService.removeOrphanFiles();
          return SessionAppServices(
            repository: repository,
            attachmentService: attachmentService,
            dispose: repository.close,
          );
        } catch (_) {
          await repository.close();
          rethrow;
        }
      },
    ),
  );
}
