// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/services/school_service.dart';

import '../../../core/utils/ui_helpers.dart';
/// Shows the new login (email + default password) right after the admin
/// creates a student / instructor / admin, with Copy and WhatsApp buttons.
Future<void> showCredentialsDialog(
  BuildContext context, {
  required String title,
  required NewAccount account,
  String phone = '',
  String note = '',
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CredentialsDialog(
      title: title,
      account: account,
      phone: phone,
      note: note,
    ),
  );
}

class _CredentialsDialog extends StatefulWidget {
  const _CredentialsDialog({
    required this.title,
    required this.account,
    required this.phone,
    required this.note,
  });

  final String title;
  final NewAccount account;
  final String phone;
  final String note;

  @override
  State<_CredentialsDialog> createState() => _CredentialsDialogState();
}

class _CredentialsDialogState extends State<_CredentialsDialog> {
  bool _show = true;
  bool _copied = false;

  String get _message =>
      'DrivePro login\nLogin: ${widget.account.email}\n'
      'Default password: ${widget.account.temporaryPassword}\n'
      'Please sign in and set a new password.';

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _message));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _whatsApp() async {
    var digits = widget.phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0') && digits.length == 11) digits = '44${digits.substring(1)}';
    if (digits.startsWith('0044')) digits = digits.substring(2);
    final text = Uri.encodeComponent(_message);
    final uri = Uri.parse(
      digits.isEmpty ? 'https://wa.me/?text=$text' : 'https://wa.me/$digits?text=$text',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open WhatsApp. Use Copy instead.')),
      );
    }
  }

  Widget _row(String label, String value, {List<Widget> trailing = const []}) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: .4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: theme.textTheme.labelSmall),
            const SizedBox(height: 2),
            SelectableText(
              value,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ]),
        ),
        ...trailing,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pw = widget.account.temporaryPassword;
    return AlertDialog(
      title: Row(children: [
        const Icon(Icons.check_circle, color: Color(0xFF16A34A)),
        const SizedBox(width: 10),
        Expanded(child: Text(widget.title)),
      ]),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row('LOGIN (EMAIL)', widget.account.email),
              _row(
                'TEMPORARY PASSWORD',
                _show ? pw : '•' * pw.length,
                trailing: [
                  IconButton(
                    tooltip: _show ? 'Hide' : 'Show',
                    onPressed: () => setState(() => _show = !_show),
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  ),
                ],
              ),
              if (widget.note.isNotEmpty) ...[
                Text(widget.note),
                const SizedBox(height: 8),
              ],
              const Text(
                'Share these details now. For security the password is not shown again. '
                'The user must set a new password and security questions at first login.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _copy,
          icon: Icon(_copied ? Icons.check : Icons.copy_rounded),
          label: Text(_copied ? 'Copied' : 'Copy'),
        ),
        TextButton.icon(
          onPressed: _whatsApp,
          icon: const Icon(Icons.send_rounded),
          label: const Text('WhatsApp'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
