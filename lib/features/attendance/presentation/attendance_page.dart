// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/models/attendance.dart';
import '../../../core/models/app_user.dart';
import '../../../core/models/lesson.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../lessons/providers/lesson_providers.dart';
import '../providers/attendance_providers.dart';

class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key});

  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _chooseDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(today) ? today : _selectedDate,
      firstDate: DateTime(2020),
      lastDate: today,
      helpText: 'Choose lesson date',
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = DateUtils.dateOnly(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lessonsAsync = ref.watch(lessonsProvider);
    final attendanceAsync = ref.watch(attendanceProvider);
    final user = ref.watch(appUserProvider).valueOrNull;
    final isAdmin = user?.isAdmin == true;
    final isInstructor = user?.role == 'instructor';

    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(ResponsiveLayout.pagePadding(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.fact_check_outlined, size: 28),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Lesson attendance',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                        Text(isInstructor
                            ? 'Mark attendance only for your own booked lessons.'
                            : 'Select a date and mark the student and instructor for each booked lesson.'),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: _chooseDate,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(DateFormat.yMMMMd().format(_selectedDate)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: lessonsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Could not load booked lessons: $e')),
                data: (allLessons) => attendanceAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Could not load attendance: $e')),
                  data: (records) {
                    final lessons = allLessons.where((lesson) =>
                        _sameDay(lesson.startAt, _selectedDate) && lesson.status != 'cancelled').toList()
                      ..sort((a, b) => a.startAt.compareTo(b.startAt));
                    if (lessons.isEmpty) {
                      return Center(
                        child: Text('No booked lessons for ${DateFormat.yMMMd().format(_selectedDate)}.'),
                      );
                    }
                    LessonAttendance? recordFor(String lessonId, String type) {
                      for (final record in records) {
                        if (record.lessonId == lessonId && record.attendanceType == type) return record;
                      }
                      return null;
                    }

                    return ListView.separated(
                      itemCount: lessons.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final lesson = lessons[index];
                        final studentRecord = recordFor(lesson.id, 'student');
                        final instructorRecord = recordFor(lesson.id, 'instructor');
                        final lessonStarted = !lesson.startAt.isAfter(DateTime.now());
                        return _BookedLessonCard(
                          lesson: lesson,
                          studentRecord: studentRecord,
                          instructorRecord: instructorRecord,
                          isAdmin: isAdmin,
                          isInstructor: isInstructor,
                          lessonStarted: lessonStarted,
                          onMarkStudent: () => _openMarkDialog(
                            lesson: lesson,
                            type: 'student',
                            existing: studentRecord,
                            canEdit: isAdmin,
                            user: user,
                          ),
                          onMarkInstructor: isAdmin
                              ? () => _openMarkDialog(
                                    lesson: lesson,
                                    type: 'instructor',
                                    existing: instructorRecord,
                                    canEdit: true,
                                    user: user,
                                  )
                              : null,
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMarkDialog({
    required DrivingLesson lesson,
    required String type,
    required LessonAttendance? existing,
    required bool canEdit,
    required AppUser? user,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _MarkAttendanceDialog(
        lesson: lesson,
        attendanceType: type,
        existing: existing,
        canEdit: canEdit,
        userId: user?.uid ?? '',
        userRole: user?.role ?? '',
        locationId: user?.locationId ?? '',
      ),
    );
  }
}

class _BookedLessonCard extends StatelessWidget {
  const _BookedLessonCard({
    required this.lesson,
    required this.studentRecord,
    required this.instructorRecord,
    required this.isAdmin,
    required this.isInstructor,
    required this.lessonStarted,
    required this.onMarkStudent,
    required this.onMarkInstructor,
  });

  final DrivingLesson lesson;
  final LessonAttendance? studentRecord;
  final LessonAttendance? instructorRecord;
  final bool isAdmin;
  final bool isInstructor;
  final bool lessonStarted;
  final VoidCallback onMarkStudent;
  final VoidCallback? onMarkInstructor;

  Widget _status(LessonAttendance? record) {
    if (record == null) {
      return const Chip(label: Text('Not marked'), visualDensity: VisualDensity.compact);
    }
    final color = switch (record.status) {
      'present' => Colors.green,
      'late' => Colors.orange,
      'excused' => Colors.blue,
      _ => Colors.red,
    };
    return Chip(
      label: Text(record.status.toUpperCase()),
      side: BorderSide(color: color),
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final time = DateFormat.jm().format(lesson.startAt);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.event_available_outlined),
            const SizedBox(width: 8),
            Expanded(child: Text('$time • ${lesson.studentName}', style: const TextStyle(fontWeight: FontWeight.w800))),
            Text('${lesson.durationMinutes} min', style: Theme.of(context).textTheme.bodySmall),
          ]),
          const SizedBox(height: 5),
          Text('Instructor: ${lesson.instructorName}   •   Vehicle: ${lesson.vehicleRegistration}'),
          const Divider(height: 20),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Student:', style: TextStyle(fontWeight: FontWeight.w700)),
            _status(studentRecord),
            if (studentRecord == null || isAdmin)
              OutlinedButton.icon(
                onPressed: lessonStarted ? onMarkStudent : null,
                icon: const Icon(Icons.person, size: 18),
                label: Text(studentRecord == null ? 'Mark student' : 'Edit student'),
              ),
          ]),
          if (isAdmin) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('Instructor:', style: TextStyle(fontWeight: FontWeight.w700)),
              _status(instructorRecord),
              OutlinedButton.icon(
                onPressed: lessonStarted ? onMarkInstructor : null,
                icon: const Icon(Icons.badge_outlined, size: 18),
                label: Text(instructorRecord == null ? 'Mark instructor' : 'Edit instructor'),
              ),
            ]),
          ] else if (isInstructor && studentRecord != null) ...[
            const SizedBox(height: 4),
            const Text('Student attendance is already recorded. Contact an administrator if it needs correction.', style: TextStyle(color: Colors.black54)),
          ],
          if (!lessonStarted)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Attendance can be marked after the booked lesson start time.', style: TextStyle(color: Colors.black54)),
            ),
        ]),
      ),
    );
  }
}

