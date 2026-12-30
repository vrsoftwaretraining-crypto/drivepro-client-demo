import 'dart:typed_data';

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
  Uint8List? _pendingPhotoBytes;
  bool _photoNeedsUpload = false;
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
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      // Upload first. Do not write a new photo URL to the profile unless
      // Cloudinary returns a valid HTTPS URL successfully.
      var resolvedPhotoUrl = photoUrl;
      if (resolvedPhotoUrl == null && _photoNeedsUpload) {
        final bytes = _pendingPhotoBytes;
        if (bytes == null || bytes.isEmpty) {
          throw StateError('Please select the profile photo again.');
        }
        resolvedPhotoUrl = await ProfilePhotoService.uploadBytes(
          bytes,
          folder: widget.user.role,
          userId: widget.user.uid,
        );
      }

      final patch = <String, dynamic>{
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        if (resolvedPhotoUrl != null) 'photoUrl': resolvedPhotoUrl,
      };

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
          batch.set(
            Backend.firestore
                .collection(_memberCollection)
                .doc(widget.user.uid),
            {...patch, 'updatedAt': FieldValue.serverTimestamp()},
            SetOptions(merge: true),
          );
        }
        if (widget.user.role == 'instructor' &&
            patch.containsKey('photoUrl')) {
          batch.set(
            Backend.firestore
                .collection('public_instructors')
                .doc(widget.user.uid),
            {'photoUrl': patch['photoUrl']},
            SetOptions(merge: true),
          );
        }
        await batch.commit();
        if (_name.text.trim().isNotEmpty) {
          await FirebaseAuth.instance.currentUser
              ?.updateDisplayName(_name.text.trim());
        }
      }

      if (resolvedPhotoUrl != null) {
        _photoUrl = resolvedPhotoUrl;
        _pendingPhotoBytes = null;
        _photoNeedsUpload = false;
      }
      if (mounted) {
        setState(() {});
        _notice(resolvedPhotoUrl != null
            ? 'Profile updated. Photo saved successfully.'
            : 'Profile updated.');
      }
    } catch (error) {
      if (mounted) {
        _notice('Profile save failed: $error. Your existing saved photo was kept.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadPhoto() async {
    try {
      final bytes = await ProfilePhotoService.pickImageBytes();
      if (bytes == null || !mounted) return;
      setState(() {
        _pendingPhotoBytes = bytes;
        _photoNeedsUpload = true;
      });
      _notice('Photo selected. Preview it, then tap Save profile to upload.');
    } catch (error) {
      if (mounted) _notice('Could not select photo: $error');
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
    if (confirmed == true && mounted) {
      setState(() {
        _pendingPhotoBytes = null;
        _photoNeedsUpload = false;
      });
      await _save(photoUrl: '');
    }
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
            (1, 'My profile', Icons.account_circle_rounded),
            (2, 'Schedule slots', Icons.calendar_month_rounded),
            (3, 'Lessons & progress', Icons.route_rounded),
            (4, 'Fee payments', Icons.account_balance_wallet_rounded),
            (5, 'Attendance records', Icons.fact_check_rounded),
            (6, 'Notifications', Icons.notifications_active_rounded),
          ]
        : const <(int, String, IconData)>[
            (0, 'Overview', Icons.dashboard_rounded),
            (1, 'My profile', Icons.account_circle_rounded),
            (2, 'Mark attendance', Icons.fact_check_rounded),
            (3, 'Schedule slots', Icons.calendar_month_rounded),
            (4, 'Lessons & schedule', Icons.event_note_rounded),
            (5, 'Fee payments', Icons.payments_rounded),
            (6, 'Attendance records', Icons.history_rounded),
            (7, 'Assigned students', Icons.groups_rounded),
          ];
    return Scaffold(
      drawer: Drawer(
        child: SafeArea(child: _buildProfileSidebar(menuItems, drawer: true)),
      ),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: MediaQuery.sizeOf(context).width < 700
            ? Builder(
                builder: (context) => IconButton(
                  tooltip: 'Open menu',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu_rounded),
                ),
              )
            : null,
        title: Text(
          widget.user.role == 'student'
              ? 'Motor Driving | Student dashboard'
              : 'Motor Driving | Instructor dashboard',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final showSidebar = constraints.maxWidth >= 700;
          return Row(
            children: [
              if (showSidebar)
                SizedBox(
                  width: 258,
                  child: _buildProfileSidebar(menuItems, drawer: false),
                ),
              Expanded(
                child: Shortcuts(
                  shortcuts: const <ShortcutActivator, Intent>{
                    SingleActivator(LogicalKeyboardKey.escape):
                        _CloseProfileIntent(),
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
                              Text(
                                  'Manage your contact details and profile photo.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                          color: colors.onSurfaceVariant)),
                              const SizedBox(height: 18),
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: LayoutBuilder(
                                      builder: (context, constraints) {
                                    final compact = constraints.maxWidth < 520;
                                    final avatar = CircleAvatar(
                                      radius: compact ? 38 : 46,
                                      backgroundColor: colors.primaryContainer,
                                      backgroundImage: _pendingPhotoBytes != null
                                          ? MemoryImage(_pendingPhotoBytes!)
                                          : (_photoUrl.isNotEmpty
                                              ? NetworkImage(_photoUrl)
                                              : null),
                                      child: _pendingPhotoBytes == null &&
                                              _photoUrl.isEmpty
                                          ? Icon(Icons.person_rounded,
                                              size: compact ? 38 : 46,
                                              color: colors.onPrimaryContainer)
                                          : null,
                                    );
                                    final photoDescription = Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text('Profile photo',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w800)),
                                            const SizedBox(height: 4),
                                            Text(
                                                _photoNeedsUpload
                                                    ? 'New photo selected. Save profile to upload and apply it.'
                                                    : (_photoUrl.isEmpty
                                                        ? 'Add a clear photo so your school team can recognise you.'
                                                        : 'Your current photo is visible on your profile.'),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant)),
                                          ]),
                                    );
                                    return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                          Wrap(
                                              spacing: 10,
                                              runSpacing: 10,
                                              children: [
                                                FilledButton.icon(
                                                  onPressed: _busy
                                                      ? null
                                                      : _uploadPhoto,
                                                  icon: _busy
                                                      ? const SizedBox(
                                                          width: 18,
                                                          height: 18,
                                                          child:
                                                              CircularProgressIndicator(
                                                                  strokeWidth:
                                                                      2))
                                                      : const Icon(
                                                          Icons.upload_rounded),
                                                  label: Text(_busy
                                                      ? 'Working…'
                                                      : (_photoUrl.isEmpty
                                                          ? 'Add photo'
                                                          : 'Change photo')),
                                                ),
                                                if (_photoUrl.isNotEmpty)
                                                  OutlinedButton.icon(
                                                      onPressed: _busy
                                                          ? null
                                                          : _removePhoto,
                                                      icon: const Icon(Icons
                                                          .delete_outline_rounded),
                                                      label: const Text(
                                                          'Remove photo')),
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
                                              child:
                                                  CircularProgressIndicator()))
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
                                                            fontWeight:
                                                                FontWeight
                                                                    .w800)),
                                                const SizedBox(height: 16),
                                                TextFormField(
                                                    controller: _name,
                                                    textCapitalization:
                                                        TextCapitalization
                                                            .words,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'Full name',
                                                            prefixIcon: Icon(Icons
                                                                .badge_outlined)),
                                                    validator: (value) => (value ??
                                                                    '')
                                                                .trim()
                                                                .length <
                                                            2
                                                        ? 'Enter your full name.'
                                                        : null),
                                                const SizedBox(height: 12),
                                                TextFormField(
                                                    initialValue: _email,
                                                    readOnly: true,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'Email address',
                                                            prefixIcon: Icon(Icons
                                                                .email_outlined))),
                                                const SizedBox(height: 12),
                                                TextFormField(
                                                    controller: _phone,
                                                    keyboardType:
                                                        TextInputType.phone,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'Phone number',
                                                            prefixIcon: Icon(Icons
                                                                .phone_outlined)),
                                                    validator: (value) =>
                                                        ContactValidators
                                                            .validateUkMobile(
                                                                value,
                                                                required:
                                                                    false)),
                                                const SizedBox(height: 18),
                                                Align(
                                                    alignment:
                                                        Alignment.centerRight,
                                                    child: FilledButton.icon(
                                                        onPressed: _busy
                                                            ? null
                                                            : () => _save(),
                                                        icon: const Icon(Icons
                                                            .save_outlined),
                                                        label: const Text(
                                                            'Save profile'))),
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
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProfileSidebar(
    List<(int, String, IconData)> menuItems, {
    required bool drawer,
  }) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF101A35), Color(0xFF172B52), Color(0xFF1B3B68)],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x220B1730),
            blurRadius: 18,
            offset: Offset(5, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFFB7D6FF),
                  child: Text(
                    widget.user.name.trim().isEmpty
                        ? '?'
                        : widget.user.name.trim()[0].toUpperCase(),
                    style: const TextStyle(
                      color: Color(0xFF12213F),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        widget.user.role == 'student'
                            ? 'Student workspace'
                            : 'Instructor workspace',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFB9CBE7),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Divider(color: Color(0xFF355078)),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
              itemCount: menuItems.length,
              separatorBuilder: (_, __) => const SizedBox(height: 5),
              itemBuilder: (context, index) {
                final item = menuItems[index];
                final selected = item.$1 == 1;
                return Material(
                  color: selected
                      ? const Color(0xFF287BE5)
                      : const Color(0xFF1B3155),
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () {
                      if (selected) {
                        if (drawer) Navigator.of(context).pop();
                        return;
                      }
                      if (drawer) Navigator.of(context).pop();
                      Navigator.of(context).maybePop();
                      widget.onNavigate?.call(item.$1);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: selected
                              ? Colors.white.withValues(alpha: .26)
                              : const Color(0xFF355078),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            item.$3,
                            color: selected
                                ? Colors.white
                                : const Color(0xFFBFD4F5),
                            size: 21,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.$2,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFFF3F6FC),
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (selected)
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Divider(color: Color(0xFF355078)),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'DrivePro • ${widget.user.role.toUpperCase()}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFB9CBE7),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CloseProfileIntent extends Intent {
  const _CloseProfileIntent();
}
