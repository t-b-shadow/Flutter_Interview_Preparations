import 'dart:io';
import 'dart:math';

import '../observability/privacy_safe_diagnostics.dart';
import 'attachment.dart';
import 'attachment_store.dart';

class AttachmentUploadSession {
  const AttachmentUploadSession({
    required this.sessionId,
    required this.uploadedBytes,
  });

  final String sessionId;
  final int uploadedBytes;
}

abstract interface class ResumableAttachmentTransport {
  Future<AttachmentUploadSession> begin(WorkOrderAttachment attachment);

  Future<int> getUploadedBytes(String sessionId);

  Future<int> uploadChunk({
    required String sessionId,
    required int startOffset,
    required int totalBytes,
    required List<int> bytes,
  });

  Future<String> complete(String sessionId);
}

/// Persists each acknowledged byte range so another foreground attempt can
/// resume after a process interruption. A server-reported offset is
/// authoritative if the last client-side progress write was interrupted.
class ResumableAttachmentUploadCoordinator {
  ResumableAttachmentUploadCoordinator({
    required this.store,
    required this.transport,
    this.chunkSize = 256 * 1024,
    this.diagnostics = const PrivacySafeDiagnostics(),
  }) {
    if (chunkSize <= 0) throw ArgumentError.value(chunkSize, 'chunkSize');
  }

  final WorkOrderAttachmentStore store;
  final ResumableAttachmentTransport transport;
  final int chunkSize;
  final PrivacySafeDiagnostics diagnostics;

  Future<WorkOrderAttachment> upload(String attachmentId) async {
    WorkOrderAttachment? startingAttachment;
    try {
      startingAttachment = await store.getAttachment(attachmentId);
      if (startingAttachment == null) {
        throw StateError('The attachment is no longer available.');
      }
      final result = await _upload(attachmentId, startingAttachment);
      diagnostics.recordAttachmentUpload(
        sizeBytes: result.sizeBytes,
        resumed: startingAttachment.uploadSessionId != null,
        succeeded: true,
      );
      return result;
    } catch (_) {
      diagnostics.recordAttachmentUpload(
        sizeBytes: startingAttachment?.sizeBytes ?? 0,
        resumed: startingAttachment?.uploadSessionId != null,
        succeeded: false,
      );
      rethrow;
    }
  }

  Future<WorkOrderAttachment> _upload(
    String attachmentId,
    WorkOrderAttachment foundAttachment,
  ) async {
    var attachment = foundAttachment;
    if (attachment.uploadState == AttachmentUploadState.uploaded) {
      return attachment;
    }
    if (await File(attachment.localPath).length() != attachment.sizeBytes) {
      throw StateError('The local attachment is missing or has changed.');
    }

    attachment = _copyAttachment(
      attachment,
      uploadState: AttachmentUploadState.uploading,
    );
    await store.updateAttachment(attachment);

    var sessionId = attachment.uploadSessionId;
    var offset = attachment.uploadedBytes;
    if (sessionId == null) {
      final session = await transport.begin(attachment);
      sessionId = session.sessionId;
      offset = session.uploadedBytes;
      _validateOffset(offset, attachment.sizeBytes);
      attachment = _copyAttachment(
        attachment,
        uploadSessionId: sessionId,
        uploadedBytes: offset,
        uploadState: AttachmentUploadState.uploading,
      );
      await store.updateAttachment(attachment);
    } else {
      offset = await transport.getUploadedBytes(sessionId);
      _validateOffset(offset, attachment.sizeBytes);
      attachment = _copyAttachment(
        attachment,
        uploadedBytes: offset,
        uploadState: AttachmentUploadState.uploading,
      );
      await store.updateAttachment(attachment);
    }

    final file = await File(attachment.localPath).open(mode: FileMode.read);
    try {
      while (offset < attachment.sizeBytes) {
        final length = min(chunkSize, attachment.sizeBytes - offset);
        await file.setPosition(offset);
        final bytes = await file.read(length);
        if (bytes.length != length) {
          throw StateError('The attachment changed during upload.');
        }
        final acknowledgedOffset = await transport.uploadChunk(
          sessionId: sessionId,
          startOffset: offset,
          totalBytes: attachment.sizeBytes,
          bytes: bytes,
        );
        final expectedOffset = offset + bytes.length;
        if (acknowledgedOffset != expectedOffset) {
          throw StateError(
            'The upload service acknowledged an invalid offset.',
          );
        }
        offset = acknowledgedOffset;
        attachment = _copyAttachment(
          attachment,
          uploadedBytes: offset,
          uploadState: AttachmentUploadState.uploading,
        );
        await store.updateAttachment(attachment);
      }
    } finally {
      await file.close();
    }

    final remoteAttachmentId = await transport.complete(sessionId);
    if (remoteAttachmentId.trim().isEmpty) {
      throw StateError('The upload service returned an empty attachment ID.');
    }
    attachment = _copyAttachment(
      attachment,
      uploadedBytes: attachment.sizeBytes,
      uploadState: AttachmentUploadState.uploaded,
      remoteAttachmentId: remoteAttachmentId,
    );
    await store.updateAttachment(attachment);
    return attachment;
  }

  static void _validateOffset(int offset, int totalBytes) {
    if (offset < 0 || offset > totalBytes) {
      throw StateError('The upload service returned an invalid offset.');
    }
  }

  static WorkOrderAttachment _copyAttachment(
    WorkOrderAttachment value, {
    AttachmentUploadState? uploadState,
    int? uploadedBytes,
    String? uploadSessionId,
    String? remoteAttachmentId,
  }) => WorkOrderAttachment(
    id: value.id,
    workOrderId: value.workOrderId,
    localPath: value.localPath,
    contentType: value.contentType,
    sizeBytes: value.sizeBytes,
    uploadState: uploadState ?? value.uploadState,
    uploadedBytes: uploadedBytes ?? value.uploadedBytes,
    createdAt: value.createdAt,
    uploadSessionId: uploadSessionId ?? value.uploadSessionId,
    remoteAttachmentId: remoteAttachmentId ?? value.remoteAttachmentId,
  );
}
