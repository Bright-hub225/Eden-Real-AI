import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../core/constants/app_config.dart';
import '../domain/auth_user.dart';
import '../domain/authentication_state.dart';
import 'authentication_repository.dart';

class SupabaseAuthenticationRepository implements AuthenticationRepository {
  SupabaseAuthenticationRepository(this._client);

  final supabase.SupabaseClient _client;

  @override
  AuthUser? get currentUser => _mapUser(_client.auth.currentSession?.user);

  Stream<AuthenticationState> get authStateChanges => _client.auth.onAuthStateChange.map((event) {
    final user = _mapUser(event.session?.user);
    return user == null ? const AuthenticationState.unauthenticated() : AuthenticationState(status: AuthenticationStatus.authenticated, user: user);
  });

  @override
  Future<AuthUser?> signIn({required String email, required String password}) async {
    final response = await _client.auth.signInWithPassword(email: email, password: password);
    return _mapUser(response.session?.user);
  }

  @override
  Future<AuthUser?> register({required String email, required String password, String? displayName}) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
      data: {'display_name': displayName},
      emailRedirectTo: AppConfig.emailConfirmationRedirectUrl,
    );
    return _mapUser(response.session?.user);
  }

  @override
  Future<void> updateEmail(String email) async {
    final normalized = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalized)) {
      throw supabase.AuthException('Enter a valid email address.');
    }
    await _client.auth.updateUser(supabase.UserAttributes(email: normalized));
  }

  @override
  Future<void> updatePassword(String password) async {
    if (password.length < 8) throw supabase.AuthException('Password must be at least 8 characters.');
    await _client.auth.updateUser(supabase.UserAttributes(password: password));
  }

  Future<void> resetPassword(String email) => _client.auth.resetPasswordForEmail(email);

  @override
  Future<void> signOut() => _client.auth.signOut();

  AuthUser? _mapUser(supabase.User? user) {
    if (user == null) return null;
    final metadata = user.userMetadata;
    return AuthUser(id: user.id, email: user.email ?? '', displayName: metadata?['full_name'] as String? ?? metadata?['display_name'] as String?);
  }
}
