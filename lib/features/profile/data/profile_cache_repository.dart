import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../domain/profile.dart';

abstract interface class ProfileCacheStore {
  Future<Profile?> load(String userId);

  Future<void> save(String userId, Profile profile);

  Future<void> clear(String userId);
}

class ProfileCacheRepository implements ProfileCacheStore {
  ProfileCacheRepository(this._service);

  final UserDatabaseService _service;

  @override
  Future<Profile?> load(String userId) async {
    final database = await _service.open();
    final rows = await database.query(
      'profile_cache',
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  Future<void> save(String userId, Profile profile) async {
    final database = await _service.open();
    await database.insert('profile_cache', {
      'user_id': userId,
      'display_name': profile.displayName,
      'avatar_url': profile.avatarUrl,
      'role': profile.role,
      'account_status': profile.accountStatus,
      'email': profile.email,
      'created_at': profile.createdAt?.millisecondsSinceEpoch,
      'updated_at': profile.updatedAt?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch,
      'last_seen_at': profile.lastSeenAt?.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> clear(String userId) async {
    final database = await _service.open();
    await database.delete('profile_cache', where: 'user_id = ?', whereArgs: [userId]);
  }

  Profile _fromRow(Map<String, Object?> row) {
    return Profile(
      id: '${row['user_id']}',
      email: row['email'] as String?,
      displayName: row['display_name'] as String?,
      avatarUrl: row['avatar_url'] as String?,
      role: '${row['role'] ?? 'user'}',
      accountStatus: '${row['account_status'] ?? 'active'}',
      createdAt: _fromMillis(row['created_at'] as int?),
      updatedAt: _fromMillis(row['updated_at'] as int?),
      lastSeenAt: _fromMillis(row['last_seen_at'] as int?),
    );
  }

  DateTime? _fromMillis(int? value) => value == null ? null : DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
}