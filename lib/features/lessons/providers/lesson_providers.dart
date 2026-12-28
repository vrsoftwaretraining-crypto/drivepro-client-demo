// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/lesson.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../data/lesson_repository.dart';

final lessonRepositoryProvider = Provider<LessonRepository>((ref) {
  final user = ref.watch(appUserProvider).valueOrNull;
  final locationId = user?.isLocationAdmin == true ? user!.locationId : ref.watch(scopeLocationProvider);
  return LessonRepository(
    ref.watch(firestoreProvider),
    locationId: locationId,
    userId: user?.uid,
    role: user?.role,
  );
});

final lessonsProvider = StreamProvider<List<DrivingLesson>>((ref) {
  return ref.watch(lessonRepositoryProvider).watchLessons();
});
