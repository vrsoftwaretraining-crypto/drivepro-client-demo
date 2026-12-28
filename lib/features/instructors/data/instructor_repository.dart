// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/models/instructor.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';

class InstructorRepository {
  InstructorRepository(this._db, {this.locationId});

  final FirebaseFirestore _db;

  /// null = every location (main admin).
  final String? locationId;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _db.collection('instructors');

  Stream<List<Instructor>> watchAll() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('instructors', limit: 500);
      final list = rows.where((row) => locationId == null || '${row['locationId'] ?? ''}' == locationId).map((row) => Instructor.fromMap('${row['id'] ?? ''}', row)).toList()..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
    final loc = locationId;
    if (loc != null) {
      return _collection.where('locationId', isEqualTo: loc).snapshots().map((snapshot) {
        final list = snapshot.docs.map((doc) => Instructor.fromMap(doc.id, doc.data())).toList();
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return list;
      });
    }
    return _collection.orderBy('name').snapshots().map((snapshot) =>
        snapshot.docs.map((doc) => Instructor.fromMap(doc.id, doc.data())).toList(),);
  }


  Map<String, dynamic> _apiMap(Instructor i) => {
    'name': i.name.trim(), 'phone': i.phone.trim(), 'email': i.email.trim(),
    'licenseNumber': i.licenseNumber.trim(), 'photoUrl': i.photoUrl.trim(), 'bio': i.bio.trim(),
    'experienceYears': i.experienceYears, 'studentsTrained': i.studentsTrained,
    'achievements': i.achievements.trim(), 'assignedVehicleId': i.assignedVehicleId.trim(),
    'workingDays': i.workingDays, 'workingHours': i.workingHours.trim(), 'active': i.active,
  };

  Map<String, dynamic> _public(Instructor i) => {
        'name': i.name.trim(),
        'photoUrl': i.photoUrl.trim(),
        'bio': i.bio.trim(),
        'experienceYears': i.experienceYears,
        'studentsTrained': i.studentsTrained,
        'achievements': i.achievements.trim(),
        'assignedVehicleId': i.assignedVehicleId.trim(),
        'workingDays': i.workingDays,
        'workingHours': i.workingHours.trim(),
        'active': i.active,
      };

  Future<void> add(Instructor instructor) async {
    if (DriveProApi.instance.enabled) {
      await DriveProApi.instance.post('/v1/instructors', {..._apiMap(instructor), 'locationId': locationId ?? ''}); return;
    }
    final ref = _collection.doc();
    final batch = _db.batch();
    batch.set(ref, {
      ...instructor.toMap(),
      'locationId': locationId ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('public_instructors').doc(ref.id), _public(instructor));
    await batch.commit();
  }

  Future<void> update(Instructor instructor) async {
    if (instructor.id.isEmpty) {
      throw ArgumentError('Instructor ID is required.');
    }
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.patch('/v1/instructors/${Uri.encodeComponent(instructor.id)}', _apiMap(instructor)); return; }
    final batch = _db.batch();
    batch.update(_collection.doc(instructor.id), instructor.toMap());
    batch.set(_db.collection('users').doc(instructor.id), {'active': instructor.active, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    batch.set(_db.collection('public_instructors').doc(instructor.id),
        _public(instructor), SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> archive(String id) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.patch('/v1/instructors/${Uri.encodeComponent(id)}', {'active':false}); return; }
    final batch = _db.batch();
    batch.update(_collection.doc(id), {
      'active': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('public_instructors').doc(id), {'active': false}, SetOptions(merge: true));
    batch.set(_db.collection('users').doc(id), {'active': false, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    await batch.commit();
  }
}
