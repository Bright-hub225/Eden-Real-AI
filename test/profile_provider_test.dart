import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/app/providers/profile_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/domain/auth_user.dart';
import 'package:eden_bible/features/profile/data/profile_cache_repository.dart';
import 'package:eden_bible/features/profile/data/profile_repository.dart';
import 'package:eden_bible/features/profile/domain/profile.dart';

void main() {
  final profile = Profile(id: 'user-1', email: 'reader@example.com', displayName: 'Reader', role: 'user', accountStatus: 'active');

  test('loads cached profile when the remote profile is unavailable', () async {
    final cache = _FakeProfileCache(profile);
    final repository = _FakeProfileRepository(remoteProfile: null);
    final container = _container(repository: repository, cache: cache);
    addTearDown(container.dispose);

    final result = await container.read(profileProvider.future);

    expect(result, profile);
    expect(repository.loadCalls, 1);
  });

  test('keeps cached profile when remote refresh throws', () async {
    final cache = _FakeProfileCache(profile);
    final repository = _FakeProfileRepository(remoteError: StateError('offline'));
    final container = _container(repository: repository, cache: cache);
    addTearDown(container.dispose);

    final result = await container.read(profileProvider.future);

    expect(result, profile);
    expect(container.read(profileProvider).hasValue, isTrue);
  });

  test('exposes remote failure when no cached profile exists', () async {
    final cache = _FakeProfileCache(null);
    final repository = _FakeProfileRepository(remoteError: StateError('offline'));
    final container = _container(repository: repository, cache: cache);
    addTearDown(container.dispose);

    await expectLater(container.read(profileProvider.future), throwsA(isA<StateError>()));
    expect(container.read(profileProvider).hasError, isTrue);
  });

  test('updates profile and cache after a successful display-name save', () async {
    final cache = _FakeProfileCache(profile);
    final repository = _FakeProfileRepository(remoteProfile: profile, updatedProfile: profile.copyWith(displayName: 'New Reader'));
    final container = _container(repository: repository, cache: cache);
    addTearDown(container.dispose);

    await container.read(profileProvider.future);
    await container.read(profileProvider.notifier).updateDisplayName('New Reader');

    expect(container.read(profileProvider).value?.displayName, 'New Reader');
    expect(cache.saved?.displayName, 'New Reader');
  });

  test('keeps the previous profile when an update fails', () async {
    final cache = _FakeProfileCache(profile);
    final repository = _FakeProfileRepository(remoteProfile: profile, updateError: StateError('offline'));
    final container = _container(repository: repository, cache: cache);
    addTearDown(container.dispose);

    await container.read(profileProvider.future);
    await expectLater(container.read(profileProvider.notifier).updateDisplayName('New Reader'), throwsA(isA<StateError>()));

    expect(container.read(profileProvider).value?.displayName, 'Reader');
  });
}

ProviderContainer _container({required ProfileRepository repository, required ProfileCacheStore cache}) {
  return ProviderContainer(overrides: [
    authenticationStateProvider.overrideWith((ref) => AuthenticationStateController(_FakeAuthenticationRepository())),
    profileRepositoryProvider.overrideWithValue(repository),
    profileCacheRepositoryProvider.overrideWithValue(cache),
  ]);
}

class _FakeProfileRepository implements ProfileRepository {
  _FakeProfileRepository({this.remoteProfile, this.updatedProfile, this.updateError, this.remoteError});

  final Profile? remoteProfile;
  final Profile? updatedProfile;
  final Object? updateError;
  final Object? remoteError;
  var loadCalls = 0;

  @override
  Future<Profile?> loadForUser(String userId) async {
    loadCalls++;
    if (remoteError != null) throw remoteError!;
    return remoteProfile;
  }

  @override
  Future<Profile?> load() async => remoteProfile;

  @override
  Future<Profile> updateDisplayName(String displayName) async {
    if (updateError != null) throw updateError!;
    return updatedProfile ?? remoteProfile!;
  }

  @override
  Future<Profile> updateAvatarUrl(String avatarUrl) async => remoteProfile!;

  @override
  Future<Profile> removeAvatar() async => remoteProfile!;
}

class _FakeProfileCache implements ProfileCacheStore {
  _FakeProfileCache(this.profile);

  Profile? profile;
  Profile? saved;

  @override
  Future<Profile?> load(String userId) async => profile;

  @override
  Future<void> save(String userId, Profile profile) async {
    this.profile = profile;
    saved = profile;
  }

  @override
  Future<void> clear(String userId) async => profile = null;
}

class _FakeAuthenticationRepository implements AuthenticationRepository {
  @override
  AuthUser? get currentUser => const AuthUser(id: 'user-1', email: 'reader@example.com');

  @override
  Future<AuthUser?> signIn({required String email, required String password}) async => currentUser;

  @override
  Future<AuthUser?> register({required String email, required String password, String? displayName}) async => currentUser;

  @override
  Future<void> updateEmail(String email) async {}

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> signOut() async {}
}
