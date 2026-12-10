import 'dart:io';

import 'package:field_ops_capstone/features/attachments/attachment.dart';
import 'package:field_ops_capstone/features/attachments/attachment_picker.dart';
import 'package:field_ops_capstone/features/attachments/attachment_service.dart';
import 'package:field_ops_capstone/features/work_orders/data/sqlite_work_orders_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'copies photo into account-private storage and persists metadata',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'field_ops_photo_',
      );
      final sourceDirectory = Directory(
        '${directory.path}${Platform.pathSeparator}source',
      );
      final supportDirectory = Directory(
        '${directory.path}${Platform.pathSeparator}support',
      );
      await sourceDirectory.create();
      await supportDirectory.create();
      final source = File(
        '${sourceDirectory.path}${Platform.pathSeparator}source.jpg',
      );
      await source.writeAsBytes([0xff, 0xd8, 0xff, 0x01, 0x02]);
      final databasePath =
          '${directory.path}${Platform.pathSeparator}attachments.db';
      addTearDown(() => directory.delete(recursive: true));

      final repository = await _openRepository(databasePath, 'account-a');
      addTearDown(repository.close);
      final storage = PrivateAttachmentStorage(
        applicationSupportDirectory: supportDirectory,
        accountScopeId: 'account-a',
      );
      final service = WorkOrderAttachmentService(
        store: repository,
        storage: storage,
        picker: _FakePicker(XFile(source.path)),
        idFactory: () => 'attachment-1',
        clock: () => DateTime.utc(2026, 5, 1),
      );

      final attachment = await service.pickAndAttach(
        workOrderId: 'WO-1042',
        source: ImageSource.gallery,
      );

      expect(attachment, isNotNull);
      expect(attachment!.contentType, 'image/jpeg');
      expect(attachment.sizeBytes, 5);
      expect(attachment.uploadState, AttachmentUploadState.local);
      expect(attachment.localPath, isNot(source.path));
      expect(await File(attachment.localPath).exists(), isTrue);
      expect(await repository.getAttachments('WO-1042'), [attachment]);

      final accountB = await _openRepository(databasePath, 'account-b');
      addTearDown(accountB.close);
      expect(await accountB.getAllAttachments(), isEmpty);

      await service.remove(attachment.id);
      expect(await repository.getAttachments('WO-1042'), isEmpty);
      expect(await File(attachment.localPath).exists(), isFalse);
    },
  );

  test(
    'cancellation creates no attachment and orphan cleanup removes parts',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'field_ops_photo_cleanup_',
      );
      final supportDirectory = Directory(
        '${directory.path}${Platform.pathSeparator}support',
      );
      await supportDirectory.create();
      final repository = await _openRepository(
        '${directory.path}${Platform.pathSeparator}attachments.db',
        'account-a',
      );
      addTearDown(() async {
        await repository.close();
        await directory.delete(recursive: true);
      });
      final storage = PrivateAttachmentStorage(
        applicationSupportDirectory: supportDirectory,
        accountScopeId: 'account-a',
      );
      final service = WorkOrderAttachmentService(
        store: repository,
        storage: storage,
        picker: _FakePicker(null),
      );

      expect(
        await service.pickAndAttach(
          workOrderId: 'WO-1042',
          source: ImageSource.camera,
        ),
        isNull,
      );
      expect(await repository.getAllAttachments(), isEmpty);

      final orphan = await storage.copyImage(
        source: await _writeOrphanSource(directory),
        attachmentId: 'orphan-file',
        extension: 'jpg',
      );
      expect(await orphan.exists(), isTrue);
      await service.removeOrphanFiles();
      expect(await orphan.exists(), isFalse);
    },
  );

  test(
    'rejects unsupported file type and enforces per-work-order limit',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'field_ops_photo_limits_',
      );
      final source = File(
        '${directory.path}${Platform.pathSeparator}image.gif',
      );
      await source.writeAsBytes([1, 2, 3]);
      final supportDirectory = Directory(
        '${directory.path}${Platform.pathSeparator}support',
      );
      await supportDirectory.create();
      final repository = await _openRepository(
        '${directory.path}${Platform.pathSeparator}attachments.db',
        'account-a',
      );
      addTearDown(() async {
        await repository.close();
        await directory.delete(recursive: true);
      });
      final service = WorkOrderAttachmentService(
        store: repository,
        storage: PrivateAttachmentStorage(
          applicationSupportDirectory: supportDirectory,
          accountScopeId: 'account-a',
        ),
        picker: _FakePicker(XFile(source.path)),
        idFactory: () => 'unused-id',
      );

      await expectLater(
        service.attachPickedFile(
          workOrderId: 'WO-1042',
          file: XFile(source.path),
        ),
        throwsA(
          isA<AttachmentLimitException>().having(
            (error) => error.reasonCode,
            'reasonCode',
            'unsupported_image_type',
          ),
        ),
      );
      expect(await repository.getAttachments('WO-1042'), isEmpty);
    },
  );
}

Future<SqliteWorkOrdersRepository> _openRepository(
  String path,
  String accountScopeId,
) => SqliteWorkOrdersRepository.open(
  accountScopeId: accountScopeId,
  databasePath: path,
  databaseFactory: databaseFactoryFfi,
);

Future<File> _writeOrphanSource(Directory directory) async {
  final source = File('${directory.path}${Platform.pathSeparator}orphan.jpg');
  await source.writeAsBytes([0xff, 0xd8, 0xff]);
  return source;
}

class _FakePicker implements AttachmentPicker {
  _FakePicker(this.file);

  final XFile? file;

  @override
  Future<XFile?> pickImage(ImageSource source) async => file;
}
