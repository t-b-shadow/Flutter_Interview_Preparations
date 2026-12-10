import 'dart:io';

import 'package:field_ops_capstone/features/attachments/attachment.dart';
import 'package:field_ops_capstone/features/observability/privacy_safe_diagnostics.dart';
import 'package:field_ops_capstone/features/attachments/attachment_store.dart';
import 'package:field_ops_capstone/features/attachments/resumable_attachment_upload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('resumes from the server offset after a chunk failure', () async {
    final directory = await Directory.systemTemp.createTemp(
      'field_ops_resumable_upload_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}${Platform.pathSeparator}photo.jpg');
    await file.writeAsBytes(List<int>.generate(10, (index) => index));
    final store = _MemoryAttachmentStore(
      WorkOrderAttachment(
        id: 'attachment-1',
        workOrderId: 'WO-1042',
        localPath: file.path,
        contentType: 'image/jpeg',
        sizeBytes: 10,
        uploadState: AttachmentUploadState.local,
        uploadedBytes: 0,
        createdAt: DateTime.utc(2026),
      ),
    );
    final transport = _FakeResumableTransport(failAtOffset: 4);
    final diagnosticSink = _RecordingDiagnosticSink();
    final coordinator = ResumableAttachmentUploadCoordinator(
      store: store,
      transport: transport,
      chunkSize: 4,
      diagnostics: PrivacySafeDiagnostics(sink: diagnosticSink),
    );

    await expectLater(coordinator.upload('attachment-1'), throwsStateError);
    final interrupted = await store.getAttachment('attachment-1');
    expect(interrupted?.uploadState, AttachmentUploadState.uploading);
    expect(interrupted?.uploadSessionId, 'upload-session-1');
    expect(interrupted?.uploadedBytes, 4);

    transport.failAtOffset = null;
    final resumed = await coordinator.upload('attachment-1');

    expect(transport.beginCount, 1);
    expect(transport.statusChecks, 1);
    expect(transport.successfulChunkOffsets, [0, 4, 8]);
    expect(resumed.uploadState, AttachmentUploadState.uploaded);
    expect(resumed.uploadedBytes, 10);
    expect(resumed.remoteAttachmentId, 'remote-attachment-1');
    expect(diagnosticSink.events.map((event) => event.outcome), [
      DiagnosticOutcome.failed,
      DiagnosticOutcome.completed,
    ]);
    expect(diagnosticSink.events.last.resumed, isTrue);
    expect(
      diagnosticSink.events.last.attachmentSize,
      AttachmentSizeBucket.upTo256KiB,
    );
  });

  test(
    'rejects an invalid acknowledged offset without advancing local state',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'field_ops_invalid_offset_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}${Platform.pathSeparator}photo.jpg');
      await file.writeAsBytes([1, 2, 3, 4]);
      final store = _MemoryAttachmentStore(
        WorkOrderAttachment(
          id: 'invalid-offset',
          workOrderId: 'WO-1042',
          localPath: file.path,
          contentType: 'image/jpeg',
          sizeBytes: 4,
          uploadState: AttachmentUploadState.local,
          uploadedBytes: 0,
          createdAt: DateTime.utc(2026),
        ),
      );
      final transport = _FakeResumableTransport(acknowledgeTooFar: true);
      final coordinator = ResumableAttachmentUploadCoordinator(
        store: store,
        transport: transport,
        chunkSize: 4,
      );

      await expectLater(coordinator.upload('invalid-offset'), throwsStateError);
      expect((await store.getAttachment('invalid-offset'))?.uploadedBytes, 0);
      expect(
        (await store.getAttachment('invalid-offset'))?.uploadState,
        AttachmentUploadState.uploading,
      );
    },
  );
}

class _RecordingDiagnosticSink implements SafeDiagnosticSink {
  final events = <SafeDiagnosticEvent>[];

  @override
  void record(SafeDiagnosticEvent event) => events.add(event);
}

class _MemoryAttachmentStore implements WorkOrderAttachmentStore {
  _MemoryAttachmentStore(WorkOrderAttachment attachment)
    : _attachments = {attachment.id: attachment};

  final Map<String, WorkOrderAttachment> _attachments;

  @override
  Future<List<WorkOrderAttachment>> getAttachments(String workOrderId) async =>
      _attachments.values
          .where((attachment) => attachment.workOrderId == workOrderId)
          .toList(growable: false);

  @override
  Future<List<WorkOrderAttachment>> getAllAttachments() async =>
      _attachments.values.toList(growable: false);

  @override
  Future<WorkOrderAttachment?> getAttachment(String attachmentId) async =>
      _attachments[attachmentId];

  @override
  Future<void> insertAttachment(WorkOrderAttachment attachment) async {
    _attachments[attachment.id] = attachment;
  }

  @override
  Future<void> updateAttachment(WorkOrderAttachment attachment) async {
    _attachments[attachment.id] = attachment;
  }

  @override
  Future<void> deleteAttachment(String attachmentId) async {
    _attachments.remove(attachmentId);
  }

  @override
  Future<void> clearAttachments() async => _attachments.clear();
}

class _FakeResumableTransport implements ResumableAttachmentTransport {
  _FakeResumableTransport({this.failAtOffset, this.acknowledgeTooFar = false});

  int? failAtOffset;
  final bool acknowledgeTooFar;
  int beginCount = 0;
  int statusChecks = 0;
  int _serverOffset = 0;
  final List<int> successfulChunkOffsets = [];

  @override
  Future<AttachmentUploadSession> begin(WorkOrderAttachment attachment) async {
    beginCount++;
    return AttachmentUploadSession(
      sessionId: 'upload-session-1',
      uploadedBytes: _serverOffset,
    );
  }

  @override
  Future<int> getUploadedBytes(String sessionId) async {
    statusChecks++;
    return _serverOffset;
  }

  @override
  Future<int> uploadChunk({
    required String sessionId,
    required int startOffset,
    required int totalBytes,
    required List<int> bytes,
  }) async {
    if (failAtOffset == startOffset) {
      throw StateError('synthetic network interruption');
    }
    successfulChunkOffsets.add(startOffset);
    _serverOffset = startOffset + bytes.length;
    return acknowledgeTooFar ? _serverOffset + 1 : _serverOffset;
  }

  @override
  Future<String> complete(String sessionId) async => 'remote-attachment-1';
}
