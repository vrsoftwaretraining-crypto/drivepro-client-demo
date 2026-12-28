import 'package:firebase_auth/firebase_auth.dart';
import '../config/provider_config.dart';
import 'drivepro_api_client.dart';

/// Shared authenticated API gateway. Only public Firebase ID tokens are obtained
/// client-side; database/storage/provider credentials remain on the server.
class DriveProApi {
  DriveProApi._();
  static final DriveProApi instance = DriveProApi._();
  late final DriveProApiClient _client = DriveProApiClient(
    accessToken: () => FirebaseAuth.instance.currentUser?.getIdToken(),
  );

  bool get enabled => ProviderConfig.hasApi;
  Future<Map<String, dynamic>> get(String path) => _client.get(path);
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) => _client.post(path, body);
  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) => _client.patch(path, body);
  Future<Map<String, dynamic>> delete(String path) => _client.delete(path);

  Future<List<Map<String, dynamic>>> list(String collection, {int limit = 300}) async {
    final result = await get('/v1/$collection?limit=$limit');
    final raw = result['data'] ?? result['records'] ?? result['items'] ?? result;
    if (raw is List) return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    return const [];
  }
}
