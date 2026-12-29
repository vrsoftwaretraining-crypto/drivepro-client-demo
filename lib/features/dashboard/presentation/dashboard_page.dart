// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_user.dart';
import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/school_profile_provider.dart';
import '../../../core/providers/scope_providers.dart';
import '../../../core/services/backend.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../../core/widgets/arrow_key_menu_scope.dart';
import '../../admin/providers/back_office_providers.dart';
import '../../students/presentation/students_page.dart';
import '../../instructors/presentation/instructors_page.dart';
import '../../vehicles/presentation/vehicles_page.dart';
import '../../lessons/presentation/lessons_page.dart';
import '../../payments/presentation/payments_page.dart';
import '../../attendance/presentation/attendance_page.dart';
import '../../reports/presentation/reports_page.dart';
import '../../certificates/presentation/certificates_page.dart';
import '../../reminders/presentation/reminders_page.dart';
import '../../settings/presentation/school_settings_page.dart';
import '../../admin/presentation/admin_accounts_page.dart';
import '../../call_automation/presentation/call_autoreply_page.dart';
import '../../auth/presentation/security_questions_form.dart';
import '../../call_automation/presentation/enquiries_page.dart';
import '../../schedule/presentation/schedule_page.dart';
import '../../finance/presentation/expenses_page.dart';
import '../../finance/presentation/finance_report_page.dart';
import '../../finance/presentation/instructor_fees_page.dart';
import '../../locations/presentation/locations_page.dart';
import '../../members/presentation/members_page.dart';
import '../../stories/presentation/success_stories_page.dart';
import '../../backup/presentation/backup_restore_page.dart';
import 'role_portal_page.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({required this.user, super.key});

  final AppUser user;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.user.role == 'student' || widget.user.role == 'instructor') {
      return RolePortalPage(user: widget.user);
    }

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 1100;
    final compactActions = width < 720;
    final isMain = widget.user.isMainAdmin;
    const s = _DashboardCopy();

    // New records and new logins are stamped with the location being worked in.
    Scope.locationId = ref.watch(scopeLocationProvider) ?? '';

    final items = <(String, IconData, Widget)>[
      (
        s.dashboard,
        Icons.dashboard_rounded,
        _OverviewPage(
            strings: s, locationId: widget.user.locationId, isMainAdmin: isMain)
      ),
      (s.students, Icons.people_alt_rounded, const StudentsPage()),
      (s.instructors, Icons.badge_rounded, const InstructorsPage()),
      ('Vehicles', Icons.directions_car_rounded, const VehiclesPage()),
      ('Lessons', Icons.event_available_rounded, const LessonsPage()),
      (s.schedule, Icons.calendar_month_rounded, const SchedulePage()),
      ('Payments', Icons.account_balance_wallet_rounded, const PaymentsPage()),
      ('Attendance', Icons.fact_check_rounded, const AttendancePage()),
      ('Members & tracking', Icons.track_changes_rounded, const MembersPage()),
      ('Expenses', Icons.receipt_long_rounded, const ExpensesPage()),
      ('Instructor fees', Icons.payments_rounded, const InstructorFeesPage()),
      (
        'Income & expense',
        Icons.stacked_line_chart_rounded,
        const FinanceReportPage()
      ),
      ('Reports', Icons.assessment_rounded, const ReportsPage()),
      (
        'Certificates',
        Icons.workspace_premium_rounded,
        const CertificatesPage()
      ),
      ('Reminders', Icons.notifications_active_rounded, const RemindersPage()),
      ('Call Enquiries', Icons.phone_callback_rounded, const EnquiriesPage()),
      if (isMain)
        (
          'Success Stories',
          Icons.emoji_events_rounded,
          const SuccessStoriesPage()
        ),
      if (isMain)
        ('Backup & Restore', Icons.backup_rounded, const BackupRestorePage()),
      if (isMain)
        (
          'Locations & team',
          Icons.location_city_rounded,
          const LocationsPage()
        ),
      if (isMain)
        ('School Settings', Icons.settings_rounded, const SchoolSettingsPage()),
      if (isMain)
        (
          'Admin Accounts',
          Icons.admin_panel_settings_rounded,
          const AdminAccountsPage()
        ),
      if (isMain)
        ('Auto SMS (Phone)', Icons.sms_rounded, const CallAutoReplyPage()),
    ];
    final labels = [for (final i in items) i.$1];
    final icons = [for (final i in items) i.$2];
    final pages = [for (final i in items) i.$3];
    if (_selectedIndex >= pages.length) _selectedIndex = 0;

    return Scaffold(
      drawer: isWide
          ? null
          : Drawer(
              backgroundColor: const Color(0xFF142545),
              child: SafeArea(
                child: ArrowKeyMenuScope(
                  itemCount: labels.length,
                  selectedIndex: _selectedIndex,
                  autofocus: true,
                  onSelected: (index) {
                    setState(() => _selectedIndex = index);
                    Navigator.of(context).pop();
                  },
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: .28),
                                ),
                              ),
                              child: const Icon(
                                  Icons.directions_car_filled_rounded,
                                  color: AppTheme.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                ref
                                        .watch(schoolProfileProvider)
                                        .valueOrNull?['name'] as String? ??
                                    'DrivePro',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: Color(0xFF355078)),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                          itemCount: labels.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 5),
                          itemBuilder: (context, index) {
                            final selected = index == _selectedIndex;
                            final accent =
                                _navColors[index % _navColors.length];
                            return Material(
                              color:
                                  selected ? accent : const Color(0xFF1B3155),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(13),
                                onTap: () {
                                  setState(() => _selectedIndex = index);
                                  Navigator.of(context).pop();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 13, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? null
                                        : const Color(0xFF1B3155),
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: selected
                                          ? Colors.white.withValues(alpha: .3)
                                          : const Color(0xFF355078),
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(icons[index],
                                          color: selected
                                              ? Colors.white
                                              : const Color(0xFFBFD4F5),
                                          size: 22),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          labels[index],
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: selected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (selected)
                                        const Icon(Icons.check_rounded,
                                            color: Colors.white, size: 19),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      appBar: AppBar(
        backgroundColor: const Color(0xFFE7F1FF),
        foregroundColor: const Color(0xFF183153),
        elevation: 3,
        shadowColor: const Color(0x33183153),
        titleTextStyle: const TextStyle(
          color: Color(0xFF183153),
          fontSize: 21,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.3,
        ),
        iconTheme: const IconThemeData(
          color: Color(0xFF183153),
          size: 25,
        ),
        actionsIconTheme: const IconThemeData(
          color: Color(0xFF183153),
          size: 25,
        ),
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0xFFE7F1FF),
                Color(0xFFD5E8F5),
                Color(0xFFDDF3EC),
              ],
            ),
          ),
        ),
        title: _BrandTitle(
          profile: ref.watch(schoolProfileProvider).valueOrNull,
        ),
        actions: [
          _LocationSwitcher(user: widget.user),
          if (!compactActions)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    widget.user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF183153),
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Security questions',
            onPressed: () => showSecurityQuestionsDialog(context),
            icon: const Icon(Icons.shield_outlined),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => ref.read(firebaseAuthProvider).signOut(),
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                _SideNav(
                  labels: labels,
                  icons: icons,
                  selected: _selectedIndex,
                  extended: width >= 1200,
                  onSelect: (value) => setState(() => _selectedIndex = value),
                ),
                Expanded(
                  child: _AdminContentSurface(child: pages[_selectedIndex]),
                ),
              ],
            )
          : _AdminContentSurface(child: pages[_selectedIndex]),
      bottomNavigationBar: null,
    );
  }
}

