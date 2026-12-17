import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/core/constants/app_config.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/presentation/authentication_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('authentication screen hides provider configuration details',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationRepositoryProvider.overrideWithValue(
            UnconfiguredAuthenticationRepository(),
          ),
        ],
        child: const MaterialApp(
          home: AuthenticationScreen(mode: 'login'),
        ),
      ),
    );

    expect(find.textContaining('Supabase'), findsNothing);
    expect(
      find.text(
        'Account access is temporarily unavailable. Please try again later.',
      ),
      AppConfig.hasSupabaseConfig ? findsNothing : findsOneWidget,
    );
  });
}
