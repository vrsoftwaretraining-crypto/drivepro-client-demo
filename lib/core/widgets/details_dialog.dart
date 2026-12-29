// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';

Future<void> showDetailsDialog(
  BuildContext context, {
  required String title,
  required List<MapEntry<String, String>> details,
  String photoUrl = '',
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.5),
      ),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(title)),
          const SizedBox(width: 14),
          _DetailsPhoto(photoUrl: photoUrl),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * .62,
          minWidth: 0,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in details) ...[
                Text(entry.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF4C6590))),
                const SizedBox(height: 3),
                SelectableText(entry.value.isEmpty ? '-' : entry.value, style: const TextStyle(fontSize: 15, height: 1.35, color: Color(0xFF1D2B43), fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK')),
      ],
    ),
  );
}

class _DetailsPhoto extends StatelessWidget {
  const _DetailsPhoto({required this.photoUrl});
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      height: 76,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: const Color(0xFFE8EEF9), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFB3C7EE))),
      child: photoUrl.trim().isEmpty
          ? const Icon(Icons.person_outline_rounded, size: 38, color: Color(0xFF526A91))
          : Image.network(photoUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, size: 34, color: Color(0xFF526A91))),
    );
  }
}
