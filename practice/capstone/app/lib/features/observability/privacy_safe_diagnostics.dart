import '../work_orders/domain/work_order_sync.dart';

abstract interface class SafeDiagnosticSink {
  void record(SafeDiagnosticEvent event);
}

class NoopDiagnosticSink implements SafeDiagnosticSink {
  const NoopDiagnosticSink();

  @override
  void record(SafeDiagnosticEvent event) {}
}

enum DiagnosticEventType { syncRun, attachmentUpload }

enum DiagnosticOutcome {
  completed,
  retryScheduled,
  unknown,
  needsAttention,
  skipped,
  failed,
}

enum DiagnosticCountBucket { zero, one, twoToFive, sixToTwenty, overTwenty }

enum AttachmentSizeBucket {
  unknown,
  upTo256KiB,
  upTo1MiB,
  upTo5MiB,
  upTo10MiB,
  over10MiB,
}

/// An allowlisted telemetry shape: it has no free-form strings or identifiers.
class SafeDiagnosticEvent {
  const SafeDiagnosticEvent({
    required this.type,
    required this.outcome,
    this.attemptedCount,
    this.acceptedCount,
    this.attachmentSize,
    this.resumed,
  });

  final DiagnosticEventType type;
  final DiagnosticOutcome outcome;
  final DiagnosticCountBucket? attemptedCount;
  final DiagnosticCountBucket? acceptedCount;
  final AttachmentSizeBucket? attachmentSize;
  final bool? resumed;
}

/// Emits only bounded categories and buckets; a sink must still be privacy-reviewed.
class PrivacySafeDiagnostics {
  const PrivacySafeDiagnostics({this.sink = const NoopDiagnosticSink()});

  final SafeDiagnosticSink sink;

  void recordSyncRun(WorkOrderSyncRunReport report) {
    final outcome = switch (report.stoppingOutcome) {
      WorkOrderSyncOutcome.retryableFailure => DiagnosticOutcome.retryScheduled,
      WorkOrderSyncOutcome.outcomeUnknown => DiagnosticOutcome.unknown,
      WorkOrderSyncOutcome.needsAttention => DiagnosticOutcome.needsAttention,
      WorkOrderSyncOutcome.accepted => DiagnosticOutcome.completed,
      null
          when report.skippedBecauseAlreadyRunning ||
              report.skippedBecauseAnotherWorker =>
        DiagnosticOutcome.skipped,
      null when report.attemptedCount == report.acceptedCount =>
        DiagnosticOutcome.completed,
      null => DiagnosticOutcome.unknown,
    };
    sink.record(
      SafeDiagnosticEvent(
        type: DiagnosticEventType.syncRun,
        outcome: outcome,
        attemptedCount: _countBucket(report.attemptedCount),
        acceptedCount: _countBucket(report.acceptedCount),
      ),
    );
  }

  void recordSyncFailure() {
    sink.record(
      const SafeDiagnosticEvent(
        type: DiagnosticEventType.syncRun,
        outcome: DiagnosticOutcome.failed,
        attemptedCount: DiagnosticCountBucket.zero,
        acceptedCount: DiagnosticCountBucket.zero,
      ),
    );
  }

  void recordAttachmentUpload({
    required int sizeBytes,
    required bool resumed,
    required bool succeeded,
  }) {
    sink.record(
      SafeDiagnosticEvent(
        type: DiagnosticEventType.attachmentUpload,
        outcome: succeeded
            ? DiagnosticOutcome.completed
            : DiagnosticOutcome.failed,
        attachmentSize: _sizeBucket(sizeBytes),
        resumed: resumed,
      ),
    );
  }

  static DiagnosticCountBucket _countBucket(int count) {
    if (count <= 0) return DiagnosticCountBucket.zero;
    if (count == 1) return DiagnosticCountBucket.one;
    if (count <= 5) return DiagnosticCountBucket.twoToFive;
    if (count <= 20) return DiagnosticCountBucket.sixToTwenty;
    return DiagnosticCountBucket.overTwenty;
  }

  static AttachmentSizeBucket _sizeBucket(int sizeBytes) {
    if (sizeBytes <= 0) return AttachmentSizeBucket.unknown;
    if (sizeBytes <= 256 * 1024) return AttachmentSizeBucket.upTo256KiB;
    if (sizeBytes <= 1024 * 1024) return AttachmentSizeBucket.upTo1MiB;
    if (sizeBytes <= 5 * 1024 * 1024) return AttachmentSizeBucket.upTo5MiB;
    if (sizeBytes <= 10 * 1024 * 1024) return AttachmentSizeBucket.upTo10MiB;
    return AttachmentSizeBucket.over10MiB;
  }
}
