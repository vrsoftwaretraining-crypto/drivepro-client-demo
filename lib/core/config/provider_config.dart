/// Public client configuration only. Never place API secrets in dart-define values.
/// The app uses one backend API contract; backend provider selection is server-side.
class ProviderConfig {
  ProviderConfig._();
  static const String apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String authProvider = String.fromEnvironment('AUTH_PROVIDER', defaultValue: 'firebase');
  /// Set REQUIRE_API=true in release builds so a missing API_BASE_URL fails fast
  /// instead of silently falling back to direct Firestore/Storage access.
  static const bool requireApi = bool.fromEnvironment('REQUIRE_API', defaultValue: false);
  static bool get hasApi {
    final configured = apiBaseUrl.trim().isNotEmpty;
    if (requireApi && !configured) {
      throw StateError('This production build requires API_BASE_URL. Configure the Render API URL and rebuild.');
    }
    return configured;
  }

  static Uri endpoint(String path) {
    if (!hasApi) throw StateError('API_BASE_URL was not supplied at build time.');
    final base = apiBaseUrl.endsWith('/') ? apiBaseUrl.substring(0, apiBaseUrl.length - 1) : apiBaseUrl;
    return Uri.parse('$base/${path.startsWith('/') ? path.substring(1) : path}');
  }
}
