// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/school_location.dart';
import '../../../core/providers/scope_providers.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/utils/contact_validators.dart';
import '../../../core/services/backend.dart';
import '../../../core/services/school_service.dart';
import '../../../core/utils/ui_helpers.dart';

/// Main admin only: locations (branches), location-admin logins and the default password for new members.
class LocationsPage extends ConsumerWidget {
  const LocationsPage({super.key});

  Future<void> _editLocation(BuildContext context, {SchoolLocation? current}) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _LocationDialog(current: current),
    );
    if (result == null || !context.mounted) return;
    try {
      await AdminService.saveLocation(id: current?.id, name: result.$1, address: result.$2, active: current?.active ?? true);
    } catch (e) {
      if (context.mounted) showSnack(context, '$e');
    }
  }

  Future<void> _newOperator(BuildContext context, List<SchoolLocation> locations) async {
    if (locations.isEmpty) {
      showSnack(context, 'Add a location first.');
      return;
    }
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _OperatorDialog(locations: locations),
    );
    if (result == null || !context.mounted) return;
    try {
      final account = await AdminService.createLocationAdmin(
        locationId: result['location']!,
        name: result['name']!,
        username: result['username']!,
        password: result['password']!,
        phone: result['phone']!,
      );
      if (!context.mounted) return;
      await showPasswordDialog(
        context,
        title: 'Location admin created',
        login: account.email,
        password: account.temporaryPassword,
      );
    } catch (e) {
      if (context.mounted) showSnack(context, '$e');
    }
  }

  Future<void> _reset(BuildContext context, String uid, String login) async {
    if (!await confirmAction(
      context,
      title: 'Reset password?',
      message: 'The password of $login will be set back to the default password and they must choose a new one at the next login.',
      confirmLabel: 'Reset',
    )) {
      return;
    }
    try {
      final pw = await AdminService.resetPassword(uid);
      if (context.mounted) await showPasswordDialog(context, title: 'Password reset', login: login, password: pw);
    } catch (e) {
      if (context.mounted) showSnack(context, '$e');
    }
  }

  Future<void> _delete(BuildContext context, String uid, String email, String username, String name) async {
    if (!await confirmAction(
      context,
      title: 'Delete location admin?',
      message: '$name will not be able to sign in any more.',
      confirmLabel: 'Delete',
      danger: true,
    )) {
      return;
    }
    try {
      await AdminService.deleteLoginAccount(uid: uid, email: email, username: username);
    } catch (e) {
      if (context.mounted) showSnack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locations = ref.watch(locationsProvider).valueOrNull ?? const <SchoolLocation>[];
    final names = ref.watch(locationNamesProvider);
    final me = Backend.auth.currentUser?.uid;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Locations & team', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        const Text('Super admin: create locations and location admins. Location admins can view and book for their own location, but cannot create, edit or delete students, instructors, vehicles, or payments.'),
        const SizedBox(height: 16),
        const _DefaultPasswordCard(),
        const SizedBox(height: 8),
        Row(children: [
          Text('Locations', style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          FilledButton.icon(onPressed: () => _editLocation(context), icon: const Icon(Icons.add_location_alt_outlined), label: const Text('Add location')),
        ]),
        const SizedBox(height: 8),
        if (locations.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No locations yet. Add your first location.'))),
        for (final l in locations)
          Card(
            child: ListTile(
              leading: const Icon(Icons.location_city_outlined),
              title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(l.address.isEmpty ? 'No address' : l.address),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Edit', onPressed: () => _editLocation(context, current: l), icon: const Icon(Icons.edit_outlined)),
                Switch(
                  value: l.active,
                  onChanged: (v) => AdminService.setLocationActive(l.id, v),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 22),
        Row(children: [
          Text('Location admins', style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          FilledButton.icon(onPressed: () => _newOperator(context, locations), icon: const Icon(Icons.person_add_alt_1), label: const Text('New location admin')),
        ]),
        const SizedBox(height: 8),
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: AdminService.watch('users', null),
          builder: (context, snap) {
            if (snap.hasError) return Text('Unable to load location admins: ${snap.error}');
            if (!snap.hasData) return const LinearProgressIndicator();
            final docs = snap.data!.where((d) => d['role'] == 'location_admin').toList();
            if (docs.isEmpty) return const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No location admins yet.')));
            return Column(children: [
              for (final d in docs)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.support_agent),
                    title: Text(d['name'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Username: ${d['username'] ?? d['email']}  •  ${names[d['locationId']] ?? 'Unknown location'}'),
                    trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                      IconButton(
                        tooltip: 'Reset password',
                        onPressed: () => _reset(context, '${d['id']}', '${d['username'] ?? d['email']}'),
                        icon: const Icon(Icons.lock_reset),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: '${d['id']}' == me
                            ? null
                            : () => _delete(context, '${d['id']}', '${d['email'] ?? ''}', '${d['username'] ?? ''}', '${d['name'] ?? ''}'),
                        icon: const Icon(Icons.delete_outline),
                      ),
                      Switch(
                        value: d['active'] == true,
                        onChanged: (v) => AdminService.setAccountActive('${d['id']}', v),
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

/// Default password every new student / instructor gets.
class _DefaultPasswordCard extends StatefulWidget {
  const _DefaultPasswordCard();

  @override
  State<_DefaultPasswordCard> createState() => _DefaultPasswordCardState();
}

class _DefaultPasswordCardState extends State<_DefaultPasswordCard> {
  final _controller = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    SchoolService.defaultPassword().then((v) {
      if (mounted) _controller.text = v;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await SchoolService.saveDefaultPassword(_controller.text);
      if (mounted) showSnack(context, 'Default password saved. New members get this password.');
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Default password for new members', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Every student and instructor you add signs in with their e-mail and this password. At the first login they must choose their own password and save security questions.'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: _controller, decoration: const InputDecoration(labelText: 'Default password (min 6 characters)'))),
            const SizedBox(width: 12),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
          ]),
        ]),
      ),
    );
  }
}

class _LocationDialog extends StatefulWidget {
  const _LocationDialog({this.current});

  final SchoolLocation? current;

  @override
  State<_LocationDialog> createState() => _LocationDialogState();
}

class _LocationDialogState extends State<_LocationDialog> {
  late final _name = TextEditingController(text: widget.current?.name ?? '');
  late final _address = TextEditingController(text: widget.current?.address ?? '');
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.current == null ? 'Add location' : 'Edit location'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 400),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Location name'), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            TextFormField(controller: _address, decoration: const InputDecoration(labelText: 'Address (optional)')),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, (_name.text.trim(), _address.text.trim()));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _OperatorDialog extends StatefulWidget {
  const _OperatorDialog({required this.locations});

  final List<SchoolLocation> locations;

  @override
  State<_OperatorDialog> createState() => _OperatorDialogState();
}

class _OperatorDialogState extends State<_OperatorDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late String _location = widget.locations.first.id;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New location admin'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 420),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: _location,
                decoration: const InputDecoration(labelText: 'Location'),
                items: [for (final l in widget.locations) DropdownMenuItem(value: l.id, child: Text(l.name))],
                onChanged: (v) => setState(() => _location = v ?? _location),
              ),
              TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
              TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone'), validator: ContactValidators.validateIndiaMobile),
              TextFormField(
                controller: _username,
                decoration: const InputDecoration(labelText: 'Username (for login)'),
                validator: (v) => RegExp(r'^[A-Za-z0-9._-]{3,30}$').hasMatch((v ?? '').trim()) ? null : '3-30 letters, numbers . _ -',
              ),
              TextFormField(
                controller: _password,
                decoration: const InputDecoration(labelText: 'Password (min 6 characters)'),
                validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'location': _location,
              'name': _name.text.trim(),
              'phone': _phone.text.trim(),
              'username': _username.text.trim(),
              'password': _password.text,
            });
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
