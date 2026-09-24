import 'package:eden_bible/features/authentication/domain/authentication_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('authentication starts unauthenticated', () {
    const state = AuthenticationState.unauthenticated();

    expect(state.status, AuthenticationStatus.unauthenticated);
    expect(state.user, isNull);
  });

}
