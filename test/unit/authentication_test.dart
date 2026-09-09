import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unconfigured authentication fails explicitly', () async {
    final repository = UnconfiguredAuthenticationRepository();

    expect(repository.currentUser, isNull);
    expect(
      () => repository.signIn(email: 'reader@example.com', password: 'password'),
      throwsA(isA<StateError>()),
    );
  });
}
