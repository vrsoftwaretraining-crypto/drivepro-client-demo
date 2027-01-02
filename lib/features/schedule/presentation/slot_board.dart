// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/network/drivepro_api_client.dart';
import '../../../core/models/schedule_slot.dart';
import '../../../core/models/app_user.dart';
import '../../../core/services/backend.dart';
import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/utils/contact_validators.dart';
import '../data/schedule_repository.dart';
import 'slot_format.dart';

import '../../../core/utils/ui_helpers.dart';
/// Details of a signed-in student, so booking needs only one tap.
class SlotBooker {
  const SlotBooker({required this.userId, required this.studentId, required this.name, required this.phone, required this.email});

  final String userId;
  final String studentId;
  final String name;
  final String phone;
  final String email;
}

class _BookingInput {
  const _BookingInput(this.name, this.phone, this.email, this.notes);

  final String name;
  final String phone;
  final String email;
  final String notes;
}

/// Live list of the slots the admin created, grouped by day and filtered by location.
/// Used on the public website (no login) and inside the student portal (booker set).
/// Booked slots stay visible but greyed out; cancelled slots are hidden.
class SlotBoard extends StatefulWidget {
  const SlotBoard({this.booker, super.key});

  final SlotBooker? booker;

  @override
  State<SlotBoard> createState() => _SlotBoardState();
}

class _SlotBoardState extends State<SlotBoard> {
  final _repo = ScheduleRepository();
  late final Stream<List<ScheduleSlot>> _stream = _repo.watchUpcoming();
  String _location = '';
  bool _bookingInProgress = false;

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _book(ScheduleSlot slot) async {
    final booker = widget.booker;
    _BookingInput? input;
    if (booker != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Confirm your booking'),
          content: SingleChildScrollView(child: SlotSummary(slot)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm booking')),
          ],
        ),
      );
      if (ok != true) return;
      input = _BookingInput(booker.name, booker.phone, booker.email, '');
    } else {
      input = await showDialog<_BookingInput>(context: context, builder: (c) => _VisitorBookDialog(slot: slot));
    }
    if (input == null || !mounted) return;
    final phoneError = ContactValidators.validateUkMobile(input.phone);
    final emailError = ContactValidators.validateEmail(input.email);
    if (phoneError != null || emailError != null) {
      _say(phoneError ?? emailError!);
      return;
    }
    if (_bookingInProgress) return;
    setState(() => _bookingInProgress = true);
    try {
      await _repo.book(
        slotId: slot.id,
        name: input.name,
        phone: input.phone,
        email: input.email,
        notes: input.notes,
        studentUserId: booker?.userId ?? '',
        studentId: booker?.studentId ?? '',
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Color(0xFF1B8A5A), size: 44),
          title: const Text('Slot booked'),
          content: Text('Your slot on ${fmtDay(slot.startAt)}, ${fmtRange(slot)} at ${slot.location} is reserved. '
              'The school will confirm it shortly.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
    } on ScheduleException catch (e) {
      if (mounted) _say(e.message);
    } on FirebaseException {
      if (mounted) _say('Could not book this slot. Please refresh and try again.');
    } catch (error) {
      if (mounted) _say(error is DriveProApiException
          ? 'Booking failed (HTTP ${error.statusCode}). ${error.responseBody}'
          : 'Could not book this slot. Please try again.');
    } finally {
      if (mounted) setState(() => _bookingInProgress = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ScheduleSlot>>(
      stream: _stream,
      builder: (context, snap) {
       if (snap.hasError) {
  debugPrint('SLOT LOAD ERROR: ${snap.error}');
  debugPrint('SLOT LOAD STACK: ${snap.stackTrace}');
  return const _Note(
    'Slots could not be loaded right now. Please try again in a moment.',
  );
}
        if (!snap.hasData) return const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()));
        final all = snap.data!.where((s) => s.status == 'available' || s.status == 'booked').toList();
        if (all.isEmpty) return const _Note('No driving slots are scheduled yet. Please check back soon.');

        final openByLocation = <String, int>{};
        for (final s in all) {
          if (s.location.isEmpty) continue;
          openByLocation.update(s.location, (v) => s.isOpen ? v + 1 : v, ifAbsent: () => s.isOpen ? 1 : 0);
        }
        final names = openByLocation.keys.toList()..sort();
        final selected = names.contains(_location) ? _location : '';
        final shown = selected.isEmpty ? all : all.where((s) => s.location == selected).toList();
        final openTotal = all.where((s) => s.isOpen).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(
                label: Text('All locations ($openTotal available)'),
                selected: selected.isEmpty,
                onSelected: (_) => setState(() => _location = ''),
              ),
              for (final n in names)
                ChoiceChip(
                  label: Text('$n (${openByLocation[n]} available)'),
                  selected: selected == n,
                  onSelected: (_) => setState(() => _location = n),
                ),
            ]),
            const SizedBox(height: 12),
            const _Legend(),
            const SizedBox(height: 10),
            _SlotTable(slots: shown, onBook: _book, onView: _viewDetails),
          ],
        );
      },
    );
  }

  /// Booked slots cannot be booked, but a tap (phone) still shows their details.
  Future<void> _viewDetails(ScheduleSlot slot) {
    return showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Slot details'),
        content: SingleChildScrollView(child: SlotSummary(slot)),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 12.5)),
        ]);
    return Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      dot(const Color(0xFF1B8A5A), 'Available - click to book'),
      dot(const Color(0xFF8A8F9C), 'Booked'),
      const Text('Hover on a slot to see vehicle, instructor, time and date.', style: TextStyle(fontSize: 12.5, color: Colors.black54)),
    ]);
  }
}

