// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/scope_providers.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../../core/widgets/details_dialog.dart';
import '../../admin/providers/back_office_providers.dart';

/// Admin: car repair, petrol and every other running expense of the school.
class ExpensesPage extends ConsumerStatefulWidget {
  const ExpensesPage({super.key});

  @override
  ConsumerState<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends ConsumerState<ExpensesPage> {
  String _period = 'month'; // month | last | all
  String _category = '';

  bool _inPeriod(DateTime? d) {
    if (_period == 'all') return true;
    if (d == null) return false;
    final now = DateTime.now();
    final target = _period == 'month' ? DateTime(now.year, now.month) : DateTime(now.year, now.month - 1);
    return d.year == target.year && d.month == target.month;
  }

  Future<void> _add() async {
    final scope = ref.read(scopeLocationProvider);
    final result = await showDialog<Map<String, Object>>(
      context: context,
      builder: (_) => const _ExpenseDialog(),
    );
    if (result == null || !mounted) return;
    try {
      await AdminService.addExpense(
        category: result['category']! as String,
        amount: result['amount']! as double,
        date: result['date']! as DateTime,
        notes: result['notes']! as String,
        vehicle: result['vehicle']! as String,
        locationId: scope ?? '',
      );
      if (mounted) showSnack(context, 'Expense saved.');
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    }
  }

  Future<void> _delete(String id) async {
    if (!await confirmAction(context, title: 'Delete expense?', message: 'This removes the entry from the reports.', confirmLabel: 'Delete', danger: true)) return;
    try {
      await AdminService.deleteExpense(id);
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(expensesProvider);
    final names = ref.watch(locationNamesProvider);
    final scope = ref.watch(scopeLocationProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add expense')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Unable to load expenses: $e')),
        data: (rows) {
          final shown = rows.where((r) {
            if (!_inPeriod(AdminService.when(r, ['date', 'createdAt']))) return false;
            return _category.isEmpty || r['category'] == _category;
          }).toList()
            ..sort((a, b) => (AdminService.when(b, ['date', 'createdAt']) ?? DateTime(2000)).compareTo(AdminService.when(a, ['date', 'createdAt']) ?? DateTime(2000)));
          final total = shown.fold<double>(0, (t, r) => t + AdminService.number(r['amount']));

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
            children: [
              Text('Expenses', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(scope == null
                  ? 'All locations. Pick a location in the top bar to record an expense for it.'
                  : 'Location: ${names[scope] ?? scope}'),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                ChoiceChip(label: const Text('This month'), selected: _period == 'month', onSelected: (_) => setState(() => _period = 'month')),
                ChoiceChip(label: const Text('Last month'), selected: _period == 'last', onSelected: (_) => setState(() => _period = 'last')),
                ChoiceChip(label: const Text('All time'), selected: _period == 'all', onSelected: (_) => setState(() => _period = 'all')),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Category', isDense: true),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All categories')),
                      for (final c in AdminService.expenseCategories) DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) => setState(() => _category = v ?? ''),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      const Icon(Icons.receipt_long, color: Color(0xFFC62828)),
                      Text('Total: ${currencyAmount(total)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      Text('(${shown.length} entries)'),
                    ],
                  ),
                ),
              ),
              if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No expenses for this selection.'))),
              for (final r in shown)
                Card(
                  child: ListTile(
                    onTap: () => showDetailsDialog(
                      context,
                      title: 'Expense details',
                      details: [
                        MapEntry('Category', '${r['category'] ?? ''}'),
                        MapEntry('Amount', currencyAmount(AdminService.number(r['amount']))),
                        MapEntry('Date', AdminService.when(r, ['date', 'createdAt'])?.toLocal().toString() ?? ''),
                        MapEntry('Vehicle', '${r['vehicle'] ?? ''}'),
                        MapEntry('Location', names[r['locationId']] ?? '${r['locationId'] ?? ''}'),
                        MapEntry('Notes', '${r['notes'] ?? ''}'),
                        MapEntry('Expense ID', '${r['id'] ?? ''}'),
                      ],
                    ),
                    leading: Icon(_icon('${r['category']}')),
                    title: Text('${r['category']}  -  ${currencyAmount(AdminService.number(r['amount']))}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      if (AdminService.when(r, ['date', 'createdAt']) != null) dayText(AdminService.when(r, ['date', 'createdAt'])!),
                      if ('${r['vehicle'] ?? ''}'.isNotEmpty) '${r['vehicle']}',
                      if (names[r['locationId']] != null) '${names[r['locationId']]}',
                      if ('${r['notes'] ?? ''}'.isNotEmpty) '${r['notes']}',
                    ].join('  •  ')),
                    trailing: IconButton(tooltip: 'Delete', onPressed: () => _delete('${r['id']}'), icon: const Icon(Icons.delete_outline)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  IconData _icon(String category) {
    if (category.startsWith('Petrol')) return Icons.local_gas_station;
    if (category.contains('repair') || category.contains('maintenance')) return Icons.build_circle_outlined;
    if (category.startsWith('Insurance')) return Icons.verified_user_outlined;
    if (category.startsWith('Office')) return Icons.apartment;
    if (category.startsWith('Electricity')) return Icons.bolt;
    if (category.startsWith('Staff')) return Icons.groups_outlined;
    return Icons.receipt_long_outlined;
  }
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog();

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _vehicle = TextEditingController();
  final _notes = TextEditingController();
  String _category = AdminService.expenseCategories.first;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _vehicle.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add expense'),
      content: SizedBox(
        width: ResponsiveLayout.dialogWidth(context, 420),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Expense type'),
                items: [for (final c in AdminService.expenseCategories) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (£)'),
                validator: (v) => (double.tryParse((v ?? '').trim()) ?? 0) <= 0 ? 'Enter the amount' : null,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: _pickDate, icon: const Icon(Icons.event), label: Text('Date: ${dayText(_date)}')),
              TextFormField(controller: _vehicle, decoration: const InputDecoration(labelText: 'Vehicle (optional, e.g. TS 09 AB 1234)')),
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
              'category': _category,
              'amount': double.parse(_amount.text.trim()),
              'date': _date,
              'vehicle': _vehicle.text.trim(),
              'notes': _notes.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
