// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';

/// Soft multi-colour background used behind every panel (admin, instructor, student).
/// Cards and the side menu are white, so they stand out on it.
class BrightBackground extends StatelessWidget {
  const BrightBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDDEBFF), Color(0xFFF1E6FF), Color(0xFFFFE6EF), Color(0xFFFFF1D6)],
          stops: [0, .38, .72, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(top: -120, right: -90, child: _blob(const Color(0xFF7C5CFF), 340)),
          Positioned(bottom: -140, left: -100, child: _blob(const Color(0xFF12B5A6), 360)),
          Positioned(top: 260, left: -140, child: _blob(const Color(0xFFFF8A3D), 280)),
          Positioned.fill(child: child),
        ],
      ),
    );
  }

  static Widget _blob(Color color, double size) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color.withValues(alpha: .20), color.withValues(alpha: 0)]),
          ),
        ),
      );
}
