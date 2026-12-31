import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../booking/data/public_catalog.dart';

/// Public home page fleet cards, sourced from active public vehicle records.
class PublicVehicleSection extends StatefulWidget {
  const PublicVehicleSection({super.key});

  @override
  State<PublicVehicleSection> createState() => _PublicVehicleSectionState();
}

class _PublicVehicleSectionState extends State<PublicVehicleSection> {
  late final Future<PublicCatalog> _catalog = PublicCatalog.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicCatalog>(
        future: _catalog,
        builder: (context, snapshot) {
          if (!snapshot.hasData || snapshot.data!.vehicles.isEmpty) {
            return const SizedBox.shrink();
          }
          final vehicles = [...snapshot.data!.vehicles]
            ..sort((a, b) {
              DateTime dateOf(Map<String, dynamic> item) {
                final raw = item['createdAt'];
                if (raw is Timestamp) return raw.toDate();
                if (raw is DateTime) return raw;
                if (raw is Map) {
                  final seconds = raw['_seconds'] ?? raw['seconds'];
                  if (seconds is num) {
                    return DateTime.fromMillisecondsSinceEpoch(
                      seconds.toInt() * 1000,
                      isUtc: true,
                    );
                  }
                }
                return DateTime.tryParse(raw?.toString() ?? '') ?? DateTime(2000);
              }
              return dateOf(b).compareTo(dateOf(a));
            });
          final latestVehicles = vehicles.take(6).toList();
          final width = MediaQuery.sizeOf(context).width;
          final cardWidth = width >= 1050
              ? 310.0
              : width >= 700
                  ? (width - 56) / 2
                  : width - 36;
          return Container(
            width: double.infinity,
            color: const Color(0xFFF5F7FB),
            padding: EdgeInsets.symmetric(
                horizontal: width < 600 ? 18 : 36, vertical: 54),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9EFFA),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Text('OUR FLEET',
                      style: TextStyle(
                          color: Color(0xFF3157A4),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          fontSize: 12)),
                ),
                const SizedBox(height: 12),
                Text('Our training vehicles',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: const Color(0xFF202B3D),
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                const Text('Meet the vehicles you can learn to drive in.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF58667A), fontSize: 16)),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final vehicle in latestVehicles)
                      SizedBox(
                        width: cardWidth,
                        child: Card(
                          color: Colors.white,
                          elevation: 3,
                          shadowColor: const Color(0x1718273C),
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: const BorderSide(color: Color(0xFFDDE5F0))),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: double.infinity,
                                height: width < 600 ? 180 : 195,
                                child: (vehicle['photoUrl'] as String? ?? '')
                                        .trim()
                                        .isEmpty
                                    ? const _VehiclePlaceholder()
                                    : Image.network(
                                        vehicle['photoUrl'] as String,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const _VehiclePlaceholder(),
                                      ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        vehicle['makeModel'] as String? ??
                                            'Training vehicle',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                                color: const Color(0xFF202B3D),
                                                fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 8),
                                    Wrap(spacing: 7, runSpacing: 7, children: [
                                      _FleetChip(
                                          '${vehicle['transmission'] ?? 'Manual'}'),
                                      _FleetChip(
                                          '${vehicle['fuelType'] ?? 'Petrol'}'),
                                    ]),
                                    const SizedBox(height: 10),
                                    Text(
                                        'Registration: ${vehicle['registrationNumber'] ?? 'Available on request'}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Color(0xFF58667A),
                                            fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      );
}

class _VehiclePlaceholder extends StatelessWidget {
  const _VehiclePlaceholder();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
          Color(0xFFDCE7F5),
          Color(0xFFEAF0F8),
        ])),
        child: Center(
            child: Icon(Icons.directions_car_filled_rounded,
                size: 62, color: Color(0xFF7890B0))),
      );
}

class _FleetChip extends StatelessWidget {
  const _FleetChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: const Color(0xFFEDF2FA),
            borderRadius: BorderRadius.circular(20)),
        child: Text(label,
            style: const TextStyle(
                color: Color(0xFF39516F),
                fontSize: 12,
                fontWeight: FontWeight.w700)),
      );
}
