class Profile {
  final String id;
  final String? fullName;
  final String? phone;
  final String? email;

  /// 'customer' | 'staff' | 'owner'
  final String role;

  const Profile(
      {required this.id,
      this.fullName,
      this.phone,
      this.email,
      this.role = 'customer'});

  bool get isStaff => role == 'owner' || role == 'staff';

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        fullName: j['full_name'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        role: j['role'] as String? ?? 'customer',
      );
}
