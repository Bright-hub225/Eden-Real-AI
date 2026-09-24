import '../domain/auth_user.dart';

abstract interface class AuthenticationRepository {
  AuthUser? get currentUser;

  Future<AuthUser?> signIn({required String email, required String password});

  Future<AuthUser?> register({required String email, required String password, String? displayName});

  Future<void> updateEmail(String email);

  Future<void> updatePassword(String password);

  Future<void> signOut();
}

class UnconfiguredAuthenticationRepository implements AuthenticationRepository {
  @override
  AuthUser? get currentUser => null;

  @override
  Future<AuthUser?> signIn({required String email, required String password}) => _unavailable();

  @override
  Future<AuthUser?> register({required String email, required String password, String? displayName}) => _unavailable();

  @override
  Future<void> updateEmail(String email) => _unavailable();

  @override
  Future<void> updatePassword(String password) => _unavailable();

  @override
  Future<void> signOut() async {}

  Future<T> _unavailable<T>() => Future.error(
    StateError('Online authentication is not configured for this build.'),
  );
}
