// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception_handler.dart';
import '../../../core/models/student.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';

class StudentRepository {
  StudentRepository(this._firestore, {this.locationId});

  final FirebaseFirestore _firestore;

  /// null = every location (main admin). Otherwise only this location is listed and new records are stamped with it.
  final String? locationId;

  CollectionReference<Map<String, dynamic>> get _students =>
      _firestore.collection('students');

  Stream<List<Student>> watchStudents() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('students', limit: 500);
      final items = rows.where((row) => locationId == null || '${row['locationId'] ?? ''}' == locationId).map((row) => Student.fromMap('${row['id'] ?? ''}', row)).toList();
      items.sort((a,b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      return items;
    });
    final loc = locationId;
    if (loc != null) {
      return _students.where('locationId', isEqualTo: loc).snapshots().map((snapshot) {
        final list = snapshot.docs.map((doc) => Student.fromMap(doc.id, doc.data())).toList();
        list.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
        return list;
      });
    }
    return _students.orderBy('createdAt', descending: true).snapshots().map(
        (snapshot) => snapshot.docs
            .map((doc) => Student.fromMap(doc.id, doc.data()))
            .toList(),);
  }

  Future<void> addStudent(Student student) => AppExceptionHandler.guard(
        'Unable to add student',
        () async {
          if (DriveProApi.instance.enabled) {
            await DriveProApi.instance.post('/v1/students', {'name':student.name.trim(),'phone':student.phone.trim(),'email':student.email.trim(),'course':student.course.trim(),'totalFee':student.totalFee,'paidFee':student.paidFee,'active':student.active,'photoUrl':student.photoUrl.trim(),'locationId':locationId ?? ''});
          } else { await _students.add({...student.toMap(), 'locationId': locationId ?? ''}); }
        },
        tag: 'StudentRepository',
      );

  Future<void> updateStudent(Student student) => AppExceptionHandler.guard(
        'Unable to update student',
        () async {
          if (student.id.isEmpty) {
            throw ArgumentError('Student ID is required for update.');
          }
          if (DriveProApi.instance.enabled) {
            await DriveProApi.instance.patch('/v1/students/${Uri.encodeComponent(student.id)}', {'name':student.name.trim(),'phone':student.phone.trim(),'email':student.email.trim(),'course':student.course.trim(),'totalFee':student.totalFee,'paidFee':student.paidFee,'active':student.active,'photoUrl':student.photoUrl.trim()}); return;
          }
          final batch = _firestore.batch();
          batch.update(_students.doc(student.id), student.toMap());
          batch.set(_firestore.collection('users').doc(student.id), {
            'active': student.active,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          await batch.commit();
        },
        tag: 'StudentRepository',
      );

  Future<void> archiveStudent(String id) => AppExceptionHandler.guard(
        'Unable to archive student',
        () async {
          if (DriveProApi.instance.enabled) { await DriveProApi.instance.patch('/v1/students/${Uri.encodeComponent(id)}', {'active':false}); return; }
          final batch = _firestore.batch();
          batch.update(_students.doc(id), {'active': false, 'updatedAt': FieldValue.serverTimestamp()});
          batch.set(_firestore.collection('users').doc(id), {'active': false, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
          await batch.commit();
        },
        tag: 'StudentRepository',
      );
}
