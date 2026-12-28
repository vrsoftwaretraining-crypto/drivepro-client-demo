// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/scope_providers.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../admin/providers/back_office_providers.dart';
import '../../finance/presentation/instructor_fees_page.dart';

typedef _Row = Map<String, dynamic>;

/// Admin / location admin: every student and instructor with course tracking, payments,
/// completed-course students, password reset and delete.
class MembersPage extends ConsumerStatefulWidget {
  const MembersPage({super.key});

  @override
  ConsumerState<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends ConsumerState<MembersPage> {
  String _query = '';

  bool _match(_Row m) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return '${m['name']} ${m['email']} ${m['phone']} ${m['course']}'.toLowerCase().contains(q);
  }

  DateTime _t(_Row m, String key) => AdminService.when(m, [key]) ?? DateTime(2000);

  // ------------------------------------------------------------ actions

  Future<void> _resetPassword(String uid, String login) async {
    if (!await confirmAction(
      context,
      title: 'Reset password?',
      message: 'The password will be set back to the default password. $login must choose a new password and security questions at the next login.',
      confirmLabel: 'Reset',
    )) {
      return;
    }
    try {
      final pw = await AdminService.resetPassword(uid);
      if (mounted) await showPasswordDialog(context, title: 'Password reset', login: login, password: pw);
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    }
  }

  Future<void> _delete(String role, _Row m) async {
    if (!await confirmAction(
      context,
      title: 'Delete ${m['name']}?',
      message: 'The ${role == 'student' ? 'student' : 'instructor'} and the login are removed. Fee receipts and lesson history stay in the records.',
      confirmLabel: 'Delete',
      danger: true,
    )) {
      return;
    }
    try {
      await AdminService.deleteMember(role: role, recordId: '${m['id']}', uid: '${m['userId'] ?? ''}', email: '${m['email'] ?? ''}');
      if (mounted) showSnack(context, '${m['name']} deleted.');
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    }
  }

  Future<void> _setCompleted(_Row s, bool done) async {
    try {
      await AdminService.setCourseCompleted('${s['id']}', done);
      if (mounted) showSnack(context, done ? '${s['name']} marked as course completed.' : '${s['name']} moved back to in progress.');
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    }
  }

  // ------------------------------------------------------------ dialogs

  Widget _kv(String k, String v) {
    if (v.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 96, child: Text(k, style: const TextStyle(color: Colors.black54))),
        Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      );

  Color _lessonColor(String status) {
    switch (status) {
      case 'completed':
        return const Color(0xFF1B8A5A);
      case 'cancelled':
        return const Color(0xFF8A8F9C);
      default:
        return const Color(0xFFE07A00);
    }
  }

