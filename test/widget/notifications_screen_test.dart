import 'dart:async';

import 'package:eden_bible/app/providers/notification_providers.dart';
import 'package:eden_bible/app/providers/profile_providers.dart';
import 'package:eden_bible/app/providers/learning_center_providers.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book_notification.dart';
import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/domain/auth_user.dart';
import 'package:eden_bible/features/notifications/data/notification_repository.dart';
import 'package:eden_bible/features/notifications/domain/notification.dart';
import 'package:eden_bible/features/notifications/presentation/notifications_screen.dart';
import 'package:eden_bible/features/settings/application/settings_controller.dart';
import 'package:eden_bible/features/settings/domain/settings_state.dart';
import 'package:eden_bible/features/profile/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/learning_center_fixtures.dart';

void main() {
  testWidgets('administrators can compose an all-users notification',
      (tester) async {
    _FakeNotificationsController.broadcasts.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsProvider.overrideWith(_FakeNotificationsController.new),
          learningBookNotificationsProvider
              .overrideWith(_FakeLearningBookNotificationsController.new),
          settingsProvider.overrideWith(_FakeSettingsController.new),
          profileProvider.overrideWith(
            () => _FakeProfileController(
              const Profile(
                id: 'admin-1',
                role: 'admin',
                accountStatus: 'active',
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Send notification to all users'), findsOneWidget);
    await tester.tap(find.byTooltip('Send notification to all users'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('notificationTitleField')),
      'Service update',
    );
    await tester.enterText(
      find.byKey(const ValueKey('notificationMessageField')),
      'The Bible study service will be available shortly.',
    );
    await tester.tap(find.byKey(const ValueKey('submitBroadcastNotification')));
    await tester.pumpAndSettle();

    expect(_FakeNotificationsController.broadcasts, [
      (
        'Service update',
        'The Bible study service will be available shortly.',
      ),
    ]);
    expect(find.text('Notification sent to 3 users.'), findsOneWidget);
  });

  testWidgets('non-administrators cannot see the broadcast action',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsProvider.overrideWith(_FakeNotificationsController.new),
          learningBookNotificationsProvider
              .overrideWith(_FakeLearningBookNotificationsController.new),
          settingsProvider.overrideWith(_FakeSettingsController.new),
          profileProvider.overrideWith(
            () => _FakeProfileController(
              const Profile(
                id: 'user-1',
                role: 'user',
                accountStatus: 'active',
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Send notification to all users'), findsNothing);
  });

  testWidgets('users receive notification updates while the screen is open',
      (tester) async {
    final source = _FakeNotificationDataSource();
    addTearDown(source.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith(
            (ref) => AuthenticationStateController(_AuthenticatedTestUser()),
          ),
          notificationRepositoryProvider.overrideWithValue(source),
          learningBookNotificationsProvider
              .overrideWith(_FakeLearningBookNotificationsController.new),
          settingsProvider.overrideWith(_FakeSettingsController.new),
          profileProvider.overrideWith(
            () => _FakeProfileController(null),
          ),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pump();

    final notification = EdenNotification(
      id: 'notice-1',
      title: 'Service update',
      message: 'A new study resource is available.',
      isRead: false,
      createdAt: DateTime.utc(2026, 11, 30),
    );
    source.notifications.add([notification]);
    await tester.pump();
    await tester.pump();

    expect(find.text('Service update'), findsOneWidget);
    expect(
      find.textContaining('A new study resource is available.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Read all'))
          .onPressed,
      isNotNull,
    );

    source.notifications.add([
      EdenNotification(
        id: notification.id,
        title: notification.title,
        message: notification.message,
        isRead: true,
        createdAt: notification.createdAt,
      ),
    ]);
    await tester.pump();

    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Read all'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('notifications remain available when realtime updates fail',
      (tester) async {
    final source = _FakeNotificationDataSource(
      initialNotifications: [
        EdenNotification(
          id: 'notice-1',
          title: 'Service update',
          message: 'A new study resource is available.',
          isRead: false,
          createdAt: DateTime.utc(2026, 11, 30),
        ),
      ],
      failOnWatch: true,
    );
    addTearDown(source.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationStateProvider.overrideWith(
            (ref) => AuthenticationStateController(_AuthenticatedTestUser()),
          ),
          notificationRepositoryProvider.overrideWithValue(source),
          learningBookNotificationsProvider
              .overrideWith(_FakeLearningBookNotificationsController.new),
          settingsProvider.overrideWith(_FakeSettingsController.new),
          profileProvider.overrideWith(
            () => _FakeProfileController(null),
          ),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Service update'), findsOneWidget);
    expect(find.text('Notifications could not be loaded.'), findsNothing);
  });

  testWidgets('Learning Center notification marks read and opens book details',
      (tester) async {
    final book = learningBookFixture(id: 84, title: 'The Book of Wisdom');
    _FakeLearningBookNotificationsController.items = [
      LearningBookNotification(
        book: book,
        createdAt: DateTime.utc(2026, 12, 1),
        isRead: false,
      ),
    ];
    final router = GoRouter(
      initialLocation: '/notifications',
      routes: [
        GoRoute(
          path: '/notifications',
          builder: (_, __) => const NotificationsScreen(),
        ),
        GoRoute(
          path: '/learning-center/books/:id',
          builder: (_, state) => Scaffold(
            body: Text('Book ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(() => _FakeLearningBookNotificationsController.items = []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsProvider.overrideWith(_FakeNotificationsController.new),
          learningBookNotificationsProvider
              .overrideWith(_FakeLearningBookNotificationsController.new),
          settingsProvider.overrideWith(_FakeSettingsController.new),
          profileUnreadNotificationCountProvider.overrideWithValue(1),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('The Book of Wisdom'), findsOneWidget);
    await tester.tap(find.text('The Book of Wisdom'));
    await tester.pumpAndSettle();

    expect(find.text('Book 84'), findsOneWidget);
    expect(
      _FakeLearningBookNotificationsController.markedRead,
      contains(84),
    );
  });

  testWidgets('refresh checks for newly uploaded Learning Center books',
      (tester) async {
    _FakeLearningBookNotificationsController.items = [];
    var catalogueRefreshes = 0;
    final book = learningBookFixture(id: 91, title: 'Newly uploaded study');
    addTearDown(() => _FakeLearningBookNotificationsController.items = []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsProvider.overrideWith(_FakeNotificationsController.new),
          learningBookNotificationsProvider
              .overrideWith(_FakeLearningBookNotificationsController.new),
          learningCatalogueProvider.overrideWith((ref, query) async {
            catalogueRefreshes++;
            _FakeLearningBookNotificationsController.items = [
              LearningBookNotification(
                book: book,
                createdAt: DateTime.utc(2026, 12, 21),
                isRead: false,
              ),
            ];
            return learningCatalogueFixture(books: [book]);
          }),
          settingsProvider.overrideWith(_FakeSettingsController.new),
          profileProvider.overrideWith(
            () => _FakeProfileController(null),
          ),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Newly uploaded study'), findsNothing);
    await tester.tap(find.byTooltip('Refresh notifications'));
    await tester.pumpAndSettle();

    expect(catalogueRefreshes, 1);
    expect(find.text('Newly uploaded study'), findsOneWidget);
  });
}

class _FakeNotificationsController extends NotificationsController {
  static final broadcasts = <(String, String)>[];

  @override
  Future<List<EdenNotification>> build() async => const [];

  @override
  Future<int> broadcastNotification({
    required String title,
    required String message,
  }) async {
    broadcasts.add((title, message));
    return 3;
  }
}

class _FakeLearningBookNotificationsController
    extends LearningBookNotificationsController {
  static List<LearningBookNotification> items = [];
  static final markedRead = <int>[];

  @override
  Future<List<LearningBookNotification>> build() async => items;

  @override
  Future<void> markRead(int bookId) async {
    markedRead.add(bookId);
    state = AsyncData([
      for (final item in state.valueOrNull ?? items)
        LearningBookNotification(
          book: item.book,
          createdAt: item.createdAt,
          isRead: item.isRead || item.book.id == bookId,
        ),
    ]);
  }
}

class _FakeSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState();
}

class _FakeProfileController extends ProfileController {
  _FakeProfileController(this.profile);

  final Profile? profile;

  @override
  Future<Profile?> build() async => profile;
}

class _FakeNotificationDataSource implements NotificationDataSource {
  _FakeNotificationDataSource({
    this.initialNotifications = const [],
    this.failOnWatch = false,
  });

  final List<EdenNotification> initialNotifications;
  final bool failOnWatch;
  final notifications =
      StreamController<List<EdenNotification>>.broadcast(sync: true);

  @override
  Future<List<EdenNotification>> load() async => initialNotifications;

  @override
  Stream<List<EdenNotification>> watch(String userId) => failOnWatch
      ? Stream<List<EdenNotification>>.error(
          StateError('Realtime is unavailable.'),
        )
      : notifications.stream;

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> markAllRead() async {}

  @override
  Future<int> broadcastNotification({
    required String title,
    required String message,
  }) async =>
      0;

  Future<void> dispose() => notifications.close();
}

class _AuthenticatedTestUser implements AuthenticationRepository {
  @override
  AuthUser? get currentUser => const AuthUser(id: 'user-1', email: 'user@test');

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
  Future<void> updateEmail(String email) async {}

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> signOut() async {}
}
