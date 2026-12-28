// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/school_location.dart';
import 'auth_providers.dart';
import '../config/provider_config.dart';
import '../services/admin_service.dart';
import '../network/drivepro_api.dart';
import '../network/api_polling_stream.dart';

/// All locations (branches), A-Z.
final locationsProvider = StreamProvider<List<SchoolLocation>>((ref) {
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return Stream<List<SchoolLocation>>.value(const <SchoolLocation>[]);
  if (ProviderConfig.hasApi) {
    if (user.isLocationAdmin) {
      return ApiPollingStream.periodic(() async {
        final row = await DriveProApi.instance.get('/v1/me/location');
        return [SchoolLocation.fromMap('${row['id'] ?? user.locationId}', row)];
      });
    }
    return AdminService.watch('locations', null).map((rows) {
      final list = rows.map((row) => SchoolLocation.fromMap('${row['id'] ?? ''}', row)).toList()..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }
  Query<Map<String, dynamic>> query = ref.watch(firestoreProvider).collection('locations');
  if (user.isLocationAdmin) {
    query = query.where(FieldPath.documentId, isEqualTo: user.locationId);
  }
  return query.snapshots().map((s) {
    final list = s.docs.map((d) => SchoolLocation.fromMap(d.id, d.data())).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  });
});

/// Main admin only: the location currently being worked on. null = all locations.
final activeLocationProvider = StateProvider<String?>((ref) => null);

/// The location every list is limited to. A location admin is always locked to their own location.
/// The main admin gets whatever was picked in the top bar, or null (= everything).
final scopeLocationProvider = Provider<String?>((ref) {
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return null;
  if (user.isLocationAdmin) return user.locationId;
  return ref.watch(activeLocationProvider);
});

/// id -> name lookup for showing location names.
final locationNamesProvider = Provider<Map<String, String>>((ref) {
  final list = ref.watch(locationsProvider).valueOrNull ?? const <SchoolLocation>[];
  return {for (final l in list) l.id: l.name};
});
