
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/config/provider_config.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/services/backend.dart';
import '../../../core/services/profile_photo_service.dart';

class SuccessStoriesPage extends StatefulWidget {
  const SuccessStoriesPage({super.key});

  @override
  State<SuccessStoriesPage> createState() => _SuccessStoriesPageState();
}

class _SuccessStoriesPageState extends State<SuccessStoriesPage> {
  Future<void> _edit(
    BuildContext context, [
    Map<String, dynamic>? current,
  ]) async {
    final name = TextEditingController(
      text: current?['studentName'] as String? ?? '',
    );
    final course = TextEditingController(
      text: current?['course'] as String? ?? '',
    );
    final instructor = TextEditingController(
      text: current?['instructor'] as String? ?? '',
    );
    final achievement = TextEditingController(
      text: current?['achievement'] as String? ?? '',
    );

    var photoUrl = current?['photoUrl'] as String? ?? '';
    Uint8List? localPhotoBytes;
    var photoUploading = false;
    var photoNeedsUpload = false;

    final form = GlobalKey<FormState>();

    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Widget photoPicker() {
            return SizedBox(
              width: 116,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 116,
                    height: 108,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade400),
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.grey.shade100,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: localPhotoBytes != null
                        ? Image.memory(
                            localPhotoBytes!,
                            fit: BoxFit.cover,
                            width: 116,
                            height: 108,
                          )
                        : photoUrl.isNotEmpty
                            ? Image.network(
                                photoUrl,
                                fit: BoxFit.cover,
                                width: 116,
                                height: 108,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.broken_image, size: 34),
                              )
                            : const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 38,
                                color: Colors.grey,
                              ),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 9,
                        ),
                      ),
                      onPressed: photoUploading
                          ? null
                          : () async {
                              try {
                                final bytes =
                                    await ProfilePhotoService.pickImageBytes();

                                if (bytes == null || !dialogContext.mounted) {
                                  return;
                                }

                                setDialogState(() {
                                  localPhotoBytes = bytes;
                                  photoUploading = true;
                                  photoNeedsUpload = true;
                                });

                                final url =
                                    await ProfilePhotoService.uploadBytes(
                                  bytes,
                                  folder: 'success-story',
                                  userId: Backend.auth.currentUser?.uid ??
                                      'admin',
                                );

                                if (!dialogContext.mounted) return;

                                setDialogState(() {
                                  photoUrl = url;
                                  photoUploading = false;
                                  photoNeedsUpload = false;
                                });
                              } catch (error) {
                                if (!dialogContext.mounted) return;

                                setDialogState(() {
                                  photoUploading = false;
                                });

                                ScaffoldMessenger.of(dialogContext)
                                    .showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Photo upload failed: $error',
                                    ),
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.photo_camera, size: 17),
                      label: Text(
                        photoUrl.isEmpty ? 'Add Image' : 'Change Image',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  if (photoUrl.trim().isEmpty && !photoUploading) ...[
                    const SizedBox(height: 5),
                    const Text(
                      'Image required',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (photoUploading) ...[
                    const SizedBox(height: 5),
                    const LinearProgressIndicator(),
                    const SizedBox(height: 3),
                    const Text(
                      'Uploading...',
                      style: TextStyle(fontSize: 10),
                    ),
                  ],
                ],
              ),
            );
          }

          Widget compactField({
            required TextEditingController controller,
            required String label,
            required String? Function(String?) validator,
          }) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: TextFormField(
                controller: controller,
                validator: validator,
                decoration: InputDecoration(
                  labelText: label,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 11,
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
            );
          }

          return AlertDialog(
            title: Text(
              current == null ? 'Add success story' : 'Edit success story',
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                compactField(
                                  controller: name,
                                  label: 'Student name',
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'Required'
                                          : null,
                                ),
                                compactField(
                                  controller: instructor,
                                  label: 'Instructor name',
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'Required'
                                          : null,
                                ),
                                compactField(
                                  controller: course,
                                  label: 'Course details',
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'Required'
                                          : null,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          photoPicker(),
                        ],
                      ),
                      const SizedBox(height: 5),
                      TextFormField(
                        controller: achievement,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Achievement details',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty
                                ? 'Required'
                                : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: photoUploading
                    ? null
                    : () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: photoUploading ||
                        photoNeedsUpload ||
                        photoUrl.trim().isEmpty
                    ? null
                    : () {
                        if (!form.currentState!.validate()) return;
                        Navigator.pop(dialogContext, true);
                      },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (save == true) {
      final data = {
        'studentName': name.text.trim(),
        'course': course.text.trim(),
        'instructor': instructor.text.trim(),
        'achievement': achievement.text.trim(),
        'photoUrl': photoUrl,
        'active': true,
      };

      if (ProviderConfig.hasApi) {
        if (current == null) {
          await DriveProApi.instance.post('/v1/success_stories', data);
        } else {
          await DriveProApi.instance.patch(
            '/v1/success_stories/${Uri.encodeComponent('${current['id']}')}',
            data,
          );
        }
      } else {
        final collection =
            FirebaseFirestore.instance.collection('success_stories');

        if (current == null) {
          await collection.add({
            ...data,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          await collection.doc('${current['id']}').update({
            ...data,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
      if (mounted) setState(() {});
    }

    name.dispose();
    course.dispose();
    instructor.dispose();
    achievement.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Success Stories'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: () => _edit(context),
                icon: const Icon(Icons.add),
                label: const Text('Add story'),
              ),
            ),
          ],
        ),
        body: StreamBuilder<List<Map<String, dynamic>>>(
          stream: AdminService.watch('success_stories', null),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text('Unable to load stories: ${snapshot.error}'),
              );
            }

            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final stories = snapshot.data!;

            if (stories.isEmpty) {
              return const Center(child: Text('No success stories yet.'));
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: stories.length,
              itemBuilder: (context, index) {
                final story = stories[index];
                final photo = story['photoUrl'] as String? ?? '';

                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundImage:
                          photo.isNotEmpty ? NetworkImage(photo) : null,
                      child: photo.isNotEmpty
                          ? null
                          : const Icon(Icons.emoji_events),
                    ),
                    title: Text(story['studentName'] as String? ?? ''),
                    subtitle: Text(
                      '${story['course'] ?? ''} • ${story['instructor'] ?? ''}\n'
                      '${story['achievement'] ?? ''}',
                    ),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'edit') {
                          await _edit(context, story);
                        }

                        if (!context.mounted) return;

                        if (value == 'delete') {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Delete story?'),
                              content: const Text(
                                'This story will be permanently removed.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );

                          if (ok == true) {
                            if (ProviderConfig.hasApi) {
                              await DriveProApi.instance.delete(
                                '/v1/success_stories/'
                                '${Uri.encodeComponent('${story['id']}')}',
                              );
                            } else {
                              await FirebaseFirestore.instance
                                  .collection('success_stories')
                                  .doc('${story['id']}')
                                  .delete();
                            }
                            if (mounted) setState(() {});
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text('Edit'),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      );
}

