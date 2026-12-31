// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/details_dialog.dart';

import '../../../core/models/student.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/services/school_service.dart';
import '../../../core/services/admin_service.dart';
import '../../admin/presentation/credentials_dialog.dart';
import '../providers/student_providers.dart';
import 'student_form_dialog.dart';

class StudentsPage extends ConsumerStatefulWidget {
  const StudentsPage({super.key});

  @override
  ConsumerState<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends ConsumerState<StudentsPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _addStudent() async {
    final student = await showDialog<Student>(
      context: context,
      builder: (_) => const StudentFormDialog(),
    );
    if (student == null || !mounted) return;

    try {
      // Creates the student's login together with the student record.
      final account = await SchoolService.createAccount(
        role: 'student',
        name: student.name,
        email: student.email,
        phone: student.phone,
        activate: true,
        extra: {
          'course': student.course.trim(),
          'totalFee': student.totalFee,
          'paidFee': student.paidFee,
          'photoUrl': student.photoUrl,
        },
      );
      if (!mounted) return;
      await showCredentialsDialog(
        context,
        title: 'Student added',
        account: account,
        phone: student.phone,
      );
      ref.invalidate(studentsProvider);
    } catch (error) {
      if (mounted) _showError('Unable to add student: $error');
    }
  }

  Future<void> _editStudent(Student current) async {
    final updated = await showDialog<Student>(
      context: context,
      builder: (_) => StudentFormDialog(student: current),
    );
    if (updated == null || !mounted) return;

    try {
      await ref.read(studentRepositoryProvider).updateStudent(updated);
      ref.invalidate(studentsProvider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Student saved'),
          content: Text('${updated.name} details have been saved.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) _showError('Unable to update student: $error');
    }
  }

  Future<void> _archiveStudent(Student student) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive student?'),
        content: Text('Archive ${student.name}? They will remain in records.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(studentRepositoryProvider).archiveStudent(student.id);
      ref.invalidate(studentsProvider);
    } catch (error) {
      if (mounted) _showError('Unable to archive student: $error');
    }
  }

  Future<void> _restoreStudent(Student student) async {
    try { await ref.read(studentRepositoryProvider).updateStudent(Student(id:student.id,name:student.name,phone:student.phone,email:student.email,course:student.course,totalFee:student.totalFee,paidFee:student.paidFee,active:true,createdAt:student.createdAt,photoUrl:student.photoUrl)); ref.invalidate(studentsProvider); }
    catch(e){if(mounted)_showError('Unable to restore student: $e');}
  }

  Future<void> _deleteStudent(Student student) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Permanently delete student?'),
      content: Text('Delete ${student.name} and their login/profile? Historical payment and attendance records are retained for audit.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete permanently'))],
    ));
    if (ok != true || !mounted) return;
    try {
      await AdminService.deleteMember(role:'student', recordId:student.id, uid:student.id, email:student.email);
      ref.invalidate(studentsProvider);
    } catch (e) { if (mounted) _showError('Unable to delete student: $e'); }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(studentsProvider);
    final user = ref.watch(appUserProvider).valueOrNull;
    final canManage = user?.isMainAdmin ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Students'),
        actions: [
          if (canManage)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _addStudent,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add student'),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search by name, phone or course',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: studentsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Center(
                  child: Text('Unable to load students: $error'),
                ),
                data: (students) {
                  final filtered = students.where((student) {
                    final matches =
                        student.name.toLowerCase().contains(_query) ||
                            student.phone.toLowerCase().contains(_query) ||
                            student.course.toLowerCase().contains(_query);
                    return matches;
                  }).toList();

                  if (filtered.isEmpty) {
                    return const Center(
                      child: Text('No students found. Add your first student.'),
                    );
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 680) {
                        return ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) => _StudentCard(
                            student: filtered[index],
                            canEdit: canManage,
                            onEdit: () => _editStudent(filtered[index]),
                            onArchive: () => _archiveStudent(filtered[index]),
                            onDelete: () => _deleteStudent(filtered[index]),
                            onRestore: () => _restoreStudent(filtered[index]),
                          ),
                        );
                      }

                      return SingleChildScrollView(
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              showCheckboxColumn: false,
                              columns: const [
                                DataColumn(label: Text('Name')),
                                DataColumn(label: Text('Phone')),
                                DataColumn(label: Text('Course')),
                                DataColumn(label: Text('Total fee')),
                                DataColumn(label: Text('Paid')),
                                DataColumn(label: Text('Pending')),
                                DataColumn(label: Text('Status')),
                                DataColumn(label: Text('Actions')),
                              ],
                              rows: filtered.map((student) {
                                return DataRow(
                                  onSelectChanged: (_) => showDetailsDialog(
                                    context,
                                    title: 'Student details',
                                    photoUrl: student.photoUrl,
                                    details: [
                                      MapEntry('Name', student.name),
                                      MapEntry('Phone', student.phone),
                                      MapEntry('Email', student.email),
                                      MapEntry('Course', student.course),
                                      MapEntry('Total fee', NumberFormat.currency(locale: 'en_GB', symbol: 'Â£', decimalDigits: 0).format(student.totalFee)),
                                      MapEntry('Paid', NumberFormat.currency(locale: 'en_GB', symbol: 'Â£', decimalDigits: 0).format(student.paidFee)),
                                      MapEntry('Pending', NumberFormat.currency(locale: 'en_GB', symbol: 'Â£', decimalDigits: 0).format(student.pendingFee)),
                                      MapEntry('Status', student.active ? 'Active' : 'Archived'),
                                      MapEntry('Student ID', student.id),
                                      if (student.createdAt != null) MapEntry('Created', DateFormat.yMMMd().add_jm().format(student.createdAt!)),
                                    ],
                                  ),
                                  cells: [
                                    DataCell(Text(student.name)),
                                    DataCell(Text(student.phone)),
                                    DataCell(Text(student.course)),
                                    DataCell(Text(_money(student.totalFee))),
                                    DataCell(Text(_money(student.paidFee))),
                                    DataCell(Text(_money(student.pendingFee))),
                                    DataCell(
                                        _StatusChip(active: student.active),),
                                    DataCell(
                                      canManage
                                          ? Row(
                                              children: [
                                                IconButton(
                                                  tooltip: 'Edit',
                                                  onPressed: () =>
                                                      _editStudent(student),
                                                  icon: const Icon(
                                                      Icons.edit_outlined,),
                                                ),
                                                IconButton(
                                                  tooltip: 'Delete permanently',
                                                  onPressed: () => _deleteStudent(student),
                                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                                ),
                                                IconButton(
                                                  tooltip: 'Archive',
                                                  onPressed: () =>
                                                      _archiveStudent(student),
                                                  icon: const Icon(
                                                      Icons.archive_outlined,),
                                                ),
                                              ],
                                            )
                                          : const Text('View only'),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _money(double value) => NumberFormat.currency(
        locale: 'en_GB',
        symbol: 'Â£',
        decimalDigits: 0,
      ).format(value);
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({
    required this.student,
    required this.canEdit,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
    required this.onRestore,
  });

  final Student student;
  final bool canEdit;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onDelete;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        onTap: () => showDetailsDialog(
          context,
          title: 'Student details',
          photoUrl: student.photoUrl,
          details: [
            MapEntry('Name', student.name),
            MapEntry('Phone', student.phone),
            MapEntry('Email', student.email),
            MapEntry('Course', student.course),
            MapEntry('Total fee', NumberFormat.currency(locale: 'en_GB', symbol: 'Â£', decimalDigits: 0).format(student.totalFee)),
            MapEntry('Paid', NumberFormat.currency(locale: 'en_GB', symbol: 'Â£', decimalDigits: 0).format(student.paidFee)),
            MapEntry('Pending', NumberFormat.currency(locale: 'en_GB', symbol: 'Â£', decimalDigits: 0).format(student.pendingFee)),
            MapEntry('Status', student.active ? 'Active' : 'Archived'),
            MapEntry('Student ID', student.id),
            if (student.createdAt != null) MapEntry('Created', DateFormat.yMMMd().add_jm().format(student.createdAt!)),
          ],
        ),
        leading: CircleAvatar(
          backgroundImage: student.photoUrl.isNotEmpty ? NetworkImage(student.photoUrl) : null,
          child: student.photoUrl.isEmpty ? Text(student.name.isEmpty ? '?' : student.name[0].toUpperCase()) : null,
        ),
        title: Text(student.name,
            style: const TextStyle(fontWeight: FontWeight.w700),),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '${student.phone} â€¢ ${student.course}\nPending: Â£${student.pendingFee.toStringAsFixed(0)}',
          ),
        ),
        isThreeLine: true,
        trailing: canEdit
            ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') onEdit();
                  if (value == 'archive') onArchive();
                  if (value == 'delete') onDelete();
                  if (value == 'restore') onRestore();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'archive', child: Text('Archive')),
                  PopupMenuItem(value: 'delete', child: Text('Delete permanently')),
                  PopupMenuItem(value: 'restore', child: Text('Restore')),
                ],
              )
            : _StatusChip(active: student.active),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(active ? 'Active' : 'Archived'),
      backgroundColor:
          active ? const Color(0xFFE2F6EC) : const Color(0xFFF0F1F4),
      side: BorderSide.none,
      labelStyle: TextStyle(
        color: active ? const Color(0xFF16794B) : Colors.black54,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