/// Table: one row per date, one column per time slot, small cells show Available / Booked.
class _SlotTable extends StatelessWidget {
  const _SlotTable({required this.slots, required this.onBook, required this.onView});

  final List<ScheduleSlot> slots;
  final void Function(ScheduleSlot) onBook;
  final void Function(ScheduleSlot) onView;

  static String _timeKey(ScheduleSlot s) => '${s.startAt.hour.toString().padLeft(2, '0')}:${s.startAt.minute.toString().padLeft(2, '0')}|${s.durationMinutes}';

  @override
  Widget build(BuildContext context) {
    // column = time of day (+ duration), row = date
    final columns = <String, ScheduleSlot>{};
    final cells = <DateTime, Map<String, List<ScheduleSlot>>>{};
    for (final s in slots) {
      final k = _timeKey(s);
      columns.putIfAbsent(k, () => s);
      final day = DateTime(s.startAt.year, s.startAt.month, s.startAt.day);
      ((cells[day] ??= {})[k] ??= <ScheduleSlot>[]).add(s);
    }
    final keys = columns.keys.toList()..sort();
    final days = cells.keys.toList()..sort();
    if (days.isEmpty) return const _Note('No slots for this location yet.');

    const dateW = 128.0;
    const colW = 112.0;
    const headBg = Color(0xFFF3ECE3);
    const line = BorderSide(color: Color(0xFFE2D9CF));

    Widget head(String t, {Alignment a = Alignment.center}) => Container(
          alignment: a,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          color: headBg,
          child: Text(t, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
        );

    final table = Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: const TableBorder(horizontalInside: line, verticalInside: line, top: line, bottom: line, left: line, right: line),
      columnWidths: {
        0: const FixedColumnWidth(dateW),
        for (var i = 0; i < keys.length; i++) i + 1: const FixedColumnWidth(colW),
      },
      children: [
        TableRow(children: [
          head('Date', a: Alignment.centerLeft),
          for (final k in keys) head(fmtRange(columns[k]!)),
        ]),
        for (final d in days)
          TableRow(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              color: Colors.white,
              child: Text(DateFormat('EEE, d MMM').format(d), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ),
            for (final k in keys)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(4),
                child: _Cell(slots: cells[d]![k] ?? const [], onBook: onBook, onView: onView),
              ),
          ]),
      ],
    );

    return Scrollbar(
      thumbVisibility: true,
      notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 0), child: table),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.slots, required this.onBook, required this.onView});

  final List<ScheduleSlot> slots;
  final void Function(ScheduleSlot) onBook;
  final void Function(ScheduleSlot) onView;

  @override
  Widget build(BuildContext context) {
    if (slots.isEmpty) {
      return const SizedBox(height: 30, child: Center(child: Text('-', style: TextStyle(color: Colors.black26))));
    }
    return Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
      for (final s in slots) _SlotChip(slot: s, showVehicle: slots.length > 1, onBook: onBook, onView: onView),
    ]);
  }
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({required this.slot, required this.showVehicle, required this.onBook, required this.onView});

  final ScheduleSlot slot;
  final bool showVehicle;
  final void Function(ScheduleSlot) onBook;
  final void Function(ScheduleSlot) onView;

  @override
  Widget build(BuildContext context) {
    final open = slot.isOpen;
    final color = open ? const Color(0xFF1B8A5A) : const Color(0xFF8A8F9C);
    final label = open ? 'Available' : 'Booked';
    final extra = showVehicle ? slot.vehicleName.split(' ').first : '';

    const lab = TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFFFD9A0));
    const val = TextStyle(color: Colors.white);
    TextSpan row(String k, String v) => v.trim().isEmpty ? const TextSpan() : TextSpan(children: [TextSpan(text: '$k: ', style: lab), TextSpan(text: '$v\n', style: val)]);

    return Tooltip(
      waitDuration: const Duration(milliseconds: 120),
      showDuration: const Duration(seconds: 6),
      preferBelow: true,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xEE2C2430), borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13, height: 1.45),
      richMessage: TextSpan(children: [
        row('Status', label),
        row('Date', fmtDay(slot.startAt)),
        row('Time', fmtRange(slot)),
        row('Duration', fmtDuration(slot.durationMinutes)),
        row('Vehicle', slot.vehicleName),
        row('Instructor', slot.instructorName),
        row('Location', slot.location),
        row('Course', [slot.courseName, slot.courseDuration].where((e) => e.isNotEmpty).join(' • ')),
        if (slot.fee > 0) row('Fee', '£${slot.fee}'),
      ]),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => open ? onBook(slot) : onView(slot),
          child: Container(
            constraints: const BoxConstraints(minWidth: 92, minHeight: 28),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: open ? .14 : .12),
              border: Border.all(color: color.withValues(alpha: .6)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(open ? Icons.check_circle : Icons.block, size: 13, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(extra.isEmpty ? label : '$label · $extra',
                    overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The slot's full details, used inside confirmation dialogs.
class SlotSummary extends StatelessWidget {
  const SlotSummary(this.slot, {super.key});

  final ScheduleSlot slot;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('${fmtDay(slot.startAt)}  ${fmtRange(slot)}', style: const TextStyle(fontWeight: FontWeight.w800)),
      InfoLine(Icons.place_outlined, slot.location),
      InfoLine(Icons.school_outlined, [slot.courseName, slot.courseDuration].where((e) => e.isNotEmpty).join(' • ')),
      InfoLine(Icons.directions_car_outlined, slot.vehicleName),
      InfoLine(Icons.person_outline, slot.instructorName),
      if (slot.fee > 0) InfoLine(Icons.currency_rupee, 'Fee: £${slot.fee}'),
    ]);
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15))),
      );
}

