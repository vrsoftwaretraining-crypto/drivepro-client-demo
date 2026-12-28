// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/services/school_service.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../../core/services/backend.dart';
import '../../../core/utils/dispose_later.dart';
import '../../../core/utils/contact_validators.dart';

/// Admin: see every login account and create additional administrators.
class AdminAccountsPage extends StatelessWidget {
  const AdminAccountsPage({super.key});

  Future<void> _createAdmin(BuildContext context) async {
    final locations = await AdminService.watch('locations', null).first;
    if (!context.mounted) return;
    final name = TextEditingController();
    final email = TextEditingController();
    final phone = TextEditingController();
    final key = GlobalKey<FormState>();
    String role = 'location_admin';
    String? locationId = locations.isEmpty ? null : '${locations.first['id']}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Create administrator account'),
          content: SizedBox(
            width: ResponsiveLayout.dialogWidth(context, 440),
            child: Form(
              key: key,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration: const InputDecoration(labelText: 'Administrator type'),
                    items: const [
                      DropdownMenuItem(value: 'location_admin', child: Text('Location admin')),
                      DropdownMenuItem(value: 'admin', child: Text('Super admin')),
                    ],
                    onChanged: (v) => setState(() => role = v ?? 'location_admin'),
                  ),
                  if (role == 'location_admin') ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: locationId,
                      decoration: const InputDecoration(labelText: 'Location'),
                      items: [for (final d in locations) DropdownMenuItem(value: '${d['id']}', child: Text('${d['name'] ?? ''}'))],
                      validator: (v) => v == null || v.isEmpty ? 'Choose a location.' : null,
                      onChanged: (v) => setState(() => locationId = v),
                    ),
                  ],
                  TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Full name'), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
                  TextFormField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (login)'), validator: ContactValidators.validateEmail),
                  TextFormField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone'), validator: ContactValidators.validateIndiaMobile),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Create')),
          ],
        ),
      ),
    );
    final n = name.text.trim();
    final m = email.text.trim();
    final ph = phone.text.trim();
    disposeLater(name); disposeLater(email); disposeLater(phone);
    if (ok != true || !context.mounted) return;
    try {
      final acc = await SchoolService.createAccount(
        role: role,
        name: n,
        email: m,
        phone: ph,
        locationId: role == 'location_admin' ? locationId : null,
        activate: true,
      );
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(role == 'admin' ? 'Super admin created' : 'Location admin created'),
          content: SelectableText('Login: ${acc.email}\nDefault password: ${acc.temporaryPassword}\n\nThe user must change the password and save security questions at first login.'),
          actions: [
            TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: 'Login: ${acc.email}\nPassword: ${acc.temporaryPassword}')), child: const Text('Copy')),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _reset(BuildContext context, String uid, String login) async {
    if (!await confirmAction(context, title: 'Reset password?', message: 'The password will be reset to the configured default. The user must choose a new password at next login.', confirmLabel: 'Reset')) return;
    try {
      final pw = await AdminService.resetPassword(uid);
      if (context.mounted) await showPasswordDialog(context, title: 'Password reset', login: login, password: pw);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Backend.auth.currentUser?.uid;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createAdmin(context),
        icon: const Icon(Icons.admin_panel_settings),
        label: const Text('New admin'),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: AdminService.watch('users', null),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Unable to load accounts: ${snapshot.error}'));
          }
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.where((d) => ['admin','location_admin'].contains(d['role'])).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
            children: [
              Text('Administrator accounts', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              const Text('Only the Super Admin can create, disable, reset or delete administrator accounts.'),
              const SizedBox(height: 12),
              for (final doc in docs)
                Card(
                  child: ListTile(
                    leading: Icon(switch (doc['role']) {
                      'admin' => Icons.admin_panel_settings,
                      _ => Icons.support_agent,
                    }),
                    title: Text(doc['name'] as String? ?? ''),
                    subtitle: Text('${doc['email'] ?? ''} • ${doc['role'] == 'admin' ? 'Super admin' : 'Location admin'} • ${doc['locationId'] ?? ''}'),
                    trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                    IconButton(tooltip: 'Reset password', onPressed: '${doc['id']}' == me ? null : () => _reset(context, '${doc['id']}', '${doc['email'] ?? ''}'), icon: const Icon(Icons.lock_reset)),
                    Switch(
                      value: doc['active'] == true,
                      onChanged: '${doc['id']}' == me ? null : (v) => AdminService.setAccountActive('${doc['id']}', v),
                    ),
                  ]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
