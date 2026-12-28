// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_providers.dart';
import '../../../core/utils/dispose_later.dart';
import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';

class EnquiriesPage extends ConsumerStatefulWidget {
  const EnquiriesPage({super.key});

  @override
  ConsumerState<EnquiriesPage> createState() => _EnquiriesPageState();
}

class _EnquiriesPageState extends ConsumerState<EnquiriesPage> {
  final Set<String> _selectedIds = <String>{};
  bool _working = false;

  Future<bool> _confirm(String title, String message, String action) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _archiveDocs(
    List<Map<String, dynamic>> docs,
    String actorUid,
  ) async {
    if (docs.isEmpty) return;
    setState(() => _working = true);
    try {
      if (ProviderConfig.hasApi) {
        for (final doc in docs) { await DriveProApi.instance.patch('/v1/call_enquiries/${Uri.encodeComponent('${doc['id']}')}', {'archived':true,'archivedAt':DateTime.now().toIso8601String(),'archivedBy':actorUid}); }
      } else {
        for (var start = 0; start < docs.length; start += 450) {
          final batch = ref.read(firestoreProvider).batch();
          for (final doc in docs.skip(start).take(450)) { batch.update(ref.read(firestoreProvider).collection('call_enquiries').doc('${doc['id']}'), {'archived':true,'archivedAt':FieldValue.serverTimestamp(),'archivedBy':actorUid,'updatedAt':FieldValue.serverTimestamp()}); }
          await batch.commit();
        }
      }
      if (mounted) {
        setState(_selectedIds.clear);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${docs.length} enquiry record(s) cleared. Records are archived, not deleted.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not clear enquiries: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _deleteDocs(
    List<Map<String, dynamic>> docs,
  ) async {
    if (docs.isEmpty) return;
    setState(() => _working = true);
    try {
      if (ProviderConfig.hasApi) {
        for (final doc in docs) { await DriveProApi.instance.delete('/v1/call_enquiries/${Uri.encodeComponent('${doc['id']}')}'); }
      } else {
        for (var start = 0; start < docs.length; start += 450) {
          final batch = ref.read(firestoreProvider).batch();
          for (final doc in docs.skip(start).take(450)) { batch.delete(ref.read(firestoreProvider).collection('call_enquiries').doc('${doc['id']}')); }
          await batch.commit();
        }
      }
      if (mounted) {
        setState(_selectedIds.clear);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${docs.length} enquiry record(s) permanently deleted.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete enquiries: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(firestoreProvider);
    final currentUser = ref.watch(appUserProvider).valueOrNull;
    final isMainAdmin = currentUser?.isMainAdmin == true;
    if (currentUser == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    Stream<List<Map<String, dynamic>>> firestoreQuery() {
      Query<Map<String, dynamic>> scoped = db.collection('call_enquiries');
      if (currentUser.isLocationAdmin) scoped = scoped.where('locationId', isEqualTo: currentUser.locationId);
      return scoped.snapshots().map((s) => s.docs.map((d) => {...d.data(),'id':d.id}).toList());
    }
    final Stream<List<Map<String, dynamic>>> query = ProviderConfig.hasApi
        ? ApiPollingStream.periodic(() => DriveProApi.instance.list('call_enquiries', limit: 200))
        : firestoreQuery();

    return Scaffold(
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: query,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Unable to load enquiries: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final allDocs = snapshot.data!;
          final docs = allDocs.where((doc) => doc['archived'] != true).toList();
          DateTime? dateOf(dynamic v) => v is Timestamp ? v.toDate() : DateTime.tryParse(v?.toString() ?? '');
          docs.sort((a, b) => (dateOf(b['receivedAt']) ?? DateTime(2000)).compareTo(dateOf(a['receivedAt']) ?? DateTime(2000)));
          _selectedIds.removeWhere((id) => !docs.any((doc) => '${doc['id']}' == id));
          final pending = docs.where((doc) => (doc['followUpStatus'] as String? ?? 'pending') == 'pending').length;
          final selectedDocs = docs.where((doc) => _selectedIds.contains('${doc['id']}')).toList();

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Call enquiries', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              const Text('Missed and answered calls received on your DrivePro business number.'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _MetricCard(label: 'Total enquiries', value: '${docs.length}', icon: Icons.call),
                  _MetricCard(label: 'Pending follow-ups', value: '$pending', icon: Icons.pending_actions),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _working || selectedDocs.isEmpty
                        ? null
                        : () async {
                            if (await _confirm('Clear selected enquiries?',
                                'Selected enquiries will be archived and hidden from this list. They will not be permanently deleted.', 'Clear selected')) {
                              await _archiveDocs(selectedDocs, currentUser.uid);
                            }
                          },
                    icon: const Icon(Icons.clear),
                    label: Text('Clear selected (${selectedDocs.length})'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _working || docs.isEmpty
                        ? null
                        : () async {
                            if (await _confirm('Clear all enquiries?',
                                'All active enquiry records in your permitted scope will be archived and hidden. They will not be permanently deleted.', 'Clear all')) {
                              final active = allDocs.where((doc) => doc['archived'] != true).toList();
                              await _archiveDocs(active, currentUser.uid);
                            }
                          },
                    icon: const Icon(Icons.clear_all),
                    label: const Text('Clear all'),
                  ),
                  if (isMainAdmin) ...[
                    OutlinedButton.icon(
                      onPressed: _working || selectedDocs.isEmpty
                          ? null
                          : () async {
                              if (await _confirm('Delete selected enquiries?',
                                  'This permanently deletes ${selectedDocs.length} selected enquiry record(s). This cannot be undone.', 'Delete selected')) {
                                await _deleteDocs(selectedDocs);
                              }
                            },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete selected'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working || docs.isEmpty
                          ? null
                          : () async {
                              if (await _confirm('Delete all enquiries?',
                                  'This permanently deletes every enquiry record in your permitted scope, including archived records. This cannot be undone.', 'Delete all')) {
                                await _deleteDocs(allDocs);
                              }
                            },
                      icon: const Icon(Icons.delete_forever),
                      label: const Text('Delete all'),
                    ),
                  ],
                ],
              ),
              if (_working) const LinearProgressIndicator(),
              const SizedBox(height: 12),
              if (docs.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No active call enquiries. Archived records are hidden from this list.'),
                  ),
                )
              else
                ...docs.map((doc) => _EnquiryTile(
                      id: '${doc['id']}',
                      data: doc,
                      selected: _selectedIds.contains('${doc['id']}'),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedIds.add('${doc['id']}');
                        } else {
                          _selectedIds.remove('${doc['id']}');
                        }
                      }),
                      onStatusChanged: (status) async {
                        final id = '${doc['id']}';
                        if (ProviderConfig.hasApi) await DriveProApi.instance.patch('/v1/call_enquiries/${Uri.encodeComponent(id)}', {'followUpStatus':status});
                        else await db.collection('call_enquiries').doc(id).update({'followUpStatus':status,'updatedAt':FieldValue.serverTimestamp()});
                      },
                      onNotesChanged: (notes) async {
                        final id = '${doc['id']}';
                        if (ProviderConfig.hasApi) await DriveProApi.instance.patch('/v1/call_enquiries/${Uri.encodeComponent(id)}', {'followUpNotes':notes});
                        else await db.collection('call_enquiries').doc(id).update({'followUpNotes':notes,'updatedAt':FieldValue.serverTimestamp()});
                      },
                    )),
            ],
          );
        },
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(icon, size: 28),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value, style: Theme.of(context).textTheme.headlineSmall),
                Text(label),
              ]),
            ]),
          ),
        ),
      );
}

