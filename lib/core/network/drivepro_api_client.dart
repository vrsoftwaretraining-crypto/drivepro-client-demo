import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/provider_config.dart';

typedef AccessTokenProvider = Future<String?> Function();

/// Shared API client for provider-neutral backend modules. The token is obtained
/// from the selected auth provider; no service credentials are shipped in Flutter.
class DriveProApiClient {
  DriveProApiClient({required this.accessToken, http.Client? client})
      : _client = client ?? http.Client();

  final AccessTokenProvider accessToken;
  final http.Client _client;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) => _send('POST', path, body: body);
  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) => _send('PATCH', path, body: body);
  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);
  Future<Map<String, dynamic>> publicGet(String path) => _send('GET', path, authenticated: false);
  Future<Map<String, dynamic>> publicPost(String path, Map<String, dynamic> body) => _send('POST', path, body: body, authenticated: false);

  Future<Map<String, dynamic>> uploadImage(List<int> bytes, {required String purpose}) async {
    final token = await accessToken();
    if (token == null || token.isEmpty) throw StateError('Sign in is required to upload images.');
    final request = http.Request('POST', ProviderConfig.endpoint('/v1/storage/upload-image'))
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'application/octet-stream'
      ..headers['X-Image-Purpose'] = purpose
      ..bodyBytes = bytes;
    final streamed = await _client.send(request).timeout(const Duration(seconds: 90));
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DriveProApiException(response.statusCode, response.body);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    throw StateError('Image upload returned an invalid response.');
  }

  Future<Map<String, dynamic>> _send(String method, String path, {Map<String, dynamic>? body, bool authenticated = true}) async {
    final token = authenticated ? await accessToken() : null;
    if (authenticated && (token == null || token.isEmpty)) throw StateError('Sign in is required to call DrivePro API.');
    final uri = ProviderConfig.endpoint(path);
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    if (authenticated) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final streamed = await _client.send(request).timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DriveProApiException(response.statusCode, response.body);
    }
    if (response.body.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{'data': decoded};
  }

  void close() => _client.close();
}

class DriveProApiException implements Exception {
  const DriveProApiException(this.statusCode, this.responseBody);
  final int statusCode;
  final String responseBody;
  @override
  String toString() => 'DrivePro API error ($statusCode): $responseBody';
}
