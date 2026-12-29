// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/scope_providers.dart';
import '../../../core/providers/school_profile_provider.dart';
import '../../../core/services/payment_receipt_service.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../admin/providers/back_office_providers.dart';
import '../../../core/widgets/details_dialog.dart';

/// Opens the "pay instructor" form and saves the payment.
Future<void> showPayInstructorDialog(
  BuildContext context, {
  required String instructorId,
  required String instructorName,
  required String locationId,
}) async {
  final result = await showDialog<Map<String, Object>>(
    context: context,
    builder: (_) => _PayDialog(name: instructorName),
  );
  if (result == null || !context.mounted) return;
  try {
    await AdminService.payInstructor(
      instructorId: instructorId,
      instructorName: instructorName,
      amount: result['amount']! as double,
      period: result['period']! as String,
      method: result['method']! as String,
      notes: result['notes']! as String,
      locationId: locationId,
    );
    if (context.mounted) showSnack(context, 'Paid ${currencyAmount(result['amount']! as double)} to $instructorName.');
  } catch (e) {
    if (context.mounted) showSnack(context, '$e');
  }
}

/// Admin: pay instructors their fee and see everything paid to them.
class InstructorFeesPage extends ConsumerWidget {
  const InstructorFeesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final instructors = ref.watch(rawInstructorsProvider);
    final payouts = ref.watch(payoutsProvider);
    final names = ref.watch(locationNamesProvider);
    final schoolProfile = ref.watch(schoolProfileProvider).valueOrNull;
    if (instructors.hasError) return Center(child: Text('Unable to load instructors: ${instructors.error}'));
    if (payouts.hasError) return Center(child: Text('Unable to load payments: ${payouts.error}'));
    if (!instructors.hasValue || !payouts.hasValue) return const Center(child: CircularProgressIndicator());

