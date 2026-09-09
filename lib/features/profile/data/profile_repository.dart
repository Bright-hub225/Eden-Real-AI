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
      final row = await _client.from('profiles').select('id, display_name, avatar_url, role, account_status').eq('id', user.id).maybeSingle();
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
      final row = await _client.from('profiles').update({'display_name': normalizedName, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', user.id).select('id, display_name, avatar_url, role, account_status').single();
      return _fromRow(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Profile _fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final displayName = row['display_name'];
    final avatarUrl = row['avatar_url'];
    final role = row['role'];
    final accountStatus = row['account_status'];
    if (id is! String || (displayName != null && displayName is! String) || (avatarUrl != null && avatarUrl is! String) || role is! String || accountStatus is! String) {
      throw const ProfileException(ProfileFailureKind.malformedData, 'The profile response was not valid.');
    }
    return Profile(id: id, displayName: displayName as String?, avatarUrl: avatarUrl as String?, role: role, accountStatus: accountStatus);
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