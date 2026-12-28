// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

String currencyAmount(num v) => NumberFormat.currency(locale: 'en_GB', symbol: '£', decimalDigits: 0).format(v);

String dayText(DateTime d) => DateFormat('d MMM yyyy').format(d);

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Yes',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828)) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Shows a login + password the admin has to pass on (copy button included).
Future<void> showPasswordDialog(
  BuildContext context, {
  required String title,
  required String login,
  required String password,
  String note = 'The member must set a new password and security questions at the first login.',
}) {
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SelectableText('Login: $login\nPassword: $password\n\n$note'),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: 'DrivePro login\nLogin: $login\nPassword: $password'));
            if (c.mounted) showSnack(c, 'Copied');
          },
          child: const Text('Copy'),
        ),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
      ],
    ),
  );
}

/// Small coloured label.
class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

/// Shared breakpoints and sizing rules used by responsive screens.
class ResponsiveLayout {
  ResponsiveLayout._();

  static bool compact(BuildContext context) => MediaQuery.sizeOf(context).width < 600;
  static bool medium(BuildContext context) => MediaQuery.sizeOf(context).width < 900;
  static double pagePadding(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 360) return 10;
    if (width < 600) return 14;
    if (width < 900) return 20;
    return 24;
  }

  static double dialogWidth(BuildContext context, [double preferred = 520]) {
    final available = MediaQuery.sizeOf(context).width - 32;
    return available.clamp(0.0, preferred).toDouble();
  }

  static double adaptiveWidth(BuildContext context, double preferred, {double inset = 32}) {
    return (MediaQuery.sizeOf(context).width - inset).clamp(0.0, preferred).toDouble();
  }

  static double contentWidth(BuildContext context, [double maximum = 1440]) =>
      MediaQuery.sizeOf(context).width < maximum
          ? MediaQuery.sizeOf(context).width
          : maximum;
}
