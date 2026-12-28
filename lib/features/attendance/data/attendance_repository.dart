// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception_handler.dart';
import '../../../core/models/attendance.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';

class AttendanceRepository {
  AttendanceRepository(this.db, {this.locationId, this.userId, this.role});

  final FirebaseFirestore db;
  final String? locationId;
  final String? userId;
  final String? role;

  Stream<List<LessonAttendance>> watch() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('attendance', limit: 500);
      final filtered = rows.where((e) {
        if (role == 'instructor' && userId != null) return '${e['instructorUserId'] ?? e['instructorUid'] ?? ''}' == userId;
        if (role == 'student' && userId != null) return '${e['studentUserId'] ?? ''}' == userId;
        return locationId == null || '${e['locationId'] ?? ''}' == locationId;
      }).map((e) => LessonAttendance.fromMap('${e['id'] ?? ''}', e)).toList()..sort((a,b) => b.lessonAt.compareTo(a.lessonAt));
      return filtered;
    });
    Query<Map<String, dynamic>> q = db.collection('attendance');
    if (role == 'instructor' && userId != null) {
      q = q.where('instructorUserId', isEqualTo: userId);
    } else if (role == 'student' && userId != null) {
      q = q.where('studentUserId', isEqualTo: userId);
    } else if (locationId != null && locationId!.isNotEmpty) {
      q = q.where('locationId', isEqualTo: locationId);
    }
    return q.snapshots().map((snapshot) {
      final items = snapshot.docs
          .map((doc) => LessonAttendance.fromMap(doc.id, doc.data()))
          .toList();
      items.sort((a, b) => b.lessonAt.compareTo(a.lessonAt));
      return items;
    });
  }

  /// Student attendance keeps the historical document ID (lessonId) so old
  /// attendance rows remain compatible. Instructor attendance is a separate
  /// document `${lessonId}__instructor`.
  Future<void> save(LessonAttendance item, {required bool canEdit}) =>
      AppExceptionHandler.guard(
        'Unable to save attendance',
        () async {
          if (DriveProApi.instance.enabled) {
            final payload = {'id':item.id,'lessonId':item.lessonId,'studentId':item.studentId,'studentName':item.studentName,'instructorName':item.instructorName,'lessonAt':item.lessonAt.toIso8601String(),'status':item.status,'notes':item.notes.trim(),'studentUserId':item.studentUserId,'instructorUserId':item.instructorUserId,'locationId':item.locationId.isNotEmpty ? item.locationId : (locationId ?? ''),'attendanceType':item.attendanceType,'subjectUserId':item.subjectUserId,'subjectName':item.subjectName,'markedByUserId':item.markedByUserId,'markedByRole':item.markedByRole};
            if (canEdit) { await DriveProApi.instance.patch('/v1/attendance/${Uri.encodeComponent(item.id)}', payload); }
            else { await DriveProApi.instance.post('/v1/attendance', payload); }
            return;
          }
          final ref = db.collection('attendance').doc(item.id);
          await db.runTransaction((transaction) async {
            final existing = await transaction.get(ref);
            if (existing.exists && !canEdit) {
              throw StateError('Attendance has already been recorded. Ask an administrator to change it.');
            }
            final payload = <String, dynamic>{
              ...item.toMap(),
              'locationId': item.locationId.isNotEmpty
                  ? item.locationId
                  : (locationId ?? ''),
            };
            if (!existing.exists) {
              payload['createdAt'] = FieldValue.serverTimestamp();
            }
            transaction.set(ref, payload, SetOptions(merge: true));
          });
        },
        tag: 'AttendanceRepository',
      );
}
