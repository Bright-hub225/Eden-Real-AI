import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/app/providers/profile_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/domain/auth_user.dart';
import 'package:eden_bible/features/authentication/domain/authentication_state.dart';
import 'package:eden_bible/features/profile/domain/profile.dart';
import 'package:eden_bible/features/profile/presentation/profile_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('signed-out profile provides a clear authentication entry point', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pump();

    expect(find.text('Your Eden profile'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Sign in to keep your personal study connected across Eden.'), findsOneWidget);
  });

  testWidgets('signed-in profile shows account space and real feature links', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(const UserStudySummary(progress: null, bookmarkCount: 0, highlightCount: 0, noteCount: 0))),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ada Lovelace'), findsNWidgets(2));
    expect(find.widgetWithText(Chip, 'Active account'), findsOneWidget);
    expect(find.text('Administrator'), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Your Eden'), 300, scrollable: find.byType(Scrollable));
    expect(find.text('Your Eden'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Preferences'), 300, scrollable: find.byType(Scrollable));
    expect(find.text('Preferences'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('About Eden'), 300, scrollable: find.byType(Scrollable));
    expect(find.text('About Eden'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Sign out'), 300, scrollable: find.byType(Scrollable));
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('http avatar URLs fall back instead of rendering as profile images', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_HttpAvatarProfileController.new),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(const UserStudySummary(progress: null, bookmarkCount: 0, highlightCount: 0, noteCount: 0))),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AL'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}

class _AuthenticatedController extends AuthenticationStateController {
  _AuthenticatedController() : super(UnconfiguredAuthenticationRepository()) {
    state = const AuthenticationState(
      status: AuthenticationStatus.authenticated,
      user: AuthUser(id: 'user-1', email: 'ada@example.com'),
    );
  }
}

class _ProfileController extends ProfileController {
  @override
  Future<Profile?> build() async => const Profile(
        id: 'user-1',
        displayName: 'Ada Lovelace',
        role: 'admin',
        accountStatus: 'active',
      );
}

class _HttpAvatarProfileController extends ProfileController {
  @override
  Future<Profile?> build() async => const Profile(
        id: 'user-1',
        displayName: 'Ada Lovelace',
        avatarUrl: 'http://example.com/avatar.jpg',
        role: 'user',
        accountStatus: 'active',
      );
}
