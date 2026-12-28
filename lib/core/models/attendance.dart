// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';

class LessonAttendance {
  const LessonAttendance({
    required this.id,
    required this.lessonId,
    required this.studentId,
    required this.studentName,
    required this.instructorName,
    required this.lessonAt,
    required this.status,
    this.notes = '',
    this.studentUserId = '',
    this.instructorUserId = '',
    this.locationId = '',
    this.attendanceType = 'student',
    this.subjectUserId = '',
    this.subjectName = '',
    this.markedByUserId = '',
    this.markedByRole = '',
  });

  final String id;
  final String lessonId;
  final String studentId;
  final String studentName;
  final String instructorName;
  final String status;
  final String notes;
  final String studentUserId;
  final String instructorUserId;
  final String locationId;
  final String attendanceType;
  final String subjectUserId;
  final String subjectName;
  final String markedByUserId;
  final String markedByRole;
  final DateTime lessonAt;

  factory LessonAttendance.fromMap(String id, Map<String, dynamic> map) {
    return LessonAttendance(
      id: id,
      lessonId: map['lessonId'] as String? ?? '',
      studentId: map['studentId'] as String? ?? '',
      studentName: map['studentName'] as String? ?? '',
      instructorName: map['instructorName'] as String? ?? '',
      lessonAt: map['lessonAt'] is Timestamp ? (map['lessonAt'] as Timestamp).toDate() : DateTime.tryParse('${map['lessonAt'] ?? ''}') ?? DateTime.now(),
      status: map['status'] as String? ?? 'present',
      notes: map['notes'] as String? ?? '',
      studentUserId: map['studentUserId'] as String? ?? '',
      instructorUserId: map['instructorUserId'] as String? ?? '',
      locationId: map['locationId'] as String? ?? '',
      // Old records were student attendance and did not have attendanceType.
      attendanceType: map['attendanceType'] as String? ?? 'student',
      subjectUserId: map['subjectUserId'] as String? ?? '',
      subjectName: map['subjectName'] as String? ?? '',
      markedByUserId: map['markedByUserId'] as String? ?? '',
      markedByRole: map['markedByRole'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'lessonId': lessonId,
        'studentId': studentId,
        'studentName': studentName,
        'instructorName': instructorName,
        'lessonAt': Timestamp.fromDate(lessonAt),
        'status': status,
        'notes': notes.trim(),
        'studentUserId': studentUserId,
        'instructorUserId': instructorUserId,
        'locationId': locationId,
        'attendanceType': attendanceType,
        'subjectUserId': subjectUserId,
        'subjectName': subjectName,
        'markedByUserId': markedByUserId,
        'markedByRole': markedByRole,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}
