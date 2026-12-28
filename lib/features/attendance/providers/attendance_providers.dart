// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/attendance.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../data/attendance_repository.dart';

final attendanceRepositoryProvider =
    Provider((ref) {
      final user = ref.watch(appUserProvider).valueOrNull;
      final locationId = user?.isLocationAdmin == true ? user!.locationId : ref.watch(scopeLocationProvider);
      return AttendanceRepository(
        ref.watch(firestoreProvider),
        locationId: locationId,
        userId: user?.uid,
        role: user?.role,
      );
    });
final attendanceProvider = StreamProvider<List<LessonAttendance>>(
    (ref) => ref.watch(attendanceRepositoryProvider).watch(),);
