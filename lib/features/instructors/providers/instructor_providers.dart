// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../../../core/models/instructor.dart';
import '../data/instructor_repository.dart';

final instructorRepositoryProvider = Provider<InstructorRepository>((ref) {
  return InstructorRepository(ref.watch(firestoreProvider), locationId: ref.watch(scopeLocationProvider));
});

final instructorsProvider = StreamProvider<List<Instructor>>((ref) {
  // Wait for the authenticated profile before opening a Firestore query.
  // This prevents a location admin from briefly querying all locations.
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return Stream<List<Instructor>>.value(const <Instructor>[]);
  return ref.watch(instructorRepositoryProvider).watchAll();
});
