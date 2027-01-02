// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/instructor.dart';
import '../../../core/utils/contact_validators.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/services/school_service.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/services/profile_photo_service.dart';
import '../../../core/widgets/details_dialog.dart';
import '../../admin/presentation/credentials_dialog.dart';
import '../providers/instructor_providers.dart';
import '../../../core/utils/ui_helpers.dart';

class InstructorsPage extends ConsumerWidget {
  const InstructorsPage({super.key});

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    Instructor? current,
  }) async {
    final result = await showDialog<Instructor>(
      context: context,
      builder: (_) => _InstructorFormDialog(current: current),
    );
    if (result == null) return;

    final repository = ref.read(instructorRepositoryProvider);
    try {
      if (current == null) {
        final account = await SchoolService.createAccount(
          role: 'instructor',
          name: result.name,
          email: result.email,
          phone: result.phone,
          extra: {
            'assignedVehicleId': result.assignedVehicleId,
            'workingDays': result.workingDays,
            'workingHours': result.workingHours,
            'experienceYears': result.experienceYears,
            'studentsTrained': result.studentsTrained,
            'achievements': result.achievements,
          },
        );

        await repository.update(Instructor(
          id: account.uid,
          name: result.name,
          phone: result.phone,
          email: account.email,
          licenseNumber: result.licenseNumber,
          photoUrl: result.photoUrl,
          bio: result.bio,
          experienceYears: result.experienceYears,
          studentsTrained: result.studentsTrained,
          achievements: result.achievements,
          assignedVehicleId: result.assignedVehicleId,
          workingDays: result.workingDays,
          workingHours: result.workingHours,
        ));

        if (context.mounted) {
          await showCredentialsDialog(
            context,
            title: 'Instructor added',
            account: account,
            phone: result.phone,
          );
          ref.invalidate(instructorsProvider);
        }
      } else {
        await repository.update(result);
        ref.invalidate(instructorsProvider);
        if (context.mounted) {
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Instructor saved'),
              content: Text('${result.name} details have been saved.'),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to save instructor: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(appUserProvider).valueOrNull;
    final canManage = user?.isMainAdmin ?? false;
    final data = ref.watch(instructorsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Instructors'),
        actions: [
          if (canManage)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: () => _openForm(context, ref),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add instructor'),
              ),
            ),
        ],
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) =>
            Center(child: Text('Unable to load instructors: $error')),
        data: (items) {
          if (items.isEmpty) {
            return const Center(child: Text('No instructors added yet.'));
          }

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final licence = item.licenseNumber.isEmpty
                      ? 'Not provided'
                      : item.licenseNumber;

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () => showDetailsDialog(
                          context,
                          title: 'Instructor details',
                          photoUrl: item.photoUrl,
                          details: [
                            MapEntry('Name', item.name),
                            MapEntry('Phone', item.phone),
                            MapEntry('Email', item.email),
                            MapEntry('Licence number', item.licenseNumber),
                            MapEntry(
                                'Experience', '${item.experienceYears} years'),
                            MapEntry(
                                'Students trained', '${item.studentsTrained}'),
                            MapEntry('Achievements', item.achievements),
                            MapEntry(
                                'Assigned vehicle ID', item.assignedVehicleId),
                            MapEntry(
                                'Working days', item.workingDays.join(', ')),
                            MapEntry('Working hours', item.workingHours),
                            MapEntry(
                                'Status', item.active ? 'Active' : 'Archived'),
                            MapEntry('Instructor ID', item.id),
                            MapEntry('Bio', item.bio),
                          ],
                        ),
                        leading: item.photoUrl.isEmpty
                            ? CircleAvatar(
                                radius: 24,
                                backgroundColor:
                                    theme.colorScheme.primaryContainer,
                                child: Icon(
                                  Icons.badge_outlined,
                                  color: theme.colorScheme.primary,
                                ),
                              )
                            : CircleAvatar(
                                radius: 24,
                                backgroundImage: NetworkImage(item.photoUrl),
                              ),
                        title: Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${item.phone}  ΓÇó  ${item.email}\nLicence: $licence',
                          ),
                        ),
                        isThreeLine: true,
                        trailing: canManage
                            ? PopupMenuButton<String>(
                                onSelected: (value) async {
                                  if (value == 'edit') {
                                    await _openForm(
                                      context,
                                      ref,
                                      current: item,
                                    );
                                  } else if (value == 'restore') {
                                    await ref
                                        .read(instructorRepositoryProvider)
                                        .update(Instructor(
                                          id: item.id,
                                          name: item.name,
                                          phone: item.phone,
                                          email: item.email,
                                          licenseNumber: item.licenseNumber,
                                          photoUrl: item.photoUrl,
                                          bio: item.bio,
                                          experienceYears: item.experienceYears,
                                          studentsTrained: item.studentsTrained,
                                          achievements: item.achievements,
                                          assignedVehicleId:
                                              item.assignedVehicleId,
                                          workingDays: item.workingDays,
                                          workingHours: item.workingHours,
                                          active: true,
                                        ));
                                    ref.invalidate(instructorsProvider);
                                  } else if (value == 'delete') {
                                    final ok = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                        title: const Text(
                                          'Permanently delete instructor?',
                                        ),
                                        content: Text(
                                          'Delete ${item.name} and their login/profile? Historical attendance and payout records are retained.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, false),
                                            child: const Text('Cancel'),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(c, true),
                                            child: const Text(
                                                'Delete permanently'),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (ok == true) {
                                      await AdminService.deleteMember(
                                        role: 'instructor',
                                        recordId: item.id,
                                        uid: item.id,
                                        email: item.email,
                                      );
                                      ref.invalidate(instructorsProvider);
                                    }
                                  } else if (value == 'archive') {
                                    await ref
                                        .read(instructorRepositoryProvider)
                                        .archive(item.id);
                                    ref.invalidate(instructorsProvider);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'archive',
                                    child: Text('Archive'),
                                  ),
                                  PopupMenuItem(
                                    value: 'restore',
                                    child: Text('Restore'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete permanently'),
                                  ),
                                ],
                              )
                            : Chip(
                                label: Text(
                                  item.active ? 'Active' : 'Archived',
                                ),
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InstructorFormDialog extends StatefulWidget {
  const _InstructorFormDialog({this.current});

  final Instructor? current;

  @override
  State<_InstructorFormDialog> createState() => _InstructorFormDialogState();
}

class _InstructorFormDialogState extends State<_InstructorFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _license;
  late final TextEditingController _photoUrl;
  Uint8List? _localPhotoBytes;
  bool _photoUploading = false;
  late final TextEditingController _bio;
  late final TextEditingController _experience;
  late final TextEditingController _trained;
  late final TextEditingController _achievements;
  late final TextEditingController _vehicleId;
  late final TextEditingController _days;
  late final TextEditingController _hours;

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    _name = TextEditingController(text: c?.name ?? '');
    _phone = TextEditingController(text: c?.phone ?? '');
    _email = TextEditingController(text: c?.email ?? '');
    _license = TextEditingController(text: c?.licenseNumber ?? '');
    _photoUrl = TextEditingController(text: c?.photoUrl ?? '');
    _bio = TextEditingController(text: c?.bio ?? '');
    _experience = TextEditingController(text: '${c?.experienceYears ?? 0}');
    _trained = TextEditingController(text: '${c?.studentsTrained ?? 0}');
    _achievements = TextEditingController(text: c?.achievements ?? '');
    _vehicleId = TextEditingController(text: c?.assignedVehicleId ?? '');
    _days = TextEditingController(text: c?.workingDays.join(', ') ?? '');
    _hours = TextEditingController(text: c?.workingHours ?? '');
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _license.dispose();
    _photoUrl.dispose();
    _bio.dispose();
    _experience.dispose();
    _trained.dispose();
    _achievements.dispose();
    _vehicleId.dispose();
    _days.dispose();
    _hours.dispose();
    super.dispose();
  }

  void _scrollBy(double amount) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final target = (position.pixels + amount)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    _scrollController.animateTo(
      target.toDouble(),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
    );
  }

  KeyEventResult _handleScrollKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    // Keep arrow keys available for normal text editing.
    switch (event.logicalKey) {
      case LogicalKeyboardKey.pageDown:
        _scrollBy(300);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageUp:
        _scrollBy(-300);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.home:
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          );
          return KeyEventResult.handled;
        }
        break;
      case LogicalKeyboardKey.end:
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          );
          return KeyEventResult.handled;
        }
        break;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _uploadPhoto() async {
    if (_photoUploading) return;

    try {
      final bytes = await ProfilePhotoService.pickImageBytes();
      if (bytes == null || !mounted) return;

      setState(() {
        _localPhotoBytes = bytes;
        _photoUploading = true;
      });

      final url = await ProfilePhotoService.uploadBytes(
        bytes,
        folder: 'instructors',
        userId: widget.current?.id ??
            'pending-${DateTime.now().microsecondsSinceEpoch}',
      );

      if (!mounted) return;

      setState(() {
        _photoUrl.text = url;
        _photoUploading = false;
      });

    } catch (e) {
      if (!mounted) return;

      setState(() => _photoUploading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Photo upload failed: $e')),
      );
    }
  }

  void _save() {
    if (_photoUploading) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please wait for photo upload to finish.'),
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    Navigator.pop(
      context,
      Instructor(
        id: widget.current?.id ?? '',
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        licenseNumber: _license.text.trim(),
        photoUrl: _photoUrl.text.trim(),
        bio: _bio.text.trim(),
        experienceYears: int.tryParse(_experience.text.trim()) ?? 0,
        studentsTrained: int.tryParse(_trained.text.trim()) ?? 0,
        achievements: _achievements.text.trim(),
        assignedVehicleId: _vehicleId.text.trim(),
        workingDays: _days.text
            .split(',')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList(),
        workingHours: _hours.text.trim(),
        active: widget.current?.active ?? true,
      ),
    );
  }

  Widget _photoPicker() {
    return SizedBox(
      width: 116,
      child: Column(
        children: [
          Container(
            width: 116,
            height: 104,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade400),
              borderRadius: BorderRadius.circular(10),
              color: Colors.grey.shade100,
            ),
            clipBehavior: Clip.antiAlias,
            child: _localPhotoBytes != null
                ? Image.memory(
                    _localPhotoBytes!,
                    fit: BoxFit.cover,
                    width: 116,
                    height: 104,
                  )
                : _photoUrl.text.trim().isNotEmpty
                    ? Image.network(
                        _photoUrl.text.trim(),
                        fit: BoxFit.cover,
                        width: 116,
                        height: 104,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.broken_image_outlined,
                          size: 34,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline,
                        size: 42,
                        color: Colors.grey,
                      ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 116,
            child: OutlinedButton(
              onPressed: _photoUploading ? null : _uploadPhoto,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 9,
                ),
              ),
              child: _photoUploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, size: 16),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Add Photo',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    bool required = false,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: maxLines > 1,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
        ),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return '$label is required.';
          }
          if (label.startsWith('Email')) {
            return ContactValidators.validateEmail(
              value,
              required: required,
            );
          }
          if (label.startsWith('Phone') || label.startsWith('Mobile')) {
            return ContactValidators.validateUkMobile(
              value,
              required: required,
            );
          }
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final dialogHeight = (height * 0.65).clamp(280.0, 620.0);

    return AlertDialog(
      title: Text(
        widget.current == null ? 'Add instructor' : 'Edit instructor',
      ),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 440),
        height: dialogHeight,
        child: Focus(
          onKeyEvent: _handleScrollKey,
          child: Scrollbar(
            controller: _scrollController,
            thumbVisibility: true,
            trackVisibility: true,
            interactive: true,
            thickness: 10,
            radius: const Radius.circular(8),
            child: SingleChildScrollView(
              controller: _scrollController,
              primary: false,
              padding: const EdgeInsets.only(right: 14, top: 4, bottom: 8),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _input(_name, 'Full name', required: true),
                              _input(
                                _phone,
                                'Phone number',
                                required: true,
                                keyboardType: TextInputType.phone,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        _photoPicker(),
                      ],
                    ),
                    _input(
                      _email,
                      widget.current == null
                          ? 'Email (used as login)'
                          : 'Email address',
                      required: true,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    _input(_license, 'Driving licence number'),
                    _input(
                      _bio,
                      'Public profile / experience',
                      maxLines: 3,
                    ),
                    _input(
                      _experience,
                      'Experience (years)',
                      keyboardType: TextInputType.number,
                    ),
                    _input(
                      _trained,
                      'Number of students trained',
                      keyboardType: TextInputType.number,
                    ),
                    _input(_achievements, 'Achievements (public)'),
                    _input(_vehicleId, 'Assigned vehicle document ID'),
                    _input(_days, 'Working days (comma separated)'),
                    _input(_hours, 'Working hours'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _photoUploading ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
