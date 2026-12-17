import 'package:eden_bible/app/providers/authentication_providers.dart';
import 'package:eden_bible/features/authentication/data/authentication_repository.dart';
import 'package:eden_bible/features/authentication/domain/auth_user.dart';
import 'package:eden_bible/features/authentication/domain/authentication_state.dart';
import 'package:eden_bible/features/authentication/presentation/authentication_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _SuccessfulAuthenticationRepository implements AuthenticationRepository {
  @override
  AuthUser? get currentUser => null;

  @override
  Future<AuthUser?> signIn({
    required String email,
    required String password,
  }) async =>
      AuthUser(id: 'user-1', email: email);

  @override
  Future<AuthUser?> register({
    required String email,
    required String password,
    String? displayName,
  }) async =>
      AuthUser(id: 'user-1', email: email, displayName: displayName);

  @override
  Future<void> signOut() async {}

  @override
  Future<void> updateEmail(String email) async {}

  @override
  Future<void> updatePassword(String password) async {}
}

class _PendingConfirmationAuthenticationRepository
    extends _SuccessfulAuthenticationRepository {
  @override
  Future<AuthUser?> register({
    required String email,
    required String password,
    String? displayName,
  }) async =>
      null;
}

void main() {
  testWidgets('successful sign-in and registration return to Eden AI',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/eden-ai',
      routes: [
        GoRoute(
          path: '/eden-ai',
          builder: (context, state) => Scaffold(
            body: Column(
              children: [
                const Text('Eden AI chat interface'),
                TextButton(
                  onPressed: () => context.push('/auth/login'),
                  child: const Text('Open sign-in'),
                ),
                TextButton(
                  onPressed: () => context.push('/auth/register'),
                  child: const Text('Open registration'),
                ),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/auth/login',
          builder: (context, state) =>
              const AuthenticationScreen(mode: 'login'),
        ),
        GoRoute(
          path: '/auth/register',
          builder: (context, state) =>
              const AuthenticationScreen(mode: 'register'),
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(
          _SuccessfulAuthenticationRepository(),
        ),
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

    await tester.tap(find.text('Open sign-in'));
    await tester.pumpAndSettle();
    await container
        .read(authenticationStateProvider.notifier)
        .signIn(email: 'reader@example.com', password: 'password');
    await tester.pumpAndSettle();
    expect(find.text('Eden AI chat interface'), findsOneWidget);
    expect(find.byType(AuthenticationScreen), findsNothing);

    await tester.tap(find.text('Open registration'));
    await tester.pumpAndSettle();
    await container.read(authenticationStateProvider.notifier).register(
          email: 'reader@example.com',
          password: 'password',
          displayName: 'Reader',
        );
    await tester.pumpAndSettle();
    expect(find.text('Eden AI chat interface'), findsOneWidget);
    expect(find.byType(AuthenticationScreen), findsNothing);
  });

  testWidgets(
      'returning after email confirmation replaces registration with sign-in',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/eden-ai',
      routes: [
        GoRoute(
          path: '/eden-ai',
          builder: (context, state) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/auth/register'),
              child: const Text('Open registration'),
            ),
          ),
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
        authenticationRepositoryProvider.overrideWithValue(
          _PendingConfirmationAuthenticationRepository(),
        ),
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
    await tester.tap(find.text('Open registration'));
    await tester.pumpAndSettle();

    await container.read(authenticationStateProvider.notifier).register(
          email: 'reader@example.com',
          password: 'password',
          displayName: 'Reader',
        );
    await tester.pumpAndSettle();
    expect(find.text('Create an Eden account'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('Sign in to Eden'), findsOneWidget);
    expect(find.text('Create an Eden account'), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, '/auth/login');
    expect(router.canPop(), isFalse);
  });

  test('registration without an active session requests email confirmation',
      () async {
    final repository = _PendingConfirmationAuthenticationRepository();
    final container = ProviderContainer(
      overrides: [
        authenticationRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authenticationStateProvider.notifier).register(
          email: 'reader@example.com',
          password: 'password',
          displayName: 'Reader',
        );

    final state = container.read(authenticationStateProvider);
    expect(state.status, AuthenticationStatus.unauthenticated);
    expect(state.message, contains('Check your email to confirm your account'));
    expect(state.requiresEmailConfirmation, isTrue);
  });
}
