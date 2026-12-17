import 'auth_user.dart';

enum AuthenticationStatus {
  unauthenticated,
  authenticating,
  authenticated,
  error
}

class AuthenticationState {
  const AuthenticationState({
    required this.status,
    this.user,
    this.message,
    this.requiresEmailConfirmation = false,
  });

  const AuthenticationState.unauthenticated({
    String? message,
    bool requiresEmailConfirmation = false,
  }) : this(
          status: AuthenticationStatus.unauthenticated,
          message: message,
          requiresEmailConfirmation: requiresEmailConfirmation,
        );

  final AuthenticationStatus status;
  final AuthUser? user;
  final String? message;
  final bool requiresEmailConfirmation;
}
