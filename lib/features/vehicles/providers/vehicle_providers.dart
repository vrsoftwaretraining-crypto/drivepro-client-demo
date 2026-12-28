// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/vehicle.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../data/vehicle_repository.dart';

final vehicleRepositoryProvider = Provider<VehicleRepository>((ref) {
  return VehicleRepository(ref.watch(firestoreProvider), locationId: ref.watch(scopeLocationProvider));
});

final vehiclesProvider = StreamProvider<List<SchoolVehicle>>((ref) {
  // Wait for the authenticated profile before opening a scoped query.
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return Stream<List<SchoolVehicle>>.value(const <SchoolVehicle>[]);
  return ref.watch(vehicleRepositoryProvider).watchAll();
});
