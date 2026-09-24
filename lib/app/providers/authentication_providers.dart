import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_config.dart';
import '../../features/authentication/data/authentication_repository.dart';
import '../../features/authentication/data/supabase_authentication_repository.dart';
import '../../features/authentication/domain/authentication_state.dart';

final authenticationRepositoryProvider = Provider<AuthenticationRepository>((ref) {
  if (!AppConfig.hasSupabaseConfig) return UnconfiguredAuthenticationRepository();
  return SupabaseAuthenticationRepository(Supabase.instance.client);
});

final authenticationStateProvider = StateNotifierProvider<AuthenticationStateController, AuthenticationState>((ref) => AuthenticationStateController(ref.watch(authenticationRepositoryProvider)));

class AuthenticationStateController extends StateNotifier<AuthenticationState> {
  AuthenticationStateController(this._repository) : super(_initialState(_repository)) {
    final repository = _repository;
    if (repository is SupabaseAuthenticationRepository) {
      _authSubscription = repository.authStateChanges.listen((nextState) => state = nextState);
    }
  }

  final AuthenticationRepository _repository;
  StreamSubscription<AuthenticationState>? _authSubscription;

  static AuthenticationState _initialState(AuthenticationRepository repository) {
    final user = repository.currentUser;
    return user == null ? const AuthenticationState.unauthenticated() : AuthenticationState(status: AuthenticationStatus.authenticated, user: user);
  }

  Future<void> signIn({required String email, required String password}) async {
    state = const AuthenticationState(status: AuthenticationStatus.authenticating);
    try {
      final user = await _repository.signIn(email: email, password: password);
      state = user == null ? const AuthenticationState.unauthenticated() : AuthenticationState(status: AuthenticationStatus.authenticated, user: user);
    } catch (error) {
      state = AuthenticationState(status: AuthenticationStatus.error, message: _friendlyError(error));
    }
  }

  Future<void> register({required String email, required String password, String? displayName}) async {
    state = const AuthenticationState(status: AuthenticationStatus.authenticating);
    try {
      final user = await _repository.register(email: email, password: password, displayName: displayName);
      state = user == null ? const AuthenticationState.unauthenticated() : AuthenticationState(status: AuthenticationStatus.authenticated, user: user);
    } catch (error) {
      state = AuthenticationState(status: AuthenticationStatus.error, message: _friendlyError(error));
    }
  }

  Future<void> updateEmail(String email) => _repository.updateEmail(email);

  Future<void> updatePassword(String password) => _repository.updatePassword(password);

  Future<void> signOut() async {
    await _repository.signOut();
    state = const AuthenticationState.unauthenticated();
  }

  void markSessionExpired() {
    if (state.status == AuthenticationStatus.authenticated) state = const AuthenticationState.unauthenticated();
  }

  String _friendlyError(Object error) {
    final message = error.toString();
    if (message.contains('network') || message.contains('Failed host lookup')) return 'Network access is required to continue.';
    return message.replaceFirst('Exception: ', '').replaceFirst('AuthException: ', '').replaceFirst('StateError: ', '').trim();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
