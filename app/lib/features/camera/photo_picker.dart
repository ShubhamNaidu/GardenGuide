import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

export 'package:image_picker/image_picker.dart' show ImageSource;

/// The user said no to camera or photo access. They can only change that in
/// the phone's Settings app, so the screen offers a button to open it.
class PhotoPermissionDenied implements Exception {
  const PhotoPermissionDenied({required this.camera});

  final bool camera;
}

class PhotoPickFailed implements Exception {
  const PhotoPickFailed(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Opens the phone's own camera or photo picker and returns the picked file's
/// path, or null if the user cancelled.
///
/// image_picker uses the system UI on both platforms: the iOS camera and photo
/// picker, and Android's camera app and Photo Picker. The system pickers need
/// no photo-library permission; the camera asks once, using the text from
/// Info.plist on iOS.
class PhotoPicker {
  PhotoPicker([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<String?> pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        // Shrink on the phone so the upload is small and fast. The server
        // still re-checks size, rotation and format (HEIC -> JPEG).
        maxWidth: 1568,
        maxHeight: 1568,
        imageQuality: 85,
        // Don't ask for full photo-library access just to read metadata.
        requestFullMetadata: false,
      );
      return file?.path;
    } on PlatformException catch (error) {
      if (error.code == 'camera_access_denied' ||
          error.code == 'photo_access_denied') {
        throw PhotoPermissionDenied(camera: source == ImageSource.camera);
      }
      throw PhotoPickFailed(
        error.code == 'no_available_camera'
            ? 'This device has no camera. Choose a photo from the library instead.'
            : "Couldn't open the ${source == ImageSource.camera ? 'camera' : 'photo library'}.",
      );
    }
  }
}

final photoPickerProvider = Provider<PhotoPicker>((ref) => PhotoPicker());
