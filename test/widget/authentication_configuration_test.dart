import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/core/constants/app_config.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/presentation/authentication_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('authentication screen reflects Supabase compile-time config',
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

    final unavailableMessage =
        find.textContaining('Online authentication is unavailable');
    final configurationStatus = find.text(
      AppConfig.hasSupabaseConfig
          ? 'Supabase authentication is configured for this build.'
          : 'Supabase authentication is not configured for this build.',
    );

    expect(
      unavailableMessage,
      AppConfig.hasSupabaseConfig ? findsNothing : findsOneWidget,
    );
    expect(configurationStatus, findsOneWidget);
  });
}
