
 // Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/auth_providers.dart';
import 'core/services/session_timeout_guard.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/bright_background.dart';
import 'features/auth/presentation/auth_gate.dart';

class DriveProApp extends ConsumerWidget {
  const DriveProApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(authStateProvider).valueOrNull;

    // Clear the previous session timestamp on manual or automatic logout.
    ref.listen(authStateProvider, (previous, next) {
      final oldUser = previous?.valueOrNull;
      final newUser = next.valueOrNull;

      if (oldUser != null && newUser == null) {
        SessionTimeoutStore.clear(oldUser.uid);
      }
    });

    return MaterialApp(
      title: 'MentorDrivingSchool',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.light,
      builder: (context, child) {
        Widget content = child ?? const SizedBox.shrink();

        if (Theme.of(context).brightness == Brightness.light) {
          content = BrightBackground(child: content);
        }

        if (authUser != null) {
          content = SessionTimeoutGuard(
            key: ValueKey(authUser.uid),
            uid: authUser.uid,
            child: content,
          );
        }

        return content;
      },
      home: const AuthGate(),
    );
  }
}

