import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/home/presentation/home_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:eden_bible/features/study/presentation/user_study_records_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _MemoryStudyRepository extends UserStudyRepository {
  _MemoryStudyRepository()
      : _records = [
          UserStudyRecord(
            id: 1,
            type: UserStudyRecordType.bookmark,
            book: 'John',
            chapter: 3,
            verse: 16,
            recordedAt: DateTime(2026, 5, 4),
          ),
          UserStudyRecord(
            id: 2,
            type: UserStudyRecordType.bookmark,
            book: 'Romans',
            chapter: 8,
            verse: 28,
            recordedAt: DateTime(2026, 5, 5),
          ),
        ],
        super(UserDatabaseService());

  final List<UserStudyRecord> _records;

  @override
  Future<List<UserStudyRecord>> records({
    required UserStudyRecordType type,
    String? query,
    DateTime? fromDate,
    DateTime? throughDate,
  }) async {
    final normalizedQuery = query?.trim().toLowerCase() ?? '';
    return _records.where((record) {
      final matchesQuery = normalizedQuery.isEmpty ||
          '${record.book} ${record.chapter}:${record.verse}'
              .toLowerCase()
              .contains(normalizedQuery);
      final matchesFromDate =
          fromDate == null || !record.recordedAt.isBefore(fromDate);
      final matchesThroughDate =
          throughDate == null || !record.recordedAt.isAfter(throughDate);
      return record.type == type &&
          matchesQuery &&
          matchesFromDate &&
          matchesThroughDate;
    }).toList();
  }
}

void main() {
  testWidgets('home bookmark count opens dated searchable verse records',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: HomeScreen()),
        ),
        GoRoute(
          path: '/study/bookmarks',
          builder: (_, __) => const Scaffold(
            body: UserStudyRecordsScreen(type: UserStudyRecordType.bookmark),
          ),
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
          userStudyRepositoryProvider
              .overrideWithValue(_MemoryStudyRepository()),
          homeDashboardProvider.overrideWith(
            (ref) async => HomeDashboardData(
              dailyVerse: null,
              studySummary: const UserStudySummary(
                progress: null,
                bookmarkCount: 2,
                highlightCount: 0,
                noteCount: 0,
              ),
              isOffline: true,
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final bookmarksLabel = find.text('Bookmarks');
    await tester.scrollUntilVisible(
      bookmarksLabel,
      250,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
      maxScrolls: 10,
    );
    await tester.tap(bookmarksLabel);
    await tester.pumpAndSettle();

    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('Romans 8:28'), findsOneWidget);
    expect(find.textContaining('Saved ·'), findsNWidgets(2));
    expect(find.text('Filter by date'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Romans');
    await tester.pumpAndSettle();
    expect(find.text('Romans 8:28'), findsOneWidget);
    expect(find.text('John 3:16'), findsNothing);

    await tester.tap(find.text('Romans 8:28'));
    await tester.pumpAndSettle();
    expect(find.text('Romans 8:28'), findsOneWidget);
  });
}
