// Developed by @Ramana Code Softwares
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_providers.dart';
import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/drivepro_api_client.dart';
import '../../../core/network/api_polling_stream.dart';
import '../../../core/utils/school_timings.dart';
import '../../../core/utils/contact_validators.dart';

/// Main admin: everything about the school that is shown in the app and on the public website.
class SchoolSettingsPage extends ConsumerStatefulWidget {
  const SchoolSettingsPage({super.key});

  @override
  ConsumerState<SchoolSettingsPage> createState() => _SchoolSettingsPageState();
}

class _Social {
  const _Social(this.key, this.label, this.icon, this.color, this.hint);

  final String key; // field name in Firestore
  final String label;
  final IconData icon;
  final Color color;
  final String hint;
}

class _SchoolSettingsPageState extends ConsumerState<SchoolSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  bool _loaded = false;
  bool _saving = false;
  bool _initializingSchoolId = false;
  final Set<String> _uploadingImages = <String>{};

  // text fields, one controller per Firestore key
  static const _textKeys = <String>[
    'schoolName', 'appName', 'tagline', 'logoUrl', 'bannerUrl', 'registrationNo', 'about',
    'phone', 'alternatePhone', 'whatsapp', 'email', 'address', 'location', 'mapUrl', 'timingsNote',
    'facebookUrl', 'instagramUrl', 'youtubeUrl', 'twitterUrl', 'linkedinUrl', 'telegramUrl', 'websiteUrl',
  ];
  final Map<String, TextEditingController> _c = {for (final k in _textKeys) k: TextEditingController()};

  late Map<String, Map<String, dynamic>> _timings = SchoolTimings.defaults();

  static const _socials = <_Social>[
    _Social('facebookUrl', 'Facebook', Icons.facebook, Color(0xFF1877F2), 'https://facebook.com/yourpage'),
    _Social('instagramUrl', 'Instagram', Icons.camera_alt, Color(0xFFE1306C), 'https://instagram.com/yourname'),
    _Social('youtubeUrl', 'YouTube', Icons.smart_display, Color(0xFFFF0000), 'https://youtube.com/@yourchannel'),
    _Social('twitterUrl', 'X (Twitter)', Icons.alternate_email, Color(0xFF111111), 'https://x.com/yourname'),
    _Social('linkedinUrl', 'LinkedIn', Icons.business_center, Color(0xFF0A66C2), 'https://linkedin.com/company/yourname'),
    _Social('telegramUrl', 'Telegram', Icons.send, Color(0xFF229ED9), 'https://t.me/yourname'),
    _Social('websiteUrl', 'Website', Icons.language, Color(0xFF12B5A6), 'https://www.yourschool.com'),
  ];

  @override
  void dispose() {
    for (final controller in _c.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String key) => _c[key]!;

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final db = ProviderConfig.hasApi ? null : ref.watch(firestoreProvider);
    final settingsRef = db?.collection('school_settings').doc('general');
    return Scaffold(
      body: StreamBuilder<Map<String, dynamic>>(
        stream: ProviderConfig.hasApi
            ? ApiPollingStream.periodic(() async {
                try { return await DriveProApi.instance.get('/v1/school_settings/general'); }
                on DriveProApiException catch (error) { if (error.statusCode == 404) return <String, dynamic>{}; rethrow; }
              })
            : settingsRef!.snapshots().map((s) => s.data() ?? <String, dynamic>{}),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Unable to load settings: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!_loaded) {
            final data = snapshot.data!;
            for (final k in _textKeys) {
              final v = k == 'schoolName' ? (data['schoolName'] ?? data['name']) : data[k];
              _ctl(k).text = (v as String?) ?? '';
            }
            _timings = SchoolTimings.from(data['timings']);
            _loaded = true;
          }
          return LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 820;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text('School settings', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    const Text('Everything entered here is shown in the app title bar and on the public DrivePro website (header, contact section and footer).'),
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: const Text('School ID: mentor-driving-london', style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text('One-time setup for the main administrator account. After success, sign out and sign in again.'),
                        trailing: OutlinedButton(
                          onPressed: _initializingSchoolId ? null : _initializeSchoolId,
                          child: _initializingSchoolId
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Verify / initialize'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Form(
                      key: _formKey,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _card('School & app name', Icons.school_rounded, const Color(0xFF7C5CFF), [
                          _pair(wide, _field('schoolName', 'Driving school name', required: true), _field('appName', 'App name (shown in the title bar)')),
                          _pair(wide, _field('tagline', 'Tagline (e.g. Learn safely. Drive confidently.)'), _field('registrationNo', 'Registration / licence number')),
                          _field('about', 'About the school (short description)', maxLines: 3),
                        ]),
                        _card('Logo & banner images', Icons.image_rounded, const Color(0xFFF0568A), [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text('Choose an image from Gallery or Files, or paste an existing image URL. Uploaded images are stored using the configured image storage service.', style: TextStyle(color: Colors.black54)),
                          ),
                          _pair(wide, _imageField('logoUrl', 'Logo image link', 110, circle: true), _imageField('bannerUrl', 'Banner / cover image link', 110)),
                        ]),
                        _card('Address & contact', Icons.call_rounded, const Color(0xFF2F5BEA), [
                          _field('address', 'Full school address', maxLines: 3),
                          _pair(wide, _field('location', 'Area / city / landmark'), _field('mapUrl', 'Google Maps / directions link', keyboard: TextInputType.url)),
                          _pair(wide, _field('phone', 'Primary contact number', keyboard: TextInputType.phone), _field('alternatePhone', 'Alternate contact number', keyboard: TextInputType.phone)),
                          _pair(wide, _field('whatsapp', 'WhatsApp number', keyboard: TextInputType.phone), _field('email', 'Contact email', keyboard: TextInputType.emailAddress, email: true)),
                        ]),
                        _card('Driving school timings', Icons.schedule_rounded, const Color(0xFFFF8A3D), [
                          for (final d in SchoolTimings.days) _dayRow(d.$1, d.$2),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _copyMondayToAll,
                              icon: const Icon(Icons.copy_all),
                              label: const Text('Use Monday timings for all open days'),
                            ),
                          ),
                          _field('timingsNote', 'Timings note (e.g. Closed on public holidays)'),
                        ]),
                        _card('Social media', Icons.public_rounded, const Color(0xFF12B5A6), [
                          for (final s in _socials) _socialField(s),
                        ]),
                        const SizedBox(height: 4),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.publish_rounded),
                          label: const Text('Save and publish'),
                        ),
                        const SizedBox(height: 30),
                      ]),
                    ),
                  ],
                ),
              ),
            );
          });
        },
      ),
    );
  }


  Future<void> _initializeSchoolId() async {
    if (!ProviderConfig.hasApi) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('School ID initialization requires the configured DrivePro API.')));
      return;
    }
    setState(() => _initializingSchoolId = true);
    try {
      final result = await DriveProApi.instance.post('/v1/admin/initialize-school-id', const {});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${result['message'] ?? 'School ID verified.'}')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('School ID initialization failed: $error')));
    } finally {
      if (mounted) setState(() => _initializingSchoolId = false);
    }
  }

  // ---------------------------------------------------------------- widgets

  Widget _card(String title, IconData icon, Color color, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              decoration: BoxDecoration(gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, .35)!])),
              child: Row(children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 10),
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
            Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
          ]),
        ),
      );

  Widget _pair(bool wide, Widget a, Widget b) {
    if (!wide) return Column(children: [a, b]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)]);
  }

  Widget _field(String key, String label, {bool required = false, int maxLines = 1, TextInputType? keyboard, bool email = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: _ctl(key),
          maxLines: maxLines,
          keyboardType: keyboard,
          decoration: InputDecoration(labelText: label),
          validator: (value) {
            final v = (value ?? '').trim();
            if (required && v.isEmpty) return 'Enter $label';
            if (email && v.isNotEmpty && !ContactValidators.isValidEmail(v)) return 'Enter a valid email';
            if (['phone', 'alternatePhone', 'whatsapp'].contains(key)) {
              return ContactValidators.validateUkMobile(v, required: false);
            }
            return null;
          },
        ),
      );

  Widget _imageField(String key, String label, double size, {bool circle = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _ctl(key),
            keyboardType: TextInputType.url,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: circle ? size : size * 2.2,
              height: size,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F4FF),
                shape: circle ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: circle ? null : BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFB9C9F5), width: 1.2),
              ),
              child: _ctl(key).text.trim().isEmpty
                  ? const Center(child: Icon(Icons.image_outlined, color: Colors.black38, size: 34))
                  : Image.network(
                      _normalizeUrl(_ctl(key).text),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: Colors.redAccent, size: 34)),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _uploadingImages.contains(key) ? null : () => _pickAndUploadImage(key),
              icon: _uploadingImages.contains(key)
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.upload_file),
              label: Text(_uploadingImages.contains(key) ? 'Uploading...' : 'Choose & upload'),
            ),
            if (_ctl(key).text.trim().isNotEmpty)
              TextButton.icon(
                onPressed: _uploadingImages.contains(key) ? null : () => setState(() => _ctl(key).clear()),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove image'),
              ),
          ]),
        ]),
      );

  Future<void> _pickAndUploadImage(String key) async {
    if (!ProviderConfig.hasApi) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Image upload requires the configured DrivePro API. Please check the API configuration.'),
        ),
      );
      return;
    }

    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (selection == null || selection.files.isEmpty || !mounted) return;

      setState(() => _uploadingImages.add(key));

      final file = selection.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Could not read the selected image. Please try another file.');
      }
      if (bytes.length > 5 * 1024 * 1024) {
        throw Exception('Please select an image smaller than 5 MB.');
      }

      final extension = (file.extension ?? 'jpg').toLowerCase();
      if (!['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
        throw Exception('Choose a JPG, PNG or WebP image.');
      }

      final purpose = key == 'logoUrl' ? 'school-logo' : 'school-banner';
      final uploaded = await DriveProApi.instance.uploadImage(
        bytes,
        purpose: purpose,
      );

      final url = (uploaded['imageUrl'] ?? '').toString().trim();
      final parsedUrl = Uri.tryParse(url);
      if (parsedUrl == null ||
          parsedUrl.scheme != 'https' ||
          parsedUrl.host.isEmpty) {
        throw StateError('The image service did not return a valid HTTPS image URL.');
      }

      if (!mounted) return;
      setState(() => _ctl(key).text = url);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${key == 'logoUrl' ? 'Logo' : 'Banner'} uploaded. Press Save and publish to apply it.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image upload failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingImages.remove(key));
    }
  }

  Widget _socialField(_Social s) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(14)),
            child: Icon(s.icon, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _ctl(s.key),
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: '${s.label} link', hintText: s.hint),
            ),
          ),
        ]),
      );

  // ---------------------------------------------------------------- timings

  TimeOfDay _time(String hhmm) {
    final p = hhmm.split(':');
    return TimeOfDay(hour: int.tryParse(p.first) ?? 6, minute: p.length > 1 ? (int.tryParse(p[1]) ?? 0) : 0);
  }

  String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pick(String day, String which) async {
    final picked = await showTimePicker(context: context, initialTime: _time('${_timings[day]![which]}'));
    if (picked != null) setState(() => _timings[day]![which] = _hhmm(picked));
  }

  void _copyMondayToAll() {
    final mon = _timings['mon']!;
    setState(() {
      for (final d in SchoolTimings.days) {
        if (_timings[d.$1]!['open'] == true) {
          _timings[d.$1]!['from'] = mon['from'];
          _timings[d.$1]!['to'] = mon['to'];
        }
      }
    });
  }

  Widget _dayRow(String key, String label) {
    final open = _timings[key]!['open'] == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: [
          SizedBox(width: 92, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
          Switch(value: open, onChanged: (v) => setState(() => _timings[key]!['open'] = v)),
          if (open) ...[
            OutlinedButton(onPressed: () => _pick(key, 'from'), child: Text(SchoolTimings.clock('${_timings[key]!['from']}'))),
            const Text('to'),
            OutlinedButton(onPressed: () => _pick(key, 'to'), child: Text(SchoolTimings.clock('${_timings[key]!['to']}'))),
          ] else
            const Text('Closed', style: TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------- save

  /// Adds https:// when the admin typed a link without it.
  static String _normalizeUrl(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return '';
    return v.contains('://') ? v : 'https://$v';
  }

  Future<void> _save() async {
    if (_uploadingImages.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please wait for image upload to finish.')));
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final db = ref.read(firestoreProvider);
    String t(String k) => _ctl(k).text.trim();
    String u(String k) => _normalizeUrl(_ctl(k).text);
    final shared = <String, dynamic>{
      'appName': t('appName'),
      'tagline': t('tagline'),
      'logoUrl': u('logoUrl'),
      'bannerUrl': u('bannerUrl'),
      'registrationNo': t('registrationNo'),
      'about': t('about'),
      'phone': t('phone'),
      'alternatePhone': t('alternatePhone'),
      'whatsapp': t('whatsapp'),
      'email': t('email'),
      'address': t('address'),
      'location': t('location'),
      'mapUrl': u('mapUrl'),
      'timings': _timings,
      'timingsNote': t('timingsNote'),
      for (final s in _socials) s.key: u(s.key),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    try {
      if (ProviderConfig.hasApi) {
        final settings = {'schoolName':t('schoolName'), ...shared}..remove('updatedAt');
        final publicInfo = {'name':t('schoolName'), ...shared}..remove('updatedAt');
        Future<void> upsert(String collection, String id, Map<String, dynamic> values) async {
          try { await DriveProApi.instance.get('/v1/$collection/$id'); await DriveProApi.instance.patch('/v1/$collection/$id', values); }
          on DriveProApiException catch (error) { if (error.statusCode != 404) rethrow; await DriveProApi.instance.post('/v1/$collection', {'id':id, ...values}); }
        }
        await upsert('school_settings','general',settings);
        await upsert('public_info','school',publicInfo);
      } else {
        final firestore = db;
        final batch = firestore.batch();
        batch.set(firestore.collection('school_settings').doc('general'), {'schoolName': t('schoolName'), ...shared}, SetOptions(merge: true));
        // The public mirror holds only what visitors may see, never admin credentials.
        batch.set(firestore.collection('public_info').doc('school'), {'name': t('schoolName'), ...shared}, SetOptions(merge: true));
        await batch.commit();
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved. The app and the website now show these details.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
