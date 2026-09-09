import 'package:go_router/go_router.dart';

import '../features/eden_ai/presentation/eden_ai_screen.dart';
import '../features/bible/presentation/bible_reader_screen.dart';
import '../features/bible/presentation/bible_search_screen.dart';
import '../features/bible/presentation/deep_research_screen.dart';
import '../features/bible/presentation/scripture_explorer_screen.dart';
import '../features/authentication/presentation/authentication_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'navigation/eden_shell.dart';

final edenRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    ShellRoute(
      builder: (context, state, child) => EdenShell(child: child),
      routes: [
        GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/bible', builder: (_, __) => const BibleReaderScreen()),
        GoRoute(path: '/bible/search', builder: (_, __) => const BibleSearchScreen()),
        GoRoute(path: '/bible/research', builder: (_, __) => const DeepResearchScreen()),
        GoRoute(path: '/bible/explorer', builder: (_, state) => ScriptureExplorerScreen(
          book: state.uri.queryParameters['book'] ?? '',
          chapter: int.tryParse(state.uri.queryParameters['chapter'] ?? '') ?? 0,
          verse: int.tryParse(state.uri.queryParameters['verse'] ?? '') ?? 0,
        )),
        GoRoute(path: '/eden-ai', builder: (_, state) => EdenAiScreen(contextLabel: state.uri.queryParameters['context'], conversationId: state.uri.queryParameters['conversation'])),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      ],
    ),
    GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
    GoRoute(path: '/auth/login', builder: (_, __) => const AuthenticationScreen(mode: 'login')),
    GoRoute(path: '/auth/register', builder: (_, __) => const AuthenticationScreen(mode: 'register')),
  ],
);

