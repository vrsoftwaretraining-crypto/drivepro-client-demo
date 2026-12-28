// Developed by @Ramana Code Softwares

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_providers.dart';
import '../../../core/providers/scope_providers.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/utils/ui_helpers.dart';
import '../../../core/widgets/details_dialog.dart';

/// Income (student fees) against expenses (petrol, repairs, ... and instructor fees),
/// for one location or for all locations, over any period.
class FinanceReportPage extends ConsumerStatefulWidget {
  const FinanceReportPage({super.key});

  @override
  ConsumerState<FinanceReportPage> createState() => _FinanceReportPageState();
}

class _Entry {
  const _Entry(this.kind, this.label, this.amount, this.at, this.locationId, this.detail);

  final String kind; // income | expense
  final String label;
  final double amount;
  final DateTime? at;
  final String locationId;
  final String detail;
}

class _FinanceReportPageState extends ConsumerState<FinanceReportPage> {
  String _period = 'month'; // month | last | 30 | year | all | custom
  String? _location; // null = all locations (main admin only)
  DateTimeRange? _custom;

  // A location admin's queries are always limited to their own location (the security rules require it).
  Stream<List<Map<String, dynamic>>>? _pay;
  Stream<List<Map<String, dynamic>>>? _exp;
  Stream<List<Map<String, dynamic>>>? _out;
  String? _streamsFor;
  bool _streamsReady = false;

  void _ensureStreams(String? lockedTo) {
    if (_streamsReady && _streamsFor == lockedTo) return;
    _pay = AdminService.watch('payments', lockedTo);
    _exp = AdminService.watch('expenses', lockedTo);
    _out = AdminService.watch('instructor_payouts', lockedTo);
    _streamsFor = lockedTo;
    _streamsReady = true;
  }

