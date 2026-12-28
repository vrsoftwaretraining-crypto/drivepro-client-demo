import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/services/backend.dart';
import '../../../core/services/profile_photo_service.dart';

class SuccessStoriesPage extends StatelessWidget {
  const SuccessStoriesPage({super.key});

  Future<void> _edit(BuildContext context, [Map<String, dynamic>? current]) async {
    final name = TextEditingController(text: current?['studentName'] as String? ?? '');
    final course = TextEditingController(text: current?['course'] as String? ?? '');
    final instructor = TextEditingController(text: current?['instructor'] as String? ?? '');
    final achievement = TextEditingController(text: current?['achievement'] as String? ?? '');
    var photoUrl = current?['photoUrl'] as String? ?? '';
    final form = GlobalKey<FormState>();
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(current == null ? 'Add success story' : 'Edit success story'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Student name'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
                TextFormField(controller: course, decoration: const InputDecoration(labelText: 'Course details'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
                TextFormField(controller: instructor, decoration: const InputDecoration(labelText: 'Instructor'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
                TextFormField(controller: achievement, decoration: const InputDecoration(labelText: 'Achievement details'), maxLines: 3, validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final url = await ProfilePhotoService.pickAndUpload(folder: 'success-story', userId: Backend.auth.currentUser?.uid ?? 'admin');
                      if (url != null) setDialogState(() => photoUrl = url);
                    } catch (error) {
                      if (dialogContext.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Photo upload failed: $error')));
                    }
                  },
                  icon: const Icon(Icons.photo),
                  label: Text(photoUrl.isEmpty ? 'Upload photo' : 'Change photo'),
                ),
                if (photoUrl.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Image.network(photoUrl, height: 100)),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (form.currentState!.validate() && photoUrl.isNotEmpty) Navigator.pop(dialogContext, true); }, child: const Text('Save')),
        ],
      )),
    );
    if (save == true) {
      final data = {'studentName': name.text.trim(), 'course': course.text.trim(), 'instructor': instructor.text.trim(), 'achievement': achievement.text.trim(), 'photoUrl': photoUrl, 'active': true};
      if (ProviderConfig.hasApi) {
        if (current == null) { await DriveProApi.instance.post('/v1/success_stories', data); }
        else { await DriveProApi.instance.patch('/v1/success_stories/${Uri.encodeComponent('${current['id']}')}', data); }
      } else {
        final collection = FirebaseFirestore.instance.collection('success_stories');
        if (current == null) { await collection.add({...data, 'createdAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp()}); }
        else { await collection.doc('${current['id']}').update({...data, 'updatedAt': FieldValue.serverTimestamp()}); }
      }
    }
    name.dispose(); course.dispose(); instructor.dispose(); achievement.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Success Stories'), actions: [Padding(padding: const EdgeInsets.only(right: 12), child: FilledButton.icon(onPressed: () => _edit(context), icon: const Icon(Icons.add), label: const Text('Add story')))]),
    body: StreamBuilder<List<Map<String, dynamic>>>(
      stream: AdminService.watch('success_stories', null),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Unable to load stories: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final stories = snapshot.data!;
        if (stories.isEmpty) return const Center(child: Text('No success stories yet.'));
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: stories.length,
          itemBuilder: (context, index) {
            final story = stories[index];
            final photo = story['photoUrl'] as String? ?? '';
            return Card(child: ListTile(
              leading: CircleAvatar(backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null, child: photo.isNotEmpty ? null : const Icon(Icons.emoji_events)),
              title: Text(story['studentName'] as String? ?? ''),
              subtitle: Text('${story['course'] ?? ''} • ${story['instructor'] ?? ''}\n${story['achievement'] ?? ''}'),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'edit') await _edit(context, story);
                  if (!context.mounted) return;
                  if (value == 'delete') {
                    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
                      title: const Text('Delete story?'), content: const Text('This story will be permanently removed.'),
                      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete'))],
                    ));
                    if (ok == true) {
                      if (ProviderConfig.hasApi) await DriveProApi.instance.delete('/v1/success_stories/${Uri.encodeComponent('${story['id']}')}');
                      else await FirebaseFirestore.instance.collection('success_stories').doc('${story['id']}').delete();
                    }
                  }
                },
                itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Edit')), PopupMenuItem(value: 'delete', child: Text('Delete'))],
              ),
            ));
          },
        );
      },
    ),
  );
}
