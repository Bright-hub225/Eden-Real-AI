class Profile {
  const Profile({required this.id, this.displayName, this.avatarUrl, required this.role, required this.accountStatus});

  final String id;
  final String? displayName;
  final String? avatarUrl;
  final String role;
  final String accountStatus;

  bool get isAdministrator => role == 'admin';

  String get roleLabel => switch (role) {
        'admin' => 'Administrator',
        'researcher' => 'Researcher',
        'customer' => 'Eden customer',
        'user' => 'Eden user',
        _ => 'Role unavailable',
      };

  String get accountStatusLabel => switch (accountStatus) {
        'active' => 'Active account',
        'inactive' => 'Inactive account',
        'suspended' => 'Suspended account',
        'disabled' => 'Disabled account',
        _ => 'Account status unavailable',
      };

  static String? normalizeDisplayName(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty || normalized.length > 80) return null;
    return normalized;
  }
}