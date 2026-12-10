import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:image_picker/image_picker.dart';

import 'attachment.dart';
import 'attachment_picker.dart';
import 'attachment_store.dart';

class WorkOrderAttachmentService {
  WorkOrderAttachmentService({
    required this.store,
    required this.storage,
    required this.picker,
    DateTime Function()? clock,
    String Function()? idFactory,
  }) : _clock = clock ?? DateTime.now,
       _idFactory = idFactory ?? _newAttachmentId;

  static const int maximumAttachmentsPerWorkOrder = 5;
  static const int maximumImageBytes = 10 * 1024 * 1024;

  final WorkOrderAttachmentStore store;
  final PrivateAttachmentStorage storage;
  final AttachmentPicker picker;
  final DateTime Function() _clock;
  final String Function() _idFactory;

  Future<List<WorkOrderAttachment>> getAttachments(String workOrderId) =>
      store.getAttachments(workOrderId);

  Future<WorkOrderAttachment?> pickAndAttach({
    required String workOrderId,
    required ImageSource source,
  }) async {
    final file = await picker.pickImage(source);
    if (file == null) return null;
    return attachPickedFile(workOrderId: workOrderId, file: file);
  }

  Future<WorkOrderAttachment> attachPickedFile({
    required String workOrderId,
    required XFile file,
  }) async {
    if (workOrderId.trim().isEmpty) {
      throw ArgumentError.value(workOrderId, 'workOrderId');
    }
    final currentAttachments = await store.getAttachments(workOrderId);
    if (currentAttachments.length >= maximumAttachmentsPerWorkOrder) {
      throw const AttachmentLimitException('attachment_limit_reached');
    }

    final contentType = _contentTypeFor(file.name);
    final source = File(file.path);
    final sizeBytes = await source.length();
    if (sizeBytes <= 0 || sizeBytes > maximumImageBytes) {
      throw const AttachmentLimitException('image_size_not_supported');
    }

    final attachmentId = _idFactory();
    if (attachmentId.trim().isEmpty) {
      throw StateError('The attachment ID factory returned an empty ID.');
    }

    final storedFile = await storage.copyImage(
      source: source,
      attachmentId: attachmentId,
      extension: _extensionFor(contentType),
    );
    final attachment = WorkOrderAttachment(
      id: attachmentId,
      workOrderId: workOrderId,
      localPath: storedFile.path,
      contentType: contentType,
      sizeBytes: sizeBytes,
      uploadState: AttachmentUploadState.local,
      uploadedBytes: 0,
      createdAt: _clock().toUtc(),
    );
    try {
      await store.insertAttachment(attachment);
      return attachment;
    } catch (_) {
      await storage.deleteFile(storedFile.path);
      rethrow;
    }
  }

  Future<void> remove(String attachmentId) async {
    final attachment = await store.getAttachment(attachmentId);
    if (attachment == null) return;
    await store.deleteAttachment(attachmentId);
    await storage.deleteFile(attachment.localPath);
  }

  Future<void> removeAllForAccount() async {
    final attachments = await store.getAllAttachments();
    await store.clearAttachments();
    for (final attachment in attachments) {
      await storage.deleteFile(attachment.localPath);
    }
    await storage.deleteAccountDirectory();
  }

  Future<void> removeOrphanFiles() async {
    final attachments = await store.getAllAttachments();
    await storage.removeOrphans(
      attachments.map((attachment) => attachment.localPath).toSet(),
    );
  }

  static String _contentTypeFor(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' || 'heif' => 'image/heic',
      _ => throw const AttachmentLimitException('unsupported_image_type'),
    };
  }

  static String _extensionFor(String contentType) => switch (contentType) {
    'image/jpeg' => 'jpg',
    'image/png' => 'png',
    'image/webp' => 'webp',
    'image/heic' => 'heic',
    _ => throw ArgumentError.value(contentType, 'contentType'),
  };
}

class AttachmentLimitException implements Exception {
  const AttachmentLimitException(this.reasonCode);

  final String reasonCode;

  @override
  String toString() => 'AttachmentLimitException($reasonCode)';
}

class PrivateAttachmentStorage {
  PrivateAttachmentStorage({
    required this.applicationSupportDirectory,
    required String accountScopeId,
  }) : _accountDirectory = Directory(
         '${applicationSupportDirectory.path}${Platform.pathSeparator}'
         'field_ops_attachments${Platform.pathSeparator}'
         '${base64Url.encode(utf8.encode(accountScopeId)).replaceAll('=', '')}',
       ) {
    if (accountScopeId.trim().isEmpty) {
      throw ArgumentError.value(accountScopeId, 'accountScopeId');
    }
  }

  final Directory applicationSupportDirectory;
  final Directory _accountDirectory;

  Future<File> copyImage({
    required File source,
    required String attachmentId,
    required String extension,
  }) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(attachmentId) ||
        !RegExp(r'^[a-z0-9]{1,8}$').hasMatch(extension)) {
      throw ArgumentError('Invalid generated attachment path component.');
    }
    await _accountDirectory.create(recursive: true);
    final finalFile = File(
      '${_accountDirectory.path}${Platform.pathSeparator}'
      '$attachmentId.$extension',
    );
    final partialFile = File('${finalFile.path}.partial');
    try {
      final sink = partialFile.openWrite();
      await source.openRead().pipe(sink);
      if (await finalFile.exists()) {
        throw StateError('An attachment file with this ID already exists.');
      }
      return await partialFile.rename(finalFile.path);
    } catch (_) {
      if (await partialFile.exists()) await partialFile.delete();
      rethrow;
    }
  }

  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (!_isInAccountDirectory(file)) return;
    if (await file.exists()) await file.delete();
  }

  Future<void> removeOrphans(Set<String> persistedPaths) async {
    if (!await _accountDirectory.exists()) return;
    await for (final entity in _accountDirectory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File || persistedPaths.contains(entity.path)) continue;
      await entity.delete();
    }
  }

  Future<void> deleteAccountDirectory() async {
    if (await _accountDirectory.exists()) {
      await _accountDirectory.delete(recursive: true);
    }
  }

  bool _isInAccountDirectory(File file) {
    final directoryPath = _accountDirectory.absolute.path;
    final filePath = file.absolute.path;
    return filePath.startsWith('$directoryPath${Platform.pathSeparator}');
  }
}

String _newAttachmentId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