/// Name / phone form for a visitor who is not signed in.
class _VisitorBookDialog extends StatefulWidget {
  const _VisitorBookDialog({required this.slot});

  final ScheduleSlot slot;

  @override
  State<_VisitorBookDialog> createState() => _VisitorBookDialogState();
}

class _VisitorBookDialogState extends State<_VisitorBookDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Book this slot'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 420),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SlotSummary(widget.slot),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Your name'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Mobile number'),
                validator: ContactValidators.validateUkMobile,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) {
                  final t = (v ?? '').trim();
                  return ContactValidators.validateEmail(t);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Message (optional)'),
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
            Navigator.pop(context, _BookingInput(_name.text, _phone.text, _email.text, _notes.text));
          },
          child: const Text('Book slot'),
        ),
      ],
    );
  }
}

/// Finds the signed-in student's record, then shows the slot board with one-tap booking.
class StudentSlotsCard extends StatefulWidget {
  const StudentSlotsCard({required this.user, super.key});

  final AppUser user;

  @override
  State<StudentSlotsCard> createState() => _StudentSlotsCardState();
}

class _StudentSlotsCardState extends State<StudentSlotsCard> {
  late final Future<SlotBooker> _booker = _load();

  Future<SlotBooker> _load() async {
    var studentId = '';
    var phone = '';
    try {
      if (ProviderConfig.hasApi) {
        final rows = await DriveProApi.instance.list('students', limit: 500);
        final matches = rows.where((row) => '${row['userId'] ?? row['studentUserId'] ?? ''}' == widget.user.uid).toList();
        if (matches.isNotEmpty) { studentId = '${matches.first['id'] ?? ''}'; phone = matches.first['phone'] as String? ?? ''; }
      } else {
        final snap = await Backend.firestore.collection('students').where('userId', isEqualTo: widget.user.uid).limit(1).get();
        if (snap.docs.isNotEmpty) { studentId = snap.docs.first.id; phone = snap.docs.first.data()['phone'] as String? ?? ''; }
      }
    } catch (_) {
      // booking still works; the lesson is linked later by the school
    }
    return SlotBooker(userId: widget.user.uid, studentId: studentId, name: widget.user.name, phone: phone, email: widget.user.email);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Available driving slots', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Choose a location and book a slot. The school confirms it, and it then appears in My booked lessons.'),
          const SizedBox(height: 14),
          FutureBuilder<SlotBooker>(
            future: _booker,
            builder: (context, snap) {
              if (!snap.hasData) return const LinearProgressIndicator();
              return SlotBoard(booker: snap.data);
            },
          ),
        ]),
      ),
    );
  }
}

