// Developed by @Ramana Code Softwares
//
// Account and school-management workflows use the production Firebase Auth and Firestore project.

import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'backend.dart';
import '../config/provider_config.dart';
import '../network/drivepro_api.dart';

class SchoolException implements Exception {
  SchoolException(this.message);
  final String message;
  @override
  String toString() => message;
}

class NewAccount {
  const NewAccount(this.uid, this.email, this.temporaryPassword);
  final String uid;
  final String email;
  final String temporaryPassword;
}

/// Result of a successful security-question check.
class RecoveredPassword {
  const RecoveredPassword(this.email, this.password);
  final String email;

  /// The saved password, or null when this account has no recoverable copy
  /// (security questions saved before this feature existed).
  final String? password;
}

class SchoolService {
  SchoolService._();

  /// Password every new member gets until the admin changes it in Locations & Team. The member must
  /// replace it (and save security questions) at the first login.
  static const fallbackMemberPassword = 'DrivePro@123';

  static FirebaseFirestore get _db => Backend.firestore;

  // ---------------------------------------------------------------- slots

  static String slotId(String resourceId, DateTime startUtc) =>
      '${resourceId}_${startUtc.millisecondsSinceEpoch}';
  static String vehicleSlotId(String vehicleId, DateTime startUtc) =>
      'v_${vehicleId}_${startUtc.millisecondsSinceEpoch}';

  static bool _blocks(DocumentSnapshot<Map<String, dynamic>> d, {String? ignoreRequestId}) {
    if (!d.exists) return false;
    final data = d.data()!;
    if (ignoreRequestId != null && data['bookingRequestId'] == ignoreRequestId) {
      return false;
    }
    // In the free/Spark queue model only an ADMIN-CONFIRMED booking blocks
    // the slot. Public booking requests never create a temporary slot hold.
    return data['status'] == 'booked';
  }

