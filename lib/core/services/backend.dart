// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Location the signed-in back-office user is currently working in ('' = no location).
/// The dashboard keeps this up to date so services that have no Riverpod `ref` can stamp new records.
class Scope {
  Scope._();
  static String locationId = '';
}

/// Single access point for Firestore and Auth. Production uses the real Firebase instances;
/// All reads and writes use the configured production Firebase instances.
class Backend {
  Backend._();

  static FirebaseFirestore get firestore => FirebaseFirestore.instance;
  static FirebaseAuth get auth => FirebaseAuth.instance;
}
