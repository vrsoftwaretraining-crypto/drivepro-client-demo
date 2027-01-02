import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/config/provider_config.dart';
import '../../../core/network/api_polling_stream.dart';
import '../../../core/network/drivepro_api.dart';

class PublicSuccessStories extends StatelessWidget {
  const PublicSuccessStories({super.key});

  static List<Map<String, dynamic>> _published(Iterable<Map<String, dynamic>> rows) {
    final stories = rows.where((story) {
      final photo = (story['photoUrl'] ?? '').toString().trim();
      return story['active'] == true && photo.isNotEmpty;
    }).toList();

    stories.sort((a, b) {
      DateTime? date(Map<String, dynamic> item) {
        final value = item['createdAt'];
        if (value is Timestamp) return value.toDate();
        if (value is DateTime) return value;
        if (value is String) return DateTime.tryParse(value);
        return null;
      }

      return (date(b)?.millisecondsSinceEpoch ?? 0)
          .compareTo(date(a)?.millisecondsSinceEpoch ?? 0);
    });
    return stories.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final Stream<List<Map<String, dynamic>>> stream = ProviderConfig.hasApi
        ? ApiPollingStream.periodic(() async {
            final result = await DriveProApi.instance.publicGet(
              '/v1/public/success-stories',
            );
            final raw = result['data'];
            final rows = raw is List
                ? raw
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : <Map<String, dynamic>>[];
            return _published(rows);
          })
        : FirebaseFirestore.instance
            .collection('success_stories')
            .where('active', isEqualTo: true)
            .limit(100)
            .snapshots()
            .map((snapshot) => _published(
                  snapshot.docs
                      .map((doc) => {...doc.data(), 'id': doc.id}),
                ));

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Container(
            key: const ValueKey('public-success-stories-error'),
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            color: const Color(0xFFF6F1E9),
            child: const Center(
              child: Text('Success stories are temporarily unavailable.'),
            ),
          );
        }

        final stories = snapshot.data ?? const <Map<String, dynamic>>[];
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
                  const Text(
                    'SUCCESS STORIES',
                    style: TextStyle(
                      letterSpacing: 2,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF80513B),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Our students, their achievements',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  if (stories.isEmpty)
                    const Text('New success stories will appear here soon.')
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth > 900
                            ? 3
                            : constraints.maxWidth > 580
                                ? 2
                                : 1;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisExtent: 270,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                          ),
                          itemCount: stories.length,
                          itemBuilder: (context, index) {
                            final story = stories[index];
                            final photo =
                                (story['photoUrl'] ?? '').toString().trim();
                            return Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Image.network(
                                      photo,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Center(
                                        child: Icon(
                                          Icons.broken_image,
                                          size: 44,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          story['studentName'] as String? ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 17,
                                          ),
                                        ),
                                        Text(
                                          '${story['course'] ?? ''} • ${story['instructor'] ?? ''}',
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          story['achievement'] as String? ?? '',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
