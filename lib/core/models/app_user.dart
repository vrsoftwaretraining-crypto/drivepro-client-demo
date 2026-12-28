// Developed by @Ramana Code Softwares

class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.active,
    this.username = '',
    this.mustChangePassword = false,
    this.securityQuestionsSet = false,
    this.locationId = '',
  });

  final String uid;
  final String name;
  final String email;
  final String role;
  final bool active;
  final String username;
  final bool mustChangePassword;
  final bool securityQuestionsSet;

  /// Location this user belongs to ('' = not tied to one location, e.g. the main admin).
  final String locationId;

  /// Main (head-office) admin: sees every location.
  bool get isMainAdmin => role == 'admin';

  /// Operator of one location office: full rights, but only inside that location.
  bool get isLocationAdmin => role == 'location_admin';

  /// Any back-office user (main admin or location admin).
  bool get isAdmin => isMainAdmin || isLocationAdmin;

  bool get needsSetup => mustChangePassword || !securityQuestionsSet;

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    return AppUser(
      uid: uid,
      name: map['name'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: map['role'] as String? ?? 'student',
      active: map['active'] as bool? ?? false,
      username: map['username'] as String? ?? '',
      mustChangePassword: map['mustChangePassword'] as bool? ?? false,
      securityQuestionsSet: map['securityQuestionsSet'] as bool? ?? false,
      locationId: map['locationId'] as String? ?? '',
    );
  }
}