/// Fixed English copy for the administrator overview.
class _DashboardCopy {
  const _DashboardCopy();

  String get dashboard => 'Dashboard';
  String get students => 'Students';
  String get instructors => 'Instructors';
  String get schedule => 'Schedule';
  String get totalStudents => 'Total Students';
  String get activeInstructors => 'Active Instructors';
  String get todayLessons => "Today's Lessons";
  String get pendingFees => 'Pending Fees';
  String get recentActivity => 'Recent Activity';
  String get welcome => 'Welcome!';
  String get overview => 'Here is your driving school overview.';
}

/// Keeps the workspace content visibly separate from the dark navigation rail.
class _AdminContentSurface extends StatelessWidget {
  const _AdminContentSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const surface = Color(0xFFF3F6FB);
    const ink = Color(0xFF1C2B44);
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: surface,
        textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 3,
          shadowColor: const Color(0x1A1A3154),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFCEDAF0), width: 1.25),
          ),
        ),
        listTileTheme: const ListTileThemeData(
          iconColor: Color(0xFF3157A4),
          textColor: ink,
          selectedColor: Colors.white,
          selectedTileColor: Color(0xFF3157A4),
          titleTextStyle:
              TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w700),
          subtitleTextStyle: TextStyle(
              color: Color(0xFF586982),
              fontSize: 13,
              fontWeight: FontWeight.w500),
        ),
        dataTableTheme: const DataTableThemeData(
          headingRowColor: WidgetStatePropertyAll(Color(0xFFE3EBFA)),
          headingTextStyle:
              TextStyle(color: Color(0xFF23447C), fontWeight: FontWeight.w800),
          dataTextStyle:
              TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 13),
          dividerThickness: 0.8,
        ),
      ),
      child: ColoredBox(color: surface, child: child),
    );
  }
}

