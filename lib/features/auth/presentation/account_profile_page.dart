import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/provider_config.dart';
import '../../../core/models/app_user.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/services/backend.dart';
import '../../../core/services/profile_photo_service.dart';
import '../../../core/utils/contact_validators.dart';

class AccountProfilePage extends StatefulWidget {
  const AccountProfilePage({required this.user, this.onNavigate, super.key});

  final AppUser user;
  final ValueChanged<int>? onNavigate;

  @override
  State<AccountProfilePage> createState() => _AccountProfilePageState();
}

class _AccountProfilePageState extends State<AccountProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.name);
  late final _phone = TextEditingController();
  String _email = '';
  String _photoUrl = '';
  bool _loading = true;
  bool _busy = false;

  Future<void> _goBack() async {
    await Navigator.of(context).maybePop();
  }

  String get _memberCollection => widget.user.role == 'student'
      ? 'students'
      : widget.user.role == 'instructor'
          ? 'instructors'
          : 'users';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      Map<String, dynamic> data;
      if (ProviderConfig.hasApi) {
        data = await DriveProApi.instance.get('/v1/me');
        if (widget.user.role == 'student' || widget.user.role == 'instructor') {
          final member = await DriveProApi.instance.get(
            '/v1/$_memberCollection/${Uri.encodeComponent(widget.user.uid)}',
          );
          data = {...data, ...member};
        }
      } else {
        final userDoc = await Backend.firestore
            .collection('users')
            .doc(widget.user.uid)
            .get();
        data = userDoc.data() ?? <String, dynamic>{};
        if (widget.user.role == 'student' || widget.user.role == 'instructor') {
          final member = await Backend.firestore
              .collection(_memberCollection)
              .doc(widget.user.uid)
              .get();
          data = {...data, ...?member.data()};
        }
      }
      _name.text = (data['name'] as String? ?? widget.user.name);
      _phone.text = (data['phone'] as String? ?? '');
      _email = (data['email'] as String? ?? widget.user.email);
      _photoUrl = (data['photoUrl'] as String? ?? '');
    } catch (error) {
      if (mounted) _notice('Profile could not be loaded: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save({String? photoUrl}) async {
    if (photoUrl == null && !(_formKey.currentState?.validate() ?? false))
      return;
    setState(() => _busy = true);
    final patch = <String, dynamic>{
      if (photoUrl == null) 'name': _name.text.trim(),
      if (photoUrl == null) 'phone': _phone.text.trim(),
      if (photoUrl != null) 'photoUrl': photoUrl,
    };
    try {
      if (ProviderConfig.hasApi) {
        await DriveProApi.instance.patch('/v1/me/profile', patch);
      } else {
        final batch = Backend.firestore.batch();
        batch.set(
          Backend.firestore.collection('users').doc(widget.user.uid),
          {...patch, 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true),
        );
        if (widget.user.role == 'student' || widget.user.role == 'instructor') {
          batch.update(
            Backend.firestore
                .collection(_memberCollection)
                .doc(widget.user.uid),
            {...patch, 'updatedAt': FieldValue.serverTimestamp()},
          );
        }
        if (widget.user.role == 'instructor' && patch.containsKey('photoUrl')) {
          batch.set(
            Backend.firestore
                .collection('public_instructors')
                .doc(widget.user.uid),
            {'photoUrl': patch['photoUrl']},
            SetOptions(merge: true),
          );
        }
        await batch.commit();
        if (photoUrl == null && _name.text.trim().isNotEmpty) {
          await FirebaseAuth.instance.currentUser
              ?.updateDisplayName(_name.text.trim());
        }
      }
      if (photoUrl != null) _photoUrl = photoUrl;
      if (mounted) {
        setState(() {});
        _notice(
            photoUrl == null ? 'Profile updated.' : 'Profile photo updated.');
      }
    } catch (error) {
      if (mounted) _notice('Profile update failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadPhoto() async {
    setState(() => _busy = true);
    try {
      final url = await ProfilePhotoService.pickAndUpload(
        folder: widget.user.role,
        userId: widget.user.uid,
      );
      if (url != null) await _save(photoUrl: url);
    } catch (error) {
      if (mounted) _notice('Photo upload failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removePhoto() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove profile photo?'),
        content: const Text('Your profile will show the default avatar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep photo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove photo'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _save(photoUrl: '');
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final menuItems = widget.user.role == 'student'
        ? const <(int, String, IconData)>[
            (0, 'Overview', Icons.dashboard_rounded),
            (2, 'Schedule slots', Icons.calendar_month_rounded),
            (3, 'Lessons & progress', Icons.route_rounded),
            (4, 'Fee payments', Icons.account_balance_wallet_rounded),
            (5, 'Attendance records', Icons.fact_check_rounded),
            (6, 'Notifications', Icons.notifications_active_rounded),
          ]
        : const <(int, String, IconData)>[
            (0, 'Overview', Icons.dashboard_rounded),
            (2, 'Mark attendance', Icons.fact_check_rounded),
            (3, 'Schedule slots', Icons.calendar_month_rounded),
            (4, 'Lessons & schedule', Icons.event_note_rounded),
            (5, 'Fee payments', Icons.payments_rounded),
            (6, 'Attendance records', Icons.history_rounded),
            (7, 'Assigned students', Icons.groups_rounded),
          ];
    return Scaffold(
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(widget.user.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(widget.user.role == 'student' ? 'Student menu' : 'Instructor menu'),
              ),
              const Divider(),
              for (final item in menuItems)
                ListTile(
                  leading: Icon(item.$3),
                  title: Text(item.$2),
                  onTap: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).pop();
                    widget.onNavigate?.call(item.$1);
                  },
                ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        title: const Text('My profile'),
        actions: [
          IconButton(tooltip: 'Back to dashboard', onPressed: _goBack, icon: const Icon(Icons.arrow_back_rounded)),
        ],
      ),
      body: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): _CloseProfileIntent(),
          SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
              _CloseProfileIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _CloseProfileIntent: CallbackAction<_CloseProfileIntent>(
              onInvoke: (_) {
                _goBack();
                return null;
              },
            ),
          },
          child: ColoredBox(
            color: const Color(0xFFF3F6FB),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text('Manage your contact details and profile photo.',
                        style: Theme.of(context)
                            .textTheme
                            .bodyLarge
                            ?.copyWith(color: colors.onSurfaceVariant)),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: LayoutBuilder(builder: (context, constraints) {
                          final compact = constraints.maxWidth < 520;
                          final avatar = CircleAvatar(
                            radius: compact ? 38 : 46,
                            backgroundColor: colors.primaryContainer,
                            backgroundImage: _photoUrl.isNotEmpty
                                ? NetworkImage(_photoUrl)
                                : null,
                            child: _photoUrl.isEmpty
                                ? Icon(Icons.person_rounded,
                                    size: compact ? 38 : 46,
                                    color: colors.onPrimaryContainer)
                                : null,
                          );
                          final photoDescription = Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Profile photo',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 4),
                                  Text(
                                      _photoUrl.isEmpty
                                          ? 'Add a clear photo so your school team can recognise you.'
                                          : 'Your current photo is visible on your profile.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: colors.onSurfaceVariant)),
                                ]),
                          );
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (compact)
                                  Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        avatar,
                                        const SizedBox(width: 14),
                                        photoDescription
                                      ])
                                else
                                  Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        avatar,
                                        const SizedBox(width: 18),
                                        photoDescription
                                      ]),
                                const SizedBox(height: 18),
                                Wrap(spacing: 10, runSpacing: 10, children: [
                                  FilledButton.icon(
                                    onPressed: _busy ? null : _uploadPhoto,
                                    icon: _busy
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                        : const Icon(Icons.upload_rounded),
                                    label: Text(_busy
                                        ? 'Working…'
                                        : (_photoUrl.isEmpty
                                            ? 'Add photo'
                                            : 'Change photo')),
                                  ),
                                  if (_photoUrl.isNotEmpty)
                                    OutlinedButton.icon(
                                        onPressed: _busy ? null : _removePhoto,
                                        icon: const Icon(
                                            Icons.delete_outline_rounded),
                                        label: const Text('Remove photo')),
                                ]),
                              ]);
                        }),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: _loading
                            ? const Center(
                                child: Padding(
                                    padding: EdgeInsets.all(20),
                                    child: CircularProgressIndicator()))
                            : Form(
                                key: _formKey,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text('Personal details',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                          controller: _name,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          decoration: const InputDecoration(
                                              labelText: 'Full name',
                                              prefixIcon:
                                                  Icon(Icons.badge_outlined)),
                                          validator: (value) =>
                                              (value ?? '').trim().length < 2
                                                  ? 'Enter your full name.'
                                                  : null),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                          initialValue: _email,
                                          readOnly: true,
                                          decoration: const InputDecoration(
                                              labelText: 'Email address',
                                              prefixIcon:
                                                  Icon(Icons.email_outlined))),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                          controller: _phone,
                                          keyboardType: TextInputType.phone,
                                          decoration: const InputDecoration(
                                              labelText: 'Phone number',
                                              prefixIcon:
                                                  Icon(Icons.phone_outlined)),
                                          validator: (value) =>
                                              ContactValidators.validateUkMobile(value, required: false)),
                                      const SizedBox(height: 18),
                                      Align(
                                          alignment: Alignment.centerRight,
                                          child: FilledButton.icon(
                                              onPressed:
                                                  _busy ? null : () => _save(),
                                              icon: const Icon(
                                                  Icons.save_outlined),
                                              label:
                                                  const Text('Save profile'))),
                                    ]),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloseProfileIntent extends Intent {
  const _CloseProfileIntent();
}
