class WmsProfile {
  final String userId;
  final String role;
  final String? fullName;

  const WmsProfile({required this.userId, required this.role, this.fullName});

  factory WmsProfile.fromRow(Map<String, dynamic> row) {
    return WmsProfile(
      userId: row['user_id'] as String,
      role: (row['role'] as String?) ?? 'viewer',
      fullName: row['full_name'] as String?,
    );
  }
}
