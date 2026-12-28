// Developed by @Ramana Code Softwares

/// One branch / office of the driving school. Stored in `locations`.
class SchoolLocation {
  const SchoolLocation({required this.id, required this.name, this.address = '', this.active = true});

  final String id;
  final String name;
  final String address;
  final bool active;

  factory SchoolLocation.fromMap(String id, Map<String, dynamic> map) => SchoolLocation(
        id: id,
        name: map['name'] as String? ?? '',
        address: map['address'] as String? ?? '',
        active: map['active'] as bool? ?? true,
      );
}
