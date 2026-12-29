// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/services/backend.dart';
import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/services/telephony_provider.dart';
import '../../../core/services/telephony_settings_service.dart';
import '../../../core/utils/contact_validators.dart';
import '../data/call_autoreply_channel.dart';

/// Unified telephony settings page.
///
/// Normal SIM keeps the existing Android implementation. Cloud providers use
/// the same DrivePro Call Enquiries UI through the server webhook.
class CallAutoReplyPage extends StatefulWidget {
  const CallAutoReplyPage({super.key});

  @override
  State<CallAutoReplyPage> createState() => _CallAutoReplyPageState();
}

class _CallAutoReplyPageState extends State<CallAutoReplyPage>
    with WidgetsBindingObserver {
  final _school = TextEditingController();
  final _businessNumber = TextEditingController();
  final _missed = TextEditingController();
  final _answered = TextEditingController();
  final _cooldown = TextEditingController(text: '30');
  final _testNumber = TextEditingController();

  TelephonyProvider _provider = TelephonyProvider.normalSim;
  bool _enabled = false;
  bool _sendMissed = true;
  bool _sendAnswered = true;
  bool _loading = true;
  bool _saving = false;
  Map<String, bool> _perm = {};
  List<AutoReplyLogEntry> _log = [];
  final Set<String> _selectedLogIds = <String>{};
  String? _message;

  bool get _isCloud => _provider != TelephonyProvider.normalSim;
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _school.dispose();
    _businessNumber.dispose();
    _missed.dispose();
    _answered.dispose();
    _cooldown.dispose();
    _testNumber.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isAndroid && !_isCloud) {
      _refreshLog();
    }
  }

  Future<void> _load() async {
    try {
      final cfg = await TelephonySettingsService.load();
      var school = cfg['schoolName'] as String? ?? '';
      if (school.isEmpty) {
        if (ProviderConfig.hasApi) {
          final info =
              await DriveProApi.instance.publicGet('/v1/public/catalog');
          final data = info['school'];
          if (data is Map) school = data['name'] as String? ?? '';
        } else {
          final info = await Backend.firestore
              .collection('public_info')
              .doc('school')
              .get();
          school = info.data()?['schoolName'] as String? ?? '';
        }
      }
      _school.text = school;
      _businessNumber.text = cfg['businessNumber'] as String? ?? '';
      _missed.text = cfg['missedTemplate'] as String? ?? '';
      _answered.text = cfg['answeredTemplate'] as String? ?? '';
      _cooldown.text = '${cfg['cooldownMinutes'] ?? 30}';
      _enabled = cfg['enabled'] == true;
      _sendMissed = cfg['sendMissed'] != false;
      _sendAnswered = cfg['sendAnswered'] != false;
      _provider = TelephonyProviderX.fromValue(
        cfg['provider'] as String? ?? TelephonyProvider.normalSim.value,
      );

      if (_isAndroid) {
        try {
          _perm = await CallAutoReplyChannel.permissions();
          await _refreshLog();
        } catch (_) {
          // Native bridge is optional when using a cloud provider.
        }
      }
    } catch (e) {
      _message = 'Could not load telephony settings: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Copies new device log rows into Firestore so they show in Call Enquiries.
  Future<void> _refreshLog() async {
    if (!_isAndroid) return;
    try {
      final log = await CallAutoReplyChannel.getLog();
      final fresh = log.where((e) => !e.synced).toList();
      if (fresh.isNotEmpty) {
        if (ProviderConfig.hasApi) {
          for (final e in fresh) {
            try {
              await DriveProApi.instance.post('/v1/call_enquiries', {
                'id': 'device_${e.id}',
                'source': 'phone_autoreply',
                'provider': 'android_device',
                'phoneNumber': e.number,
                'callStatus': e.kind,
                'smsStatus': e.sms,
                'followUpStatus': 'pending',
                'followUpNotes': '',
                'receivedAt': e.at.toIso8601String()
              });
            } catch (_) {/* A previously synced record is not duplicated. */}
          }
        } else {
          final db = Backend.firestore;
          final batch = db.batch();
          for (final e in fresh) {
            batch.set(db.collection('call_enquiries').doc('device_${e.id}'), {
              'source': 'phone_autoreply',
              'provider': 'android_device',
              'phoneNumber': e.number,
              'callStatus': e.kind,
              'smsStatus': e.sms,
              'followUpStatus': 'pending',
              'followUpNotes': '',
              'receivedAt': Timestamp.fromDate(e.at),
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp()
            });
          }
          await batch.commit();
        }
        await CallAutoReplyChannel.markSynced(fresh.map((e) => e.id).toList());
      }
      final updated = await CallAutoReplyChannel.getLog();
      if (mounted) {
        setState(() {
          _log = updated;
          _selectedLogIds.removeWhere((id) => !updated.any((e) => e.id == id));
        });
      }
    } catch (_) {
      // Cloud provider mode does not depend on this local phone log.
    }
  }

  Future<void> _clearSelectedPhoneLog() async {
    final ids = _selectedLogIds.toList();
    if (ids.isEmpty) {
      _snack('Select at least one call first.');
      return;
    }
    try {
      if (_isAndroid) await CallAutoReplyChannel.clearLog(ids);
      if (mounted) {
        setState(() {
          _log.removeWhere((e) => ids.contains(e.id));
          _selectedLogIds.removeAll(ids);
        });
      }
      _snack('Selected calls cleared from this phone.');
    } catch (e) {
      _snack('Could not clear selected calls: $e');
    }
  }

  Future<void> _clearAllPhoneLog() async {
    if (_log.isEmpty) {
      _snack('There are no phone call records to clear.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear phone call history?'),
        content: const Text(
            'This removes the Auto SMS call list from this school phone. Firestore records are not deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Clear all')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (_isAndroid) await CallAutoReplyChannel.clearAllLog();
      if (mounted)
        setState(() {
          _log.clear();
          _selectedLogIds.clear();
        });
      _snack('Phone call history cleared.');
    } catch (e) {
      _snack('Could not clear call history: $e');
    }
  }

  Future<void> _deleteSelectedRecords() async {
    final ids = _selectedLogIds.toList();
    if (ids.isEmpty) {
      _snack('Select at least one call first.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete selected call records?'),
        content: Text(
            'Permanently delete ${ids.length} selected Auto SMS record(s) from the phone and Firestore?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (ProviderConfig.hasApi) {
        for (final id in ids) {
          try {
            await DriveProApi.instance
                .delete('/v1/call_enquiries/device_${Uri.encodeComponent(id)}');
          } catch (_) {}
        }
      } else {
        final batch = Backend.firestore.batch();
        for (final id in ids) {
          batch.delete(
              Backend.firestore.collection('call_enquiries').doc('device_$id'));
        }
        await batch.commit();
      }
      if (_isAndroid) await CallAutoReplyChannel.clearLog(ids);
      if (mounted) {
        setState(() {
          _log.removeWhere((e) => ids.contains(e.id));
          _selectedLogIds.removeAll(ids);
        });
      }
      _snack('Selected call records deleted.');
    } on FirebaseException catch (e) {
      _snack('Delete failed: ${e.message ?? e.code}');
    } catch (e) {
      _snack('Delete failed: $e');
    }
  }

  Future<void> _deleteAllRecords() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete all Auto SMS call records?'),
        content: const Text(
            'This permanently deletes the Auto SMS phone-call history stored in Firestore and clears the local phone history. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete all')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (ProviderConfig.hasApi) {
        final rows =
            await DriveProApi.instance.list('call_enquiries', limit: 500);
        final phoneRows = rows
            .where((row) =>
                row['source'] == 'phone_autoreply' ||
                '${row['id']}'.startsWith('device_'))
            .toList();
        for (final row in phoneRows) {
          await DriveProApi.instance.delete(
              '/v1/call_enquiries/${Uri.encodeComponent('${row['id']}')}');
        }
      } else {
        final snap = await Backend.firestore
            .collection('call_enquiries')
            .orderBy('receivedAt', descending: true)
            .limit(500)
            .get();
        final phoneDocs = snap.docs
            .where((d) =>
                d.data()['source'] == 'phone_autoreply' ||
                d.id.startsWith('device_'))
            .toList();
        for (var start = 0; start < phoneDocs.length; start += 450) {
          final batch = Backend.firestore.batch();
          for (final doc in phoneDocs.skip(start).take(450)) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
      }
      if (_isAndroid) await CallAutoReplyChannel.clearAllLog();
      if (mounted)
        setState(() {
          _log.clear();
          _selectedLogIds.clear();
        });
      _snack('All Auto SMS phone-call records deleted.');
    } on FirebaseException catch (e) {
      _snack('Delete all failed: ${e.message ?? e.code}');
    } catch (e) {
      _snack('Delete all failed: $e');
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final values = {
        'provider': _provider.value,
        'enabled': _enabled,
        'businessNumber': _businessNumber.text.trim(),
        'schoolName': _school.text.trim(),
        'missedTemplate': _missed.text.trim(),
        'answeredTemplate': _answered.text.trim(),
        'sendMissed': _sendMissed,
        'sendAnswered': _sendAnswered,
        'cooldownMinutes': int.tryParse(_cooldown.text.trim()) ?? 30,
      };

      await TelephonySettingsService.save(values);

      // Keep the existing Android/SIM implementation working unchanged.
      if (_isAndroid) {
        await CallAutoReplyChannel.saveConfig(values);
      }
      _snack('Telephony settings saved.');
    } catch (e) {
      _snack('Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _grant() async {
    if (!_isAndroid) return;
    final p = await CallAutoReplyChannel.requestPermissions();
    if (mounted) setState(() => _perm = p);
  }

  Future<void> _test() async {
    if (ContactValidators.validateUkMobile(_testNumber.text) != null) {
      _snack('Enter a valid UK mobile number for the test SMS (e.g. 07123 456789).');
      return;
    }
    await _save();
    if (_isCloud) {
      _snack(
          'Cloud test SMS is sent by the configured provider webhook/API. Use the provider test tool or trigger a test call after saving.');
      return;
    }
    if (!_isAndroid) {
      _snack(
          'Normal SIM SMS testing is available on the Android school phone.');
      return;
    }
    try {
      await CallAutoReplyChannel.sendTest(_testNumber.text.trim());
      _snack('Test SMS submitted.');
    } catch (e) {
      _snack('Test failed: $e');
    }
  }

  String _messageFor(String template) => template.replaceAll(
        '{school}',
        _school.text.trim().isEmpty
            ? 'our driving school'
            : _school.text.trim(),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Auto SMS & Cloud Telephony',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text(
          'Choose Normal SIM or a cloud telephony provider. The Call Enquiries page stays the same for every option.',
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_message!, style: const TextStyle(color: Colors.red)),
          ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Telephony provider',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                DropdownButtonFormField<TelephonyProvider>(
                  initialValue: _provider,
                  decoration: const InputDecoration(
                    labelText: 'Provider',
                    border: OutlineInputBorder(),
                  ),
                  items: TelephonyProvider.values
                      .map((p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _provider = value);
                  },
                ),
                const SizedBox(height: 8),
                Text(_provider.description,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                TextField(
                  controller: _businessNumber,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'School business / virtual number',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_isCloud) ...[
                  const SizedBox(height: 12),
                  SelectableText(
                    'Webhook URL: ${TelephonySettingsService.webhookUrl()}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Provider API keys stay on Firebase Functions. Do not enter Exotel/MyOperator secrets in Flutter or Firestore.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto SMS enabled'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send after missed / not answered call'),
                  value: _sendMissed,
                  onChanged: (v) => setState(() => _sendMissed = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send after answered call'),
                  value: _sendAnswered,
                  onChanged: (v) => setState(() => _sendAnswered = v),
                ),
                TextField(
                  controller: _school,
                  decoration: const InputDecoration(
                    labelText: 'School name ({school})',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _missed,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Missed-call message',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _answered,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Answered-call message',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _cooldown,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Do not message same number again for (minutes)',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_isAndroid && !_isCloud)
          Card(
            child: ListTile(
              leading: Icon(
                _perm['sms'] == true &&
                        _perm['callLog'] == true &&
                        _perm['phoneState'] == true
                    ? Icons.verified_user
                    : Icons.warning_amber,
              ),
              title: Text(
                _perm['sms'] == true &&
                        _perm['callLog'] == true &&
                        _perm['phoneState'] == true
                    ? 'Normal SIM permissions granted'
                    : 'Normal SIM permissions needed',
              ),
              subtitle: const Text('SMS, Call log and Phone state'),
              trailing: FilledButton(
                onPressed: _grant,
                child: const Text('Grant'),
              ),
            ),
          ),
        if (_isCloud)
          const Card(
            child: ListTile(
              leading: Icon(Icons.cloud_done),
              title: Text('Cloud provider mode'),
              subtitle: Text(
                'Incoming calls and call-end events are received by the DrivePro webhook. Call Enquiries does not depend on the admin phone being online.',
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: const Text('Save Settings'),
            ),
            SizedBox(
              width: 190,
              child: TextField(
                controller: _testNumber,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Test number'),
              ),
            ),
            OutlinedButton(
              onPressed: _test,
              child: const Text('Test SMS'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Missed preview: ${_messageFor(_missed.text)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Text(
          'Answered preview: ${_messageFor(_answered.text)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_isAndroid && !_isCloud) ...[
          const Divider(height: 32),
          Row(
            children: [
              Expanded(
                child: Text('Recent phone calls',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              IconButton(
                  onPressed: _refreshLog,
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh)),
            ],
          ),
          if (_log.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      _selectedLogIds.isEmpty ? null : _clearSelectedPhoneLog,
                  icon: const Icon(Icons.clear),
                  label: const Text('Clear selected'),
                ),
                OutlinedButton.icon(
                  onPressed: _clearAllPhoneLog,
                  icon: const Icon(Icons.clear_all),
                  label: const Text('Clear all'),
                ),
                FilledButton.icon(
                  onPressed:
                      _selectedLogIds.isEmpty ? null : _deleteSelectedRecords,
                  icon: const Icon(Icons.delete_outline),
                  label: Text('Delete selected (${_selectedLogIds.length})'),
                ),
                FilledButton.icon(
                  onPressed: _log.isEmpty ? null : _deleteAllRecords,
                  icon: const Icon(Icons.delete_forever),
                  label: const Text('Delete all'),
                ),
              ],
            ),
          const SizedBox(height: 8),
          if (_log.isEmpty)
            const Text('No calls handled yet.')
          else
            ..._log.take(100).map((e) {
              final selected = _selectedLogIds.contains(e.id);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).dividerColor,
                    width: selected ? 2.5 : 1.5,
                  ),
                ),
                child: CheckboxListTile(
                  value: selected,
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _selectedLogIds.add(e.id);
                    } else {
                      _selectedLogIds.remove(e.id);
                    }
                  }),
                  secondary: Icon(
                    e.kind == 'missed'
                        ? Icons.phone_missed
                        : Icons.phone_in_talk,
                    color: e.kind == 'missed' ? Colors.red : Colors.green,
                  ),
                  title: Text(e.number.isEmpty ? 'Hidden number' : e.number),
                  subtitle: Text('${e.kind} • SMS: ${e.sms}\n${e.at}'),
                  isThreeLine: true,
                ),
              );
            }),
        ],
        const SizedBox(height: 12),
        const Text(
          'SMS messages may be split into multiple parts depending on character count and provider.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
