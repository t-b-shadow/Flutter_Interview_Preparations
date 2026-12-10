import 'package:field_ops_capstone/features/observability/privacy_safe_diagnostics.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('records bounded sync categories without operation identifiers', () {
    final sink = _RecordingDiagnosticSink();
    final diagnostics = PrivacySafeDiagnostics(sink: sink);

    diagnostics.recordSyncRun(
      WorkOrderSyncRunReport(
        attemptedCount: 37,
        acceptedCount: 2,
        stoppedOperationId: 'sensitive-operation-123',
        stoppingOutcome: WorkOrderSyncOutcome.outcomeUnknown,
      ),
    );

    expect(sink.events, hasLength(1));
    final event = sink.events.single;
    expect(event.type, DiagnosticEventType.syncRun);
    expect(event.outcome, DiagnosticOutcome.unknown);
    expect(event.attemptedCount, DiagnosticCountBucket.overTwenty);
    expect(event.acceptedCount, DiagnosticCountBucket.twoToFive);
    expect(event.toString(), isNot(contains('sensitive-operation-123')));
  });

  test('buckets attachment sizes and records no path or content', () {
    final sink = _RecordingDiagnosticSink();
    final diagnostics = PrivacySafeDiagnostics(sink: sink);

    diagnostics.recordAttachmentUpload(
      sizeBytes: 3 * 1024 * 1024,
      resumed: true,
      succeeded: false,
    );

    final event = sink.events.single;
    expect(event.type, DiagnosticEventType.attachmentUpload);
    expect(event.outcome, DiagnosticOutcome.failed);
    expect(event.attachmentSize, AttachmentSizeBucket.upTo5MiB);
    expect(event.resumed, isTrue);
  });
}

class _RecordingDiagnosticSink implements SafeDiagnosticSink {
  final events = <SafeDiagnosticEvent>[];

  @override
  void record(SafeDiagnosticEvent event) => events.add(event);
}
