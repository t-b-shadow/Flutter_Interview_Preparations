import 'attachment.dart';

abstract interface class WorkOrderAttachmentStore {
  Future<List<WorkOrderAttachment>> getAttachments(String workOrderId);

  Future<List<WorkOrderAttachment>> getAllAttachments();

  Future<WorkOrderAttachment?> getAttachment(String attachmentId);

  Future<void> insertAttachment(WorkOrderAttachment attachment);

  Future<void> updateAttachment(WorkOrderAttachment attachment);

  Future<void> deleteAttachment(String attachmentId);

  Future<void> clearAttachments();
}
