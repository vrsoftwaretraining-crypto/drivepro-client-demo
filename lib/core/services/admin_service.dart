
// Developed by @Ramana Code Softwares
//
// Back-office logic for the main admin and the location admins: locations, location-admin logins,
// password reset, deleting members, course completion, expenses and instructor fee payments.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'backend.dart';
import 'school_service.dart';
import '../config/provider_config.dart';
import '../network/drivepro_api.dart';
import '../network/api_polling_stream.dart';

class AdminService {
  AdminService._();

  static FirebaseFirestore get _db => Backend.firestore;

  static const expenseCategories = <String>[
    'Petrol / Fuel',
    'Vehicle repair',
    'Service & maintenance',
    'Insurance / FC / Tax',
    'Office rent',
    'Electricity & utilities',
    'Staff salary',
    'Marketing',
    'Other',
  ];

  static const payMethods = <String>[
    'cash',
    'upi',
    'bank transfer',
    'cheque',
  ];

  static const instructorFeeLabel = 'Instructor fees';

  // ---------------------------------------------------------------- helpers

  /// Live documents of [collection].
  /// [locationId] null = everything, otherwise only that location.
  ///
  /// API mode: location filtering is performed by the backend Firestore query.
  /// Direct Firestore mode: existing snapshots query is preserved.
  static Stream<List<Map<String, dynamic>>> watch(
    String collection,
    String? locationId,
  ) {
    if (ProviderConfig.hasApi) {
      return ApiPollingStream.periodic(() async {
        return DriveProApi.instance.list(
          collection,
          limit: 500,
          locationId: locationId,
        );
      });
    }

    Query<Map<String, dynamic>> q = _db.collection(collection);

    if (locationId != null) {
      q = q.where('locationId', isEqualTo: locationId);
    }

    return q.snapshots().map(
          (s) => [
            for (final d in s.docs) {...d.data(), 'id': d.id},
          ],
        );
  }

  /// First timestamp found under [keys] as a DateTime, or null.
  static DateTime? when(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];

      if (v is Timestamp) return v.toDate();

