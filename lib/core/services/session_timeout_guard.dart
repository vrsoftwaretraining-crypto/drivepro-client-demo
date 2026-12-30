
 // Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/bright_background.dart';
import 'features/auth/presentation/auth_gate.dart';

class DriveProApp extends StatelessWidget {
  const DriveProApp({super.key});

  @override
  Widget build(BuildContext context) {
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

        return content;
      },
      home: const AuthGate(),
    );
  }
}

