enum ProfileFailureKind { unauthenticated, sessionExpired, unauthorized, network, notFound, validation, malformedData, unknown }

class ProfileException implements Exception {
  const ProfileException(this.kind, this.message);

  final ProfileFailureKind kind;
  final String message;

  bool get requiresAuthentication => kind == ProfileFailureKind.unauthenticated || kind == ProfileFailureKind.sessionExpired;

  @override
  String toString() => message;
}