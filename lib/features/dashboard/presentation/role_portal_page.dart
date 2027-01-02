// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';

import '../../../core/models/app_user.dart';
import '../../../core/widgets/details_dialog.dart';
import '../../../core/widgets/arrow_key_menu_scope.dart';
import '../../auth/presentation/security_questions_form.dart';
import '../../auth/presentation/account_profile_page.dart';
import '../../schedule/presentation/slot_board.dart';
import '../../attendance/presentation/attendance_page.dart';
import '../../../core/services/backend.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/drivepro_api_client.dart';
import '../../../core/network/api_polling_stream.dart';

DateTime? _portalDate(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  if (value is Map) {
    final seconds = value['_seconds'] ?? value['seconds'];
    if (seconds is num) {
      return DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000);
    }
  }
  return null;
}

Stream<List<Map<String, dynamic>>> _watchPortalRecords(String collection,
    {String? field, String? value, String? documentId}) {
  if (ProviderConfig.hasApi) {
    return ApiPollingStream.periodic(() async {
      if (documentId != null) {
        try {
          return [
            await DriveProApi.instance
                .get('/v1/$collection/${Uri.encodeComponent(documentId)}')
          ];
        } on DriveProApiException catch (error) {
          if (error.statusCode == 404) return <Map<String, dynamic>>[];
          rethrow;
        }
      }
      final rows = await DriveProApi.instance.list(collection, limit: 500);
      return rows
          .where((row) => field == null || '${row[field] ?? ''}' == value)
          .toList();
    });
  }
  final db = Backend.firestore;
  if (documentId != null)
    return db
        .collection(collection)
        .doc(documentId)
        .snapshots()
        .map((doc) => doc.exists ? [doc.data()!] : <Map<String, dynamic>>[]);
  Query<Map<String, dynamic>> query = db.collection(collection);
  if (field != null) query = query.where(field, isEqualTo: value);
  return query
      .snapshots()
      .map((snapshot) => snapshot.docs.map((doc) => doc.data()).toList());
}

class RolePortalPage extends ConsumerStatefulWidget {
  const RolePortalPage({required this.user, super.key});

  final AppUser user;

  @override
  ConsumerState<RolePortalPage> createState() => _RolePortalPageState();
}

class _RolePortalPageState extends ConsumerState<RolePortalPage> {
  final _scrollController = ScrollController();
  final _profileKey = GlobalKey();
  final _slotsKey = GlobalKey();
  final _lessonsKey = GlobalKey();
  final _feesKey = GlobalKey();
  final _attendanceKey = GlobalKey();
  final _assignedKey = GlobalKey();
  final _updatesKey = GlobalKey();
  final _certificatesKey = GlobalKey();
  int _selectedIndex = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final isStudent = user.role == 'student';
    final uid = user.uid;
    final title = isStudent ? 'Student dashboard' : 'Instructor dashboard';
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 700;
    final wide = width >= 1000;
    final items = isStudent
        ? const <(String, IconData)>[
            ('Overview', Icons.dashboard_rounded),
            ('My profile', Icons.account_circle_rounded),
            ('Schedule slots', Icons.calendar_month_rounded),
            ('Lessons & progress', Icons.route_rounded),
            ('Fee payments', Icons.account_balance_wallet_rounded),
            ('Attendance records', Icons.fact_check_rounded),
            ('Notifications', Icons.notifications_active_rounded),
            ('My Certificates', Icons.workspace_premium_rounded),
          ]
        : const <(String, IconData)>[
            ('Overview', Icons.dashboard_rounded),
            ('My profile', Icons.account_circle_rounded),
            ('Mark attendance', Icons.fact_check_rounded),
            ('Schedule slots', Icons.calendar_month_rounded),
            ('Lessons & schedule', Icons.event_note_rounded),
            ('Fee payments', Icons.payments_rounded),
            ('Attendance records', Icons.history_rounded),
            ('Assigned students', Icons.groups_rounded),
            ('Notifications', Icons.notifications_active_rounded),
          ];

