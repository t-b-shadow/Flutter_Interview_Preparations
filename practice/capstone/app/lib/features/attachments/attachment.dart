enum AttachmentUploadState { local, uploading, uploaded }

class WorkOrderAttachment {
  const WorkOrderAttachment({
    required this.id,
    required this.workOrderId,
    required this.localPath,
    required this.contentType,
    required this.sizeBytes,
    required this.uploadState,
    required this.uploadedBytes,
    required this.createdAt,
    this.uploadSessionId,
    this.remoteAttachmentId,
  });

  final String id;
  final String workOrderId;
  final String localPath;
  final String contentType;
  final int sizeBytes;
  final AttachmentUploadState uploadState;
  final int uploadedBytes;
  final DateTime createdAt;
  final String? uploadSessionId;
  final String? remoteAttachmentId;

  @override
  bool operator ==(Object other) =>
      other is WorkOrderAttachment &&
      other.id == id &&
      other.workOrderId == workOrderId &&
      other.localPath == localPath &&
      other.contentType == contentType &&
      other.sizeBytes == sizeBytes &&
      other.uploadState == uploadState &&
      other.uploadedBytes == uploadedBytes &&
      other.createdAt == createdAt &&
      other.uploadSessionId == uploadSessionId &&
      other.remoteAttachmentId == remoteAttachmentId;

  @override
  int get hashCode => Object.hash(
    id,
    workOrderId,
    localPath,
    contentType,
    sizeBytes,
    uploadState,
    uploadedBytes,
    createdAt,
    uploadSessionId,
    remoteAttachmentId,
  );
}
