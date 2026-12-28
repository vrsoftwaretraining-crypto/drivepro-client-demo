// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../data/student_repository.dart';
import '../../../core/models/student.dart';

final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  return StudentRepository(ref.watch(firestoreProvider), locationId: ref.watch(scopeLocationProvider));
});

final studentsProvider = StreamProvider<List<Student>>((ref) {
  // Do not start an unscoped Firestore query while the signed-in profile is
  // still loading. A location admin must never issue the temporary
  // all-locations query because Firestore rules correctly reject it.
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return Stream<List<Student>>.value(const <Student>[]);
  return ref.watch(studentRepositoryProvider).watchStudents();
});
