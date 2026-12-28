// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/services/school_service.dart';

import '../../../core/utils/ui_helpers.dart';
/// Forgot password: answer the saved security questions and the password is
/// shown right here on screen (no reset e-mail / link).
class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({super.key});

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  static const _maxAttempts = 5;

  final _id = TextEditingController();
  final _answers = List.generate(3, (_) => TextEditingController());
  List<String> _questions = [];
  RecoveredPassword? _result;
  bool _busy = false;
  bool _showPassword = true;
  bool _copied = false;
  int _attempts = 0;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    for (final a in _answers) {
      a.dispose();
    }
    super.dispose();
  }

  Future<void> _loadQuestions() async {
    if (_id.text.trim().isEmpty) {
      setState(() => _error = 'Enter your username or email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final q = await SchoolService.getSecurityQuestions(_id.text.trim());
      if (mounted) setState(() => _questions = q);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_attempts >= _maxAttempts) {
      setState(() => _error = 'Too many wrong attempts. Close this window and try again later.');
      return;
    }
    if (_answers.take(_questions.length).any((a) => a.text.trim().isEmpty)) {
      setState(() => _error = 'Answer all three questions.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await SchoolService.recoverPassword(
        _id.text.trim(),
        _answers.map((a) => a.text.trim()).toList(),
      );
      if (mounted) setState(() => _result = result);
    } catch (e) {
      _attempts++;
      if (mounted) {
        setState(() => _error = '$e (${_maxAttempts - _attempts} tries left)');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _copied = true);
  }

  Widget _passwordResult(RecoveredPassword result) {
    final theme = Theme.of(context);
    final password = result.password;
    if (password == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.verified_user_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Answers verified.',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 10),
          const Text(
            'A password copy was not saved for this account (the security '
            'questions were set before this feature). Please ask the school '
            'administrator to reset it. After you sign in, re-save your '
            'security questions from the shield icon so it works next time.',
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(children: [
          Icon(Icons.check_circle, color: Color(0xFF16A34A)),
          SizedBox(width: 8),
          Expanded(
            child: Text('Answers verified. Your password is:',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: .45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.primary.withValues(alpha: .35)),
          ),
          child: Row(children: [
            Expanded(
              child: SelectableText(
                _showPassword ? password : '•' * password.length,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ),
            IconButton(
              tooltip: _showPassword ? 'Hide' : 'Show',
              onPressed: () => setState(() => _showPassword = !_showPassword),
              icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
            ),
            IconButton(
              tooltip: 'Copy',
              onPressed: () => _copy(password),
              icon: Icon(_copied ? Icons.check : Icons.copy_rounded),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Text(
          'Account: ${result.email}\nUse this password to sign in, then keep it safe.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final step2 = _questions.isNotEmpty;
    return AlertDialog(
      title: const Text('Forgot password'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 420),
        child: SingleChildScrollView(
          child: result != null
              ? _passwordResult(result)
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(height: 4),
                  TextField(
                    controller: _id,
                    enabled: !step2,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => step2 || _busy ? null : _loadQuestions(),
                    decoration: const InputDecoration(
                      labelText: 'Username or email',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  if (step2) ...[
                    const SizedBox(height: 14),
                    for (var i = 0; i < _questions.length; i++) ...[
                      TextField(
                        controller: _answers[i],
                        decoration: InputDecoration(labelText: _questions[i]),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(_error!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(result != null ? 'Close' : 'Cancel'),
        ),
        if (result == null)
          FilledButton(
            onPressed: _busy ? null : (step2 ? _verify : _loadQuestions),
            child: Text(step2 ? 'Verify & show password' : 'Continue'),
          ),
      ],
    );
  }
}
