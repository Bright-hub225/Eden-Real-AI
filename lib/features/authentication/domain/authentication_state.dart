import 'auth_user.dart';

enum AuthenticationStatus { unauthenticated, authenticating, authenticated, error }

class AuthenticationState {
  const AuthenticationState({required this.status, this.user, this.message});

  const AuthenticationState.unauthenticated({String? message})
      : this(status: AuthenticationStatus.unauthenticated, message: message);

  final AuthenticationStatus status;
  final AuthUser? user;
  final String? message;
}
