import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/profile.dart';
import '../domain/profile_error.dart';

class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  Future<Profile?> load() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final row = await _client.from('profiles').select('id, full_name, avatar_url, role, is_active').eq('id', user.id).maybeSingle();
      if (row == null) return null;
      return _fromRow(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<Profile> updateDisplayName(String displayName) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('An authenticated account is required.');
    final normalizedName = Profile.normalizeDisplayName(displayName);
    if (normalizedName == null) throw const ProfileException(ProfileFailureKind.validation, 'Display name must be between 1 and 80 characters.');
    try {
      final row = await _client.from('profiles').update({'full_name': normalizedName, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', user.id).select('id, full_name, avatar_url, role, is_active').single();
      return _fromRow(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Profile _fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final fullName = row['full_name'];
    final avatarUrl = row['avatar_url'];
    final role = row['role'];
    final isActive = row['is_active'];

    if (id is! String || (fullName != null && fullName is! String) || (avatarUrl != null && avatarUrl is! String) || role is! String || isActive is! bool) {
      throw const ProfileException(ProfileFailureKind.malformedData, 'The profile response was not valid.');
    }

    final accountStatus = isActive ? 'active' : 'inactive';
    return Profile(id: id, displayName: fullName as String?, avatarUrl: avatarUrl as String?, role: role, accountStatus: accountStatus);
  }

  ProfileException _failure(Object error) {
    if (error is ProfileException) return error;
    if (error is AuthException) return const ProfileException(ProfileFailureKind.sessionExpired, 'Your session has expired.');
    if (error is PostgrestException) {
      final code = error.code;
      if (code == '401') return const ProfileException(ProfileFailureKind.sessionExpired, 'Your session has expired.');
      if (code == '403') return const ProfileException(ProfileFailureKind.unauthorized, 'You are not allowed to access this profile.');
      if (code == '404' || code == 'PGRST116') return const ProfileException(ProfileFailureKind.notFound, 'Your profile could not be found.');
    }
    return const ProfileException(ProfileFailureKind.network, 'Your profile could not be reached.');
  }
}