import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/presentation/authentication_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('password visibility can be toggled', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationRepositoryProvider.overrideWithValue(
            UnconfiguredAuthenticationRepository(),
          ),
        ],
        child: const MaterialApp(
          home: AuthenticationScreen(mode: 'register'),
        ),
      ),
    );

    final passwordField = find.byType(TextField).at(1);
    await tester.enterText(passwordField, 'test-password');
    expect(tester.widget<TextField>(passwordField).obscureText, isTrue);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();

    expect(tester.widget<TextField>(passwordField).obscureText, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();

    expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
  });
}