  (DateTime?, DateTime?) _range() {
    final now = DateTime.now();
    switch (_period) {
      case 'month':
        return (DateTime(now.year, now.month), DateTime(now.year, now.month + 1));
      case 'last':
        return (DateTime(now.year, now.month - 1), DateTime(now.year, now.month));
      case '30':
        return (now.subtract(const Duration(days: 30)), now.add(const Duration(days: 1)));
      case 'year':
        return (DateTime(now.year), DateTime(now.year + 1));
      case 'custom':
        final c = _custom;
        return c == null ? (null, null) : (DateTime(c.start.year, c.start.month, c.start.day), DateTime(c.end.year, c.end.month, c.end.day + 1));
      default:
        return (null, null);
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: _custom ?? DateTimeRange(start: DateTime(now.year, now.month), end: now),
    );
    if (r != null) setState(() {
      _custom = r;
      _period = 'custom';
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(appUserProvider).valueOrNull;
    final locations = ref.watch(locationsProvider).valueOrNull ?? const [];
    final names = ref.watch(locationNamesProvider);
    final lockedTo = (user?.isLocationAdmin ?? false) ? user!.locationId : null;
    final focus = lockedTo ?? _location;
    _ensureStreams(lockedTo);
    final (from, to) = _range();

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _pay,
      builder: (context, paySnap) => StreamBuilder<List<Map<String, dynamic>>>(
        stream: _exp,
        builder: (context, expSnap) => StreamBuilder<List<Map<String, dynamic>>>(
          stream: _out,
          builder: (context, outSnap) {
            for (final s in [paySnap, expSnap, outSnap]) {
              if (s.hasError) return Center(child: Text('Unable to load the report: ${s.error}'));
            }
            if (!paySnap.hasData || !expSnap.hasData || !outSnap.hasData) return const Center(child: CircularProgressIndicator());

            bool inRange(DateTime? d) {
              if (from == null || to == null) return true;
              return d != null && !d.isBefore(from) && d.isBefore(to);
            }

            bool inLocation(Map<String, dynamic> m) => focus == null || '${m['locationId'] ?? ''}' == focus;

            final entries = <_Entry>[];
            for (final p in paySnap.data!) {
              final at = AdminService.when(p, ['paidAt', 'createdAt']);
              if (!inLocation(p) || !inRange(at)) continue;
              entries.add(_Entry('income', 'Student fees', AdminService.number(p['amount']), at, '${p['locationId'] ?? ''}',
                  '${p['studentName'] ?? ''}${'${p['receiptNo'] ?? ''}'.isEmpty ? '' : '  •  ${p['receiptNo']}'}'));
            }
            for (final e in expSnap.data!) {
              final at = AdminService.when(e, ['date', 'createdAt']);
              if (!inLocation(e) || !inRange(at)) continue;
              entries.add(_Entry('expense', '${e['category'] ?? 'Other'}', AdminService.number(e['amount']), at, '${e['locationId'] ?? ''}',
                  [ '${e['vehicle'] ?? ''}', '${e['notes'] ?? ''}' ].where((x) => x.isNotEmpty).join('  •  ')));
            }
            for (final o in outSnap.data!) {
              final at = AdminService.when(o, ['paidAt', 'createdAt']);
              if (!inLocation(o) || !inRange(at)) continue;
              entries.add(_Entry('expense', AdminService.instructorFeeLabel, AdminService.number(o['amount']), at, '${o['locationId'] ?? ''}',
                  '${o['instructorName'] ?? ''}${'${o['period'] ?? ''}'.isEmpty ? '' : '  •  ${o['period']}'}'));
            }
            entries.sort((a, b) => (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000)));

            double income = 0, expense = 0;
            final byCategory = <String, double>{};
            final locIncome = <String, double>{};
            final locExpense = <String, double>{};
            for (final e in entries) {
              if (e.kind == 'income') {
                income += e.amount;
                locIncome[e.locationId] = (locIncome[e.locationId] ?? 0) + e.amount;
              } else {
                expense += e.amount;
                byCategory[e.label] = (byCategory[e.label] ?? 0) + e.amount;
                locExpense[e.locationId] = (locExpense[e.locationId] ?? 0) + e.amount;
              }
            }
            final net = income - expense;
            final categories = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
            final locationIds = {...locIncome.keys, ...locExpense.keys}.toList()
              ..sort((a, b) => (names[a] ?? 'zzz').compareTo(names[b] ?? 'zzz'));

            Widget stat(String label, double value, Color color, IconData icon) => SizedBox(
                  width: 240,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(children: [
                        Icon(icon, color: color, size: 30),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(currencyAmount(value), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
                            Text(label),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                );

            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Income & expense report', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (lockedTo == null)
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _location,
                        decoration: const InputDecoration(labelText: 'Location', isDense: true),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('All locations')),
                          for (final l in locations) DropdownMenuItem<String?>(value: l.id, child: Text(l.name)),
                        ],
                        onChanged: (v) => setState(() => _location = v),
                      ),
                    )
                  else
                    Chip(avatar: const Icon(Icons.location_on_outlined, size: 18), label: Text(names[lockedTo] ?? 'Your location')),
                  ChoiceChip(label: const Text('This month'), selected: _period == 'month', onSelected: (_) => setState(() => _period = 'month')),
                  ChoiceChip(label: const Text('Last month'), selected: _period == 'last', onSelected: (_) => setState(() => _period = 'last')),
                  ChoiceChip(label: const Text('Last 30 days'), selected: _period == '30', onSelected: (_) => setState(() => _period = '30')),
                  ChoiceChip(label: const Text('This year'), selected: _period == 'year', onSelected: (_) => setState(() => _period = 'year')),
                  ChoiceChip(label: const Text('All time'), selected: _period == 'all', onSelected: (_) => setState(() => _period = 'all')),
                  ChoiceChip(
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: Text(_period == 'custom' && _custom != null ? '${dayText(_custom!.start)} - ${dayText(_custom!.end)}' : 'Pick dates'),
                    selected: _period == 'custom',
                    onSelected: (_) => _pickRange(),
                  ),
                ]),
                const SizedBox(height: 14),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  stat('Income (student fees)', income, const Color(0xFF1B8A5A), Icons.south_west),
                  stat('Expenses', expense, const Color(0xFFC62828), Icons.north_east),
                  stat(net >= 0 ? 'Profit' : 'Loss', net.abs(), net >= 0 ? const Color(0xFF2F5BD3) : const Color(0xFFC62828), Icons.account_balance),
                ]),
                const SizedBox(height: 18),
                if (focus == null && locationIds.isNotEmpty) ...[
                  Text('Location wise', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Card(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('Location')),
                          DataColumn(label: Text('Income'), numeric: true),
                          DataColumn(label: Text('Expenses'), numeric: true),
                          DataColumn(label: Text('Profit / loss'), numeric: true),
                        ],
                        rows: [
                          for (final id in locationIds)
                            DataRow(cells: [
                              DataCell(Text(id.isEmpty ? 'Not assigned to a location' : (names[id] ?? 'Unknown'))),
                              DataCell(Text(currencyAmount(locIncome[id] ?? 0))),
                              DataCell(Text(currencyAmount(locExpense[id] ?? 0))),
                              DataCell(Text(currencyAmount((locIncome[id] ?? 0) - (locExpense[id] ?? 0)),
                                  style: TextStyle(fontWeight: FontWeight.w700, color: (locIncome[id] ?? 0) - (locExpense[id] ?? 0) >= 0 ? const Color(0xFF1B8A5A) : const Color(0xFFC62828)))),
                            ]),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                Text('Where the money went', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                if (categories.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No expenses in this period.'))),
                for (final c in categories)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(c.key, style: const TextStyle(fontWeight: FontWeight.w700))),
                          Text(currencyAmount(c.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(value: expense == 0 ? 0 : c.value / expense, minHeight: 6, color: const Color(0xFFC62828)),
                      ]),
                    ),
                  ),
                const SizedBox(height: 18),
                Text('All entries (${entries.length})', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (final e in entries.take(300))
                  Card(
                    child: ListTile(
                      dense: true,
                      onTap: () => showDetailsDialog(
                        context,
                        title: 'Finance entry details',
                        details: [
                          MapEntry('Type', e.kind == 'income' ? 'Income' : 'Expense'),
                          MapEntry('Entry', e.label),
                          MapEntry('Amount', currencyAmount(e.amount)),
                          MapEntry('Date', e.at?.toLocal().toString() ?? ''),
                          MapEntry('Location', names[e.locationId] ?? (e.locationId.isEmpty ? 'Not assigned' : e.locationId)),
                          MapEntry('Details', e.detail),
                        ],
                      ),
                      leading: Icon(e.kind == 'income' ? Icons.south_west : Icons.north_east, color: e.kind == 'income' ? const Color(0xFF1B8A5A) : const Color(0xFFC62828)),
                      title: Text(e.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([
                        if (e.at != null) dayText(e.at!),
                        if (focus == null && names[e.locationId] != null) names[e.locationId]!,
                        e.detail,
                      ].where((x) => x.isNotEmpty).join('  •  ')),
                      trailing: Text('${e.kind == 'income' ? '+' : '-'} ${currencyAmount(e.amount)}',
                          style: TextStyle(fontWeight: FontWeight.w800, color: e.kind == 'income' ? const Color(0xFF1B8A5A) : const Color(0xFFC62828))),
                    ),
                  ),
                if (entries.length > 300) const Padding(padding: EdgeInsets.all(12), child: Text('Showing the latest 300 entries. Narrow the period to see older ones.')),
              ],
            );
          },
        ),
      ),
    );
  }
}
