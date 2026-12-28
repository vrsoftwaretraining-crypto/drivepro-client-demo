// Developed by @Ramana Code Softwares

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Disposes a controller / focus node only AFTER a dialog's closing animation
/// has finished.
///
/// `showDialog(...)` completes the moment the dialog is popped, but the dialog's
/// widgets stay on screen for another ~200 ms while it fades out. Disposing a
/// `TextEditingController` right after `await showDialog` therefore throws
/// `Assertion failed: framework.dart  _dependents.isEmpty is not true`.
void disposeLater(ChangeNotifier notifier) {
  Timer(const Duration(milliseconds: 600), notifier.dispose);
}
