// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import 'backend.dart';
import 'telephony_provider.dart';
import '../config/provider_config.dart';
import '../network/drivepro_api.dart';
import '../network/drivepro_api_client.dart';

class TelephonySettingsService {
  TelephonySettingsService._();

  static final _ref = Backend.firestore
      .collection('call_automation_settings')
      .doc('global');

  static Map<String, dynamic> defaults() => {
        'provider': TelephonyProvider.normalSim.value,
        'enabled': false,
        'businessNumber': '',
        'schoolName': '',
        'sendMissed': true,
        'sendAnswered': true,
        'missedTemplate':
            'Sorry we missed your call to {school}. Thank you for your interest in our driving classes. We will call you back shortly. - {school}',
        'answeredTemplate':
            'Thank you for calling {school}. Thanks for your interest in our driving classes, we will get back to you soon. - {school}',
        'cooldownMinutes': 30,
      };

  static Future<Map<String, dynamic>> load() async {
    if (ProviderConfig.hasApi) {
      try { final result = await DriveProApi.instance.get('/v1/call_automation_settings/global'); final data = defaults(); data.addAll(result); return data; }
      catch (_) { return defaults(); }
    }
    final snap = await _ref.get();
    final data = defaults();
    if (snap.exists && snap.data() != null) {
      data.addAll(snap.data()!);
    }
    return data;
  }

  static Future<void> save(Map<String, dynamic> values) async {
    if (ProviderConfig.hasApi) {
      final data = defaults()..addAll(values);
      try { await DriveProApi.instance.get('/v1/call_automation_settings/global'); await DriveProApi.instance.patch('/v1/call_automation_settings/global', data); }
      on DriveProApiException catch (error) { if (error.statusCode != 404) rethrow; await DriveProApi.instance.post('/v1/call_automation_settings', {'id':'global', ...data}); }
      return;
    }
    final data = defaults();
    data.addAll(values);
    data['updatedAt'] = FieldValue.serverTimestamp();
    await _ref.set(data, SetOptions(merge: true));
  }

  static String webhookUrl() {
    final projectId = Firebase.app().options.projectId;
    return 'https://asia-south1-$projectId.cloudfunctions.net/callWebhook';
  }
}