class _EnquiryTile extends StatelessWidget {
  const _EnquiryTile({
    required this.id,
    required this.data,
    required this.selected,
    required this.onSelected,
    required this.onStatusChanged,
    required this.onNotesChanged,
  });

  final String id;
  final Map<String, dynamic> data;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String> onNotesChanged;

  @override
  Widget build(BuildContext context) {
    final phone = data['phoneNumber'] as String? ?? 'Unknown number';
    final status = data['followUpStatus'] as String? ?? 'pending';
    final callStatus = data['callStatus'] as String? ?? 'missed';
    final rawReceived = data['receivedAt'];
    final receivedAt = rawReceived is Timestamp ? rawReceived.toDate() : DateTime.tryParse(rawReceived?.toString() ?? '');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Checkbox(value: selected, onChanged: (value) => onSelected(value == true)),
            const CircleAvatar(child: Icon(Icons.phone_missed)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(phone, style: Theme.of(context).textTheme.titleMedium),
                Text('$callStatus${receivedAt == null ? '' : ' • ${MaterialLocalizations.of(context).formatMediumDate(receivedAt)} ${TimeOfDay.fromDateTime(receivedAt).format(context)}'}'),
              ]),
            ),
            PopupMenuButton<String>(
              initialValue: status,
              onSelected: onStatusChanged,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'pending', child: Text('Pending')),
                PopupMenuItem(value: 'contacted', child: Text('Contacted')),
                PopupMenuItem(value: 'converted', child: Text('Converted')),
                PopupMenuItem(value: 'not_interested', child: Text('Not interested')),
              ],
              child: Chip(label: Text(status.replaceAll('_', ' '))),
            ),
          ]),
          const SizedBox(height: 8),
          if ((data['callerName'] as String? ?? '').isNotEmpty) Text('Name: ${data['callerName']}'),
          if ((data['instructorName'] as String? ?? '').isNotEmpty) Text('Instructor: ${data['instructorName']}'),
          if ((data['slotLabel'] as String? ?? '').isNotEmpty) Text('Slot: ${data['slotLabel']}'),
          if ((data['message'] as String? ?? '').isNotEmpty) Text('Message: ${data['message']}'),
          Text('SMS: ${data['smsStatus'] ?? 'not sent'}'),
          if ((data['followUpNotes'] as String? ?? '').isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Notes: ${data['followUpNotes']}')),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _editNotes(context),
              icon: const Icon(Icons.edit_note),
              label: const Text('Add follow-up note'),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _editNotes(BuildContext context) async {
    final controller = TextEditingController(text: data['followUpNotes'] as String? ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Follow-up notes'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Customer requirement / next follow-up'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (result != null) onNotesChanged(result);
    disposeLater(controller);
  }
}
