// Developed by @Ramana Code Softwares

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../../../core/services/admin_service.dart';

typedef Rows = List<Map<String, dynamic>>;

/// Raw records limited to the location the user is working in (all locations for the main admin).
Stream<Rows> _scopedRows(Ref ref, String collection) {
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return Stream<Rows>.value(const <Map<String, dynamic>>[]);
  return AdminService.watch(collection, ref.watch(scopeLocationProvider));
}

final rawStudentsProvider = StreamProvider<Rows>((ref) => _scopedRows(ref, 'students'));
final rawInstructorsProvider = StreamProvider<Rows>((ref) => _scopedRows(ref, 'instructors'));
final rawPaymentsProvider = StreamProvider<Rows>((ref) => _scopedRows(ref, 'payments'));
final expensesProvider = StreamProvider<Rows>((ref) => _scopedRows(ref, 'expenses'));
final payoutsProvider = StreamProvider<Rows>((ref) => _scopedRows(ref, 'instructor_payouts'));

/// Lessons are also protected by the admin rule, so wait for the profile before reading them.
final rawLessonsProvider = StreamProvider<Rows>((ref) => _scopedRows(ref, 'lessons'));
