// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/models/lesson.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/config/provider_config.dart';
import 'dart:async';

class LessonRepository {
  LessonRepository(this._db, {this.locationId, this.userId, this.role});

  final FirebaseFirestore _db;
  final String? locationId;
  final String? userId;
  final String? role;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _db.collection('lessons');

  Stream<List<DrivingLesson>> watchLessons() {
    if (ProviderConfig.hasApi) {
      return Stream.periodic(const Duration(seconds: 20))
          .asyncMap((_) => _loadApiLessons()).startWithFuture(_loadApiLessons());
    }
    Query<Map<String, dynamic>> q = _collection;
    if (role == 'instructor' && userId != null) {
      q = q.where('instructorId', isEqualTo: userId);
    } else if (role == 'student' && userId != null) {
      q = q.where('studentUserId', isEqualTo: userId);
    } else if (locationId != null && locationId!.isNotEmpty) {
      q = q.where('locationId', isEqualTo: locationId);
    }
    return q.snapshots().map((snapshot) {
      final lessons = snapshot.docs
          .map((doc) => DrivingLesson.fromMap(doc.id, doc.data()))
          .toList();
      lessons.sort((a, b) => a.startAt.compareTo(b.startAt));
      return lessons;
    });
  }

  Future<List<DrivingLesson>> _loadApiLessons() async {
    final rows = await DriveProApi.instance.list('lessons');
    final lessons = rows.map((row) {
      final data = Map<String, dynamic>.from((row['data'] as Map?) ?? row);
      return DrivingLesson.fromMap(
        (row['id'] ?? data['id'] ?? '').toString(), data,
      );
    }).where((lesson) {
      if (role == 'instructor' && userId != null) return lesson.instructorUserId == userId || lesson.instructorId == userId;
      if (role == 'student' && userId != null) return lesson.studentUserId == userId || lesson.studentId == userId;
      if (locationId != null && locationId!.isNotEmpty) return lesson.locationId == locationId;
      return true;
    }).toList()..sort((a, b) => a.startAt.compareTo(b.startAt));
    return lessons;
  }

  Future<void> add(DrivingLesson lesson) async {
    if (ProviderConfig.hasApi) {
      final payload = lesson.toApiMap()..['locationId'] = lesson.locationId.isNotEmpty ? lesson.locationId : (locationId ?? '');
      await DriveProApi.instance.post('/v1/lessons', payload);
      return;
    }
    final batch = _db.batch();
    batch.set(_collection.doc(), {
      ...lesson.toMap(),
      'locationId': lesson.locationId.isNotEmpty ? lesson.locationId : (locationId ?? ''),
      'createdAt': FieldValue.serverTimestamp(),
    });
    // Show the lesson as BOOKED on the public slot board too.
    if (lesson.instructorId.isNotEmpty) {
      final ms = lesson.startAt.toUtc().millisecondsSinceEpoch;
      final data = {
        'instructorId': lesson.instructorId,
        'vehicleId': lesson.vehicleId,
        'startAt': Timestamp.fromDate(lesson.startAt),
        'durationMinutes': lesson.durationMinutes,
        'status': 'booked',
        'source': 'lesson',
      };
      batch.set(_db.collection('booking_slots').doc('${lesson.instructorId}_$ms'),
          {...data, 'kind': 'instructor'});
      if (lesson.vehicleId.isNotEmpty) {
        batch.set(_db.collection('booking_slots').doc('v_${lesson.vehicleId}_$ms'),
            {...data, 'kind': 'vehicle'});
      }
    }
    await batch.commit();
  }

  Future<void> updateStatus(String id, String status) async {
    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.patch('/v1/lessons/$id', {'status': status});
      return;
    }
    final lessonRef = _collection.doc(id);
    final snapshot = await lessonRef.get();
    if (!snapshot.exists) throw StateError('Lesson was not found.');
    final data = snapshot.data()!;
    final batch = _db.batch();
    batch.update(lessonRef, {
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    // A cancelled lesson must release both resources so the public slot board
    // can offer the time again. Completed lessons remain historical records.
    if (status == 'cancelled') {
      final startAt = (data['startAt'] as Timestamp?)?.toDate();
      final instructorId = data['instructorId'] as String? ?? '';
      final vehicleId = data['vehicleId'] as String? ?? '';
      if (startAt != null) {
        final milliseconds = startAt.toUtc().millisecondsSinceEpoch;
        if (instructorId.isNotEmpty) {
          batch.delete(_db.collection('booking_slots').doc('${instructorId}_$milliseconds'));
        }
        if (vehicleId.isNotEmpty) {
          batch.delete(_db.collection('booking_slots').doc('v_${vehicleId}_$milliseconds'));
        }
      }
    }
    await batch.commit();
  }
}

extension _StreamStartWithFuture<T> on Stream<T> {
  Stream<T> startWithFuture(Future<T> first) async* {
    yield await first;
    yield* this;
  }
}
