import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Lets the student choose a picture for their profile: the photo picker on
/// a phone, the file chooser in a browser. Nothing else on the device is
/// read, and no permission is asked for.
abstract final class PhotoPicker {
  /// Returns the chosen picture, or null when they closed the picker.
  /// A variable so tests can stand in for the device's picker.
  static Future<Uint8List?> Function() pick = _pickFromDevice;

  static Future<Uint8List?> _pickFromDevice() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        // Big enough to zoom into while cropping; what is uploaded is the
        // cropped 512 px square.
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      return await file?.readAsBytes();
    } catch (e) {
      debugPrint('Could not open the photo picker: $e');
      return null;
    }
  }
}
