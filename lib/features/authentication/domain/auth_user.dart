class AuthUser {
  const AuthUser({required this.email, this.displayName, this.id});

  final String email;
  final String? displayName;
  final String? id;
}
