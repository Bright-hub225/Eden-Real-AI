import 'profile_error.dart';

class Profile {
  const Profile({
    required this.id,
    this.email,
    this.displayName,
    this.avatarUrl,
    required this.role,
    required this.accountStatus,
    this.createdAt,
    this.updatedAt,
    this.lastSeenAt,
  });

  final String id;
  final String? email;
  final String? displayName;
  final String? avatarUrl;
  final String role;
  final String accountStatus;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastSeenAt;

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

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'display_name': displayName,
        'avatar_url': avatarUrl,
        'role': role,
        'account_status': accountStatus,
        'created_at': createdAt?.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'last_seen_at': lastSeenAt?.toUtc().toIso8601String(),
      };

  factory Profile.fromSupabaseMap(Map<String, dynamic> row) {
    final id = row['id'];
    final displayNameValue = row['display_name'] ?? row['full_name'];
    final avatarUrl = row['avatar_url'];
    final role = row['role'];
    final accountStatusValue = row['account_status'] ?? row['is_active'];
    final email = row['email'];

    if (role is! String) {
      throw const ProfileException(ProfileFailureKind.malformedData, 'The profile role was not valid.');
    }

    final normalizedRole = role.trim().isEmpty ? 'user' : role.trim();

    if (id is! String) {
      throw const ProfileException(ProfileFailureKind.malformedData, 'The profile id was not valid.');
    }

    final normalizedDisplayName = normalizeDisplayName(displayNameValue is String ? displayNameValue : null);
    final sanitizedAvatarUrl = avatarUrl is String ? avatarUrl : null;
    final sanitizedEmail = email is String ? email : null;
    final sanitizedAccountStatus = _normalizeAccountStatus(accountStatusValue);

    return Profile(
      id: id,
      email: sanitizedEmail,
      displayName: normalizedDisplayName,
      avatarUrl: sanitizedAvatarUrl,
      role: normalizedRole,
      accountStatus: sanitizedAccountStatus,
      createdAt: _parseTimestamp(row['created_at']),
      updatedAt: _parseTimestamp(row['updated_at']),
      lastSeenAt: _parseTimestamp(row['last_seen_at']),
    );
  }

  static String? normalizeDisplayName(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty || normalized.length > 80) return null;
    return normalized;
  }

  static String _normalizeAccountStatus(Object? value) {
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized.isEmpty) return 'active';
      return normalized;
    }
    if (value is bool) return value ? 'active' : 'inactive';
    return 'active';
  }

  static DateTime? _parseTimestamp(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      return parsed?.toUtc();
    }
    return null;
  }

  Profile copyWith({
    String? id,
    String? email,
    String? displayName,
    String? avatarUrl,
    String? role,
    String? accountStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastSeenAt,
  }) {
    return Profile(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      role: role ?? this.role,
      accountStatus: accountStatus ?? this.accountStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  @override
  bool operator ==(Object other) => other is Profile && other.id == id && other.email == email && other.displayName == displayName && other.avatarUrl == avatarUrl && other.role == role && other.accountStatus == accountStatus;

  @override
  int get hashCode => Object.hash(id, email, displayName, avatarUrl, role, accountStatus);
}