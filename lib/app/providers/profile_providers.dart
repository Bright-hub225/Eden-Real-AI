import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_config.dart';
import '../../features/profile/data/profile_repository.dart';
import '../../features/profile/domain/profile.dart';
import '../../features/profile/domain/profile_error.dart';
import 'authentication_providers.dart';

final profileRepositoryProvider = Provider<ProfileRepository?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  return ProfileRepository(Supabase.instance.client);
});

final profileProvider = AsyncNotifierProvider<ProfileController, Profile?>(ProfileController.new);

class ProfileController extends AsyncNotifier<Profile?> {
  ProfileRepository? get _repository => ref.read(profileRepositoryProvider);

  @override
  Future<Profile?> build() async {
    final authState = ref.watch(authenticationStateProvider);
    if (authState.user == null) return null;
    final accountId = authState.user!.id;
    try {
      final profile = await _repository?.load();
      if (ref.read(authenticationStateProvider).user?.id != accountId) return null;
      return profile;
    } on ProfileException catch (error) {
      if (error.requiresAuthentication) ref.read(authenticationStateProvider.notifier).markSessionExpired();
      rethrow;
    }
  }

  Future<void> updateDisplayName(String displayName) async {
    final repository = _repository;
    if (repository == null) throw StateError('Profile services are unavailable in this build.');
    final accountId = ref.read(authenticationStateProvider).user?.id;
    if (accountId == null) throw const ProfileException(ProfileFailureKind.unauthenticated, 'An authenticated account is required.');
    final previous = state.valueOrNull;
    state = AsyncData(previous);
    try {
      final updated = await repository.updateDisplayName(displayName);
      if (ref.read(authenticationStateProvider).user?.id != accountId) return;
      state = AsyncData(updated);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}