    return Scaffold(
      drawer: wide
          ? null
          : Drawer(
              width: (width * .84).clamp(260.0, 340.0),
              child: SafeArea(child: _portalMenu(items, user, drawer: true)),
            ),
      appBar: AppBar(
        foregroundColor: const Color(0xFF183153),
        titleTextStyle: const TextStyle(
            color: Color(0xFF183153), fontSize: 20, fontWeight: FontWeight.w800),
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              Color(0xFFE7F1FF),
              Color(0xFFD5E8F5),
              Color(0xFFDDF3EC)
            ]),
          ),
        ),
        title: Text(compact ? 'Motor Driving | $title' : 'Motor Driving  |  $title',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF183153), fontWeight: FontWeight.w800)),
        actions: [
          if (!compact)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: Text(user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFF183153),
                              fontWeight: FontWeight.w700)))),
            ),
          IconButton(
            tooltip: 'Security questions',
            onPressed: () => showSecurityQuestionsDialog(context),
            icon: const Icon(Icons.shield_outlined),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => Backend.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ColoredBox(
        color: const Color(0xFFF3F6FB),
        child: Row(children: [
          if (wide) _portalMenu(items, user, drawer: false),
          Expanded(
              child: Center(
                  child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListView(
              controller: _scrollController,
              padding: EdgeInsets.all(ResponsiveLayout.pagePadding(context)),
              children: [
                if (_selectedIndex == 0)
                  Container(
                    key: _profileKey,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Welcome back, ${user.name}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              Text(isStudent
                                  ? 'Your course, booked lessons, payments and attendance.'
                                  : 'Your assigned students, vehicle and upcoming driving lessons.'),
                            ]),
                      ),
                    ),
                  ),
                if (isStudent) ...[
                  if (_selectedIndex == 2) ...[
                    StudentSlotsCard(key: _slotsKey, user: user),
                    MySlotBookingsCard(uid: uid),
                  ],
                  if (_selectedIndex == 4)
                    _recordCard(
                      key: _feesKey,
                      title: 'My registration',
                      stream: _watchPortalRecords('students',
                          field: 'userId', value: uid),
                      empty:
                          'Registration details are being prepared by the school.',
                      builder: (docs) {
                        if (docs.isEmpty)
                          return const Text('No registration record found.');
                        final data = docs.first;
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Course: ${data['course'] ?? '-'}'),
                              Text(
                                  'Instructor: ${data['assignedInstructorName'] ?? data['assignedInstructorId'] ?? '-'}'),
                              Text(
                                  'Vehicle: ${data['assignedVehicleRegistration'] ?? data['assignedVehicleId'] ?? '-'}'),
                              Text('Contact: ${data['phone'] ?? user.email}'),
                              Text(
                                  'Status: ${data['courseCompleted'] == true ? 'Course completed' : data['active'] == true ? 'Active' : 'Pending activation'}'),
                              Text('Total fee: £${data['totalFee'] ?? 0}'),
                              Text('Paid: £${data['paidFee'] ?? 0}'),
                              Text(
                                  'Balance: £${((data['totalFee'] as num?)?.toDouble() ?? 0) - ((data['paidFee'] as num?)?.toDouble() ?? 0)}'),
                            ]);
                      },
                    ),
                  if (_selectedIndex == 3)
                    _recordCard(
                      key: _lessonsKey,
                      title: 'Course progress',
                      stream: _watchPortalRecords('lessons',
                          field: 'studentUserId', value: uid),
                      empty:
                          'Your course progress will appear after your first lesson is scheduled.',
                      builder: (docs) {
                        final dates = docs
                            .map((d) => _portalDate(d['startAt']))
                            .whereType<DateTime>()
                            .toList()
                          ..sort();
                        final done = docs
                            .where((d) => d['status'] == 'completed')
                            .length;
                        final total = docs
                            .where((d) => d['status'] != 'cancelled')
                            .length;
                        final span = dates.length < 2
                            ? 1
                            : dates.last.difference(dates.first).inDays + 1;
                        final fmt = MaterialLocalizations.of(context);
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LinearProgressIndicator(
                                  value: total == 0 ? 0 : done / total),
                              const SizedBox(height: 8),
                              Text('$done of $total lessons completed'),
                              if (dates.isNotEmpty)
                                Text(
                                    'Course start: ${fmt.formatMediumDate(dates.first)}'),
                              if (dates.isNotEmpty)
                                Text(
                                    'Last scheduled lesson: ${fmt.formatMediumDate(dates.last)} ($span days)'),
                            ]);
                      },
                    ),
                  if (_selectedIndex == 3)
                    _recordCard(
                      title: 'My booked lessons',
                      stream: _watchPortalRecords('lessons',
                          field: 'studentUserId', value: uid),
                      empty: 'No lessons have been scheduled yet.',
                      builder: (docs) => _lessonList(context, docs),
                    ),
                  if (_selectedIndex == 4)
                    _recordCard(
                      title: 'Payment history',
                      stream: _watchPortalRecords('payments',
                          field: 'studentUserId', value: uid),
                      empty: 'No payments recorded yet.',
                      builder: (docs) => Column(
                        children: docs.map((data) {
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('£${data['amount'] ?? 0}'),
                            subtitle: Text(
                                '${data['method'] ?? 'Payment'} • ${data['status'] ?? ''}'),
                          );
                        }).toList(),
                      ),
                    ),
                  if (_selectedIndex == 5)
                    _recordCard(
                      key: _attendanceKey,
                      title: 'Attendance',
                      stream: _watchPortalRecords('attendance',
                              field: 'studentUserId', value: uid)
                          .map((rows) => rows
                              .where((row) =>
                                  (row['attendanceType'] as String? ??
                                      'student') ==
                                  'student')
                              .toList()),
                      empty: 'Attendance records will appear here.',
                      builder: (docs) =>
                          _studentAttendanceSummary(context, uid, docs),
                    ),
                  if (_selectedIndex == 6)
                    _recordCard(
                      key: _updatesKey,
                      title: 'Notifications',
                      stream: _watchStudentNotifications(uid),
                      empty: 'No notifications yet.',
                      builder: (docs) => Column(
                        children: docs.map((data) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.notifications_active_outlined, color: Color(0xFF3157A4)),
                          title: Text(data['title'] as String? ?? 'Notification'),
                          subtitle: Text(data['message'] as String? ?? ''),
                          trailing: _portalDate(data['createdAt'] ?? data['date']) == null
                              ? null
                              : Text(DateFormat('d MMM').format(_portalDate(data['createdAt'] ?? data['date'])!), style: const TextStyle(fontSize: 11)),
                        )).toList(),
                      ),
                    ),
                  if (_selectedIndex == 7)
                    _recordCard(
                      key: _certificatesKey,
                      title: 'My Certificates',
                      stream: _watchMyCertificates(uid),
                      empty: 'No certificates have been issued to your account yet.',
                      builder: (docs) {
                        if (docs.isEmpty || docs.first['__state'] == 'no_course') {
                          return const Text('No course completed yet.');
                        }
                        if (docs.first['__state'] == 'no_certificates') {
                          return const Text('No certificates have been issued yet.');
                        }
                        return Column(
                        children: docs.map((data) {
                          final certificateId = (data['id'] ?? '').toString();
                          final fileName = (data['fileName'] ??
                                  'course-completion.pdf')
                              .toString();
                          final issuedAt = _portalDate(
                              data['issuedAt'] ?? data['issueDate']);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(
                              child: Icon(Icons.picture_as_pdf_outlined),
                            ),
                            title: Text(data['studentName'] as String? ??
                                'Course completion certificate'),
                            subtitle: Text(
                              'Course: ${data['course'] ?? '-'}'
                              '${issuedAt == null ? '' : ' • Issued: ${DateFormat.yMMMd().format(issuedAt)}'}',
                            ),
                            trailing: Wrap(
                              spacing: 4,
                              children: [
                                IconButton(
                                  tooltip: 'Preview certificate',
                                  icon: const Icon(Icons.visibility_outlined),
                                  onPressed: certificateId.isEmpty
                                      ? null
                                      : () => _openStudentCertificate(
                                            certificateId,
                                            fileName,
                                            download: false,
                                          ),
                                ),
                                IconButton(
                                  tooltip: 'Download certificate',
                                  icon: const Icon(Icons.download_rounded),
                                  onPressed: certificateId.isEmpty
                                      ? null
                                      : () => _openStudentCertificate(
                                            certificateId,
                                            fileName,
                                            download: true,
                                          ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                      },
                    ),
                ] else ...[
                  if (_selectedIndex == 2)
                    Card(
                      key: _attendanceKey,
                      child: ListTile(
                        leading: const CircleAvatar(
                            child: Icon(Icons.fact_check_outlined)),
                        title: const Text('Mark student attendance',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text(
                            'Choose the lesson date and mark only students assigned to your booked lessons.'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => const AttendancePage())),
                      ),
                    ),
                  if (_selectedIndex == 3)
                    InstructorSlotsCard(key: _slotsKey, instructorId: uid),
                  if (_selectedIndex == 0) _instructorOverview(context, uid),
                  if (_selectedIndex == 4)
                    _recordCard(
                      key: _lessonsKey,
                      title: 'My lessons & schedule',
                      stream: _watchPortalRecords('lessons',
                          field: 'instructorId', value: uid),
                      empty: 'No lessons assigned yet.',
                      builder: (docs) => _lessonList(context, docs),
                    ),
                  if (_selectedIndex == 5)
                    _recordCard(
                      key: _feesKey,
                      title: 'My fee payments',
                      stream: _watchPortalRecords('instructor_payouts',
                              field: 'instructorId', value: uid)
                          .map((rows) => rows
                            ..sort((a, b) =>
                                (_portalDate(b['paidAt']) ?? DateTime(2000))
                                    .compareTo(_portalDate(a['paidAt']) ??
                                        DateTime(2000)))),
                      empty: 'No fee payments recorded yet.',
                      builder: (docs) {
                        final total = docs.fold<double>(
                            0,
                            (t, d) =>
                                t + ((d['amount'] as num?)?.toDouble() ?? 0));
                        final fmt = MaterialLocalizations.of(context);
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  'Total received: £${total.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              for (final d in docs)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.payments_outlined),
                                  title: Text(
                                      '£${d['amount'] ?? 0}  ${d['period'] ?? ''}'),
                                  subtitle: Text([
                                    if (_portalDate(d['paidAt']) != null)
                                      fmt.formatMediumDate(
                                          _portalDate(d['paidAt'])!),
                                    '${d['method'] ?? ''}',
                                  ].where((e) => e.isNotEmpty).join('  •  ')),
                                ),
                            ]);
                      },
                    ),
                  if (_selectedIndex == 6)
                    _recordCard(
                      key: _attendanceKey,
                      title: 'Attendance records',
                      stream: _watchPortalRecords('attendance',
                              field: 'subjectUserId', value: uid)
                          .map((rows) => rows
                              .where((row) =>
                                  row['attendanceType'] == 'instructor')
                              .toList()),
                      empty: 'No instructor attendance records yet.',
                      builder: (docs) =>
                          Text('${docs.length} attendance record(s)'),
                    ),
                  if (_selectedIndex == 7)
                    _recordCard(
                      key: _assignedKey,
                      title: 'Assigned students',
                      stream: _watchPortalRecords('students',
                          field: 'assignedInstructorId', value: uid),
                      empty: 'No students assigned yet.',
                      builder: (docs) => Column(
                        children: docs.map((data) {
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(
                                  color: Color(0xFF8EA9E8), width: 1.8),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              leading: const CircleAvatar(
                                  child: Icon(Icons.person_outline)),
                              title: Text(data['name'] as String? ?? 'Student',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                  '${data['phone'] ?? ''}  •  ${data['course'] ?? ''}'),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => showDetailsDialog(
                                context,
                                title: 'Student details',
                                details: [
                                  MapEntry('Name', '${data['name'] ?? '-'}'),
                                  MapEntry('Phone', '${data['phone'] ?? '-'}'),
                                  MapEntry('Email', '${data['email'] ?? '-'}'),
                                  MapEntry(
                                      'Course', '${data['course'] ?? '-'}'),
                                  MapEntry('Instructor',
                                      '${data['assignedInstructorName'] ?? data['assignedInstructorId'] ?? '-'}'),
                                  MapEntry('Vehicle',
                                      '${data['assignedVehicleRegistration'] ?? data['assignedVehicleId'] ?? '-'}'),
                                  MapEntry(
                                      'Status',
                                      data['courseCompleted'] == true
                                          ? 'Course completed'
                                          : (data['active'] == true
                                              ? 'Active'
                                              : 'Inactive')),
                                  MapEntry(
                                      'Total fee', '£${data['totalFee'] ?? 0}'),
                                  MapEntry(
                                      'Paid fee', '£${data['paidFee'] ?? 0}'),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  if (_selectedIndex == 8)
                    _recordCard(
                      title: 'Notifications',
                      stream: _watchInstructorNotifications(uid),
                      empty: 'No notifications yet.',
                      builder: (docs) => Column(
                        children: docs.map((data) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.notifications_active_outlined, color: Color(0xFF3157A4)),
                          title: Text(data['title'] as String? ?? 'Notification'),
                          subtitle: Text((data['message'] ?? data['details'] ?? '').toString()),
                          trailing: _portalDate(data['createdAt'] ?? data['date']) == null
                              ? null
                              : Text(DateFormat('d MMM').format(_portalDate(data['createdAt'] ?? data['date'])!), style: const TextStyle(fontSize: 11)),
                        )).toList(),
                      ),
                    ),
                ],
              ],
            ),
          ))),
        ]),
      ),
    );
  }

  Widget _instructorOverview(BuildContext context, String uid) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _watchPortalRecords('students',
          field: 'assignedInstructorId', value: uid),
      builder: (context, studentsSnapshot) =>
          StreamBuilder<List<Map<String, dynamic>>>(
        stream: _watchPortalRecords('instructor_payouts',
            field: 'instructorId', value: uid),
        builder: (context, paymentsSnapshot) =>
            StreamBuilder<List<Map<String, dynamic>>>(
          stream:
              _watchPortalRecords('lessons', field: 'instructorId', value: uid),
          builder: (context, lessonsSnapshot) {
            if (studentsSnapshot.hasError ||
                paymentsSnapshot.hasError ||
                lessonsSnapshot.hasError) {
              return const Card(
                  child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text('Overview details could not be loaded.')));
            }
            if (!studentsSnapshot.hasData ||
                !paymentsSnapshot.hasData ||
                !lessonsSnapshot.hasData) {
              return const Card(
                  child: Padding(
                      padding: EdgeInsets.all(18),
                      child: LinearProgressIndicator()));
            }
            final lessons = lessonsSnapshot.data!;
            final activeClasses = lessons
                .where((row) => const {
                      'scheduled',
                      'booked',
                      'confirmed',
                      'in_progress'
                    }.contains('${row['status'] ?? ''}'))
                .length;
            final completedClasses =
                lessons.where((row) => row['status'] == 'completed').length;
            final received = paymentsSnapshot.data!.fold<double>(
                0,
                (total, row) =>
                    total + ((row['amount'] as num?)?.toDouble() ?? 0));
            final metrics = <(String, String, IconData, Color)>[
              (
                'Assigned students',
                '${studentsSnapshot.data!.length}',
                Icons.groups_rounded,
                const Color(0xFF2876D2)
              ),
              (
                'Payments received',
                '£${received.toStringAsFixed(2)}',
                Icons.payments_rounded,
                const Color(0xFF19836B)
              ),
              (
                'Upcoming / active classes',
                '$activeClasses',
                Icons.event_available_rounded,
                const Color(0xFFB66A19)
              ),
              (
                'Classes completed',
                '$completedClasses',
                Icons.task_alt_rounded,
                const Color(0xFF7351B9)
              ),
            ];
            return LayoutBuilder(builder: (context, constraints) {
              final compact = constraints.maxWidth < 620;
              final tileWidth = compact
                  ? (constraints.maxWidth - 12) / 2
                  : (constraints.maxWidth - 36) / 4;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (final item in metrics)
                  SizedBox(
                      width: tileWidth,
                      child: Card(
                        color: Colors.white,
                        elevation: 2,
                        shadowColor: const Color(0x171B3155),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: Color(0xFFDCE5F1))),
                        child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                          color: item.$4.withValues(alpha: .12),
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                      child: Icon(item.$3,
                                          color: item.$4, size: 21)),
                                  const SizedBox(height: 13),
                                  Text(item.$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              color: const Color(0xFF17243B),
                                              fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 3),
                                  Text(item.$1,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                              color: const Color(0xFF52627A),
                                              fontWeight: FontWeight.w600)),
                                ])),
                      )),
              ]);
            });
          },
        ),
      ),
    );
  }

  Widget _portalMenu(List<(String, IconData)> items, AppUser user,
      {required bool drawer}) {
    final keys = user.role == 'student'
        ? [
            _profileKey,
            _profileKey,
            _slotsKey,
            _lessonsKey,
            _feesKey,
            _attendanceKey,
            _updatesKey,
            _certificatesKey
          ]
        : [
            _profileKey,
            _profileKey,
            _attendanceKey,
            _slotsKey,
            _lessonsKey,
            _feesKey,
            _attendanceKey,
            _assignedKey
          ];
    return ArrowKeyMenuScope(
      itemCount: items.length,
      selectedIndex: _selectedIndex,
      autofocus: !drawer,
      onSelected: (index) => _activatePortalItem(index, user, drawer, keys),
      child: Container(
        width: drawer ? double.infinity : 258,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF101A35),
                Color(0xFF172B52),
                Color(0xFF1B3B68)
              ]),
          boxShadow: [
            BoxShadow(
                color: Color(0x220B1730), blurRadius: 18, offset: Offset(5, 0))
          ],
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 16),
              child: Row(children: [
                CircleAvatar(
                    radius: 24,
                    backgroundColor: const Color(0xFFB7D6FF),
                    child: Text(
                        user.name.trim().isEmpty
                            ? '?'
                            : user.name.trim()[0].toUpperCase(),
                        style: const TextStyle(
                            color: Color(0xFF12213F),
                            fontWeight: FontWeight.w900))),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15)),
                      Text(
                          user.role == 'student'
                              ? 'Student workspace'
                              : 'Instructor workspace',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFFB9CBE7), fontSize: 12)),
                    ])),
              ])),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Divider(color: Color(0xFF355078))),
          Expanded(
              child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 5),
            itemBuilder: (context, index) {
              final selected = _selectedIndex == index;
              final accent = _portalNavColor(index);
              return Material(
                color: selected ? accent : const Color(0xFF1B3155),
                borderRadius: BorderRadius.circular(13),
                child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () => _activatePortalItem(index, user, drawer, keys),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 13),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                              color: selected
                                  ? Colors.white.withValues(alpha: .26)
                                  : const Color(0xFF355078))),
                      child: Row(children: [
                        Icon(items[index].$2,
                            color: selected
                                ? Colors.white
                                : const Color(0xFFBFD4F5),
                            size: 21),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(items[index].$1,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : const Color(0xFFF3F6FC),
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600))),
                        if (selected)
                          const Icon(Icons.chevron_right_rounded,
                              color: Colors.white, size: 20),
                      ]),
                    )),
              );
            },
          )),
        ]),
      ),
    );
  }

  Stream<List<Map<String, dynamic>>> _watchStudentNotifications(String uid) {
    Future<List<Map<String, dynamic>>> load() async {
      final result = <Map<String, dynamic>>[];
      bool belongsToStudent(Map<String, dynamic> row, Set<String> studentIds) {
        final owner = [row['userId'], row['studentUserId'], row['studentUid'],
          row['recipientUserId'], row['recipientUid'], row['ownerId']]
          .map((v) => '${v ?? ''}').firstWhere((v) => v.isNotEmpty, orElse: () => '');
        return owner == uid || studentIds.contains('${row['studentId'] ?? ''}') ||
            ['all', 'students', 'student'].contains('${row['audience'] ?? row['recipientRole'] ?? ''}'.toLowerCase());
      }

      if (ProviderConfig.hasApi) {
        final students = await DriveProApi.instance.list('students', limit: 100);
        final ownStudents = students.where((row) =>
          '${row['userId'] ?? row['studentUserId'] ?? row['studentUid'] ?? ''}' == uid).toList();
        final studentIds = ownStudents.map((row) => '${row['id'] ?? ''}').toSet();
        final reminders = await DriveProApi.instance.list('reminders', limit: 200);
        final notifications = await DriveProApi.instance.list('notifications', limit: 200);
        final payments = await DriveProApi.instance.list('payments', limit: 300);
        final certificates = await DriveProApi.instance.list('certificates', limit: 200);
        result.addAll(notifications.where((row) => belongsToStudent(row, studentIds)).map((row) => {
          ...row, 'title': row['title'] ?? 'School notification',
          'message': row['message'] ?? row['details'] ?? '',
        }));
        result.addAll(reminders.where((row) => belongsToStudent(row, studentIds)).map((row) => {
          ...row, 'title': row['title'] ?? 'Reminder',
          'message': row['message'] ?? row['details'] ?? '',
        }));
        for (final student in ownStudents) {
          final registered = student['createdAt'] ?? student['registeredAt'];
          if (registered != null) result.add({'title': 'Student registration', 'message': 'Your student registration is recorded.', 'createdAt': registered});
          if (student['courseCompleted'] == true) {
            result.add({'title': 'Course completed', 'message': 'Your course completion has been recorded.', 'createdAt': student['courseCompletedAt'] ?? student['updatedAt'] ?? registered});
          }
        }
        for (final payment in payments.where((row) => belongsToStudent(row, studentIds))) {
          result.add({'title': 'Fee payment', 'message': 'Payment ${payment['status'] ?? 'recorded'}${payment['amount'] == null ? '' : ' • Amount: ${payment['amount']}'}', 'createdAt': payment['paidAt'] ?? payment['createdAt']});
        }
        for (final certificate in certificates.where((row) => studentIds.contains('${row['studentId'] ?? ''}'))) {
          result.add({'title': 'Course completion', 'message': 'Your course certificate is available.', 'createdAt': certificate['issuedAt'] ?? certificate['issueDate']});
        }
      } else {
        final db = Backend.firestore;
        final studentDocs = await db.collection('students').where('userId', isEqualTo: uid).get();
        final studentIds = studentDocs.docs.map((d) => d.id).toSet();
        final reminders = await db.collection('reminders').where('userId', isEqualTo: uid).get();
        final notifications = await db.collection('notifications').where('userId', isEqualTo: uid).get();
        final broadcastNotifications = await db.collection('notifications').where('audience', whereIn: ['all', 'students', 'student']).get();
        final payments = await db.collection('payments').where('studentUserId', isEqualTo: uid).get();
        result.addAll(notifications.docs.map((d) => {'id': d.id, ...d.data()}));
        result.addAll(broadcastNotifications.docs.map((d) => {'id': d.id, ...d.data()}));
        result.addAll(reminders.docs.map((d) => {'id': d.id, ...d.data()}));
        for (final doc in studentDocs.docs) {
          final row = doc.data();
          final registered = row['createdAt'] ?? row['registeredAt'];
          if (registered != null) result.add({'title': 'Student registration', 'message': 'Your student registration is recorded.', 'createdAt': registered});
          if (row['courseCompleted'] == true) result.add({'title': 'Course completed', 'message': 'Your course completion has been recorded.', 'createdAt': row['courseCompletedAt'] ?? row['updatedAt'] ?? registered});
        }
        final paymentRows = <Map<String, dynamic>>[
          ...payments.docs.map((d) => {'id': d.id, ...d.data()}),
        ];
        if (studentIds.isNotEmpty) {
          final byStudentId = await db.collection('payments').where('studentId', whereIn: studentIds.take(30).toList()).get();
          paymentRows.addAll(byStudentId.docs.map((d) => {'id': d.id, ...d.data()}));
        }
        final seenPayments = <String>{};
        for (final row in paymentRows) {
          final key = '${row['id'] ?? row['paymentId'] ?? ''}';
          if (key.isEmpty || !seenPayments.add(key)) continue;
          result.add({'title': 'Fee payment', 'message': 'Payment ${row['status'] ?? 'recorded'}${row['amount'] == null ? '' : ' • Amount: ${row['amount']}'}', 'createdAt': row['paidAt'] ?? row['createdAt']});
        }
        if (studentIds.isNotEmpty) {
          final certs = await db.collection('certificates').where('studentId', whereIn: studentIds.take(30).toList()).get();
          for (final doc in certs.docs) result.add({'title': 'Course completion', 'message': 'Your course certificate is available.', 'createdAt': doc.data()['issuedAt'] ?? doc.data()['issueDate']});
        }
      }
      result.sort((a, b) => (_portalDate(b['createdAt'] ?? b['date']) ?? DateTime(1970)).compareTo(_portalDate(a['createdAt'] ?? a['date']) ?? DateTime(1970)));
      return result;
    }
    return ApiPollingStream.periodic(load);
  }


  Stream<List<Map<String, dynamic>>> _watchInstructorNotifications(String uid) {
    Future<List<Map<String, dynamic>>> load() async {
      final result = <Map<String, dynamic>>[];
      if (ProviderConfig.hasApi) {
        final notifications = await DriveProApi.instance.list('notifications', limit: 200);
        final reminders = await DriveProApi.instance.list('reminders', limit: 200);
        result.addAll([...notifications, ...reminders].map((row) => {
          ...row,
          'title': row['title'] ?? 'School notification',
          'message': row['message'] ?? row['details'] ?? '',
        }));
      } else {
        final db = Backend.firestore;
        final own = await db.collection('notifications').where('userId', isEqualTo: uid).get();
        final broadcast = await db.collection('notifications').where('audience', whereIn: ['all', 'instructors', 'instructor']).get();
        final ownReminders = await db.collection('reminders').where('userId', isEqualTo: uid).get();
        result.addAll(own.docs.map((d) => {'id': d.id, ...d.data()}));
        result.addAll(broadcast.docs.map((d) => {'id': d.id, ...d.data()}));
        result.addAll(ownReminders.docs.map((d) => {'id': d.id, ...d.data()}));
      }
      final seen = <String>{};
      final scoped = result.where((row) {
        final owner = '${row['userId'] ?? row['recipientUserId'] ?? row['recipientUid'] ?? row['ownerId'] ?? ''}';
        final audience = '${row['audience'] ?? row['recipientRole'] ?? ''}'.toLowerCase();
        final assigned = '${row['instructorId'] ?? row['instructorUid'] ?? row['instructorUserId'] ?? ''}';
        final id = '${row['id'] ?? row['createdAt'] ?? row.hashCode}';
        return (owner == uid || assigned == uid || ['all', 'instructors', 'instructor'].contains(audience)) && seen.add(id);
      }).toList();
      scoped.sort((a, b) => (_portalDate(b['createdAt'] ?? b['date']) ?? DateTime(1970)).compareTo(_portalDate(a['createdAt'] ?? a['date']) ?? DateTime(1970)));
      return scoped;
    }
    return ApiPollingStream.periodic(load);
  }

  Stream<List<Map<String, dynamic>>> _watchMyCertificates(String uid) {
    Future<List<Map<String, dynamic>>> load() async {
      if (ProviderConfig.hasApi) {
        // Both endpoints are server-scoped to the authenticated student.
        final students = await DriveProApi.instance.list('students', limit: 100);
        final completed = students.where((row) => row['courseCompleted'] == true).toList();
        if (completed.isEmpty) return [{'__state': 'no_course'}];
        final certificates = await DriveProApi.instance.list('certificates', limit: 200);
        if (certificates.isEmpty) return [{'__state': 'no_certificates'}];
        final completedIds = completed.map((row) => '${row['id'] ?? ''}').toSet();
        final owned = certificates.where((row) => completedIds.contains('${row['studentId'] ?? ''}')).toList();
        return owned.isEmpty ? [{'__state': 'no_certificates'}] : owned;
      }

      final students = await Backend.firestore
          .collection('students')
          .where('userId', isEqualTo: uid)
          .get();
      final completedIds = students.docs
          .where((doc) => doc.data()['courseCompleted'] == true)
          .map((doc) => doc.id)
          .toList();
      if (completedIds.isEmpty) return [{'__state': 'no_course'}];
      final certificates = await Backend.firestore
          .collection('certificates')
          .where('studentId', whereIn: completedIds.take(30).toList())
          .get();
      if (certificates.docs.isEmpty) return [{'__state': 'no_certificates'}];
      return certificates.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
    }

    return ApiPollingStream.periodic(load);
  }

  Future<void> _openStudentCertificate(
    String certificateId,
    String fileName, {
    required bool download,
  }) async {
    try {
      final result = await DriveProApi.instance.get(
        '/v1/certificates/${Uri.encodeComponent(certificateId)}/download',
      );
      final url = (result['downloadUrl'] ?? '').toString();
      if (url.isEmpty || !url.startsWith('https://')) {
        throw StateError('The server did not provide a valid secure download link.');
      }
      final response = await http.get(Uri.parse(url));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Certificate download failed (${response.statusCode}).');
      }
      final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      if (download) {
        await Printing.sharePdf(
          bytes: response.bodyBytes,
          filename: safeName.isEmpty ? 'certificate.pdf' : safeName,
        );
      } else {
        await Printing.layoutPdf(
          onLayout: (_) async => response.bodyBytes,
          name: safeName.isEmpty ? 'certificate.pdf' : safeName,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Certificate ${download ? 'download' : 'preview'} failed: $error')),
        );
      }
    }
  }

  void _activatePortalItem(
      int index, AppUser user, bool drawer, List<GlobalKey> keys) {
    setState(() => _selectedIndex = index == 1 ? 0 : index);
    if (drawer) Navigator.of(context).pop();
    if (index == 1) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AccountProfilePage(
          user: user,
          onNavigate: (nextIndex) { if (mounted) setState(() => _selectedIndex = nextIndex); },
        ),
      ));
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = keys[index].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeInOut,
            alignment: .02);
      }
    });
  }

  Widget _recordCard({
    Key? key,
    required String title,
    required Stream<List<Map<String, dynamic>>> stream,
    required String empty,
    required Widget Function(List<Map<String, dynamic>>) builder,
  }) {
    final lowerTitle = title.toLowerCase();
    final accent = lowerTitle.contains('attendance')
        ? const Color(0xFF13867B)
        : lowerTitle.contains('fee') || lowerTitle.contains('payment')
            ? const Color(0xFF24845A)
            : lowerTitle.contains('lesson') || lowerTitle.contains('schedule')
                ? const Color(0xFF2D65C5)
                : lowerTitle.contains('student')
                    ? const Color(0xFF7651BD)
                    : const Color(0xFF3157A4);
    return Card(
      key: key,
      color: Colors.white,
      elevation: 2,
      shadowColor: const Color(0x1A1B3155),
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent.withValues(alpha: .58), width: 1.9),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Container(
                  width: 4,
                  height: 24,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: stream,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return Text('Unable to load this section: ${snapshot.error}');
                if (!snapshot.hasData) return const LinearProgressIndicator();
                if (snapshot.data!.isEmpty) return Text(empty);
                return builder(snapshot.data!);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _studentAttendanceSummary(
    BuildContext context,
    String uid,
    List<Map<String, dynamic>> attendance,
  ) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream:
          _watchPortalRecords('lessons', field: 'studentUserId', value: uid),
      builder: (context, lessonSnapshot) {
        if (lessonSnapshot.hasError) {
          return Text(
              'Unable to load scheduled lessons: ${lessonSnapshot.error}');
        }
        if (!lessonSnapshot.hasData) return const LinearProgressIndicator();

        final totalScheduled = lessonSnapshot.data!
            .where((row) => row['status'] != 'cancelled')
            .length;
        final total = totalScheduled > attendance.length
            ? totalScheduled
            : attendance.length;
        int count(String status) =>
            attendance.where((row) => row['status'] == status).length;
        final present = count('present');
        final late = count('late');
        final absent = count('absent');
        final excused = count('excused');
        final attended = present + late;
        final pending = (total - attendance.length).clamp(0, total).toInt();
        final rate = total == 0 ? 0.0 : attended / total;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                    child: Text('$attended of $total lessons attended',
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                Text('${(rate * 100).round()}%'),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: rate, minHeight: 10),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _attendanceCountChip('Present', present, Colors.green),
              _attendanceCountChip('Late', late, Colors.orange),
              _attendanceCountChip('Absent', absent, Colors.red),
              _attendanceCountChip('Excused', excused, Colors.blue),
              _attendanceCountChip('Pending', pending, Colors.blueGrey),
            ]),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _showStudentAttendanceDetails(
                  context,
                  attendance,
                  total,
                  present,
                  late,
                  absent,
                  excused,
                  pending,
                  rate,
                ),
                icon: const Icon(Icons.open_in_new),
                label: const Text('View attendance details'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _attendanceCountChip(String label, int value, Color color) => Chip(
        label: Text('$label: $value'),
        side: BorderSide(color: color.withValues(alpha: .65)),
        visualDensity: VisualDensity.compact,
      );

  void _showStudentAttendanceDetails(
    BuildContext context,
    List<Map<String, dynamic>> attendance,
    int total,
    int present,
    int late,
    int absent,
    int excused,
    int pending,
    double rate,
  ) {
    final recent = [...attendance]..sort((a, b) {
        final aAt = (a['lessonAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        final bAt = (b['lessonAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        return bAt.compareTo(aAt);
      });
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.4),
        ),
        title: const Text('My attendance details'),
        content: SizedBox(
          width: ResponsiveLayout.dialogWidth(context, 520),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${present + late} / $total lessons attended',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: rate, minHeight: 10),
                const SizedBox(height: 6),
                Text('Attendance rate: ${(rate * 100).round()}%'),
                const Divider(height: 24),
                for (final item in [
                  ('Present', present),
                  ('Late', late),
                  ('Absent', absent),
                  ('Excused', excused),
                  ('Pending', pending),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(item.$1),
                          Text('${item.$2}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700))
                        ]),
                  ),
                const Divider(height: 24),
                const Text('Recent lessons',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (recent.isEmpty) const Text('No attendance records yet.'),
                for (final row in recent.take(10))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      row['status'] == 'present'
                          ? Icons.check_circle
                          : row['status'] == 'late'
                              ? Icons.schedule
                              : row['status'] == 'excused'
                                  ? Icons.info_outline
                                  : Icons.cancel,
                      color: row['status'] == 'present'
                          ? Colors.green
                          : row['status'] == 'late'
                              ? Colors.orange
                              : row['status'] == 'excused'
                                  ? Colors.blue
                                  : Colors.red,
                    ),
                    title: Text('${row['status'] ?? 'pending'}'.toUpperCase()),
                    subtitle: Text((row['lessonAt'] as Timestamp?)?.toDate() ==
                            null
                        ? 'Date unavailable'
                        : DateFormat.yMMMd()
                            .add_jm()
                            .format((row['lessonAt'] as Timestamp).toDate())),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'))
        ],
      ),
    );
  }

  Widget _lessonList(BuildContext context, List<Map<String, dynamic>> docs) {
    final sorted = [...docs]..sort((a, b) {
        final aDate = (a['startAt'] as Timestamp?)?.toDate() ?? DateTime(2100);
        final bDate = (b['startAt'] as Timestamp?)?.toDate() ?? DateTime(2100);
        return aDate.compareTo(bDate);
      });
    return Column(
      children: sorted.map((data) {
        final date = (data['startAt'] as Timestamp?)?.toDate();
        final title =
            '${data['vehicleRegistration'] ?? data['vehicleName'] ?? 'Vehicle'} • ${data['status'] ?? 'scheduled'}';
        final subtitle = date == null
            ? 'Date to be confirmed'
            : '${DateFormat.yMMMd().format(date.toLocal())} • ${DateFormat.jm().format(date.toLocal())}';
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 1,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => showDetailsDialog(
              context,
              title: 'Lesson details',
              details: [
                MapEntry(
                    'Date',
                    date == null
                        ? 'To be confirmed'
                        : DateFormat.yMMMd().format(date.toLocal())),
                MapEntry(
                    'Time',
                    date == null
                        ? 'To be confirmed'
                        : DateFormat.jm().format(date.toLocal())),
                MapEntry('Status', '${data['status'] ?? 'scheduled'}'),
                MapEntry('Instructor',
                    '${data['instructorName'] ?? data['instructorId'] ?? '-'}'),
                MapEntry('Student',
                    '${data['studentName'] ?? data['studentUserId'] ?? '-'}'),
                MapEntry('Vehicle',
                    '${data['vehicleRegistration'] ?? data['vehicleName'] ?? data['vehicleId'] ?? '-'}'),
                MapEntry('Location', '${data['location'] ?? '-'}'),
                MapEntry(
                    'Course', '${data['courseName'] ?? data['course'] ?? '-'}'),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFE4EBFF),
                    foregroundColor: Color(0xFF2855A4),
                    child: Icon(Icons.event_available_outlined),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xFF20375F),
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 5),
                        Text(subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xFF53627A),
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded,
                      color: Color(0xFF3157A4)),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

Color _portalNavColor(int index) => const [
      Color(0xFF2376E5),
      Color(0xFF7B4FE3),
      Color(0xFF008F88),
      Color(0xFFF08A28),
      Color(0xFF2765C7),
      Color(0xFFB34775),
      Color(0xFF327E59),
      Color(0xFF5A65BD),
    ][index % 8];
