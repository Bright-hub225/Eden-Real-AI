import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/domain/auth_user.dart';
import 'package:eden_bible/features/authentication/presentation/authentication_screen.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _SwitchableAuthenticationRepository implements AuthenticationRepository {
  _SwitchableAuthenticationRepository(this._currentUser);

  AuthUser? _currentUser;

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Future<AuthUser?> signIn({
    required String email,
    required String password,
  }) async {
    _currentUser = AuthUser(id: email, email: email);
    return _currentUser;
  }

  @override
  Future<AuthUser?> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _currentUser = AuthUser(id: email, email: email, displayName: displayName);
    return _currentUser;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
  }

  @override
  Future<void> updateEmail(String email) async {}

  @override
  Future<void> updatePassword(String password) async {}
}

void main() {
  testWidgets(
      'Eden AI account gate scales for mobile and allows account switching',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _SwitchableAuthenticationRepository(
      const AuthUser(id: 'user-a', email: 'reader-a@example.com'),
    );
    final router = GoRouter(
      initialLocation: '/eden-ai',
      routes: [
        GoRoute(
          path: '/eden-ai',
          builder: (_, __) => const EdenAiScreen(),
        ),
        GoRoute(
          path: '/auth/login',
          builder: (_, __) => const AuthenticationScreen(mode: 'login'),
        ),
        GoRoute(
          path: '/auth/register',
          builder: (_, __) => const AuthenticationScreen(mode: 'register'),
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await _logOut(tester);
    expect(find.text('Eden AI requires an account'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.text('Eden AI requires an account'))
          .style
          ?.fontSize,
      18,
    );

    tester.view.physicalSize = const Size(800, 1200);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.text('Eden AI requires an account'))
          .style
          ?.fontSize,
      20,
    );
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    await _logIn(tester, container, 'reader-b@example.com');
    expect(find.text('Logged in as reader-b@example.com'), findsOneWidget);

    await _logOut(tester);
    expect(find.text('Eden AI requires an account'), findsOneWidget);

    await _logIn(tester, container, 'reader-c@example.com');
    expect(find.text('Logged in as reader-c@example.com'), findsOneWidget);
  });
}

Future<void> _logOut(WidgetTester tester) async {
  await tester.tap(find.text('Log out'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
  await tester.pumpAndSettle();
}

Future<void> _logIn(
  WidgetTester tester,
  ProviderContainer container,
  String email,
) async {
  await tester.tap(find.text('Log in'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), email);
  await tester.enterText(find.byType(TextField).at(1), 'password');
  await container.read(authenticationStateProvider.notifier).signIn(
        email: email,
        password: 'password',
      );
  await tester.pumpAndSettle();
}
