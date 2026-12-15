import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_config.dart';
import '../../features/profile/data/profile_cache_repository.dart';
import '../../features/profile/data/profile_repository.dart';
import '../../features/profile/data/profile_storage_repository.dart';
import '../../features/profile/domain/profile.dart';
import '../../features/profile/domain/profile_error.dart';
import '../../features/study/data/user_study_repository.dart';
import 'authentication_providers.dart';
import 'user_data_providers.dart';

final profileRepositoryProvider = Provider<ProfileRepository?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  return SupabaseProfileRepository(Supabase.instance.client);
});

final profileStorageRepositoryProvider =
    Provider<ProfileStorageRepository?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  return ProfileStorageRepository(Supabase.instance.client);
});

final profileCacheRepositoryProvider = Provider<ProfileCacheStore>(
    (ref) => ProfileCacheRepository(ref.watch(userDatabaseServiceProvider)));

final profileProvider =
    AsyncNotifierProvider<ProfileController, Profile?>(ProfileController.new);

final profileStudySummaryProvider = FutureProvider<UserStudySummary>(
    (ref) => ref.watch(userStudyRepositoryProvider).summary());

class ProfileController extends AsyncNotifier<Profile?> {
  ProfileRepository? get _repository => ref.read(profileRepositoryProvider);
  ProfileCacheStore get _cacheRepository =>
      ref.read(profileCacheRepositoryProvider);
  int _profileMutationVersion = 0;

  @override
  Future<Profile?> build() async {
    final authState = ref.watch(authenticationStateProvider);
    final accountId = authState.user?.id;
    if (accountId == null) return null;

    final loadMutationVersion = _profileMutationVersion;
    final cached = await _loadCachedProfile(accountId);
    if (cached != null) {
      state = AsyncData(cached);
    }

    try {
      final profile = await _repository?.loadForUser(accountId);
      if (ref.read(authenticationStateProvider).user?.id != accountId) {
        return null;
      }
      if (loadMutationVersion != _profileMutationVersion) {
        return await _preserveCurrentProfile(accountId, profile ?? cached);
      }
      if (profile != null) {
        await _cacheProfile(accountId, profile);
      }
      if (loadMutationVersion != _profileMutationVersion) {
        return await _preserveCurrentProfile(accountId, profile ?? cached);
      }
      return profile ?? cached;
    } on ProfileException catch (error) {
      if (error.requiresAuthentication) {
        ref.read(authenticationStateProvider.notifier).markSessionExpired();
        rethrow;
      }
      final cached = state
          .valueOrNull; // cache-first fallback while preserving session-expiration handling
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<void> updateDisplayName(String displayName) async {
    final repository = _repository;
    if (repository == null) {
      throw StateError('Profile services are unavailable in this build.');
    }
    final accountId = ref.read(authenticationStateProvider).user?.id;
    if (accountId == null) {
      throw const ProfileException(ProfileFailureKind.unauthenticated,
          'An authenticated account is required.');
    }
    _profileMutationVersion++;
    final previous = state.valueOrNull;
    if (previous != null) {
      final next = previous.copyWith(displayName: displayName.trim());
      state = AsyncData(next);
    }
    try {
      final updated = await repository.updateDisplayName(displayName);
      if (ref.read(authenticationStateProvider).user?.id != accountId) return;
      state = AsyncData(updated);
      await _cacheProfile(accountId, updated);
    } catch (error, stackTrace) {
      if (previous != null) {
        state = AsyncData(previous);
      } else {
        state = AsyncError(error, stackTrace);
      }
      rethrow;
    }
  }

  Future<Profile?> _preserveCurrentProfile(
    String accountId,
    Profile? fallback,
  ) async {
    final current = state.valueOrNull;
    if (current != null) await _cacheProfile(accountId, current);
    return current ?? fallback;
  }

  Future<Profile?> _loadCachedProfile(String accountId) async {
    try {
      return await _cacheRepository.load(accountId);
    } catch (error, stackTrace) {
      developer.log(
        'Could not load the local profile cache; the remote profile will remain authoritative.',
        name: 'eden.profile',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> _cacheProfile(String accountId, Profile profile) async {
    try {
      await _cacheRepository.save(accountId, profile);
    } catch (error, stackTrace) {
      developer.log(
        'Could not refresh the local profile cache after the remote profile operation.',
        name: 'eden.profile',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> uploadAvatar(
      {required String fileName,
      required List<int> bytes,
      String contentType = 'image/jpeg'}) async {
    final repository = _repository;
    final storage = ref.read(profileStorageRepositoryProvider);
    final accountId = ref.read(authenticationStateProvider).user?.id;
    if (repository == null || storage == null || accountId == null) {
      throw const ProfileException(ProfileFailureKind.unauthenticated,
          'An authenticated account is required.');
    }
    final previous = state.valueOrNull;
    try {
      final url = await storage.uploadAvatar(
          userId: accountId,
          bytes: Uint8List.fromList(bytes),
          contentType: contentType);
      final updated = await repository.updateAvatarUrl(url);
      await _cacheRepository.save(accountId, updated);
      state = AsyncData(updated);
    } catch (error, stackTrace) {
      if (previous != null) {
        state = AsyncData(previous);
      } else {
        state = AsyncError(error, stackTrace);
      }
      rethrow;
    }
  }

  Future<void> removeAvatar() async {
    final repository = _repository;
    final storage = ref.read(profileStorageRepositoryProvider);
    final accountId = ref.read(authenticationStateProvider).user?.id;
    if (repository == null || storage == null || accountId == null) {
      throw const ProfileException(ProfileFailureKind.unauthenticated,
          'An authenticated account is required.');
    }
    final previous = state.valueOrNull;
    try {
      await storage.removeAvatar(accountId);
      final updated = await repository.removeAvatar();
      await _cacheRepository.save(accountId, updated);
      state = AsyncData(updated);
    } catch (error, stackTrace) {
      if (previous != null) {
        state = AsyncData(previous);
      } else {
        state = AsyncError(error, stackTrace);
      }
      rethrow;
    }
  }
}