  /// Live list of actually booked slots. Pending/cancelled public requests do
  /// not block availability. A public-booking slot is considered real only
  /// when its booking request is confirmed by an admin. Lesson-created slots
  /// (which have no bookingRequestId) remain valid booked slots.
  static Stream<List<Map<String, dynamic>>> watchOccupied() {
    if (ProviderConfig.hasApi) {
      Future<List<Map<String, dynamic>>> load() async {
       final data = await DriveProApi.instance.publicGet('/v1/public/occupied');
        final raw = data['occupied'];
        if (raw is! List) return <Map<String, dynamic>>[];
        return parseOccupied(raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
      }
      return Stream<List<Map<String, dynamic>>>.fromFuture(load());
    }
    return _db
        .collection('booking_slots')
        .where('startAt',
            isGreaterThanOrEqualTo:
                Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 1))))
        .snapshots()
        .asyncMap((snapshot) async {
      final confirmed = await _db
          .collection('booking_requests')
          .where('status', isEqualTo: 'confirmed')
          .get();
      final confirmedIds = confirmed.docs.map((d) => d.id).toSet();
      return parseOccupied(
        snapshot.docs.map((d) => d.data()),
        confirmedRequestIds: confirmedIds,
      );
    });
  }

  static List<Map<String, dynamic>> parseOccupied(Iterable<Map<String, dynamic>> docs, {Set<String>? confirmedRequestIds}) {
    final out = <Map<String, dynamic>>[];
    for (final d in docs) {
      final rawStart = d['startAt'];
      final start = rawStart is Timestamp ? rawStart.toDate() : DateTime.tryParse(rawStart?.toString() ?? '');
      if (start == null || d['status'] != 'booked') continue;
      final requestId = (d['bookingRequestId'] as String?)?.trim() ?? '';
      final source = (d['source'] as String?)?.trim() ?? '';
      if (d.containsKey('confirmed') && d['confirmed'] != true && source != 'lesson') continue;
      if (requestId.isNotEmpty && d['confirmed'] != true && (confirmedRequestIds == null || !confirmedRequestIds.contains(requestId))) continue;
      if (requestId.isEmpty && source != 'lesson' && d['confirmed'] != true) continue;
      out.add({'instructorId':d['instructorId'] ?? '', 'vehicleId':d['vehicleId'] ?? '', 'startAt':start.toUtc().toIso8601String(), 'durationMinutes':(d['durationMinutes'] as num?)?.toInt() ?? 60, 'status':'booked'});
    }
    return out;
  }

  /// Public booking request. Multiple customers may request the same slot.
  /// The request is only a queue entry; the slot becomes BOOKED after admin
  /// confirms the customer/payment. This requires no Cloud Function or Blaze plan.
  static Future<String> submitBooking({
    required String name,
    required String phone,
    required String email,
    required String pickupAddress,
    required String course,
    required String instructorId,
    required String instructorName,
    required String vehicleId,
    required String vehicleRegistration,
    required DateTime startUtc,
    required int minutes,
    bool anyInstructor = false,
  }) async {
    if (ProviderConfig.hasApi) {
      final result = await DriveProApi.instance.publicPost('/v1/public/booking-requests', {'name':name.trim(),'phone':phone.trim(),'email':email.trim().toLowerCase(),'pickupAddress':pickupAddress.trim(),'course':course,'instructorId':instructorId,'instructorName':instructorName,'vehicleId':vehicleId,'vehicleRegistration':vehicleRegistration,'anyInstructor':anyInstructor,'startAt':startUtc.toUtc().toIso8601String(),'durationMinutes':minutes});
      return '${result['id'] ?? ''}';
    }
    final reqRef = _db.collection('booking_requests').doc();
    try {
      await reqRef.set({
        'name': name.trim(),
        'phone': phone.trim(),
        'email': email.trim().toLowerCase(),
        'pickupAddress': pickupAddress.trim(),
        'course': course,
        'instructorId': instructorId,
        'instructorName': instructorName,
        'vehicleId': vehicleId,
        'vehicleRegistration': vehicleRegistration,
        'anyInstructor': anyInstructor,
        'startAt': Timestamp.fromDate(startUtc),
        'durationMinutes': minutes,
        'status': 'pending_admin_contact',
        'paymentStatus': 'unpaid',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw SchoolException(e.message ?? 'Could not submit the booking request.');
    }
    return reqRef.id;
  }

  static Future<void> submitEnquiry({
    required String name,
    required String phone,
    String message = '',
    String instructorId = '',
    String instructorName = '',
    String slotLabel = '',
  }) async {
    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.publicPost('/v1/public/enquiries', {'name':name.trim(),'phone':phone.trim(),'message':message.trim(),'instructorId':instructorId,'instructorName':instructorName,'slotLabel':slotLabel}); return;
    }
    await _db.collection('call_enquiries').add({
      'source': 'web_enquiry',
      'callerName': name.trim(),
      'phoneNumber': phone.trim(),
      'callStatus': 'web enquiry',
      'smsStatus': 'not applicable',
      'instructorId': instructorId,
      'instructorName': instructorName,
      'slotLabel': slotLabel,
      'message': message.trim(),
      'followUpStatus': 'pending',
      'receivedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Admin: cancel a pending public request. Because pending requests never
  /// reserve a slot in the free/Spark queue model, cancelling simply removes
  /// that request from the queue and leaves the slot available.
  static Future<void> cancelBookingRequest(String requestId) async {
    if (ProviderConfig.hasApi) { await DriveProApi.instance.patch('/v1/booking_requests/${Uri.encodeComponent(requestId)}', {'status':'cancelled','cancelReason':'Cancelled by the school'}); return; }
    final adminUid = Backend.auth.currentUser?.uid;
    if (adminUid == null) throw SchoolException('Sign in as admin first.');
    final ref = _db.collection('booking_requests').doc(requestId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw SchoolException('Booking request not found.');
      final data = snap.data()!;
      final status = data['status'] as String? ?? '';
      if (status == 'confirmed') {
        throw SchoolException('This request is already booked. Use the booking cancellation option for the confirmed booking.');
      }
      if (status == 'cancelled') return;
      tx.update(ref, {
        'status': 'cancelled',
        'cancelledBy': adminUid,
        'cancelledAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Admin: confirm payment, (re)assign the slot, mark it BOOKED, activate student.
  static Future<void> confirmBooking({
    required String requestId,
    required double amount,
    required String instructorId,
    required String instructorName,
    required String vehicleId,
    required String vehicleRegistration,
    required DateTime startUtc,
    required int minutes,
    String method = 'manual',
    String reference = '',
  }) async {
    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.post('/v1/admin/booking-requests/${Uri.encodeComponent(requestId)}/confirm', {'amount':amount,'instructorId':instructorId,'instructorName':instructorName,'vehicleId':vehicleId,'vehicleRegistration':vehicleRegistration,'startAt':startUtc.toUtc().toIso8601String(),'minutes':minutes,'method':method,'reference':reference});
      return;
    }
    final adminUid = Backend.auth.currentUser?.uid;
    if (adminUid == null) throw SchoolException('Sign in as admin first.');
    final reqRef = _db.collection('booking_requests').doc(requestId);
    final newSlot = _db.collection('booking_slots').doc(slotId(instructorId, startUtc));
    final newVeh = _db.collection('booking_slots').doc(vehicleSlotId(vehicleId, startUtc));
    try {
      await _db.runTransaction((tx) async {
        final reqSnap = await tx.get(reqRef);
        if (!reqSnap.exists) throw SchoolException('Booking request not found.');
        final req = reqSnap.data()!;
        final studentUid = req['studentUserId'] as String? ?? '';
        if (studentUid.isEmpty) {
          throw SchoolException('Create the student account before confirming payment.');
        }
        final requestStatus = req['status'] as String? ?? '';
        if (requestStatus == 'confirmed') {
          throw SchoolException('This request is already confirmed.');
        }
        if (requestStatus != 'pending_admin_contact' &&
            requestStatus != 'registration_created_pending_payment') {
          throw SchoolException('This booking request is no longer pending and cannot be confirmed.');
        }
        final a = await tx.get(newSlot);
        final b = await tx.get(newVeh);
        if (_blocks(a, ignoreRequestId: requestId) ||
            _blocks(b, ignoreRequestId: requestId)) {
          throw SchoolException('That slot is already booked by someone else. Pick another slot.');
        }
        // Free the originally requested slot if admin moved the student.
        final oldSlot = req['slotId'] as String? ?? '';
        final oldVeh = req['vehicleSlotId'] as String? ?? '';
        if (oldSlot.isNotEmpty && oldSlot != newSlot.id) {
          tx.delete(_db.collection('booking_slots').doc(oldSlot));
        }
        if (oldVeh.isNotEmpty && oldVeh != newVeh.id) {
          tx.delete(_db.collection('booking_slots').doc(oldVeh));
        }
        final booked = {
          'instructorId': instructorId,
          'vehicleId': vehicleId,
          'startAt': Timestamp.fromDate(startUtc),
          'durationMinutes': minutes,
          'status': 'booked',
          'bookingRequestId': requestId,
          'studentUserId': studentUid,
        };
        tx.set(newSlot, {...booked, 'kind': 'instructor'});
        tx.set(newVeh, {...booked, 'kind': 'vehicle'});
        tx.update(reqRef, {
          'status': 'confirmed',
          'paymentStatus': 'paid',
          'paidAmount': amount,
          'instructorId': instructorId,
          'instructorName': instructorName,
          'vehicleId': vehicleId,
          'vehicleRegistration': vehicleRegistration,
          'slotId': newSlot.id,
          'vehicleSlotId': newVeh.id,
          'startAt': Timestamp.fromDate(startUtc),
          'durationMinutes': minutes,
          'paymentConfirmedBy': adminUid,
          'paymentConfirmedAt': FieldValue.serverTimestamp(),
          'confirmedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(_db.collection('users').doc(studentUid), {
          'active': true,
          'paymentStatus': 'paid',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(_db.collection('students').doc(studentUid), {
          'active': true,
          'paidFee': amount,
          'assignedInstructorId': instructorId,
          'assignedInstructorName': instructorName,
          'assignedVehicleId': vehicleId,
          'assignedVehicleRegistration': vehicleRegistration,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(_db.collection('lessons').doc(), {
          'studentId': studentUid,
          'studentUserId': studentUid,
          'studentName': req['name'] ?? '',
          'instructorId': instructorId,
          'instructorUserId': instructorId,
          'instructorName': instructorName,
          'vehicleId': vehicleId,
          'vehicleRegistration': vehicleRegistration,
          'startAt': Timestamp.fromDate(startUtc),
          'durationMinutes': minutes,
          'notes': 'Initial lesson created from confirmed booking.',
          'locationId': Scope.locationId,
          'status': 'scheduled',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(_db.collection('payments').doc(), {
          'studentId': studentUid,
          'studentUserId': studentUid,
          'studentName': req['name'] ?? '',
          'locationId': Scope.locationId,
          'amount': amount,
          'method': method,
          'reference': reference,
          'status': 'paid',
          'paidAt': Timestamp.now(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (e) {
      throw SchoolException(e.message ?? e.code);
    }
  }

  /// Admin: copies existing instructors/vehicles into the public mirrors, so
  /// records saved before this update appear on the public slot board.
  static Future<int> syncPublicCatalog() async {
    if (ProviderConfig.hasApi) {
      final instructors = await DriveProApi.instance.list('instructors', limit: 500);
      final vehicles = await DriveProApi.instance.list('vehicles', limit: 500);
      return instructors.length + vehicles.length;
    }
    final instructors = await _db.collection('instructors').get();
    final vehicles = await _db.collection('vehicles').get();
    final batch = _db.batch();
    for (final d in instructors.docs) {
      final m = d.data();
      batch.set(_db.collection('public_instructors').doc(d.id), {
        'name': m['name'] ?? '',
        'photoUrl': m['photoUrl'] ?? '',
        'bio': m['bio'] ?? '',
        'experienceYears': m['experienceYears'] ?? 0,
        'studentsTrained': m['studentsTrained'] ?? 0,
        'achievements': m['achievements'] ?? '',
        'assignedVehicleId': m['assignedVehicleId'] ?? '',
        'workingDays': m['workingDays'] ?? <String>[],
        'workingHours': m['workingHours'] ?? '',
        'active': m['active'] ?? true,
      });
    }
    for (final d in vehicles.docs) {
      final m = d.data();
      batch.set(_db.collection('public_vehicles').doc(d.id), {
        'registrationNumber': m['registrationNumber'] ?? '',
        'makeModel': m['makeModel'] ?? '',
        'transmission': m['transmission'] ?? '',
        'fuelType': m['fuelType'] ?? '',
        'photoUrl': m['photoUrl'] ?? '',
        'active': m['active'] ?? true,
      });
    }
    await batch.commit();
    return instructors.size + vehicles.size;
  }

  // ------------------------------------------------------------- accounts

  static Future<FirebaseApp> _secondaryApp() async {
    try {
      return Firebase.app('secondary');
    } catch (_) {
      final app = await Firebase.initializeApp(
        name: 'secondary',
        options: Firebase.app().options,
      );
      return app;
    }
  }

  /// The default password for new members: the admin's setting, or [fallbackMemberPassword].
  static Future<String> defaultPassword() async {
    if (ProviderConfig.hasApi) {
      try { final saved = await DriveProApi.instance.get('/v1/school_settings/security'); final password = (saved['defaultMemberPassword'] as String? ?? '').trim(); if (password.length >= 8) return password; } catch (_) {}
      return fallbackMemberPassword;
    }
    try {
      final snap = await _db.collection('school_settings').doc('security').get();
      final saved = (snap.data()?['defaultMemberPassword'] as String?)?.trim() ?? '';
      if (saved.length >= 6) return saved;
    } catch (_) {
      // settings not readable: use the built-in default
    }
    return fallbackMemberPassword;
  }

  static Future<void> saveDefaultPassword(String password) async {
    final p = password.trim();
    if (p.length < 6) throw SchoolException('The default password needs at least 6 characters.');
    if (ProviderConfig.hasApi) { await DriveProApi.instance.patch('/v1/school_settings/security', {'defaultMemberPassword':p}); return; }
    await _db.collection('school_settings').doc('security').set({
      'defaultMemberPassword': p,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Second Firebase app used to create logins without signing the admin out.
  static Future<FirebaseApp> secondaryApp() => _secondaryApp();

  /// Admin creates a login (admin / instructor / student). The app generates a
  /// temporary password; the user must change it at first login.
  static Future<NewAccount> createAccount({
    required String role,
    required String name,
    required String email,
    required String phone,
    Map<String, dynamic> extra = const {},
    String? bookingRequestId,
    Map<String, dynamic>? bookingRequest,
    bool activate = false,
    String? locationId,
  }) async {
    final mail = email.trim().toLowerCase();
    final loc = role == 'admin' ? '' : (locationId ?? Scope.locationId);
    final temp = await defaultPassword();
    if (ProviderConfig.hasApi) {
      final result = await DriveProApi.instance.post('/v1/admin/accounts', {'role':role,'name':name.trim(),'email':mail,'phone':phone.trim(),'password':temp,'locationId':loc,'extra':extra,'bookingRequestId':bookingRequestId,'bookingRequest':bookingRequest,'activate':activate});
      return NewAccount('${result['uid'] ?? ''}', mail, '${result['temporaryPassword'] ?? temp}');
    }
    String uid;
    final app = await _secondaryApp();
    final auth = FirebaseAuth.instanceFor(app: app);
    try {
      final cred = await auth.createUserWithEmailAndPassword(email: mail, password: temp);
      uid = cred.user!.uid;
    } on FirebaseAuthException catch (e) {
      throw SchoolException(e.code == 'email-already-in-use'
          ? 'An account already exists for this email.'
          : (e.message ?? 'Could not create the account.'));
    } finally {
      await auth.signOut();
    }

    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      'uid': uid,
      'name': name.trim(),
      'email': mail,
      'username': mail,
      'phone': phone.trim(),
      'role': role,
      'locationId': loc,
      'active': role != 'student' || activate,
      'paymentStatus': role == 'student' ? (activate ? 'paid' : 'pending') : 'not_required',
      'mustChangePassword': true,
      'securityQuestionsSet': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('login_index').doc(mail), {'email': mail, 'uid': uid});
    if (role == 'student') {
      final r = bookingRequest ?? {};
      batch.set(_db.collection('students').doc(uid), {
        'userId': uid,
        'locationId': loc,
        'name': name.trim(),
        'phone': phone.trim(),
        'email': mail,
        'course': extra['course'] ?? r['course'] ?? 'Driving course',
        'totalFee': extra['totalFee'] ?? 0,
        'paidFee': extra['paidFee'] ?? 0,
        'photoUrl': extra['photoUrl'] ?? '',
        'active': activate,
        'bookingRequestId': bookingRequestId,
        'assignedInstructorId': r['instructorId'] ?? '',
        'assignedInstructorName': r['instructorName'] ?? '',
        'assignedVehicleId': r['vehicleId'] ?? '',
        'assignedVehicleRegistration': r['vehicleRegistration'] ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (bookingRequestId != null) {
        batch.update(_db.collection('booking_requests').doc(bookingRequestId), {
          'studentUserId': uid,
          'status': 'registration_created_pending_payment',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } else if (role == 'instructor') {
      final days = extra['workingDays'] ?? <String>[];
      final profile = {
        'name': name.trim(),
        'assignedVehicleId': extra['assignedVehicleId'] ?? '',
        'workingDays': days,
        'workingHours': extra['workingHours'] ?? '',
        'active': true,
        'experienceYears': extra['experienceYears'] ?? 0,
        'studentsTrained': extra['studentsTrained'] ?? 0,
        'achievements': extra['achievements'] ?? '',
        'bio': '',
        'photoUrl': '',
      };
      batch.set(_db.collection('instructors').doc(uid), {
        ...profile,
        'phone': phone.trim(),
        'email': mail,
        'userId': uid,
        'locationId': loc,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('public_instructors').doc(uid), profile);
    }
    await batch.commit();
    return NewAccount(uid, mail, temp);
  }

  // ------------------------------------------------- login / recovery

  /// Username (e.g. "admin") or email -> login email.
  static Future<String> resolveEmail(String idOrEmail) async {
    final id = idOrEmail.trim().toLowerCase();
    if (id.contains('@')) return id;
    if (ProviderConfig.hasApi) {
      final result = await DriveProApi.instance.publicPost('/v1/public/resolve-login', {'identifier':id});
      return '${result['email'] ?? id}';
    }
    final snap = await _db.collection('login_index').doc(id).get();
    return (snap.data()?['email'] as String?) ?? id;
  }

  static String _normalize(String a) =>
      a.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String _hash(String answer, String salt) {
    var digest = sha256.convert(utf8.encode('$salt|${_normalize(answer)}'));
    for (var i = 0; i < 5000; i++) {
      digest = sha256.convert([...digest.bytes, ...utf8.encode(salt)]);
    }
    return digest.toString();
  }

  static String _salt() {
    final r = Random.secure();
    return base64UrlEncode(List.generate(16, (_) => r.nextInt(256)));
  }

  /// Builds the `recovery/{uid}` document. Answers are stored only as salted
  /// hashes. When [password] is given, a copy of it is stored ENCRYPTED with a
  /// key derived from the three answers, so that only someone who knows all
  /// three answers can read it back (see [recoverPassword]).
  static Map<String, dynamic> buildRecoveryRecord(
    String uid,
    List<Map<String, String>> items, {
    String? password,
  }) {
    final salts = List.generate(3, (_) => _salt());
    final answers = [for (final e in items) (e['answer'] ?? '').trim()];
    return {
      'uid': uid,
      'questions': items.map((e) => e['question']).toList(),
      'salts': salts,
      'hashes': [for (var i = 0; i < 3; i++) _hash(answers[i], salts[i])],
      if (password != null && password.isNotEmpty)
        'pw': _sealPassword(password, answers),
    };
  }

  /// Signed-in user saves 3 questions. Pass the user's CURRENT password so it
  /// can be recovered later by answering the questions.
  static Future<void> saveSecurityQuestions(
    List<Map<String, String>> items, {
    String? password,
  }) async {
    final user = Backend.auth.currentUser;
    if (user == null) throw SchoolException('Sign in first.');
    if (items.length != 3 || items.map((e) => e['question']).toSet().length != 3) {
      throw SchoolException('Choose 3 different questions.');
    }
    final mail = (user.email ?? '').toLowerCase();
    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.post('/v1/recovery', {...buildRecoveryRecord(user.uid, items, password:password), 'uid':user.uid});
      return;
    }
    final batch = _db.batch();
    batch.set(_db.collection('recovery').doc(user.uid), {
      ...buildRecoveryRecord(user.uid, items, password: password),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(_db.collection('users').doc(user.uid), {
      'securityQuestionsSet': true,
      'mustChangePassword': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    if (mail.isNotEmpty) {
      await _db.collection('login_index').doc(mail).set({'email': mail, 'uid': user.uid});
    }
  }

  /// Re-checks the signed-in user's current password before sensitive account changes.
  static Future<void> verifyCurrentPassword(String password) async {
    final user = Backend.auth.currentUser;
    if (user == null) throw SchoolException('Sign in first.');
    final email = user.email;
    if (email == null || email.isEmpty) return;
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
  }

  // --- tiny password "sealing" (SHA-256 / HMAC only, no extra packages) ------

  static List<int> _pwKey(List<String> answers, String salt) {
    final joined = answers.map(_normalize).join('|');
    var digest = sha256.convert(utf8.encode('pw|$salt|$joined'));
    for (var i = 0; i < 5000; i++) {
      digest = sha256.convert([...digest.bytes, ...utf8.encode(salt)]);
    }
    return digest.bytes;
  }

  static List<int> _keystream(List<int> key, int length) {
    final hmac = Hmac(sha256, key);
    final out = <int>[];
    var counter = 0;
    while (out.length < length) {
      out.addAll(hmac.convert(utf8.encode('ks|$counter')).bytes);
      counter++;
    }
    return out.sublist(0, length);
  }

  static Map<String, String> _sealPassword(String password, List<String> answers) {
    final salt = _salt();
    final key = _pwKey(answers, salt);
    final plain = utf8.encode(password);
    final ks = _keystream(key, plain.length);
    final cipher = [for (var i = 0; i < plain.length; i++) plain[i] ^ ks[i]];
    final tag = Hmac(sha256, key).convert([...utf8.encode('tag|'), ...cipher]).toString();
    return {'salt': salt, 'ct': base64Encode(cipher), 'tag': tag};
  }

  static String? _openPassword(Map<String, dynamic>? blob, List<String> answers) {
    if (blob == null) return null;
    try {
      final cipher = base64Decode(blob['ct'] as String);
      final key = _pwKey(answers, blob['salt'] as String);
      final tag = Hmac(sha256, key).convert([...utf8.encode('tag|'), ...cipher]).toString();
      if (tag != blob['tag']) return null;
      final ks = _keystream(key, cipher.length);
      return utf8.decode([for (var i = 0; i < cipher.length; i++) cipher[i] ^ ks[i]]);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> _recoveryFor(String idOrEmail) async {
    final id = idOrEmail.trim().toLowerCase();
    final idx = await _db.collection('login_index').doc(id).get();
    final uid = idx.data()?['uid'] as String?;
    if (uid == null) return null;
    final rec = await _db.collection('recovery').doc(uid).get();
    final data = rec.data();
    if (data == null) return null;
    return {...data, 'email': idx.data()!['email']};
  }

  static Future<List<String>> getSecurityQuestions(String idOrEmail) async {
    if (ProviderConfig.hasApi) {
      final result = await DriveProApi.instance.publicPost('/v1/public/recovery/questions', {'identifier':idOrEmail.trim()});
      return (result['questions'] as List<dynamic>? ?? const []).cast<String>();
    }
    final rec = await _recoveryFor(idOrEmail);
    if (rec == null) {
      throw SchoolException('No security questions are saved for this account. Ask the admin.');
    }
    return (rec['questions'] as List<dynamic>).cast<String>();
  }

  /// Checks all 3 answers and, when they are right, returns the saved password
  /// so it can be shown on screen. No reset e-mail / link is involved.
  static Future<RecoveredPassword> recoverPassword(
      String idOrEmail, List<String> answers) async {
    if (ProviderConfig.hasApi) {
      final result = await DriveProApi.instance.publicPost('/v1/public/recovery/verify', {'identifier':idOrEmail.trim(),'answers':answers});
      final blob = result['passwordBlob'];
      final password = _openPassword(blob is Map ? Map<String, dynamic>.from(blob) : null, answers);
      return RecoveredPassword((result['email'] ?? '').toString(), password);
    }
    final rec = await _recoveryFor(idOrEmail);
    if (rec == null) throw SchoolException('The answers did not match.');
    final salts = (rec['salts'] as List<dynamic>).cast<String>();
    final hashes = (rec['hashes'] as List<dynamic>).cast<String>();
    var ok = answers.length == 3;
    for (var i = 0; ok && i < 3; i++) {
      if (_hash(answers[i], salts[i]) != hashes[i]) ok = false;
    }
    if (!ok) throw SchoolException('The answers did not match.');
    final blob = rec['pw'];
    final password = _openPassword(
      blob is Map ? Map<String, dynamic>.from(blob) : null,
      answers,
    );
    return RecoveredPassword(rec['email'] as String, password);
  }
}


extension _SchoolServiceStreamStart<T> on Stream<T> {
  Stream<T> startWithFuture(Future<T> first) async* {
    yield await first;
    yield* this;
  }
}
