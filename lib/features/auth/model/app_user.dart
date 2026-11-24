enum UserRole {
  invigilator,
  examOfficer;

  /// Accepts the canonical values plus common hand-typed variants from the
  /// console ("Exam Officer", "exam_officer", "examofficer ", …).
  static UserRole? tryParse(Object? raw) {
    if (raw is! String) return null;
    final key = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    return switch (key) {
      'invigilator' => UserRole.invigilator,
      'examofficer' => UserRole.examOfficer,
      _ => null,
    };
  }

  String get label => switch (this) {
        UserRole.invigilator => 'Invigilator',
        UserRole.examOfficer => 'Exam Officer',
      };
}

/// A registered SeatTap user (Firebase Auth account + `users/{uid}` profile).
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.role,
    required this.displayName,
    this.phone = '',
    this.photoUrl,
    this.staffId = '',
    this.hasPassword = true,
  });

  final String uid;
  final String email;
  final UserRole role;
  final String displayName;
  final String phone;
  final String? photoUrl;
  final String staffId;

  /// False when the account only has the Google provider linked.
  final bool hasPassword;

  String get firstName => displayName.trim().split(RegExp(r'\s+')).first;

  /// Returns null when the profile is missing a valid role (treated as unregistered).
  static AppUser? fromMap(
    String uid,
    Map<String, dynamic> data, {
    required String authEmail,
    required bool hasPassword,
  }) {
    final role = UserRole.tryParse(data['role']);
    if (role == null) return null;
    final email = (data['email'] as String?)?.trim();
    final name = (data['displayName'] as String?)?.trim();
    return AppUser(
      uid: uid,
      email: (email == null || email.isEmpty) ? authEmail : email,
      role: role,
      displayName: (name == null || name.isEmpty) ? authEmail.split('@').first : name,
      phone: (data['phone'] as String?) ?? '',
      photoUrl: data['photoUrl'] as String?,
      staffId: (data['staffId'] as String?) ?? '',
      hasPassword: hasPassword,
    );
  }
}