  void _openStudent(_Row s, List<_Row> lessons, List<_Row> payments, Map<String, String> locNames, bool canManage) {
    final sortedLessons = [...lessons]..sort((a, b) => _t(a, 'startAt').compareTo(_t(b, 'startAt')));
    final sortedPays = [...payments]..sort((a, b) => (AdminService.when(b, ['paidAt', 'createdAt']) ?? DateTime(2000)).compareTo(AdminService.when(a, ['paidAt', 'createdAt']) ?? DateTime(2000)));
    final done = lessons.where((l) => l['status'] == 'completed').length;
    final total = lessons.where((l) => l['status'] != 'cancelled').length;
    final totalFee = AdminService.number(s['totalFee']);
    final paidFee = AdminService.number(s['paidFee']);
    final completed = s['courseCompleted'] == true;
    final uid = '${s['userId'] ?? ''}';
    final completedAt = AdminService.when(s, ['courseCompletedAt']);

    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Row(children: [
          Expanded(child: Text('${s['name']}')),
          if (completed) const Pill('Course completed', Color(0xFF2F5BD3)),
        ]),
        content: SizedBox(
          width: ResponsiveLayout.dialogWidth(context, 520),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _kv('Course', '${s['course'] ?? ''}'),
              _kv('Phone', '${s['phone'] ?? ''}'),
              _kv('Login e-mail', '${s['email'] ?? ''}'),
              _kv('Location', locNames['${s['locationId']}'] ?? ''),
              _kv('Instructor', '${s['assignedInstructorName'] ?? ''}'),
              _kv('Vehicle', '${s['assignedVehicleRegistration'] ?? ''}'),
              if (completedAt != null) _kv('Completed on', dayText(completedAt)),
              _heading('Course tracking'),
              LinearProgressIndicator(value: total == 0 ? 0 : done / total, minHeight: 8),
              const SizedBox(height: 6),
              Text('$done of $total lessons completed'),
              for (final l in sortedLessons)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_note_outlined, size: 20),
                  title: Text(_t(l, 'startAt').year == 2000 ? 'Date not set' : '${dayText(_t(l, 'startAt'))}  ${TimeOfDay.fromDateTime(_t(l, 'startAt')).format(c)}'),
                  subtitle: Text([ '${l['instructorName'] ?? ''}', '${l['vehicleRegistration'] ?? ''}' ].where((e) => e.isNotEmpty).join('  •  ')),
                  trailing: Pill('${l['status'] ?? 'scheduled'}', _lessonColor('${l['status']}')),
                ),
              _heading('Fees'),
              Text('Total ${currencyAmount(totalFee)}   •   Paid ${currencyAmount(paidFee)}   •   Pending ${currencyAmount((totalFee - paidFee).clamp(0, double.infinity))}'),
              if (sortedPays.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('No payment receipts yet.')),
              for (final p in sortedPays)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.south_west, size: 20, color: Color(0xFF1B8A5A)),
                  title: Text(currencyAmount(AdminService.number(p['amount']))),
                  subtitle: Text([
                    if (AdminService.when(p, ['paidAt', 'createdAt']) != null) dayText(AdminService.when(p, ['paidAt', 'createdAt'])!),
                    '${p['method'] ?? ''}',
                    '${p['receiptNo'] ?? ''}',
                  ].where((e) => e.isNotEmpty).join('  •  ')),
                ),
            ]),
          ),
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
          TextButton.icon(
            onPressed: !canManage || uid.isEmpty
                ? null
                : () {
                    Navigator.pop(c);
                    _resetPassword(uid, '${s['email']}');
                  },
            icon: const Icon(Icons.lock_reset),
            label: const Text('Reset password'),
          ),
          TextButton.icon(
            onPressed: canManage
                ? () {
                    Navigator.pop(c);
                    _delete('student', s);
                  }
                : null,
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(c);
              _setCompleted(s, !completed);
            },
            icon: Icon(completed ? Icons.undo : Icons.verified_outlined),
            label: Text(completed ? 'Re-open course' : 'Mark course completed'),
          ),
        ],
      ),
    );
  }

  void _openInstructor(_Row i, List<_Row> students, List<_Row> lessons, List<_Row> payouts, Map<String, List<_Row>> lessonsByStudent, Map<String, String> locNames, bool canManage) {
    final done = lessons.where((l) => l['status'] == 'completed').length;
    final total = lessons.where((l) => l['status'] != 'cancelled').length;
    final paidTotal = payouts.fold<double>(0, (t, p) => t + AdminService.number(p['amount']));
    final sortedPay = [...payouts]..sort((a, b) => (AdminService.when(b, ['paidAt', 'createdAt']) ?? DateTime(2000)).compareTo(AdminService.when(a, ['paidAt', 'createdAt']) ?? DateTime(2000)));
    final uid = '${i['userId'] ?? ''}';

    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${i['name']}'),
        content: SizedBox(
          width: ResponsiveLayout.dialogWidth(context, 520),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _kv('Phone', '${i['phone'] ?? ''}'),
              _kv('Login e-mail', '${i['email'] ?? ''}'),
              _kv('Location', locNames['${i['locationId']}'] ?? ''),
              _kv('Working', '${(i['workingDays'] as List<dynamic>? ?? []).join(', ')}  ${i['workingHours'] ?? ''}'),
              _heading('Course tracking'),
              Text('$done of $total lessons completed   •   ${students.length} students assigned'),
              if (students.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('No students assigned.')),
              for (final s in students)
                Builder(builder: (_) {
                  final ls = lessonsByStudent['${s['id']}'] ?? const <_Row>[];
                  final d = ls.where((l) => l['status'] == 'completed').length;
                  final t = ls.where((l) => l['status'] != 'cancelled').length;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline, size: 20),
                    title: Text('${s['name']}'),
                    subtitle: Text('${s['course'] ?? ''}  •  $d of $t lessons'),
                    trailing: s['courseCompleted'] == true ? const Pill('Completed', Color(0xFF2F5BD3)) : null,
                  );
                }),
              _heading('Fees paid to this instructor: ${currencyAmount(paidTotal)}'),
              if (sortedPay.isEmpty) const Text('No payments yet.'),
              for (final p in sortedPay)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.north_east, size: 20, color: Color(0xFFC62828)),
                  title: Text(currencyAmount(AdminService.number(p['amount']))),
                  subtitle: Text([
                    if ('${p['period'] ?? ''}'.isNotEmpty) '${p['period']}',
                    if (AdminService.when(p, ['paidAt', 'createdAt']) != null) dayText(AdminService.when(p, ['paidAt', 'createdAt'])!),
                    '${p['method'] ?? ''}',
                  ].where((e) => e.isNotEmpty).join('  •  ')),
                ),
            ]),
          ),
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
          TextButton.icon(
            onPressed: !canManage || uid.isEmpty
                ? null
                : () {
                    Navigator.pop(c);
                    _resetPassword(uid, '${i['email']}');
                  },
            icon: const Icon(Icons.lock_reset),
            label: const Text('Reset password'),
          ),
          TextButton.icon(
            onPressed: canManage
                ? () {
                    Navigator.pop(c);
                    _delete('instructor', i);
                  }
                : null,
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
          FilledButton.icon(
            onPressed: canManage
                ? () {
                    Navigator.pop(c);
                    showPayInstructorDialog(context, instructorId: '${i['id']}', instructorName: '${i['name']}', locationId: '${i['locationId'] ?? ''}');
                  }
                : null,
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Pay fee'),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final students = ref.watch(rawStudentsProvider);
    final instructors = ref.watch(rawInstructorsProvider);
    final lessons = ref.watch(rawLessonsProvider);
    final payments = ref.watch(rawPaymentsProvider);
    final payouts = ref.watch(payoutsProvider);
    final names = ref.watch(locationNamesProvider);
    final scope = ref.watch(scopeLocationProvider);
    final canManage = ref.watch(appUserProvider).valueOrNull?.isMainAdmin ?? false;

    for (final v in [students, instructors, lessons, payments, payouts]) {
      if (v.hasError) return Center(child: Text('Unable to load members: ${v.error}'));
    }
    if (!students.hasValue || !instructors.hasValue || !lessons.hasValue || !payments.hasValue || !payouts.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }

    final lessonsByStudent = <String, List<_Row>>{};
    final lessonsByInstructor = <String, List<_Row>>{};
    for (final l in lessons.value!) {
      (lessonsByStudent['${l['studentId']}'] ??= []).add(l);
      (lessonsByInstructor['${l['instructorId']}'] ??= []).add(l);
    }
    final paymentsByStudent = <String, List<_Row>>{};
    for (final p in payments.value!) {
      (paymentsByStudent['${p['studentId']}'] ??= []).add(p);
    }
    final payoutsByInstructor = <String, List<_Row>>{};
    for (final p in payouts.value!) {
      (payoutsByInstructor['${p['instructorId']}'] ??= []).add(p);
    }

    final all = [...students.value!]..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    final inProgress = all.where((s) => s['courseCompleted'] != true && _match(s)).toList();
    final completed = all.where((s) => s['courseCompleted'] == true && _match(s)).toList()
      ..sort((a, b) => _t(b, 'courseCompletedAt').compareTo(_t(a, 'courseCompletedAt')));
    final teachers = [...instructors.value!]..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    final shownTeachers = teachers.where(_match).toList();

    Widget studentTile(_Row s) {
      final ls = lessonsByStudent['${s['id']}'] ?? const <_Row>[];
      final done = ls.where((l) => l['status'] == 'completed').length;
      final total = ls.where((l) => l['status'] != 'cancelled').length;
      final totalFee = AdminService.number(s['totalFee']);
      final pending = (totalFee - AdminService.number(s['paidFee'])).clamp(0, double.infinity);
      final isDone = s['courseCompleted'] == true;
      final doneAt = AdminService.when(s, ['courseCompletedAt']);
      return Card(
        child: ListTile(
          onTap: () => _openStudent(s, ls, paymentsByStudent['${s['id']}'] ?? const <_Row>[], names, canManage),
          leading: CircleAvatar(child: Text('${s['name']}'.isEmpty ? '?' : '${s['name']}'[0].toUpperCase())),
          title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            '${s['course'] ?? ''}',
            if (isDone && doneAt != null) 'completed ${dayText(doneAt)}' else '$done of $total lessons',
            if (scope == null && names['${s['locationId']}'] != null) names['${s['locationId']}']!,
            '${s['assignedInstructorName'] ?? ''}',
          ].where((e) => e.isNotEmpty).join('  •  ')),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('Paid ${currencyAmount(AdminService.number(s['paidFee']))}', style: const TextStyle(fontWeight: FontWeight.w700)),
            if (pending > 0) Text('Pending ${currencyAmount(pending)}', style: const TextStyle(color: Color(0xFFC62828), fontSize: 12.5)),
            if (s['active'] == false) const Text('Inactive', style: TextStyle(color: Colors.black45, fontSize: 12)),
          ]),
        ),
      );
    }

    Widget instructorTile(_Row i) {
      final ls = lessonsByInstructor['${i['id']}'] ?? const <_Row>[];
      final done = ls.where((l) => l['status'] == 'completed').length;
      final total = ls.where((l) => l['status'] != 'cancelled').length;
      final mine = all.where((s) => '${s['assignedInstructorId']}' == '${i['id']}').toList();
      final paid = (payoutsByInstructor['${i['id']}'] ?? const <_Row>[]).fold<double>(0, (t, p) => t + AdminService.number(p['amount']));
      return Card(
        child: ListTile(
          onTap: () => _openInstructor(i, mine, ls, payoutsByInstructor['${i['id']}'] ?? const <_Row>[], lessonsByStudent, names, canManage),
          leading: const CircleAvatar(child: Icon(Icons.badge_outlined)),
          title: Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            '${mine.length} students',
            '$done of $total lessons',
            if (scope == null && names['${i['locationId']}'] != null) names['${i['locationId']}']!,
            'fees paid ${currencyAmount(paid)}',
          ].join('  •  ')),
          trailing: canManage
              ? TextButton.icon(
            onPressed: () => showPayInstructorDialog(context, instructorId: '${i['id']}', instructorName: '${i['name']}', locationId: '${i['locationId'] ?? ''}'),
            icon: const Icon(Icons.payments_outlined, size: 18),
            label: const Text('Pay fee'),
          )
              : null,
        ),
      );
    }

    Widget listOf(List<_Row> rows, Widget Function(_Row) tile, String empty) {
      if (rows.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(empty)));
      return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [for (final r in rows) tile(r)]);
    }

    return DefaultTabController(
      length: 3,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(children: [
            Expanded(child: Text('Members & course tracking', style: Theme.of(context).textTheme.headlineSmall)),
            SizedBox(
              width: 260,
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name, phone, course', isDense: true),
              ),
            ),
          ]),
        ),
        TabBar(tabs: [
          Tab(text: 'Students (${inProgress.length})'),
          Tab(text: 'Course completed (${completed.length})'),
          Tab(text: 'Instructors (${shownTeachers.length})'),
        ]),
        Expanded(
          child: TabBarView(children: [
            listOf(inProgress, studentTile, 'No students in progress.'),
            listOf(completed, studentTile, 'No student has completed the course yet. Open a student and choose "Mark course completed".'),
            listOf(shownTeachers, instructorTile, 'No instructors.'),
          ]),
        ),
      ]),
    );
  }
}