/// Top-bar location: the main admin picks which location to work in (or all), a location admin sees their own.
class _LocationSwitcher extends ConsumerWidget {
  const _LocationSwitcher({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(locationNamesProvider);
    final compact = MediaQuery.sizeOf(context).width < 720;
    if (user.isLocationAdmin) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: compact
            ? Tooltip(
                message: names[user.locationId] ?? 'My location',
                child: const Icon(
                  Icons.location_on_outlined,
                  color: Color(0xFF183153),
                  size: 24,
                ),
              )
            : Chip(
                backgroundColor: const Color(0xFFEAF1FC),
                side: const BorderSide(color: Color(0xFF9CB4D5)),
                avatar: const Icon(
                  Icons.location_on_outlined,
                  size: 19,
                  color: Color(0xFF183153),
                ),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    names[user.locationId] ?? 'My location',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF183153),
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
      );
    }
    final locations = ref.watch(locationsProvider).valueOrNull ?? const [];
    final active = ref.watch(activeLocationProvider);
    return PopupMenuButton<String>(
      tooltip: 'Working location',
      onSelected: (v) => ref.read(activeLocationProvider.notifier).state =
          v.isEmpty ? null : v,
      itemBuilder: (_) => [
        const PopupMenuItem<String>(value: '', child: Text('All Locations')),
        for (final l in locations)
          PopupMenuItem<String>(value: l.id, child: Text(l.name)),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.location_on_outlined, size: 20),
          if (!compact) ...[
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 135),
              child: Text(
                active == null
                    ? 'All Locations'
                    : (names[active] ?? 'Location'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF183153),
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 23),
          ],
        ]),
      ),
    );
  }
}

/// App name (and logo, if one was saved in School Settings) in the title bar.
class _BrandTitle extends StatelessWidget {
  const _BrandTitle({required this.profile});

  final Map<String, dynamic>? profile;

  @override
  Widget build(BuildContext context) {
    final logo = logoUrlOf(profile);
    return Row(children: [
      Container(
        width: 36,
        height: 36,
        clipBehavior: Clip.antiAlias,
        decoration:
            const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: logo.isEmpty
            ? const Icon(Icons.directions_car_filled_rounded,
                color: AppTheme.primary, size: 22)
            : Image.network(logo,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(
                    Icons.directions_car_filled_rounded,
                    color: AppTheme.primary,
                    size: 22)),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: const Text(
          'Motor Driving',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Color(0xFF183153),
            fontSize: 21,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.4,
          ),
        ),
      ),
    ]);
  }
}

/// Each menu button has its own colour.
const _navColors = <Color>[
  Color(0xFF2F5BEA), // blue
  Color(0xFF12B5A6), // teal
  Color(0xFFFF8A3D), // orange
  Color(0xFFF0568A), // pink
  Color(0xFF7C5CFF), // purple
  Color(0xFF22A06B), // green
  Color(0xFFE5A100), // amber
  Color(0xFF00A3D7), // sky
];

