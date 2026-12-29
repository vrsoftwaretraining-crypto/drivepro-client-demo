// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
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
    // The dialog owns (and disposes) its own controllers, so closing it can
    // never trigger the "_dependents.isEmpty" assertion.
    final result = await showDialog<Instructor>(
      context: context,
      builder: (_) => _InstructorFormDialog(current: current),
    );
    if (result == null) return;

    final repository = ref.read(instructorRepositoryProvider);
    try {
      if (current == null) {
        // Creates the instructor's login together with the instructor record.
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
        // Save the remaining profile fields (licence, photo, bio).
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
                            MapEntry('Experience', '${item.experienceYears} years'),
                            MapEntry('Students trained', '${item.studentsTrained}'),
                            MapEntry('Achievements', item.achievements),
                            MapEntry('Assigned vehicle ID', item.assignedVehicleId),
                            MapEntry('Working days', item.workingDays.join(', ')),
                            MapEntry('Working hours', item.workingHours),
                            MapEntry('Status', item.active ? 'Active' : 'Archived'),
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
                            '${item.phone}  â€¢  ${item.email}\nLicence: $licence',
                          ),
                        ),
                        isThreeLine: true,
                        trailing: canManage
                            ? PopupMenuButton<String>(
                                onSelected: (value) async {
                                  if (value == 'edit') {
                                    await _openForm(context, ref,
                                        current: item);
                                  } else if (value == 'restore') {
                                    await ref.read(instructorRepositoryProvider).update(Instructor(id:item.id,name:item.name,phone:item.phone,email:item.email,licenseNumber:item.licenseNumber,photoUrl:item.photoUrl,bio:item.bio,experienceYears:item.experienceYears,studentsTrained:item.studentsTrained,achievements:item.achievements,assignedVehicleId:item.assignedVehicleId,workingDays:item.workingDays,workingHours:item.workingHours,active:true));
                                    ref.invalidate(instructorsProvider);
                                  } else if (value == 'delete') {
                                    final ok = await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Permanently delete instructor?'),content:Text('Delete ${item.name} and their login/profile? Historical attendance and payout records are retained.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete permanently'))]));
                                    if(ok==true){await AdminService.deleteMember(role:'instructor', recordId:item.id, uid:item.id, email:item.email);ref.invalidate(instructorsProvider);}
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
                                  PopupMenuItem(value: 'restore', child: Text('Restore')),
                                  PopupMenuItem(value: 'delete', child: Text('Delete permanently')),
                                ],
                              )
                            : Chip(
                                label:
                                    Text(item.active ? 'Active' : 'Archived'),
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

/// Add / edit instructor dialog. It is a StatefulWidget so that its text
/// controllers live exactly as long as the dialog itself.
class _InstructorFormDialog extends StatefulWidget {
  const _InstructorFormDialog({this.current});

  final Instructor? current;

  @override
  State<_InstructorFormDialog> createState() => _InstructorFormDialogState();
}

class _InstructorFormDialogState extends State<_InstructorFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _license;
  late final TextEditingController _photoUrl;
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

  Future<void> _uploadPhoto() async {
    try { final url = await ProfilePhotoService.pickAndUpload(folder: 'instructors', userId: widget.current?.id ?? 'pending-${DateTime.now().microsecondsSinceEpoch}'); if (url != null && mounted) setState(() => _photoUrl.text = url); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Photo upload failed: $e'))); }
  }

  void _save() {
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

  Widget _input(
    TextEditingController controller,
    String label, {
    bool required = false,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return '$label is required.';
          }
          if (label.startsWith('Email')) {
            return ContactValidators.validateEmail(value, required: required);
          }
          if (label.startsWith('Phone') || label.startsWith('Mobile')) {
            return ContactValidators.validateUkMobile(value, required: required);
          }
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.current == null ? 'Add instructor' : 'Edit instructor'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 440),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 4),
                _input(_name, 'Full name', required: true),
                _input(_phone, 'Phone number',
                    required: true, keyboardType: TextInputType.phone),
                _input(
                  _email,
                  widget.current == null ? 'Email (used as login)' : 'Email address',
                  required: true,
                  keyboardType: TextInputType.emailAddress,
                ),
                _input(_license, 'Driving licence number'),
                _input(_photoUrl, 'Profile photo URL (HTTPS)'),
                Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: _uploadPhoto, icon: const Icon(Icons.upload), label: const Text('Upload profile photo'))),
                _input(_bio, 'Public profile / experience', maxLines: 3),
                _input(_experience, 'Experience (years)',
                    keyboardType: TextInputType.number),
                _input(_trained, 'Number of students trained',
                    keyboardType: TextInputType.number),
                _input(_achievements, 'Achievements (public)'),
                _input(_vehicleId, 'Assigned vehicle document ID'),
                _input(_days, 'Working days (comma separated)'),
                _input(_hours, 'Working hours'),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
