import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../config/provider_config.dart';
import '../network/drivepro_api.dart';

class ProfilePhotoService {
  static Future<String?> pickAndUpload(
      {required String folder, required String userId}) async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.image, withData: true);
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty)
      throw StateError('Could not read selected image.');
    if (bytes.length >= 5 * 1024 * 1024)
      throw StateError('Image must be 5 MB or smaller.');
    final ext = (file.extension ?? 'jpg').toLowerCase();
    if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext))
      throw StateError('Choose a JPG, PNG or WEBP image.');
    final contentType = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg'
    };
    if (ProviderConfig.hasApi) {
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
      final result = await DriveProApi.instance.uploadImage(bytes, purpose: purpose);
      final url = (result['imageUrl'] ?? '').toString();
      if (url.isEmpty) throw StateError('Image service did not return a URL.');
      return url;
    }
    final ref = FirebaseStorage.instance
        .ref('profile_photos/$folder/$userId/profile.$ext');
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }
}
