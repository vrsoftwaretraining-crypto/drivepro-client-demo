
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../config/provider_config.dart';
import '../network/drivepro_api.dart';

class ProfilePhotoService {
  /// Selects and validates an image.
  /// Returns bytes immediately so the form can show a local preview.
  static Future<Uint8List?> pickImageBytes() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );

    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    final bytes = file.bytes;

    if (bytes == null || bytes.isEmpty) {
      throw StateError('Could not read selected image.');
    }

    if (bytes.length > 5 * 1024 * 1024) {
      throw StateError('Image must be 5 MB or smaller.');
    }

    final ext = (file.extension ?? '').toLowerCase();

    if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
      throw StateError('Choose a JPG, PNG or WEBP image.');
    }

    return bytes;
  }

  /// Uploads already-selected image bytes.
  static Future<String> uploadBytes(
    List<int> bytes, {
    required String folder,
    required String userId,
  }) async {
    if (bytes.isEmpty) {
      throw StateError('No image selected.');
    }

    if (bytes.length > 5 * 1024 * 1024) {
      throw StateError('Image must be 5 MB or smaller.');
    }

    if (!ProviderConfig.hasApi) {
      throw StateError(
        'Image upload requires the DrivePro API. '
        'Please check API configuration.',
      );
    }

    final normalizedFolder = folder.toLowerCase();

    final purpose = normalizedFolder.contains('vehicle')
        ? 'vehicle-image'
        : normalizedFolder.contains('success')
            ? 'success-story'
            : normalizedFolder.contains('logo')
                ? 'school-logo'
                : normalizedFolder.contains('banner')
                    ? 'school-banner'
                    : normalizedFolder.contains('instructor')
                        ? 'instructor-profile'
                        : 'student-profile';

    final response = await DriveProApi.instance.uploadImage(
      bytes,
      purpose: purpose,
    );

    final url = (response['imageUrl'] ?? '').toString();

    if (url.isEmpty || !url.startsWith('https://')) {
      throw StateError('Image service did not return a valid HTTPS URL.');
    }

    return url;
  }

  /// Kept for existing screens that use the original one-step method.
  static Future<String?> pickAndUpload({
    required String folder,
    required String userId,
  }) async {
    final bytes = await pickImageBytes();
    if (bytes == null) return null;

    return uploadBytes(
      bytes,
      folder: folder,
      userId: userId,
    );
  }
}