      if (v is String) {
        final parsed = DateTime.tryParse(v);
        if (parsed != null) return parsed;
      }
    }

    return null;
  }

  static double number(Object? v) =>
      v is num ? v.toDouble() : 0;

  // -------------------------------------------------------------- locations

  static Future<void> saveLocation({
    String? id,
    required String name,
    String address = '',
    bool active = true,
  }) async {
    final n = name.trim();

    if (n.isEmpty) {
      throw SchoolException('Enter the location name.');
    }

    final data = <String, dynamic>{
      'name': n,
      'address': address.trim(),
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (ProviderConfig.hasApi) {
      if (id == null) {
        await DriveProApi.instance.post(
          '/v1/locations',
          data..remove('updatedAt'),
        );
      } else {
        await DriveProApi.instance.patch(
          '/v1/locations/${Uri.encodeComponent(id)}',
          {
            'name': n,
            'address': address.trim(),
            'active': active,
          },
        );
      }

      return;
    }

    if (id == null) {
      await _db.collection('locations').add({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      await _db.collection('locations').doc(id).update(data);
    }
  }

  static Future<void> setLocationActive(
    String id,
    bool active,
  ) {
    if (ProviderConfig.hasApi) {
      return DriveProApi.instance
          .patch(
            '/v1/locations/${Uri.encodeComponent(id)}',
            {'active': active},
          )
          .then((_) {});
    }

    return _db.collection('locations').doc(id).update({
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Main admin creates the login of a location office operator.
  static Future<NewAccount> createLocationAdmin({
    required String locationId,
    required String name,
    required String username,
    required String password,
    String phone = '',
  }) async {
    final user = username.trim().toLowerCase();

    if (!RegExp(r'^[a-z0-9._-]{3,30}$').hasMatch(user)) {
      throw SchoolException(
        'Username: 3-30 letters, numbers, dot, dash or underscore.',
      );
    }

    if (password.length < 6) {
      throw SchoolException(
        'The password needs at least 6 characters.',
      );
    }

    if (locationId.isEmpty) {
      throw SchoolException('Choose the location.');
    }

    final mail = '$user@drivepro.app';

    if (ProviderConfig.hasApi) {
      final result = await DriveProApi.instance.post(
        '/v1/admin/accounts',
        {
          'role': 'location_admin',
          'name': name.trim(),
          'email': mail,
          'phone': phone.trim(),
          'password': password,
          'locationId': locationId,
          'activate': true,
        },
      );

      return NewAccount(
        '${result['uid'] ?? ''}',
        user,
        password,
      );
    }

    final taken = await _db.collection('login_index').doc(user).get();

    if (taken.exists) {
      throw SchoolException('This username is already used.');
    }

    String uid;

    final app = await SchoolService.secondaryApp();
    final auth = FirebaseAuth.instanceFor(app: app);

    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: mail,
        password: password,
      );

      uid = cred.user!.uid;
    } on FirebaseAuthException catch (e) {
      throw SchoolException(
        e.code == 'email-already-in-use'
            ? 'This username is already used.'
            : (e.message ?? 'Could not create the login.'),
      );
    } finally {
      await auth.signOut();
    }

    final batch = _db.batch();

    batch.set(_db.collection('users').doc(uid), {
      'uid': uid,
      'name': name.trim(),
      'email': mail,
      'username': user,
      'phone': phone.trim(),
      'role': 'location_admin',
      'locationId': locationId,
      'active': true,
      'paymentStatus': 'not_required',
      'mustChangePassword': true,
      'securityQuestionsSet': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    batch.set(
      _db.collection('login_index').doc(user),
      {'email': mail, 'uid': uid},
    );

    batch.set(
      _db.collection('login_index').doc(mail),
      {'email': mail, 'uid': uid},
    );

    await batch.commit();

    return NewAccount(uid, user, password);
  }

  // ------------------------------------------------- reset / delete a login

  static FirebaseFunctions? _fn;

  static FirebaseFunctions get _functions {
    final existing = _fn;

    if (existing != null) return existing;

    final f = FirebaseFunctions.instanceFor(
      region: 'asia-south1',
    );

    return _fn = f;
  }

  static String _functionHelp(FirebaseFunctionsException e) {
    if (e.code == 'not-found' ||
        e.code == 'unavailable' ||
        e.code == 'internal' ||
        e.code == 'unknown') {
      return 'This needs the Cloud Functions in the functions/ folder to be deployed (Firebase Blaze plan). '
          'See docs/ADMIN_LOCATIONS_GUIDE.md.';
    }

    return e.message ?? 'The server refused this action.';
  }

  /// Sets the member's password back to the default.
  static Future<String> resetPassword(String uid) async {
    if (uid.isEmpty) {
      throw SchoolException('This member has no login yet.');
    }

    final password = await SchoolService.defaultPassword();

    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.post(
        '/v1/admin/reset-password',
        {
          'uid': uid,
          'password': password,
        },
      );

      return password;
    }

    try {
      await _functions.httpsCallable('adminResetPassword').call<dynamic>({
        'uid': uid,
        'password': password,
      });
    } on FirebaseFunctionsException catch (e) {
      throw SchoolException(_functionHelp(e));
    }

    await _db.collection('users').doc(uid).update({
      'mustChangePassword': true,
      'securityQuestionsSet': false,
      'active': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return password;
  }

  /// Removes a student / instructor and their login profile.
  static Future<void> deleteMember({
    required String role,
    required String recordId,
    String uid = '',
    String email = '',
  }) async {
    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.delete(
        '/v1/admin/members/${Uri.encodeComponent(uid.isNotEmpty ? uid : recordId)}'
        '?role=${Uri.encodeComponent(role)}&email=${Uri.encodeComponent(email)}',
      );

      return;
    }

    final batch = _db.batch();

    if (role == 'student') {
      batch.delete(_db.collection('students').doc(recordId));
    } else if (role == 'instructor') {
      batch.delete(_db.collection('instructors').doc(recordId));
      batch.delete(_db.collection('public_instructors').doc(recordId));
    }

    if (uid.isNotEmpty) {
      batch.delete(_db.collection('users').doc(uid));
    }

    if (email.isNotEmpty) {
      batch.delete(
        _db.collection('login_index').doc(email.toLowerCase()),
      );
    }

    await batch.commit();
    await _deleteAuthUser(uid);
  }

  /// Removes a location admin's login.
  static Future<void> deleteLoginAccount({
    required String uid,
    String email = '',
    String username = '',
  }) async {
    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.delete(
        '/v1/admin/login-accounts/${Uri.encodeComponent(uid)}'
        '?email=${Uri.encodeComponent(email)}'
        '&username=${Uri.encodeComponent(username)}',
      );

      return;
    }

    final batch = _db.batch();

    batch.delete(_db.collection('users').doc(uid));

    if (email.isNotEmpty) {
      batch.delete(
        _db.collection('login_index').doc(email.toLowerCase()),
      );
    }

    if (username.isNotEmpty) {
      batch.delete(
        _db.collection('login_index').doc(username.toLowerCase()),
      );
    }

    await batch.commit();
    await _deleteAuthUser(uid);
  }

  static Future<void> _deleteAuthUser(String uid) async {
    if (uid.isEmpty) return;

    try {
      await _functions.httpsCallable('adminDeleteUser').call<dynamic>({
        'uid': uid,
      });
    } catch (_) {
      // Without the Cloud Function, the e-mail stays registered in Firebase Authentication.
    }
  }

  static Future<void> setAccountActive(
    String uid,
    bool active,
  ) {
    if (ProviderConfig.hasApi) {
      return DriveProApi.instance
          .patch(
            '/v1/users/${Uri.encodeComponent(uid)}',
            {'active': active},
          )
          .then((_) {});
    }

    return _db.collection('users').doc(uid).update({
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> setCourseCompleted(
    String studentId,
    bool done,
  ) {
    if (ProviderConfig.hasApi) {
      return DriveProApi.instance
          .patch(
            '/v1/students/${Uri.encodeComponent(studentId)}',
            {
              'courseCompleted': done,
              'courseCompletedAt':
                  done ? DateTime.now().toIso8601String() : null,
            },
          )
          .then((_) {});
    }

    return _db.collection('students').doc(studentId).update({
      'courseCompleted': done,
      'courseCompletedAt':
          done ? FieldValue.serverTimestamp() : FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // --------------------------------------------------------------- expenses

  static Future<void> addExpense({
    required String category,
    required double amount,
    required DateTime date,
    String notes = '',
    String vehicle = '',
    String? locationId,
  }) async {
    if (amount <= 0) {
      throw SchoolException('Enter an amount greater than zero.');
    }

    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.post(
        '/v1/expenses',
        {
          'category': category,
          'amount': amount,
          'date': date.toIso8601String(),
          'notes': notes.trim(),
          'vehicle': vehicle.trim(),
          'locationId': locationId ?? Scope.locationId,
        },
      );

      return;
    }

    await _db.collection('expenses').add({
      'category': category,
      'amount': amount,
      'date': Timestamp.fromDate(date),
      'notes': notes.trim(),
      'vehicle': vehicle.trim(),
      'locationId': locationId ?? Scope.locationId,
      'createdBy': Backend.auth.currentUser?.uid ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> deleteExpense(String id) =>
      ProviderConfig.hasApi
          ? DriveProApi.instance
              .delete('/v1/expenses/${Uri.encodeComponent(id)}')
              .then((_) {})
          : _db.collection('expenses').doc(id).delete();

  // ----------------------------------------------------- instructor payouts

  static Future<void> payInstructor({
    required String instructorId,
    required String instructorName,
    required double amount,
    required String period,
    required String method,
    String notes = '',
    String? locationId,
  }) async {
    if (amount <= 0) {
      throw SchoolException('Enter an amount greater than zero.');
    }

    if (ProviderConfig.hasApi) {
      await DriveProApi.instance.post(
        '/v1/instructor_payouts',
        {
          'instructorId': instructorId,
          'instructorName': instructorName,
          'amount': amount,
          'period': period.trim(),
          'method': method,
          'notes': notes.trim(),
          'locationId': locationId ?? Scope.locationId,
          'paidAt': DateTime.now().toIso8601String(),
        },
      );

      return;
    }

    await _db.collection('instructor_payouts').add({
      'instructorId': instructorId,
      'instructorName': instructorName,
      'amount': amount,
      'period': period.trim(),
      'method': method,
      'notes': notes.trim(),
      'locationId': locationId ?? Scope.locationId,
      'paidAt': Timestamp.now(),
      'createdBy': Backend.auth.currentUser?.uid ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
