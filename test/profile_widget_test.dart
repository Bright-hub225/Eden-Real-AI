import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/app/providers/notification_providers.dart';
import 'package:eden_bible/app/providers/profile_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/domain/auth_user.dart';
import 'package:eden_bible/features/profile/domain/profile.dart';
import 'package:eden_bible/features/profile/presentation/profile_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';

void main() {
  testWidgets('renders signed-out recovery state', (tester) async {
    await tester.pumpWidget(_testApp(authenticated: false));

    expect(find.text('Your Eden profile'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('renders loaded profile and study overview', (tester) async {
    await tester.pumpWidget(_testApp(authenticated: true));
    await tester.pumpAndSettle();

    expect(find.text('Reader'), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text('Study overview'), 300, scrollable: find.byType(Scrollable));
    expect(find.text('Study overview'), findsOneWidget);
    expect(find.text('Bookmarks'), findsOneWidget);
    expect(find.text('Account security'), findsOneWidget);
  });
}

Widget _testApp({required bool authenticated}) {
  return ProviderScope(
    overrides: [
      authenticationStateProvider.overrideWith((ref) => AuthenticationStateController(_FakeAuthRepository(authenticated))),
      profileProvider.overrideWith(_TestProfileController.new),
      profileStudySummaryProvider.overrideWith((ref) => Future.value(const UserStudySummary(progress: null, bookmarkCount: 2, highlightCount: 3, noteCount: 4))),
      unreadNotificationCountProvider.overrideWith((ref) => 0),
    ],
    child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
  );
}

class _TestProfileController extends ProfileController {
  @override
  Future<Profile?> build() async => const Profile(
        id: 'user-1',
        email: 'reader@example.com',
        displayName: 'Reader',
        role: 'user',
        accountStatus: 'active',
      );
}

class _FakeAuthRepository implements AuthenticationRepository {
  _FakeAuthRepository(this.authenticated);

  final bool authenticated;

  @override
  AuthUser? get currentUser => authenticated ? const AuthUser(id: 'user-1', email: 'reader@example.com') : null;

  @override
  Future<AuthUser?> signIn({required String email, required String password}) async => currentUser;

  @override
  Future<AuthUser?> register({required String email, required String password, String? displayName}) async => currentUser;

  @override
  Future<void> updateEmail(String email) async {}

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> signOut() async {}
}
