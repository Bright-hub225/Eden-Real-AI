import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../domain/profile.dart';
import '../domain/profile_error.dart';

abstract interface class ProfileRepository {
  Future<Profile?> loadForUser(String userId);

  Future<Profile?> load();

  Future<Profile> updateDisplayName(String displayName);

  Future<Profile> updateAvatarUrl(String avatarUrl);

  Future<Profile> removeAvatar();
}

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final supabase.SupabaseClient _client;

  static const _profileColumns =
      'id, display_name, avatar_url, role, account_status, created_at, updated_at, last_seen_at';

  @override
  Future<Profile?> loadForUser(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select(_profileColumns)
          .eq('id', userId)
          .maybeSingle();
      if (row == null) return null;
      return _withAuthEmail(Profile.fromSupabaseMap(row));
    } catch (error) {
      throw _failure(error);
    }
  }

  @override
  Future<Profile?> load() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return null;
    }
    return loadForUser(user.id);
  }

  @override
  Future<Profile> updateDisplayName(String displayName) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('An authenticated account is required.');
    final normalizedName = Profile.normalizeDisplayName(displayName);
    if (normalizedName == null) {
      throw const ProfileException(ProfileFailureKind.validation,
          'Display name must be between 1 and 80 characters.');
    }
    try {
      final row = await _client
          .from('profiles')
          .upsert(
            {'id': user.id, 'display_name': normalizedName},
            onConflict: 'id',
          )
          .select(_profileColumns)
          .single();
      return _withAuthEmail(Profile.fromSupabaseMap(row));
    } catch (error) {
      throw _failure(error);
    }
  }

  @override
  Future<Profile> updateAvatarUrl(String avatarUrl) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const ProfileException(ProfileFailureKind.unauthenticated,
          'An authenticated account is required.');
    }
    final normalized = avatarUrl.trim();
    if (normalized.isEmpty || Uri.tryParse(normalized)?.scheme != 'https') {
      throw const ProfileException(ProfileFailureKind.validation,
          'Avatar URL must be a secure HTTPS URL.');
    }
    try {
      final row = await _client
          .from('profiles')
          .update({
            'avatar_url': normalized,
            'updated_at': DateTime.now().toUtc().toIso8601String()
          })
          .eq('id', user.id)
          .select(_profileColumns)
          .single();
      return _withAuthEmail(Profile.fromSupabaseMap(row));
    } catch (error) {
      throw _failure(error);
    }
  }

  @override
  Future<Profile> removeAvatar() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const ProfileException(ProfileFailureKind.unauthenticated,
          'An authenticated account is required.');
    }
    try {
      final row = await _client
          .from('profiles')
          .update({
            'avatar_url': null,
            'updated_at': DateTime.now().toUtc().toIso8601String()
          })
          .eq('id', user.id)
          .select(_profileColumns)
          .single();
      return _withAuthEmail(Profile.fromSupabaseMap(row));
    } catch (error) {
      throw _failure(error);
    }
  }

  Profile _withAuthEmail(Profile profile) {
    final user = _client.auth.currentUser;
    return profile.copyWith(email: user?.id == profile.id ? user?.email : null);
  }

  ProfileException _failure(Object error) {
    if (error is ProfileException) return error;
    if (error is supabase.AuthException) {
      return const ProfileException(
          ProfileFailureKind.sessionExpired, 'Your session has expired.');
    }
    if (error is supabase.PostgrestException) {
      final code = error.code;
      if (code == '401' || code == 'PGRST301') {
        return const ProfileException(
            ProfileFailureKind.sessionExpired, 'Your session has expired.');
      }
      if (code == '403' || code == '42501') {
        return const ProfileException(ProfileFailureKind.unauthorized,
            'You are not allowed to update this profile. Please sign in again or contact support.');
      }
      if (code == '404' || code == 'PGRST116') {
        return const ProfileException(
            ProfileFailureKind.notFound, 'Your profile could not be found.');
      }
      if (const {'42P01', '42703', 'PGRST204', 'PGRST205'}.contains(code)) {
        return const ProfileException(ProfileFailureKind.unknown,
            'Profile storage is not configured correctly. Please contact support.');
      }
      if (const {'22023', '23503', '23505', '23514'}.contains(code)) {
        return const ProfileException(ProfileFailureKind.validation,
            'The profile update was rejected. Check your details and try again.');
      }
    }
    return const ProfileException(
        ProfileFailureKind.network, 'Your profile could not be reached.');
  }
}
