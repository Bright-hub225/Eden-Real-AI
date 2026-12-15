import 'package:eden_bible/app/app.dart';
import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/app/navigation/eden_shell.dart';
import 'package:eden_bible/app/providers/notification_providers.dart';
import 'package:eden_bible/app/providers/settings_providers.dart';
import 'package:eden_bible/app/providers/learning_center_providers.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_center_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';

ProviderScope _testScope() => ProviderScope(overrides: [
      homeDashboardProvider.overrideWith((ref) async => const HomeDashboardData(
          dailyVerse: null,
          studySummary: UserStudySummary(
              progress: null,
              bookmarkCount: 0,
              highlightCount: 0,
              noteCount: 0),
          isOffline: true)),
    ], child: const EdenApp());

void main() {
  testWidgets('Bible app bar opens search and toggles dark mode',
      (tester) async {
    _AppBarSettingsController.savedThemeModes.clear();
    final router = GoRouter(
      initialLocation: '/bible',
      routes: [
        ShellRoute(
          builder: (context, state, child) => EdenShell(child: child),
          routes: [
            GoRoute(
              path: '/bible',
              builder: (_, __) => const Scaffold(body: Text('Bible view')),
            ),
            GoRoute(
              path: '/bible/search',
              builder: (_, __) => const Scaffold(body: Text('Search view')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          unreadNotificationCountProvider.overrideWithValue(0),
          settingsProvider.overrideWith(_AppBarSettingsController.new),
        ],
        child: _AppBarHarness(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Search Scripture'), findsOneWidget);
    expect(find.byTooltip('Switch to dark mode'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);

    await tester.tap(find.byTooltip('Switch to dark mode'));
    await tester.pumpAndSettle();
    expect(_AppBarSettingsController.savedThemeModes, [ThemeMode.dark]);
    expect(find.byTooltip('Switch to light mode'), findsOneWidget);

    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();
    expect(find.text('Search view'), findsOneWidget);
  });

  testWidgets('Eden shell switches navigation modes on rotation',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testScope());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
  });

  testWidgets('Eden shell exposes five primary destinations', (tester) async {
    await tester.pumpWidget(_testScope());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Bible'), findsOneWidget);
    expect(find.byTooltip('Eden AI'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);
  });

  testWidgets('Learning Center opens inside the existing shell',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/learning-center',
      routes: [
        ShellRoute(
          builder: (context, state, child) => EdenShell(child: child),
          routes: [
            GoRoute(
              path: '/learning-center',
              builder: (_, __) => const EdenLearningCenterScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          unreadNotificationCountProvider.overrideWithValue(0),
          learningCatalogueProvider.overrideWith(
            (ref, query) async => LearningCatalogueResult(
              books: const [],
              categories: const [],
              pagination: const LearningPagination(
                page: 1,
                perPage: 20,
                total: 0,
                totalPages: 0,
              ),
              schemaVersion: '1.0',
              refreshedAt: DateTime.utc(2025, 1, 1),
              source: LearningCatalogueSource.live,
              isStale: false,
            ),
          ),
          learningFeaturedCatalogueProvider.overrideWith(
            (ref) async => LearningCatalogueResult(
              books: const [],
              categories: const [],
              pagination: const LearningPagination(
                page: 1,
                perPage: 5,
                total: 0,
                totalPages: 0,
              ),
              schemaVersion: '1.0',
              refreshedAt: DateTime.utc(2025, 1, 1),
              source: LearningCatalogueSource.live,
              isStale: false,
            ),
          ),
          downloadedBooksProvider.overrideWith((ref) async => const []),
        ],
        child: _AppBarHarness(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Eden Learning Center'), findsOneWidget);
    expect(find.text('Available books'), findsOneWidget);
    expect(find.text('No books are currently available in the catalogue.'),
        findsOneWidget);
  });

  testWidgets('Eden AI opens its authentication gate', (tester) async {
    await tester.pumpWidget(_testScope());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eden AI'));
    await tester.pumpAndSettle();

    expect(find.text('Eden AI requires an account'), findsOneWidget);
    expect(find.text('Create an Eden account'), findsOneWidget);
  });
}

class _AppBarSettingsController extends SettingsController {
  static final savedThemeModes = <ThemeMode>[];

  @override
  Future<SettingsState> build() async => const SettingsState();

  @override
  Future<void> setThemeMode(ThemeMode value) async {
    savedThemeModes.add(value);
    state = AsyncData(SettingsState(themeMode: value));
  }
}

class _AppBarHarness extends ConsumerWidget {
  const _AppBarHarness({required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    return MaterialApp.router(
      theme: EdenTheme.light,
      darkTheme: EdenTheme.dark,
      themeMode: settings?.themeMode ?? ThemeMode.system,
      routerConfig: router,
    );
  }
}
