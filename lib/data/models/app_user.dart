/// A TripMate user profile. Mirrors the planned `profiles` table.
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone = '',
    this.country = 'Bangladesh',
    this.bio = '',
    this.colorIndex = 0,
    this.avatarPath,
    this.isSystemAdmin = false,
    required this.joinedAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String country;
  final String bio;

  /// Index into `AppColors.people` used for the initials avatar.
  final int colorIndex;

  /// The profile photo: a local file path (demo mode or a newly picked
  /// photo) or a signed `https` URL from Supabase Storage.
  final String? avatarPath;
  final bool isSystemAdmin;
  final DateTime joinedAt;

  AppUser copyWith({
    String? name,
    String? email,
    String? phone,
    String? country,
    String? bio,
    String? avatarPath,
    bool clearAvatar = false,
    int? colorIndex,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      country: country ?? this.country,
      bio: bio ?? this.bio,
      colorIndex: colorIndex ?? this.colorIndex,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      isSystemAdmin: isSystemAdmin,
      joinedAt: joinedAt,
    );
  }
}