class _MarkAttendanceDialog extends ConsumerStatefulWidget {
  const _MarkAttendanceDialog({
    required this.lesson,
    required this.attendanceType,
    required this.existing,
    required this.canEdit,
    required this.userId,
    required this.userRole,
    required this.locationId,
  });

  final DrivingLesson lesson;
  final String attendanceType;
  final LessonAttendance? existing;
  final bool canEdit;
  final String userId;
  final String userRole;
  final String locationId;

  @override
  ConsumerState<_MarkAttendanceDialog> createState() => _MarkAttendanceDialogState();
}

class _MarkAttendanceDialogState extends ConsumerState<_MarkAttendanceDialog> {
  late String _status;
  late final TextEditingController _notes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.existing?.status ?? 'present';
    _notes = TextEditingController(text: widget.existing?.notes ?? '');
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isStudent = widget.attendanceType == 'student';
    return AlertDialog(
      title: Text(isStudent ? 'Student attendance' : 'Instructor attendance'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 420),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Booked lesson: ${widget.lesson.studentName}'),
            Text('${DateFormat.yMMMd().add_jm().format(widget.lesson.startAt)} • ${widget.lesson.instructorName}'),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Attendance status', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'present', child: Text('Present')),
                DropdownMenuItem(value: 'late', child: Text('Late')),
                DropdownMenuItem(value: 'absent', child: Text('Absent')),
                DropdownMenuItem(value: 'excused', child: Text('Excused')),
              ],
              onChanged: (value) => setState(() => _status = value ?? 'present'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Notes (optional)', border: OutlineInputBorder()),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(widget.existing == null ? 'Save attendance' : 'Update attendance'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final lesson = widget.lesson;
    final isStudent = widget.attendanceType == 'student';
    final instructorUid = lesson.instructorUserId.isNotEmpty
        ? lesson.instructorUserId
        : lesson.instructorId;
    final studentUid = lesson.studentUserId.isNotEmpty
        ? lesson.studentUserId
        : lesson.studentId;
    final id = isStudent ? lesson.id : '${lesson.id}__instructor';
    setState(() => _saving = true);
    try {
      final item = LessonAttendance(
        id: id,
        lessonId: lesson.id,
        studentId: lesson.studentId,
        studentName: lesson.studentName,
        instructorName: lesson.instructorName,
        lessonAt: lesson.startAt,
        status: _status,
        notes: _notes.text,
        studentUserId: studentUid,
        instructorUserId: instructorUid,
        locationId: lesson.locationId.isNotEmpty ? lesson.locationId : widget.locationId,
        attendanceType: widget.attendanceType,
        subjectUserId: isStudent ? studentUid : instructorUid,
        subjectName: isStudent ? lesson.studentName : lesson.instructorName,
        markedByUserId: widget.userId,
        markedByRole: widget.userRole,
      );
      await ref.read(attendanceRepositoryProvider).save(item, canEdit: widget.canEdit);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${isStudent ? 'Student' : 'Instructor'} attendance saved.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
