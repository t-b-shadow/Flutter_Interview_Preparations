import 'package:image_picker/image_picker.dart';

abstract interface class AttachmentPicker {
  Future<XFile?> pickImage(ImageSource source);
}

class ImagePickerAttachmentPicker implements AttachmentPicker {
  ImagePickerAttachmentPicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<XFile?> pickImage(ImageSource source) => _picker.pickImage(
    source: source,
    imageQuality: 85,
    maxWidth: 2560,
    maxHeight: 2560,
  );
}
