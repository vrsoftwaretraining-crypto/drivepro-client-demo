// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_user.dart';
import '../services/backend.dart';
import '../config/provider_config.dart';
import '../network/drivepro_api.dart';
import '../network/api_polling_stream.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => Backend.auth,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => Backend.firestore,
);

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(firebaseAuthProvider).authStateChanges();
});

/// Live profile of the signed-in user. It is a stream, so if the profile is
/// deleted or deactivated while the app is open the screen reacts at once
/// (instead of every list failing later with "permission-denied").
final appUserProvider = StreamProvider<AppUser?>((ref) {
  final authUser = ref.watch(authStateProvider).valueOrNull;
  if (authUser == null) return Stream<AppUser?>.value(null);
  if (ProviderConfig.hasApi) {
    return ApiPollingStream.periodic(() async {
      final data = await DriveProApi.instance.get('/v1/me');
      return AppUser.fromMap(authUser.uid, data);
    });
  }

  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(authUser.uid)
      .snapshots()
      .map((snapshot) {
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return AppUser.fromMap(authUser.uid, data);
  });
});
