import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/presentation/authentication_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'registration is compact on phones without changing tablet layout',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    final titleFinder = find.text('Unlock your Eden study experience.');
    final phoneFontSize = tester.widget<Text>(titleFinder).style!.fontSize!;
    expect(phoneFontSize, 18);
    expect(find.byType(TextField), findsNWidgets(3));
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
    );
    expect(
      tester
          .widget<TextField>(find.byType(TextField).first)
          .decoration
          ?.isDense,
      isTrue,
    );

    tester.view.physicalSize = const Size(800, 1024);
    await tester.pumpAndSettle();

    final tabletFontSize = tester.widget<Text>(titleFinder).style!.fontSize!;
    expect(tabletFontSize, greaterThan(phoneFontSize));
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      const EdgeInsets.all(24),
    );
    expect(find.byType(TextField), findsNWidgets(3));
  });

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
