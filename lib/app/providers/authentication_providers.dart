import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_config.dart';
import '../../features/authentication/data/authentication_repository.dart';
import '../../features/authentication/data/supabase_authentication_repository.dart';
import '../../features/authentication/domain/authentication_error_diagnostics.dart';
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
    } catch (error, stackTrace) {
      final diagnostics = diagnoseAuthenticationError(error);
      _logAuthenticationFailure('signin', error, stackTrace, diagnostics);
      state = AuthenticationState(
        status: AuthenticationStatus.error,
        message: diagnostics.userMessage(signingUp: false),
      );
    }
  }

  Future<void> register({required String email, required String password, String? displayName}) async {
    state = const AuthenticationState(status: AuthenticationStatus.authenticating);
    try {
      final user = await _repository.register(email: email, password: password, displayName: displayName);
      state = user == null
          ? const AuthenticationState.unauthenticated(
              message:
                  'Check your email to confirm your account, then sign in to use Eden AI.',
              requiresEmailConfirmation: true,
            )
          : AuthenticationState(
              status: AuthenticationStatus.authenticated, user: user);
    } catch (error, stackTrace) {
      final diagnostics = diagnoseAuthenticationError(error);
      _logAuthenticationFailure('signup', error, stackTrace, diagnostics);
      state = AuthenticationState(
        status: AuthenticationStatus.error,
        message: diagnostics.userMessage(signingUp: true),
      );
    }
  }

  Future<void> updateEmail(String email) async {
    final accountId = state.user?.id;
    await _repository.updateEmail(email);

    if (accountId == null ||
        state.status != AuthenticationStatus.authenticated ||
        state.user?.id != accountId) {
      return;
    }

    final updatedUser = _repository.currentUser;
    if (updatedUser?.id == accountId) {
      state = AuthenticationState(
        status: AuthenticationStatus.authenticated,
        user: updatedUser,
      );
    }
  }

  Future<void> updatePassword(String password) => _repository.updatePassword(password);

  Future<void> signOut() async {
    await _repository.signOut();
    state = const AuthenticationState.unauthenticated();
  }

  void markSessionExpired() {
    if (state.status == AuthenticationStatus.authenticated) state = const AuthenticationState.unauthenticated();
  }

  void _logAuthenticationFailure(
    String operation,
    Object error,
    StackTrace stackTrace,
    AuthenticationErrorDiagnostics diagnostics,
  ) {
    final exceptionType = error.runtimeType
        .toString()
        .replaceAll(RegExp(r'[^A-Za-z0-9_<>.]'), '_');
    final errorCode = diagnostics.supabaseErrorCode ?? 'none';
    final statusCode = diagnostics.httpStatusCode?.toString() ?? 'none';
    final safeDetails = [
      'operation=$operation',
      'exceptionType=$exceptionType',
      'isSocketException=${diagnostics.isSocketException}',
      'isTimeoutException=${diagnostics.isTimeoutException}',
      'isTlsException=${diagnostics.isTlsException}',
      'isSupabaseAuthException=${diagnostics.isSupabaseAuthException}',
      'isWrappedSocketException=${diagnostics.isWrappedSocketException}',
      'isWrappedTimeoutException=${diagnostics.isWrappedTimeoutException}',
      'httpStatusCode=$statusCode',
      'supabaseErrorCode=$errorCode',
      'category=${diagnostics.category.name}',
    ].join(' ');

    developer.log(
      'Authentication request failed',
      name: 'eden.authentication',
      error: safeDetails,
      stackTrace: StackTrace.fromString(_sanitizeStackTrace(stackTrace)),
    );
  }

  String _sanitizeStackTrace(StackTrace stackTrace) {
    var sanitized = stackTrace.toString();
    sanitized = sanitized.replaceAll(
      RegExp(
        r'\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b',
        caseSensitive: false,
      ),
      '[REDACTED_EMAIL]',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'\bBearer\s+[A-Za-z0-9._~+/-]+=*', caseSensitive: false),
      'Bearer [REDACTED]',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'\beyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b'),
      '[REDACTED_TOKEN]',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'https?://[^\s)]+', caseSensitive: false),
      '[REDACTED_URL]',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'[A-Z]:\\Users\\[^\\\s]+', caseSensitive: false),
      r'C:\Users\[REDACTED]',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'/(?:Users|home)/[^/\s]+'),
      '/[REDACTED]',
    );
    return sanitized;
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