    final list = [...instructors.value!]..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    final paid = [...payouts.value!]..sort((a, b) {
        final da = AdminService.when(a, ['paidAt', 'createdAt']) ?? DateTime(2000);
        final db = AdminService.when(b, ['paidAt', 'createdAt']) ?? DateTime(2000);
        return db.compareTo(da);
      });
    final now = DateTime.now();
    double thisMonth = 0, total = 0;
    final byInstructor = <String, double>{};
    final lastPaid = <String, DateTime>{};
    for (final p in paid) {
      final amount = AdminService.number(p['amount']);
      final at = AdminService.when(p, ['paidAt', 'createdAt']);
      total += amount;
      if (at != null && at.year == now.year && at.month == now.month) thisMonth += amount;
      final id = '${p['instructorId']}';
      byInstructor[id] = (byInstructor[id] ?? 0) + amount;
      if (at != null && (lastPaid[id] == null || at.isAfter(lastPaid[id]!))) lastPaid[id] = at;
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Instructor fees', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        const Text('Pay an instructor and keep the full record. These payments are counted as expenses in the income & expense report.'),
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 12, children: [
          _Stat('Paid this month', currencyAmount(thisMonth), const Color(0xFFE07A00)),
          _Stat('Paid in total', currencyAmount(total), const Color(0xFF2F5BD3)),
        ]),
        const SizedBox(height: 18),
        Text('Pay an instructor', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (list.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No instructors in this location yet.'))),
        for (final i in list)
          Card(
            child: ListTile(
              onTap: () => showDetailsDialog(
                context,
                title: 'Instructor details',
                details: [
                  MapEntry('Instructor', '${i['name']}'),
                  MapEntry('Location', names[i['locationId']] ?? '${i['locationId'] ?? ''}'),
                  MapEntry('Paid so far', currencyAmount(byInstructor[i['id']] ?? 0)),
                  MapEntry('Last payment', lastPaid[i['id']] == null ? 'No payment yet' : dayText(lastPaid[i['id']]!)),
                  MapEntry('Instructor ID', '${i['id']}'),
                ],
              ),
              leading: const Icon(Icons.badge_outlined),
              title: Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([
                if (names[i['locationId']] != null) '${names[i['locationId']]}',
                'Paid so far: ${currencyAmount(byInstructor[i['id']] ?? 0)}',
                if (lastPaid[i['id']] != null) 'last on ${dayText(lastPaid[i['id']]!)}',
              ].join('  •  ')),
              trailing: FilledButton.icon(
                onPressed: () => showPayInstructorDialog(
                  context,
                  instructorId: '${i['id']}',
                  instructorName: '${i['name']}',
                  locationId: '${i['locationId'] ?? ''}',
                ),
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: const Text('Pay fee'),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Text('Payment history', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (paid.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No instructor payments recorded yet.'))),
        for (final p in paid)
          Card(
            child: ListTile(
              dense: true,
              onTap: () => showDetailsDialog(
                context,
                title: 'Instructor fee payment details',
                details: [
                  MapEntry('Instructor', '${p['instructorName'] ?? ''}'),
                  MapEntry('Amount', currencyAmount(AdminService.number(p['amount']))),
                  MapEntry('Period', '${p['period'] ?? ''}'),
                  MapEntry('Payment method', '${p['method'] ?? ''}'),
                  MapEntry('Paid on', AdminService.when(p, ['paidAt', 'createdAt']) == null ? '' : dayText(AdminService.when(p, ['paidAt', 'createdAt'])!)),
                  MapEntry('Location', names[p['locationId']] ?? '${p['locationId'] ?? ''}'),
                  MapEntry('Notes', '${p['notes'] ?? ''}'),
                  MapEntry('Payment ID', '${p['id'] ?? ''}'),
                  MapEntry('Instructor ID', '${p['instructorId'] ?? ''}'),
                ],
              ),
              leading: const Icon(Icons.north_east, color: Color(0xFFC62828)),
              title: Text('${p['instructorName']}  -  ${currencyAmount(AdminService.number(p['amount']))}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([
                if ('${p['period'] ?? ''}'.isNotEmpty) '${p['period']}',
                '${p['method'] ?? ''}',
                if (AdminService.when(p, ['paidAt', 'createdAt']) != null) dayText(AdminService.when(p, ['paidAt', 'createdAt'])!),
                if (names[p['locationId']] != null) '${names[p['locationId']]}',
                if ('${p['notes'] ?? ''}'.isNotEmpty) '${p['notes']}',
              ].join('  •  ')),
              trailing: IconButton(
                tooltip: 'Download receipt',
                icon: const Icon(Icons.download_for_offline_outlined),
                onPressed: () async {
                  try {
                    final paidAt = AdminService.when(p, ['paidAt', 'createdAt']) ?? DateTime.now();
                    await PaymentReceiptService.download(
                      schoolName: schoolNameOf(schoolProfile),
                      recipientName: '${p['instructorName'] ?? 'Instructor'}',
                      paymentType: 'Instructor fee payment',
                      paymentDate: paidAt,
                      amount: AdminService.number(p['amount']),
                      transactionNumber: '${p['transactionNo'] ?? p['id'] ?? ''}',
                      paymentMethod: '${p['method'] ?? ''}',
                      period: '${p['period'] ?? ''}',
                    );
                  } catch (e) {
                    if (context.mounted) showSnack(context, 'Receipt download failed: $e');
                  }
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 4),
            Text(label),
          ]),
        ),
      ),
    );
  }
}

class _PayDialog extends StatefulWidget {
  const _PayDialog({required this.name});

  final String name;

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _period = TextEditingController(text: _monthName(DateTime.now()));
  final _notes = TextEditingController();
  String _method = AdminService.payMethods.first;

  static String _monthName(DateTime d) {
    const m = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    return '${m[d.month - 1]} ${d.year}';
  }

  @override
  void dispose() {
    _amount.dispose();
    _period.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Pay ${widget.name}'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 400),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (£)'),
                validator: (v) => (double.tryParse((v ?? '').trim()) ?? 0) <= 0 ? 'Enter the amount' : null,
              ),
              TextFormField(controller: _period, decoration: const InputDecoration(labelText: 'For (month / period)')),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Paid by'),
                items: [for (final m in AdminService.payMethods) DropdownMenuItem(value: m, child: Text(m))],
                onChanged: (v) => setState(() => _method = v ?? _method),
              ),
              TextFormField(controller: _notes, decoration: const InputDecoration(labelText: 'Notes (optional)')),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop<Map<String, Object>>(context, {
              'amount': double.parse(_amount.text.trim()),
              'period': _period.text.trim(),
              'method': _method,
              'notes': _notes.text.trim(),
            });
          },
          child: const Text('Pay'),
        ),
      ],
    );
  }
}
