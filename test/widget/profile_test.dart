import 'dart:async';

import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/app/providers/notification_providers.dart';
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
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('signed-out profile provides a clear authentication entry point',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pump();

    expect(find.text('Your Eden profile'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(
        find.text('Sign in to keep your personal study connected across Eden.'),
        findsOneWidget);
    expect(find.text('Eden Learning Center'), findsOneWidget);
  });

  testWidgets('signed-out profile opens Eden Learning Center', (tester) async {
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: ProfileScreen()),
        ),
        GoRoute(
          path: '/learning-center',
          builder: (_, __) =>
              const Scaffold(body: Text('Learning Center destination')),
        ),
        GoRoute(
          path: '/auth/login',
          builder: (_, __) => const Scaffold(body: Text('Sign in')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Eden Learning Center'));
    await tester.pumpAndSettle();

    expect(find.text('Learning Center destination'), findsOneWidget);
  });

  testWidgets('signed-in profile shows account space and real feature links',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider
              .overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(
              const UserStudySummary(
                  progress: null,
                  bookmarkCount: 0,
                  highlightCount: 0,
                  noteCount: 0))),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ada Lovelace'), findsNWidgets(2));
    expect(find.widgetWithText(Chip, 'Active account'), findsOneWidget);
    expect(find.text('Administrator'), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Your Eden'), 300,
        scrollable: find.byType(Scrollable));
    expect(find.text('Your Eden'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Eden Learning Center'),
      300,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Eden Learning Center'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Preferences'), 300,
        scrollable: find.byType(Scrollable));
    expect(find.text('Preferences'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('About Eden'), 300,
        scrollable: find.byType(Scrollable));
    expect(find.text('About Eden'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Sign out'), 300,
        scrollable: find.byType(Scrollable));
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('signed-in profile opens Eden Learning Center', (tester) async {
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: ProfileScreen()),
        ),
        GoRoute(
          path: '/learning-center',
          builder: (_, __) =>
              const Scaffold(body: Text('Learning Center destination')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider
              .overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(
              const UserStudySummary(
                  progress: null,
                  bookmarkCount: 0,
                  highlightCount: 0,
                  noteCount: 0))),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Eden Learning Center'),
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(find.text('Eden Learning Center'));
    await tester.pumpAndSettle();

    expect(find.text('Learning Center destination'), findsOneWidget);
  });

  testWidgets('profile notification badge includes new-book alerts',
      (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider
              .overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(
                const UserStudySummary(
                  progress: null,
                  bookmarkCount: 0,
                  highlightCount: 0,
                  noteCount: 0,
                ),
              )),
          profileUnreadNotificationCountProvider.overrideWithValue(3),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('profileNotificationsTile')),
      300,
      scrollable: find.byType(Scrollable),
    );

    expect(find.text('3 unread notifications'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('3 unread notifications')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('profile remains editable when profile loading fails',
      (tester) async {
    final authenticationRepository = _ProfileActionAuthenticationRepository();
    final profileController = _UnavailableProfileController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith(
            (ref) => AuthenticationStateController(authenticationRepository),
          ),
          profileProvider.overrideWith(() => profileController),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(
                const UserStudySummary(
                  progress: null,
                  bookmarkCount: 0,
                  highlightCount: 0,
                  noteCount: 0,
                ),
              )),
          profileUnreadNotificationCountProvider.overrideWith((ref) => 0),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your Eden profile'), findsOneWidget);
    expect(find.text('ada@example.com'), findsNWidgets(2));
    expect(find.text('Profile details could not be loaded'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Ada Reader');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(profileController.updatedDisplayName, 'Ada Reader');
    expect(find.text('Your Eden profile was updated.'), findsOneWidget);

    await tester.ensureVisible(find.text('Email address'));
    await tester.tap(find.text('Email address'));
    await tester.pumpAndSettle();
    expect(find.text('Edit email address'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'invalid-email');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(authenticationRepository.updatedEmail, isNull);

    await tester.enterText(
      find.byType(TextFormField),
      'new-reader@example.com',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(authenticationRepository.updatedEmail, 'new-reader@example.com');
    expect(find.text('new-reader@example.com'), findsWidgets);

    expect(find.text('Bible study'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Settings'),
      300,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('profile loading is announced and remains visible',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider
              .overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_PendingProfileController.new),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ProfileScreen()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Loading your profile...'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('study summaries and reading progress open their destinations',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: ProfileScreen()),
        ),
        for (final type in [
          'bookmarks',
          'highlights',
          'notes',
        ])
          GoRoute(
            path: '/study/$type',
            builder: (_, __) => Scaffold(body: Text('$type destination')),
          ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => Scaffold(
            body: Text(
              '${state.uri.queryParameters['book']} '
              '${state.uri.queryParameters['chapter']}:'
              '${state.uri.queryParameters['verse']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider
              .overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith(
            (ref) => Future.value(
              UserStudySummary(
                progress: ReadingProgress(
                  book: 'John',
                  chapter: 3,
                  verse: 16,
                  lastOpenedAt: DateTime(2026, 11, 30),
                ),
                bookmarkCount: 2,
                highlightCount: 3,
                noteCount: 4,
              ),
            ),
          ),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tapProfileTile(String label) async {
      final tile = find.text(label);
      await tester.scrollUntilVisible(
        tile,
        280,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }

    await tapProfileTile('Bookmarks');
    expect(find.text('bookmarks destination'), findsOneWidget);

    router.go('/profile');
    await tester.pumpAndSettle();
    await tapProfileTile('Highlights');
    expect(find.text('highlights destination'), findsOneWidget);

    router.go('/profile');
    await tester.pumpAndSettle();
    await tapProfileTile('Notes');
    expect(find.text('notes destination'), findsOneWidget);

    router.go('/profile');
    await tester.pumpAndSettle();
    await tapProfileTile('Continue reading');
    expect(find.text('John 3:16'), findsOneWidget);
  });

  testWidgets('account security actions call the authentication services',
      (tester) async {
    final repository = _ProfileActionAuthenticationRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith(
            (ref) => AuthenticationStateController(repository),
          ),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith(
            (ref) => Future.value(
              const UserStudySummary(
                progress: null,
                bookmarkCount: 0,
                highlightCount: 0,
                noteCount: 0,
              ),
            ),
          ),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ProfileScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Account security'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'New email address'),
      'new-reader@example.com',
    );
    await tester.tap(find.text('Update email'));
    await tester.pumpAndSettle();
    expect(repository.updatedEmail, 'new-reader@example.com');
    expect(find.textContaining('Confirmation may be required'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'New password'),
      'secure-password',
    );
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();
    expect(repository.updatedPassword, 'secure-password');
    expect(find.text('Password updated successfully.'), findsOneWidget);
  });

  testWidgets('profile controls save a name and remove an avatar',
      (tester) async {
    final controller = _ProfileControlsController();
    final container = ProviderContainer(
      overrides: [
        authenticationStateProvider
            .overrideWith((ref) => _AuthenticatedController()),
        profileProvider.overrideWith(() => controller),
        profileStudySummaryProvider.overrideWith(
          (ref) => Future.value(
            const UserStudySummary(
              progress: null,
              bookmarkCount: 0,
              highlightCount: 0,
              noteCount: 0,
            ),
          ),
        ),
        profileUnreadNotificationCountProvider.overrideWithValue(0),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ProfileScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Ada Reader');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.updatedDisplayName, 'Ada Reader');
    expect(find.text('Your Eden profile was updated.'), findsOneWidget);

    await tester.tap(find.byTooltip('Profile photo actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(controller.avatarRemoved, isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Profile photo removed.'), findsOneWidget);
  });

  testWidgets('sign out requires confirmation and calls the auth service',
      (tester) async {
    final repository = _ProfileActionAuthenticationRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith(
            (ref) => AuthenticationStateController(repository),
          ),
          profileProvider.overrideWith(_ProfileController.new),
          profileStudySummaryProvider.overrideWith(
            (ref) => Future.value(
              const UserStudySummary(
                progress: null,
                bookmarkCount: 0,
                highlightCount: 0,
                noteCount: 0,
              ),
            ),
          ),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ProfileScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Sign out of Eden?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.signOutCalls, 0);

    await tester.scrollUntilVisible(
      find.text('Sign out'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.signOutCalls, 1);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('profile identity and sections are exposed to assistive tech',
      (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
        child: ProviderScope(
          overrides: [
            authenticationStateProvider
                .overrideWith((ref) => _AuthenticatedController()),
            profileProvider.overrideWith(_ProfileController.new),
            profileStudySummaryProvider.overrideWith(
              (ref) => Future.value(
                const UserStudySummary(
                  progress: null,
                  bookmarkCount: 0,
                  highlightCount: 0,
                  noteCount: 0,
                ),
              ),
            ),
            profileUnreadNotificationCountProvider.overrideWithValue(0),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ProfileScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Profile identity'), findsOneWidget);
    expect(find.bySemanticsLabel('Change profile photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
      'http avatar URLs fall back instead of rendering as profile images',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider
              .overrideWith((ref) => _AuthenticatedController()),
          profileProvider.overrideWith(_HttpAvatarProfileController.new),
          profileUnreadNotificationCountProvider.overrideWithValue(0),
          profileStudySummaryProvider.overrideWith((ref) => Future.value(
              const UserStudySummary(
                  progress: null,
                  bookmarkCount: 0,
                  highlightCount: 0,
                  noteCount: 0))),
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

class _UnavailableProfileController extends ProfileController {
  String? updatedDisplayName;

  @override
  Future<Profile?> build() async =>
      throw StateError('Profile service unavailable');

  @override
  Future<void> updateDisplayName(String displayName) async {
    updatedDisplayName = displayName;
    state = AsyncData(
      Profile(
        id: 'user-1',
        displayName: displayName,
        role: 'user',
        accountStatus: 'active',
      ),
    );
  }
}

class _PendingProfileController extends ProfileController {
  final pendingProfile = Completer<Profile?>();

  @override
  Future<Profile?> build() => pendingProfile.future;
}

class _ProfileControlsController extends ProfileController {
  String? updatedDisplayName;
  bool avatarRemoved = false;

  @override
  Future<Profile?> build() async => const Profile(
        id: 'user-1',
        displayName: 'Ada Lovelace',
        avatarUrl: 'https://example.com/avatar.jpg',
        role: 'user',
        accountStatus: 'active',
      );

  @override
  Future<void> updateDisplayName(String displayName) async {
    updatedDisplayName = displayName;
  }

  @override
  Future<void> removeAvatar() async {
    avatarRemoved = true;
  }
}

class _ProfileActionAuthenticationRepository
    implements AuthenticationRepository {
  AuthUser _user = const AuthUser(id: 'user-1', email: 'ada@example.com');
  String? updatedEmail;
  String? updatedPassword;
  int signOutCalls = 0;

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser?> signIn({
    required String email,
    required String password,
  }) async =>
      currentUser;

  @override
  Future<AuthUser?> register({
    required String email,
    required String password,
    String? displayName,
  }) async =>
      currentUser;

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }

  @override
  Future<void> updateEmail(String email) async {
    updatedEmail = email;
    _user =
        AuthUser(id: _user.id, email: email, displayName: _user.displayName);
  }

  @override
  Future<void> updatePassword(String password) async {
    updatedPassword = password;
  }
}
