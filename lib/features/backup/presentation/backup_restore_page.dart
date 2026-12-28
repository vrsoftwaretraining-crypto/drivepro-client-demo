import 'package:flutter/material.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/config/provider_config.dart';

class BackupRestorePage extends StatefulWidget {
  const BackupRestorePage({super.key});
  @override
  State<BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends State<BackupRestorePage> {
  bool busy = false;
  String status = 'Create a school-scoped backup or restore a previous snapshot.';
  List<Map<String, dynamic>> backups = [];

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    if (!ProviderConfig.hasApi) {
      setState(() => status = 'Configure API_BASE_URL to use provider-neutral backups.');
      return;
    }
    try {
      final response = await DriveProApi.instance.get('/v1/backups');
      final rows = response['data'];
      if (mounted) setState(() => backups = rows is List
          ? rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : []);
    } catch (e) {
      if (mounted) setState(() => status = 'Unable to load backup history: $e');
    }
  }

  Future<void> _createBackup() async {
    await _run(() async {
      final result = await DriveProApi.instance.post('/v1/backups', {});
      final truncated = (result['truncatedCollections'] as List?)?.isNotEmpty == true;
      status = 'Backup created. ${result['totalRecords']} records saved. '
          '${truncated ? 'WARNING: some collections may be incomplete.' : 'Database records included.'} '
          'Photos/documents are not included; this is not an independent off-site backup.';
      await _loadBackups();
    });
  }

  Future<void> _restore(String id) async {
    final confirm = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Restore this backup?'),
      content: const Text('Records will be merged by their original IDs. Existing records may be overwritten. Newer records are not deleted. Create a fresh backup before continuing.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Restore'))],
    ));
    if (confirm != true) return;
    await _run(() async {
      final result = await DriveProApi.instance.post('/v1/backups/${Uri.encodeComponent(id)}/restore', {});
      status = 'Restore completed: ${result['documentsRestored']} records merged. ${result['warning'] ?? ''}';
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => busy = true);
    try { await action(); } catch (e) { status = 'Operation failed: $e'; }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Backup & Restore')),
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 850), child: ListView(
      padding: const EdgeInsets.all(24), children: [
        const Icon(Icons.cloud_sync_outlined, size: 56),
        const SizedBox(height: 12),
        Text('Provider-neutral school backup', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Backups use the selected Firestore or PostgreSQL database provider and include up to BACKUP_MAX_RECORDS (default 100,000) database records. Restore merges by original record ID and never deletes records. Photos/documents and other binary assets are not included. Store an independent backup before production migrations.', textAlign: TextAlign.center),
        const SizedBox(height: 20),
        FilledButton.icon(onPressed: busy ? null : _createBackup, icon: const Icon(Icons.backup), label: const Text('Create backup now')),
        if (busy) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator())),
        const SizedBox(height: 12),
        SelectableText(status),
        const Divider(height: 32),
        Text('Backup history', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (backups.isEmpty) const Text('No backups found.'),
        ...backups.map((backup) {
          final id = (backup['id'] ?? '').toString();
          final created = (backup['createdAt'] ?? '').toString();
          return Card(child: ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: Text('Backup ${id.length > 8 ? id.substring(0, 8) : id}'),
            subtitle: Text('$created • ${backup['totalRecords'] ?? 0} records • ${backup['databaseProvider'] ?? 'database'}'),
            trailing: IconButton(tooltip: 'Restore backup', onPressed: busy || id.isEmpty ? null : () => _restore(id), icon: const Icon(Icons.restore)),
          ));
        }),
        TextButton.icon(onPressed: busy ? null : _loadBackups, icon: const Icon(Icons.refresh), label: const Text('Refresh history')),
      ],
    ))),
  );
}
