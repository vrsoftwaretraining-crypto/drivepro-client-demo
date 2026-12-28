// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_providers.dart';
import '../config/provider_config.dart';
import '../network/drivepro_api.dart';
import '../network/api_polling_stream.dart';

/// The public school profile (name, app name, logo, contact, timings, social links) saved in School Settings.
final schoolProfileProvider = StreamProvider<Map<String, dynamic>>((ref) {
  if (ProviderConfig.hasApi) {
    return ApiPollingStream.periodic(() async {
      final result = await DriveProApi.instance.publicGet('/v1/public/catalog');
      return result['school'] is Map ? Map<String, dynamic>.from(result['school'] as Map) : <String, dynamic>{};
    });
  }
  return ref.watch(firestoreProvider).collection('public_info').doc('school').snapshots().map((d) => d.data() ?? <String, dynamic>{});
});

String _text(Map<String, dynamic>? m, String key) => ((m?[key] as String?) ?? '').trim();

/// Name shown in the title bar of the panels (falls back to "DrivePro").
String appNameOf(Map<String, dynamic>? profile) {
  final app = _text(profile, 'appName');
  if (app.isNotEmpty) return app;
  return 'DrivePro';
}

String schoolNameOf(Map<String, dynamic>? profile) {
  final name = _text(profile, 'name');
  return name.isNotEmpty ? name : 'DrivePro Driving School';
}

String logoUrlOf(Map<String, dynamic>? profile) => _text(profile, 'logoUrl');