/// Scrollable side menu. (The old NavigationRail could not scroll, so with 15
/// modules it overflowed the screen by hundreds of pixels.)
class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.labels,
    required this.icons,
    required this.selected,
    required this.onSelect,
    required this.extended,
  });

  final List<String> labels;
  final List<IconData> icons;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    return ArrowKeyMenuScope(
      itemCount: labels.length,
      selectedIndex: selected,
      autofocus: true,
      onSelected: onSelect,
      child: Container(
        width: extended ? 244 : 96,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF101A35),
                Color(0xFF172B52),
                Color(0xFF1B3B68)
              ]),
          border:
              Border(right: BorderSide(color: Color(0xFF30496F), width: 1.4)),
          boxShadow: [
            BoxShadow(
                color: Color(0x330B1730), blurRadius: 16, offset: Offset(3, 0))
          ],
        ),
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          itemCount: labels.length,
          itemBuilder: (context, index) {
            final accent = _navColors[index % _navColors.length];
            final isSelected = index == selected;
            final textColor = const Color(0xFFF3F6FC);
            final chip = Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: .25)
                    : accent.withValues(alpha: .9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icons[index], color: Colors.white, size: 20),
            );
            final text = Text(
              labels[index],
              maxLines: 2,
              textAlign: extended ? TextAlign.start : TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: extended ? 14 : 11.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              ),
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Material(
                color: Colors.transparent,
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? LinearGradient(colors: [
                            accent,
                            Color.lerp(accent, const Color(0xFF7C5CFF), .45)!
                          ])
                        : null,
                    color: isSelected ? null : const Color(0xFF1B3155),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: accent.withValues(alpha: isSelected ? 1 : .45),
                        width: 1.4),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                                color: accent.withValues(alpha: .35),
                                blurRadius: 10,
                                offset: const Offset(0, 4))
                          ]
                        : null,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    hoverColor: accent.withValues(alpha: .12),
                    onTap: () => onSelect(index),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: extended ? 10 : 4,
                          vertical: extended ? 9 : 8),
                      child: extended
                          ? Row(children: [
                              chip,
                              const SizedBox(width: 12),
                              Expanded(child: text)
                            ])
                          : Column(children: [
                              chip,
                              const SizedBox(height: 4),
                              text
                            ]),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _OverviewPage extends ConsumerWidget {
  const _OverviewPage(
      {required this.strings,
      required this.locationId,
      required this.isMainAdmin});

  final _DashboardCopy strings;
  final String locationId;
  final bool isMainAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Real numbers for the location being worked in (all locations for the main admin).
    final students = ref.watch(rawStudentsProvider).valueOrNull ??
        const <Map<String, dynamic>>[];
    final teachers = ref.watch(rawInstructorsProvider).valueOrNull ??
        const <Map<String, dynamic>>[];
    final lessons = ref.watch(rawLessonsProvider).valueOrNull ??
        const <Map<String, dynamic>>[];
    final now = DateTime.now();
    final todayLessons = lessons.where((l) {
      final at = AdminService.when(l, ['startAt']);
      return at != null &&
          at.year == now.year &&
          at.month == now.month &&
          at.day == now.day &&
          l['status'] != 'cancelled';
    }).length;
    final pending = students.fold<double>(
        0,
        (t, x) =>
            t +
            (AdminService.number(x['totalFee']) -
                    AdminService.number(x['paidFee']))
                .clamp(0, double.infinity));
    final metrics = [
      (
        strings.totalStudents,
        '${students.length}',
        Icons.people_alt_rounded,
        const Color(0xFF3157D5)
      ),
      (
        strings.activeInstructors,
        '${teachers.length}',
        Icons.badge_rounded,
        const Color(0xFF14B8A6)
      ),
      (
        strings.todayLessons,
        '$todayLessons',
        Icons.calendar_month_rounded,
        const Color(0xFFEA9A35)
      ),
      (
        strings.pendingFees,
        currencyAmount(pending),
        Icons.account_balance_wallet_rounded,
        const Color(0xFFE15B70)
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.welcome,
            style: theme.textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(strings.overview, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1050
                  ? 4
                  : constraints.maxWidth >= 620
                      ? 2
                      : 1;
              return GridView.builder(
                itemCount: metrics.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: columns == 1 ? 3.2 : 3.4,
                ),
                itemBuilder: (context, index) {
                  final item = metrics[index];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(item.$3, color: item.$4, size: 22),
                          Text(
                            item.$2,
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(item.$1, style: theme.textTheme.labelLarge),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.recentActivity,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: AdminService.watch(
                        'activity_logs', isMainAdmin ? null : locationId),
                    builder: (context, snapshot) {
                      if (snapshot.hasError)
                        return const ListTile(
                            leading: Icon(Icons.info_outline),
                            title: Text('Activity feed unavailable'),
                            subtitle:
                                Text('Check Firestore rules and indexes.'));
                      if (!snapshot.hasData)
                        return const Padding(
                            padding: EdgeInsets.all(18),
                            child: Center(child: CircularProgressIndicator()));
                      final rows = snapshot.data!
                        ..sort((a, b) => (AdminService.when(b, ['createdAt']) ??
                                DateTime(2000))
                            .compareTo(AdminService.when(a, ['createdAt']) ??
                                DateTime(2000)));
                      final recentRows = rows.take(8).toList();
                      if (recentRows.isEmpty)
                        return const ListTile(
                            leading: Icon(Icons.history),
                            title: Text('No recent activity yet'),
                            subtitle: Text(
                                'New registrations, payments and attendance will appear here.'));
                      return Column(children: [
                        for (final row in recentRows)
                          ListTile(
                            leading: CircleAvatar(
                                child: Icon(switch (row['type']) {
                              'payment' => Icons.payments,
                              'attendance' => Icons.fact_check,
                              'instructor' => Icons.badge,
                              _ => Icons.person_add_alt_1
                            })),
                            title: Text(row['title'] as String? ?? 'Activity'),
                            subtitle: Text(row['detail'] as String? ?? ''),
                            trailing: Text(_activityTime(row['createdAt']),
                                style: theme.textTheme.labelSmall),
                          )
                      ]);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _activityTime(dynamic value) {
  if (value is Timestamp)
    return DateFormat('dd MMM, HH:mm').format(value.toDate());
  if (value is String) {
    final date = DateTime.tryParse(value);
    if (date != null) return DateFormat('dd MMM, HH:mm').format(date.toLocal());
  }
  return 'Just now';
}
