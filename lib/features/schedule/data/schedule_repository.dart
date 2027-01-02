// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/models/schedule_slot.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';
import '../../../core/services/backend.dart';

/// A problem the person can understand and act on (shown as-is in a message).
class ScheduleException implements Exception {
  ScheduleException(this.message);
  final String message;
  @override
  String toString() => message;
}

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) => ScheduleRepository());

/// All scheduling reads and writes. Every screen (admin Schedule module, public website,
/// student portal, instructor portal) uses the same `schedule_slots` data, so a change made by the admin
/// or a booking made by a student shows up everywhere at once.
class ScheduleRepository {
  ScheduleRepository([FirebaseFirestore? db, this.locationId]) : _db = db;

  final FirebaseFirestore? _db;
  FirebaseFirestore get _firestore => _db ?? Backend.firestore;
  final String? locationId;

  CollectionReference<Map<String, dynamic>> get _slots => _firestore.collection('schedule_slots');
  CollectionReference<Map<String, dynamic>> get _bookings => _firestore.collection('slot_bookings');

  static String _stamp(DateTime d) => DateFormat('d MMM, h:mm a').format(d);

  // ------------------------------------------------------------------ reads

  /// Public + student view: every future slot (the screen hides cancelled ones).
  Stream<List<ScheduleSlot>> watchUpcoming() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final result = await DriveProApi.instance.publicGet('/v1/public/schedule-slots');
      final raw = result['data'];
      final rows = raw is List
          ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      final now = DateTime.now();
      final list = rows
          .map((e) => ScheduleSlot.fromMap('${e['id'] ?? ''}', e))
          .where((e) => e.startAt.isAfter(now) && e.status != 'cancelled')
          .toList()
        ..sort((a, b) => a.startAt.compareTo(b.startAt));
      return list;
    });
    return _slots
      .where('startAt', isGreaterThan: Timestamp.now())
      .orderBy('startAt')
      .limit(400)
      .snapshots()
      .map((s) => s.docs.map((d) => ScheduleSlot.fromMap(d.id, d.data())).toList());
  }

  /// Admin view for a date range.
  Stream<List<ScheduleSlot>> watchRange(DateTime from, [DateTime? to]) {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('schedule_slots', limit: 600);
      final list = rows.map((e) => ScheduleSlot.fromMap('${e['id'] ?? ''}', e)).where((e) => !e.startAt.isBefore(from) && (to == null || e.startAt.isBefore(to)) && (locationId == null || e.locationId == locationId)).toList()..sort((a,b) => a.startAt.compareTo(b.startAt));
      return list;
    });
    Query<Map<String, dynamic>> q = _slots.where('startAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from));
    if (locationId != null) q = q.where('locationId', isEqualTo: locationId);
    if (to != null) q = q.where('startAt', isLessThan: Timestamp.fromDate(to));
    return q.orderBy('startAt').limit(600).snapshots().map((s) => s.docs.map((d) => ScheduleSlot.fromMap(d.id, d.data())).toList());
  }

  /// Instructor view: their own slots, soonest first.
  Stream<List<ScheduleSlot>> watchForInstructor(String instructorId) {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('schedule_slots', limit: 600);
      final list = rows.map((e) => ScheduleSlot.fromMap('${e['id'] ?? ''}', e)).where((e) => e.instructorId == instructorId).toList()..sort((a,b) => a.startAt.compareTo(b.startAt));
      return list;
    });
    return _slots.where('instructorId', isEqualTo: instructorId).snapshots().map((s) {
        final list = s.docs.map((d) => ScheduleSlot.fromMap(d.id, d.data())).toList();
        list.sort((a, b) => a.startAt.compareTo(b.startAt));
        return list;
      });
  }

  Stream<List<SlotBooking>> watchBookings() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('slot_bookings', limit: 500);
      final list = rows.map((e) => SlotBooking.fromMap('${e['id'] ?? ''}', e)).where((e) => locationId == null || e.locationId == locationId).toList()..sort((a,b) => b.startAt.compareTo(a.startAt));
      return list;
    });
    Query<Map<String, dynamic>> q = _bookings;
    if (locationId != null) q = q.where('locationId', isEqualTo: locationId);
    return q.orderBy('createdAt', descending: true)
      .limit(300)
      .snapshots()
      .map((s) => s.docs.map((d) => SlotBooking.fromMap(d.id, d.data())).toList());
  }

  Stream<List<SlotBooking>> watchMyBookings(String uid) {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('slot_bookings', limit: 500);
      final list = rows.map((e) => SlotBooking.fromMap('${e['id'] ?? ''}', e)).where((e) => e.studentUserId == uid).toList()..sort((a,b) => b.startAt.compareTo(a.startAt));
      return list;
    });
    return _bookings.where('studentUserId', isEqualTo: uid).snapshots().map((s) {
        final list = s.docs.map((d) => SlotBooking.fromMap(d.id, d.data())).toList();
        list.sort((a, b) => b.startAt.compareTo(a.startAt));
        return list;
      });
  }

  Future<SlotBooking?> getBooking(String id) async {
    if (id.isEmpty) return null;
    if (DriveProApi.instance.enabled) {
      final rows = await DriveProApi.instance.list('slot_bookings', limit: 500);
      for (final row in rows) { if ('${row['id'] ?? ''}' == id) return SlotBooking.fromMap(id, row); }
      return null;
    }
    final snap = await _bookings.doc(id).get();
    final data = snap.data();
    return data == null ? null : SlotBooking.fromMap(snap.id, data);
  }

  // ------------------------------------------------------------------ admin: create / edit

  /// Returns a message when the instructor or the vehicle is already busy at that time, otherwise null.
  Future<String?> findConflict(ScheduleSlot slot, {String ignoreId = ''}) async {
    if (DriveProApi.instance.enabled) {
      final rows = await DriveProApi.instance.list('schedule_slots', limit: 600);
      for (final row in rows) {
        final other = ScheduleSlot.fromMap('${row['id'] ?? ''}', row);
        if (other.id == ignoreId || other.status == 'cancelled') continue;
        final overlap = slot.startAt.isBefore(other.endAt) && other.startAt.isBefore(slot.endAt);
        if (!overlap) continue;
        if (other.instructorId == slot.instructorId) return '${other.instructorName} already has a slot on ${_stamp(other.startAt)}.';
        if (other.vehicleId == slot.vehicleId) return '${other.vehicleName} is already used on ${_stamp(other.startAt)}.';
      }
      return null;
    }
    final dayStart = DateTime(slot.startAt.year, slot.startAt.month, slot.startAt.day);
    final snap = await _slots
        .where('startAt', isGreaterThanOrEqualTo: Timestamp.fromDate(dayStart))
        .where('startAt', isLessThan: Timestamp.fromDate(dayStart.add(const Duration(days: 1))))
        .get();
    for (final d in snap.docs) {
      if (d.id == ignoreId) continue;
      final other = ScheduleSlot.fromMap(d.id, d.data());
      if (other.status == 'cancelled') continue;
      final overlap = slot.startAt.isBefore(other.endAt) && other.startAt.isBefore(slot.endAt);
      if (!overlap) continue;
      if (other.instructorId == slot.instructorId) {
        return '${other.instructorName} already has a slot on ${_stamp(other.startAt)}. Choose another time or instructor.';
      }
      if (other.vehicleId == slot.vehicleId) {
        return '${other.vehicleName} is already used on ${_stamp(other.startAt)}. Choose another time or vehicle.';
      }
    }
    return null;
  }

  Future<void> createSlots(List<ScheduleSlot> slots) async {
    if (DriveProApi.instance.enabled) {
      for (final slot in slots) {
        final map = slot.toMap();
        map['startAt'] = slot.startAt.toIso8601String();
        map['locationId'] = Scope.locationId; map['status'] = 'available'; map['bookingId'] = '';
        await DriveProApi.instance.post('/v1/scheduling/create-slot', map);
      }
      return;
    }
    for (var i = 0; i < slots.length; i += 400) {
      final batch = _firestore.batch();
      for (final s in slots.skip(i).take(400)) {
        batch.set(_slots.doc(), {
          ...s.toMap(),
          'locationId': Scope.locationId,
          'status': 'available',
          'bookingId': '',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  Future<void> updateSlot(ScheduleSlot s) async {
    if (DriveProApi.instance.enabled) {
      final map = s.toMap()..remove('status')..remove('bookingId');
      map['startAt'] = s.startAt.toIso8601String();
      await DriveProApi.instance.patch('/v1/schedule_slots/${Uri.encodeComponent(s.id)}', map); return;
    }
    final map = s.toMap()
      ..remove('status')
      ..remove('bookingId');
    await _slots.doc(s.id).update({...map, 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> deleteSlot(String slotId) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.delete('/v1/schedule_slots/${Uri.encodeComponent(slotId)}'); return; }
    final snap = await _slots.doc(slotId).get();
    if (snap.data()?['status'] == 'booked') {
      throw ScheduleException('This slot is booked. Cancel the booking first.');
    }
    await _slots.doc(slotId).delete();
  }

  /// A cancelled slot can be offered again (if its time has not passed).
  Future<void> reopenSlot(String slotId) async {
    if (DriveProApi.instance.enabled) {
      final rows = await DriveProApi.instance.list('schedule_slots', limit: 600);
      Map<String, dynamic>? row;
      for (final candidate in rows) { if ('${candidate['id'] ?? ''}' == slotId) { row = candidate; break; } }
      if (row == null) throw ScheduleException('Slot not found.');
      final start = DateTime.tryParse('${row['startAt'] ?? ''}');
      if (start == null || !start.isAfter(DateTime.now())) throw ScheduleException('This slot time has already passed.');
      await DriveProApi.instance.patch('/v1/schedule_slots/${Uri.encodeComponent(slotId)}', {'status':'available','bookingId':''}); return;
    }
    final snap = await _slots.doc(slotId).get();
    final data = snap.data();
    if (data == null) throw ScheduleException('Slot not found.');
    final start = (data['startAt'] as Timestamp).toDate();
    if (!start.isAfter(DateTime.now())) throw ScheduleException('This slot time has already passed.');
    await _slots.doc(slotId).update({'status': 'available', 'bookingId': '', 'updatedAt': FieldValue.serverTimestamp()});
  }

  // ------------------------------------------------------------------ admin: bookings

  /// Admin cancels a whole slot. A booking on it is cancelled too.
  Future<void> cancelSlot(String slotId) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.post('/v1/scheduling/cancel-slot', {'slotId':slotId}); return; }
    var lessonId = '';
    await _firestore.runTransaction((tx) async {
      final slotRef = _slots.doc(slotId);
      final slot = await tx.get(slotRef);
      if (!slot.exists) throw ScheduleException('Slot not found.');
      final bookingId = slot.data()!['bookingId'] as String? ?? '';
      Map<String, dynamic>? booking;
      if (bookingId.isNotEmpty) booking = (await tx.get(_bookings.doc(bookingId))).data();
      tx.update(slotRef, {'status': 'cancelled', 'updatedAt': FieldValue.serverTimestamp()});
      if (booking != null && booking['status'] != 'cancelled') {
        lessonId = booking['lessonId'] as String? ?? '';
        tx.update(_bookings.doc(bookingId), {
          'status': 'cancelled',
          'cancelReason': 'Slot cancelled by the school',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
    await _setLessonStatus(lessonId, 'cancelled');
  }

  /// Admin cancels one booking. [reopen] puts the slot back on the website for other students.
  Future<void> cancelBooking(String bookingId, {required bool reopen}) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.post('/v1/scheduling/cancel-booking', {'bookingId':bookingId,'reopen':reopen}); return; }
    var lessonId = '';
    await _firestore.runTransaction((tx) async {
      final bookingRef = _bookings.doc(bookingId);
      final booking = await tx.get(bookingRef);
      final b = booking.data();
      if (b == null) throw ScheduleException('Booking not found.');
      if (b['status'] == 'cancelled') return;
      final slotRef = _slots.doc(b['slotId'] as String? ?? '-');
      final slot = await tx.get(slotRef);
      lessonId = b['lessonId'] as String? ?? '';
      tx.update(bookingRef, {
        'status': 'cancelled',
        'cancelReason': 'Cancelled by the school',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (slot.exists && slot.data()!['bookingId'] == bookingId) {
        final future = ((slot.data()!['startAt'] as Timestamp).toDate()).isAfter(DateTime.now());
        tx.update(slotRef, {
          'status': reopen && future ? 'available' : 'cancelled',
          'bookingId': '',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
    await _setLessonStatus(lessonId, 'cancelled');
  }

  /// Admin confirms a booking. For a registered student this also creates the lesson,
  /// so it appears in Lessons, Attendance and the instructor's schedule.
  Future<void> confirmBooking(String bookingId) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.post('/v1/scheduling/confirm-booking', {'bookingId':bookingId}); return; }
    final bookingRef = _bookings.doc(bookingId);
    final snap = await bookingRef.get();
    final data = snap.data();
    if (data == null) throw ScheduleException('Booking not found.');
    final b = SlotBooking.fromMap(snap.id, data);
    if (b.status != 'pending') return;
    final batch = _firestore.batch();
    var lessonId = '';
    final slotRef = _slots.doc(b.slotId);
    final slotSnap = await slotRef.get();
    final slotData = slotSnap.data();
    if (slotData == null) throw ScheduleException('The requested slot no longer exists.');
    final slotStart = (slotData['startAt'] as Timestamp).toDate();
    if (slotData['status'] != 'available' || !slotStart.isAfter(DateTime.now())) {
      throw ScheduleException('This slot is no longer available. Another booking may already be confirmed.');
    }
    final vehicleId = slotData['vehicleId'] as String? ?? '';
    batch.update(slotRef, {
      'status': 'booked',
      'bookingId': bookingId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (b.studentId.isNotEmpty) {
      final lessonRef = _firestore.collection('lessons').doc();
      lessonId = lessonRef.id;
      batch.set(lessonRef, {
        'studentId': b.studentId,
        'studentName': b.name,
        'studentUserId': b.studentUserId,
        'instructorId': b.instructorId,
        'instructorName': b.instructorName,
        'instructorUserId': b.instructorId,
        'vehicleId': vehicleId,
        'vehicleRegistration': b.vehicleName,
        'startAt': Timestamp.fromDate(b.startAt),
        'durationMinutes': b.durationMinutes,
        'notes': 'Booked slot at ${b.location}',
        'locationId': (slotData['locationId'] as String?) ?? Scope.locationId,
        'status': 'scheduled',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.update(bookingRef, {
      'status': 'confirmed',
      'lessonId': lessonId,
      'confirmedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> completeSlot(String slotId) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.post('/v1/scheduling/complete-slot', {'slotId':slotId}); return; }
    final slot = await _slots.doc(slotId).get();
    final bookingId = slot.data()?['bookingId'] as String? ?? '';
    await _slots.doc(slotId).update({'status': 'completed', 'updatedAt': FieldValue.serverTimestamp()});
    if (bookingId.isNotEmpty) {
      final lessonId = (await _bookings.doc(bookingId).get()).data()?['lessonId'] as String? ?? '';
      await _setLessonStatus(lessonId, 'completed');
    }
  }

  Future<void> _setLessonStatus(String lessonId, String status) async {
    if (lessonId.isEmpty) return;
    try {
      await _firestore.collection('lessons').doc(lessonId).update({'status': status, 'updatedAt': FieldValue.serverTimestamp()});
    } catch (_) {
      // The slot / booking change already succeeded; the lesson can be changed in Lessons.
    }
  }

  // ------------------------------------------------------------------ student / visitor: book

  /// Adds a booking request to the queue. A pending request does NOT change
  /// the public slot to booked; only admin confirmation does that.
  Future<String> book({
    required String slotId,
    required String name,
    required String phone,
    String email = '',
    String notes = '',
    String studentUserId = '',
    String studentId = '',
  }) async {
    if (DriveProApi.instance.enabled) {
      final payload = {
        'slotId': slotId,
        'name': name.trim(),
        'phone': phone.trim(),
        'email': email.trim(),
        'notes': notes.trim(),
        'studentUserId': studentUserId,
        'studentId': studentId,
      };
      final result = studentUserId.trim().isEmpty
          ? await DriveProApi.instance.publicPost('/v1/public/schedule-bookings', payload)
          : await DriveProApi.instance.post('/v1/scheduling/book', payload);
      final id = '${result['id'] ?? result['bookingId'] ?? ''}'.trim();
      if (id.isEmpty) {
        throw ScheduleException('The booking request was not saved. Please try again.');
      }
      return id;
    }
    final slotRef = _slots.doc(slotId);
    final bookingRef = _bookings.doc();
    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(slotRef);
      final d = snap.data();
      if (d == null) throw ScheduleException('This slot is no longer available.');
      final start = (d['startAt'] as Timestamp).toDate();
      if (d['status'] != 'available' || !start.isAfter(DateTime.now())) {
        throw ScheduleException('Sorry, this slot is no longer available. Please choose another slot.');
      }
      tx.set(bookingRef, {
        'slotId': slotId,
        'studentUserId': studentUserId,
        'studentId': studentId,
        'name': name.trim(),
        'phone': phone.trim(),
        'email': email.trim(),
        'notes': notes.trim(),
        'status': 'pending',
        'startAt': d['startAt'],
        'durationMinutes': d['durationMinutes'],
        'location': d['location'],
        'vehicleName': d['vehicleName'],
        'instructorId': d['instructorId'],
        'instructorName': d['instructorName'],
        'courseName': d['courseName'] ?? '',
        'locationId': d['locationId'] ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    return bookingRef.id;
  }
}
