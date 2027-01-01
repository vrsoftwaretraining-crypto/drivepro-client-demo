import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/config/provider_config.dart';
import '../../../core/network/api_polling_stream.dart';
import '../../../core/network/drivepro_api.dart';

class PublicSuccessStories extends StatelessWidget {
  const PublicSuccessStories({super.key});

  @override
  Widget build(BuildContext context) {
    final Stream<List<Map<String, dynamic>>> stream = ProviderConfig.hasApi
        ? ApiPollingStream.periodic(() async {
            final result = await DriveProApi.instance.publicGet('/v1/public/success-stories');
            final raw = result['data'];
            return raw is List
                ? raw.whereType<Map>().take(4).map((e) => Map<String, dynamic>.from(e)).toList()
                : <Map<String, dynamic>>[];
          })
        : FirebaseFirestore.instance
            .collection('success_stories')
            .where('active', isEqualTo: true)
            .orderBy('createdAt', descending: true)
            .limit(4)
            .snapshots()
            .map((s) => s.docs.map((d) => {...d.data(), 'id': d.id}).toList());

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        final stories = snapshot.data ?? const <Map<String, dynamic>>[];
        if (stories.isEmpty) return const SizedBox.shrink();
        return Container(
          key: const ValueKey('public-success-stories'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 22),
          color: const Color(0xFFF6F1E9),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('SUCCESS STORIES', style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.w800, color: Color(0xFF80513B))),
                  const SizedBox(height: 8),
                  const Text('Our students, their achievements', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),
                  LayoutBuilder(builder: (context, constraints) {
                    final columns = constraints.maxWidth > 900 ? 3 : constraints.maxWidth > 580 ? 2 : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisExtent: 270, crossAxisSpacing: 16, mainAxisSpacing: 16),
                      itemCount: stories.length,
                      itemBuilder: (context, index) {
                        final story = stories[index];
                        final photo = story['photoUrl'] as String? ?? '';
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: photo.isEmpty
                                ? const Center(child: Icon(Icons.emoji_events, size: 44))
                                : Image.network(photo, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.emoji_events, size: 44)))),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(story['studentName'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                                Text('${story['course'] ?? ''} • ${story['instructor'] ?? ''}'),
                                const SizedBox(height: 5),
                                Text(story['achievement'] as String? ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                              ]),
                            ),
                          ]),
                        );
                      },
                    );
                  }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