/// The student's own slot bookings with their status.
class MySlotBookingsCard extends StatelessWidget {
  const MySlotBookingsCard({required this.uid, super.key});

  final String uid;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('My slot bookings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          StreamBuilder<List<SlotBooking>>(
            stream: ScheduleRepository().watchMyBookings(uid),
            builder: (context, snap) {
              if (snap.hasError) return const Text('Unable to load your bookings right now.');
              if (!snap.hasData) return const LinearProgressIndicator();
              if (snap.data!.isEmpty) return const Text('You have not booked any slot yet.');
              return Column(children: [
                for (final b in snap.data!)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFF8EA9E8), width: 1.8),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      leading: const CircleAvatar(child: Icon(Icons.event_available_outlined)),
                      title: Text('${fmtDay(b.startAt)}  ${fmtTime(b.startAt)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([b.location, b.instructorName, b.vehicleName].where((e) => e.isNotEmpty).join(' • ')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusChip(b.status),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.5),
                          ),
                          title: const Text('Booking details'),
                          content: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InfoLine(Icons.calendar_month_outlined, fmtDay(b.startAt)),
                                InfoLine(Icons.schedule_outlined, fmtTime(b.startAt)),
                                InfoLine(Icons.place_outlined, b.location),
                                InfoLine(Icons.person_outline, b.instructorName),
                                InfoLine(Icons.directions_car_outlined, b.vehicleName),
                                InfoLine(Icons.school_outlined, b.courseName),
                                InfoLine(Icons.info_outline, b.status),
                              ],
                            ),
                          ),
                          actions: [
                            FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK')),
                          ],
                        ),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}

/// Instructor portal: the slots the admin assigned to this instructor.
class InstructorSlotsCard extends StatelessWidget {
  const InstructorSlotsCard({required this.instructorId, super.key});

  final String instructorId;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('My scheduled slots', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          StreamBuilder<List<ScheduleSlot>>(
            stream: ScheduleRepository().watchForInstructor(instructorId),
            builder: (context, snap) {
              if (snap.hasError) return const Text('Unable to load your slots right now.');
              if (!snap.hasData) return const LinearProgressIndicator();
              final now = DateTime.now().subtract(const Duration(hours: 3));
              final list = snap.data!.where((s) => s.status != 'cancelled' && s.startAt.isAfter(now)).toList();
              if (list.isEmpty) return const Text('No upcoming slots have been scheduled for you.');
              return Column(children: [
                for (final s in list)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFF8EA9E8), width: 1.8),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      leading: const CircleAvatar(child: Icon(Icons.schedule)),
                      title: Text('${fmtDay(s.startAt)}  ${fmtRange(s)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([s.location, s.vehicleName, s.courseName].where((e) => e.isNotEmpty).join(' • ')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [StatusChip(s.status), const SizedBox(width: 4), const Icon(Icons.chevron_right_rounded)],
                      ),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: const BorderSide(color: Color(0xFF2F5BEA), width: 2.5),
                          ),
                          title: const Text('Class details'),
                          content: SingleChildScrollView(child: SlotSummary(s)),
                          actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK'))],
                        ),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}
