// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';

import '../../../core/services/school_service.dart';

import '../../../core/utils/ui_helpers.dart';
const securityQuestionChoices = <String>[
  'What was the name of your first school?',
  'What is your mother\'s maiden name?',
  'What was the name of your first pet?',
  'In which town were you born?',
  'What was your childhood nickname?',
  'What is the name of your favourite teacher?',
  'What was the make of your first vehicle?',
  'What is your favourite food?',
];

/// Holds the 3 chosen questions and answer controllers.
class SecurityQuestionDraft {
  SecurityQuestionDraft()
      : questions = [
          securityQuestionChoices[0],
          securityQuestionChoices[1],
          securityQuestionChoices[2],
        ],
        answers = List.generate(3, (_) => TextEditingController());

  final List<String> questions;
  final List<TextEditingController> answers;

  bool get isValid =>
      questions.toSet().length == 3 &&
      answers.every((a) => a.text.trim().length >= 2);

  List<Map<String, String>> toPayload() => [
        for (var i = 0; i < 3; i++)
          {'question': questions[i], 'answer': answers[i].text.trim()},
      ];

  void dispose() {
    for (final a in answers) {
      a.dispose();
    }
  }
}

class SecurityQuestionsEditor extends StatefulWidget {
  const SecurityQuestionsEditor({required this.draft, super.key});

  final SecurityQuestionDraft draft;

  @override
  State<SecurityQuestionsEditor> createState() =>
      _SecurityQuestionsEditorState();
}

class _SecurityQuestionsEditorState extends State<SecurityQuestionsEditor> {
  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    return Column(children: [
      for (var i = 0; i < 3; i++) ...[
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: d.questions[i],
          decoration: InputDecoration(labelText: 'Security question ${i + 1}'),
          items: [
            for (final q in securityQuestionChoices)
              DropdownMenuItem(value: q, child: Text(q, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => d.questions[i] = v ?? d.questions[i]),
        ),
        TextFormField(
          controller: d.answers[i],
          decoration: InputDecoration(labelText: 'Answer ${i + 1}'),
          validator: (v) => (v ?? '').trim().length < 2 ? 'Enter an answer' : null,
        ),
        const SizedBox(height: 12),
      ],
    ]);
  }
}

/// Dialog for any signed-in user to set / update their security questions.
/// The current password is asked so that it can be shown later (after the
/// questions are answered) on the "Forgot password" screen.
Future<void> showSecurityQuestionsDialog(BuildContext context) async {
  final result = await showDialog<_SecurityDialogResult>(
    context: context,
    builder: (_) => const _SecurityQuestionsDialog(),
  );
  if (result == null || !context.mounted) return;
  try {
    await SchoolService.saveSecurityQuestions(
      result.payload,
      password: result.password,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Security questions saved.')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _SecurityDialogResult {
  const _SecurityDialogResult(this.payload, this.password);
  final List<Map<String, String>> payload;
  final String password;
}

class _SecurityQuestionsDialog extends StatefulWidget {
  const _SecurityQuestionsDialog();

  @override
  State<_SecurityQuestionsDialog> createState() =>
      _SecurityQuestionsDialogState();
}

class _SecurityQuestionsDialogState extends State<_SecurityQuestionsDialog> {
  final _draft = SecurityQuestionDraft();
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || !_draft.isValid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SchoolService.verifyCurrentPassword(_password.text);
      if (!mounted) return;
      Navigator.pop(
        context,
        _SecurityDialogResult(_draft.toPayload(), _password.text),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Current password is incorrect.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Security questions'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 440),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(
                  'Used to show your password if you forget it. Pick 3 different questions.'),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current password'),
                validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null,
              ),
              const SizedBox(height: 14),
              SecurityQuestionsEditor(draft: _draft),
              if (_error != null)
                Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
