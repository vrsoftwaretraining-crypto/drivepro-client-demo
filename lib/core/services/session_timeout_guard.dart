
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SessionTimeoutStore {
  static const String _keyPrefix = 'drivepro_last_activity_';

  static Future<void> clear(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_keyPrefix$uid');
  }
}

class SessionTimeoutGuard extends StatefulWidget {
  const SessionTimeoutGuard({
    super.key,
    required this.uid,
    required this.child,
  });

  final String uid;
  final Widget child;

  @override
  State<SessionTimeoutGuard> createState() =>
      _SessionTimeoutGuardState();
}

class _SessionTimeoutGuardState extends State<SessionTimeoutGuard>
    with WidgetsBindingObserver {
  static const Duration _timeout = Duration(minutes: 10);
  static const String _keyPrefix = 'drivepro_last_activity_';

  Timer? _timer;
  int _lastActivity = 0;
  bool _ready = false;
  bool _signingOut = false;

  String get _storageKey => '$_keyPrefix${widget.uid}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getInt(_storageKey);
      final now = DateTime.now().millisecondsSinceEpoch;

      if (!mounted) return;

      if (stored != null &&
          now - stored >= _timeout.inMilliseconds) {
        await _expireSession();
        return;
      }

      _lastActivity = stored ?? now;

      if (stored == null) {
        await prefs.setInt(_storageKey, _lastActivity);
      }

      if (!mounted) return;

      _ready = true;
      _timer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _checkTimeout(),
      );
    } catch (_) {
      if (mounted) {
        _lastActivity = DateTime.now().millisecondsSinceEpoch;
        _ready = true;
        _timer = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _checkTimeout(),
        );
      }
    }
  }

  void _recordActivity() {
    if (!_ready || _signingOut) return;

    _lastActivity = DateTime.now().millisecondsSinceEpoch;

    SharedPreferences.getInstance().then(
      (prefs) => prefs.setInt(_storageKey, _lastActivity),
    );
  }

  bool _onKeyEvent(KeyEvent event) {
    _recordActivity();
    return false;
  }

  void _checkTimeout() {
    if (!_ready || _signingOut) return;

    final now = DateTime.now().millisecondsSinceEpoch;

    if (now - _lastActivity >= _timeout.inMilliseconds) {
      _expireSession();
    }
  }

  Future<void> _expireSession() async {
    if (_signingOut) return;

    _signingOut = true;
    _timer?.cancel();

    try {
      await FirebaseAuth.instance.signOut();
    } finally {
      try {
        await SessionTimeoutStore.clear(widget.uid);
      } catch (_) {
        // Ignore local storage cleanup errors.
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkTimeout();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _recordActivity(),
      onPointerMove: (_) => _recordActivity(),
      onPointerHover: (_) => _recordActivity(),
      onPointerSignal: (_) => _recordActivity(),
      child: widget.child,
    );
  }
}

