import 'package:eden_bible/app/providers/database_providers.dart';
import 'package:eden_bible/app/providers/settings_providers.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:eden_bible/features/bible/presentation/bible_reader_screen.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_providers.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_repository.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_journey_progress.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:eden_bible/features/reading_plans/presentation/active_reading_journey_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
      'journey opens the existing reader, records opening, and confirms completion',
      (tester) async {
    final journey = _journey();
    final planRepository = _MemoryReadingPlanRepository(journey);
    final router = GoRouter(
      initialLocation: '/reading-plans/active',
      routes: [
        GoRoute(
          path: '/reading-plans/active',
          builder: (_, __) => const Scaffold(
            body: ActiveReadingJourneyScreen(),
          ),
        ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => Scaffold(
            body: BibleReaderScreen(
              initialBook: state.uri.queryParameters['book'],
              initialChapter:
                  int.tryParse(state.uri.queryParameters['chapter'] ?? ''),
            ),
          ),
        ),
        GoRoute(
          path: '/reading-plans',
          builder: (_, __) => const Scaffold(body: Text('Reading plans')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readingPlanRepositoryProvider.overrideWithValue(planRepository),
          readingJourneyProgressProvider.overrideWith((ref) async {
            final repository = planRepository;
            final active = await repository.loadActiveJourney();
            if (active == null) return null;
            final openings = await repository.loadChapterOpenings(active.id);
            final completions =
                await repository.loadChapterCompletions(active.id);
            return ReadingJourneyProgress.fromRecords(
              journey: active,
              openings: openings,
              completions: completions,
            );
          }),
          bibleRepositoryProvider
              .overrideWith((ref) => _JourneyBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _JourneyStudyRepository()),
          settingsProvider.overrideWith(_JourneySettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your Reading Journey'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue reading'));
    await tester.tap(find.text('Continue reading'));
    await tester.pumpAndSettle();

    expect(find.text('Chapter 1'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains(
                  'Genesis chapter 1 test text.',
                ),
      ),
      findsOneWidget,
    );
    expect(planRepository.openings.single.journeyId, journey.id);
    expect(planRepository.openings.single.bookOrder, 1);
    expect(planRepository.openings.single.chapterNumber, 1);
    expect(planRepository.completions, isEmpty);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Opened'), findsOneWidget);
    expect(find.text('Today’s reading'), findsOneWidget);

    await tester.ensureVisible(find.text('Mark as completed'));
    await tester.tap(find.text('Mark as completed').first);
    await tester.pumpAndSettle();
    expect(find.text('Mark chapter as completed?'), findsOneWidget);
    await tester.tap(find.text('Mark as completed').last);
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
    expect(planRepository.completions, hasLength(1));
    expect(planRepository.completions.single.chapterNumber, 1);
    expect(planRepository.openings, hasLength(1));
  });
}

ReadingPlanJourney _journey() {
  final today = DateTime.now();
  final startDate = DateTime(today.year, today.month, today.day);
  const firstChapter = ReadingPlanChapter(
    bookId: 'GEN',
    bookOrder: 1,
    bookName: 'Genesis',
    chapterNumber: 1,
    verseCount: 31,
  );
  const secondChapter = ReadingPlanChapter(
    bookId: 'GEN',
    bookOrder: 1,
    bookName: 'Genesis',
    chapterNumber: 2,
    verseCount: 25,
  );
  return ReadingPlanJourney(
    id: 'journey-test',
    userId: 'user-test',
    duration: ReadingPlanDuration.twoMonths,
    arrangement: ReadingArrangement.canonical,
    startDate: startDate,
    expectedCompletionDate: startDate.add(const Duration(days: 1)),
    status: ReadingJourneyStatus.active,
    preferences: const ReadingPlanPreferences(readingAheadEnabled: true),
    days: [
      ReadingDayAssignment(
        dayNumber: 1,
        date: startDate,
        chapters: const [firstChapter],
        estimatedVerses: 31,
      ),
      ReadingDayAssignment(
        dayNumber: 2,
        date: startDate.add(const Duration(days: 1)),
        chapters: const [secondChapter],
        estimatedVerses: 25,
      ),
    ],
    completedChapterCount: 0,
    totalChapters: 2,
  );
}

class _MemoryReadingPlanRepository extends ReadingPlanRepository {
  _MemoryReadingPlanRepository(this.journey)
      : super(UserDatabaseService(), userId: 'user-test');

  final ReadingPlanJourney journey;
  final List<ChapterOpeningRecord> openings = [];
  final List<ChapterCompletionRecord> completions = [];

  @override
  Future<ReadingPlanJourney?> loadActiveJourney() async => journey;

  @override
  Future<List<ChapterOpeningRecord>> loadChapterOpenings(
    String journeyId,
  ) async =>
      openings.where((record) => record.journeyId == journeyId).toList();

  @override
  Future<List<ChapterCompletionRecord>> loadChapterCompletions(
    String journeyId,
  ) async =>
      completions.where((record) => record.journeyId == journeyId).toList();

  @override
  Future<void> recordChapterOpened(ChapterOpeningRecord record) async {
    if (!openings.any(
      (item) =>
          item.journeyId == record.journeyId &&
          item.bookOrder == record.bookOrder &&
          item.chapterNumber == record.chapterNumber,
    )) {
      openings.add(record);
    }
  }

  @override
  Future<void> confirmChapterCompleted(ChapterCompletionRecord record) async {
    if (!completions.any(
      (item) =>
          item.journeyId == record.journeyId &&
          item.bookOrder == record.bookOrder &&
          item.chapterNumber == record.chapterNumber,
    )) {
      completions.add(record);
    }
  }
}

class _JourneyBibleRepository extends BibleRepository {
  _JourneyBibleRepository() : super(EdenDatabaseService());

  @override
  Future<List<BibleLocation>> availableLocations() async => const [
        BibleLocation(book: 'Genesis', chapter: 1),
        BibleLocation(book: 'Genesis', chapter: 2),
      ];

  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async =>
      [
        BibleVerse(
          book: book,
          chapter: chapter,
          verse: 1,
          text: '$book chapter $chapter test text.',
        ),
      ];
}

class _JourneyStudyRepository extends UserStudyRepository {
  _JourneyStudyRepository() : super(UserDatabaseService());

  @override
  Future<ReadingProgress?> latestProgress() async => null;

  @override
  Future<void> saveProgress({
    required BibleLocation location,
    int? verse,
  }) async {}

  @override
  Future<List<UserHighlight>> highlights({
    required String book,
    required int chapter,
  }) async =>
      const [];
}

class _JourneySettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState();
}
