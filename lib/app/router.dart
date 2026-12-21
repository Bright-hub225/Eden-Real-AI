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
import '../features/settings/presentation/contact_screen.dart';
import '../features/study/data/user_study_repository.dart';
import '../features/study/presentation/user_study_records_screen.dart';
import '../features/reading_plans/domain/reading_plan_models.dart';
import '../features/reading_plans/presentation/active_reading_journey_screen.dart';
import '../features/reading_plans/presentation/reading_plan_preview_screen.dart';
import '../features/reading_plans/presentation/reading_plans_screen.dart';
import '../features/reading_plans/presentation/reading_journey_history_screen.dart';
import '../features/learning_center/presentation/learning_center_screen.dart';
import '../features/learning_center/presentation/learning_book_catalogue_screen.dart';
import '../features/learning_center/presentation/learning_book_details_screen.dart';
import '../features/learning_center/presentation/learning_book_search_screen.dart';
import '../features/learning_center/presentation/downloaded_books_screen.dart';
import '../features/learning_center/presentation/downloaded_book_details_screen.dart';
import '../features/learning_center/presentation/downloaded_book_pdf_reader_screen.dart';
import '../features/learning_center/presentation/learning_center_storage_screen.dart';
import 'navigation/eden_shell.dart';

final edenRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    ShellRoute(
      builder: (context, state, child) => EdenShell(child: child),
      routes: [
        GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        GoRoute(
          path: '/reading-plans',
          builder: (_, __) => const ReadingPlansScreen(),
        ),
        GoRoute(
          path: '/reading-plans/preview',
          builder: (_, state) {
            final duration = ReadingPlanDuration.values
                .where((item) =>
                    item.name == state.uri.queryParameters['duration'])
                .firstOrNull;
            final arrangement = ReadingArrangement.values
                .where((item) =>
                    item.name == state.uri.queryParameters['arrangement'])
                .firstOrNull;
            if (duration == null || arrangement == null) {
              return const InvalidReadingPlanRouteScreen();
            }
            return ReadingPlanPreviewScreen(
              duration: duration,
              arrangement: arrangement,
            );
          },
        ),
        GoRoute(
          path: '/reading-plans/active',
          builder: (_, __) => const ActiveReadingJourneyScreen(),
        ),
        GoRoute(
          path: '/reading-plans/history',
          builder: (_, __) => const ReadingJourneyHistoryScreen(),
        ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => BibleReaderScreen(
            initialBook: state.uri.queryParameters['book'],
            initialChapter:
                int.tryParse(state.uri.queryParameters['chapter'] ?? ''),
            initialVerse:
                int.tryParse(state.uri.queryParameters['verse'] ?? ''),
            initialEndVerse:
                int.tryParse(state.uri.queryParameters['endVerse'] ?? ''),
            initialTranslation: state.uri.queryParameters['translation'],
          ),
        ),
        GoRoute(
            path: '/bible/search',
            builder: (_, __) => const BibleSearchScreen()),
        GoRoute(
            path: '/bible/research',
            builder: (_, __) => const DeepResearchScreen()),
        GoRoute(
          path: '/bible/research/tool',
          builder: (_, state) => DeepResearchScreen(
            category: state.uri.queryParameters['category'],
          ),
        ),
        GoRoute(
            path: '/bible/explorer',
            builder: (_, state) => ScriptureExplorerScreen(
                  book: state.uri.queryParameters['book'] ?? '',
                  chapter: int.tryParse(
                          state.uri.queryParameters['chapter'] ?? '') ??
                      0,
                  verse:
                      int.tryParse(state.uri.queryParameters['verse'] ?? '') ??
                          0,
                  translation: state.uri.queryParameters['translation'],
                )),
        GoRoute(
            path: '/eden-ai',
            builder: (_, state) => EdenAiScreen(
                contextLabel: state.uri.queryParameters['context'],
                passageContext: state.uri.queryParameters['passageContext'],
                passageTranslation:
                    state.uri.queryParameters['passageTranslation'],
                conversationId: state.uri.queryParameters['conversation'],
                autoThemeAnalysis:
                    state.uri.queryParameters['autoThemeAnalysis'] == 'true')),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
        GoRoute(
          path: '/learning-center',
          builder: (_, __) => const EdenLearningCenterScreen(),
        ),
        GoRoute(
          path: '/learning-center/catalogue',
          builder: (_, __) => const LearningBookCatalogueScreen(),
        ),
        GoRoute(
          path: '/learning-center/search',
          builder: (_, __) => const LearningBookSearchScreen(),
        ),
        GoRoute(
          path: '/learning-center/books/:id',
          builder: (_, state) {
            final id = int.tryParse(state.pathParameters['id'] ?? '');
            return id == null || id < 1
                ? const InvalidLearningBookRouteScreen()
                : LearningBookDetailsScreen(bookId: id);
          },
        ),
        GoRoute(
          path: '/learning-center/reader/:id',
          builder: (_, state) {
            final id = int.tryParse(state.pathParameters['id'] ?? '');
            return id == null || id < 1
                ? const InvalidLearningBookRouteScreen()
                : DownloadedBookPdfReaderScreen(bookId: id);
          },
        ),
        GoRoute(
          path: '/learning-center/downloads',
          builder: (_, __) => const DownloadedBooksScreen(),
        ),
        GoRoute(
          path: '/learning-center/downloads/:id',
          builder: (_, state) {
            final id = int.tryParse(state.pathParameters['id'] ?? '');
            return id == null || id < 1
                ? const InvalidLearningBookRouteScreen()
                : DownloadedBookDetailsScreen(bookId: id);
          },
        ),
        GoRoute(
          path: '/learning-center/storage',
          builder: (_, __) => const LearningCenterStorageScreen(),
        ),
        GoRoute(
          path: '/study/bookmarks',
          builder: (_, __) => const UserStudyRecordsScreen(
            type: UserStudyRecordType.bookmark,
          ),
        ),
        GoRoute(
          path: '/study/highlights',
          builder: (_, __) => const UserStudyRecordsScreen(
            type: UserStudyRecordType.highlight,
          ),
        ),
        GoRoute(
          path: '/study/notes',
          builder: (_, __) => const UserStudyRecordsScreen(
            type: UserStudyRecordType.note,
          ),
        ),
      ],
    ),
    GoRoute(
        path: '/notifications',
        builder: (_, __) => const NotificationsScreen()),
    GoRoute(path: '/contact', builder: (_, __) => const ContactScreen()),
    GoRoute(
        path: '/auth/login',
        builder: (_, __) => const AuthenticationScreen(mode: 'login')),
    GoRoute(
        path: '/auth/register',
        builder: (_, __) => const AuthenticationScreen(mode: 'register')),
  ],
);
