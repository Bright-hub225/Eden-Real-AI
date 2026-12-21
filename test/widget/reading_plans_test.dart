import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_search_repository.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_providers.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_repository.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_schedule_service.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_journey_progress.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_schedule_engine.dart';
import 'package:eden_bible/features/reading_plans/presentation/reading_journey_home_card.dart';
import 'package:eden_bible/features/reading_plans/presentation/reading_plan_preview_screen.dart';
import 'package:eden_bible/features/reading_plans/presentation/reading_plans_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('reading plan selections use dark-theme foreground colors',
      (tester) async {
    final theme = EdenTheme.dark;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeReadingJourneyProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: EdenTheme.light,
          darkTheme: theme,
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: ReadingPlansScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.text('Bible Reading Plans'))).brightness,
      Brightness.dark,
    );
    final selectedTitle = tester.widget<Text>(find.text('1 Year'));
    expect(selectedTitle.style?.color, theme.colorScheme.primary);
    expect(
      find.ancestor(
        of: find.text('1 Year'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material &&
              widget.color == theme.colorScheme.primaryContainer,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Home introduces reading plans when no journey is active',
      (tester) async {
    final router = _testRouter(const ReadingJourneyHomeCard());
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readingJourneyProgressProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bible Reading Journey'), findsOneWidget);
    expect(
      find.text('Your journey through the Bible starts here.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Choose a reading plan that fits your schedule and discover the '
        'entire Bible at your own pace.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Bible Reading Journey'));
    await tester.pumpAndSettle();
    expect(find.text('Reading plans route'), findsOneWidget);
  });

  testWidgets('Home shows persisted journey progress and opens its dashboard',
      (tester) async {
    final journey = _activeJourney();
    final router = _testRouter(const ReadingJourneyHomeCard());
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readingJourneyProgressProvider.overrideWith(
            (ref) async => _activeProgress(journey),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 Months · Balanced'), findsOneWidget);
    expect(
      find.text('50% · 1 of 2 chapters completed · 1 remaining'),
      findsOneWidget,
    );
    expect(find.text('Day 1 of 2 · 2 Months'), findsOneWidget);
    expect(find.text('Today’s reading is complete'), findsOneWidget);

    await tester.tap(find.text('Continue Reading'));
    await tester.pumpAndSettle();
    expect(find.text('Active journey route'), findsOneWidget);
  });

  testWidgets('duration and arrangement options are independently selectable',
      (tester) async {
    final router = _testRouter(const ReadingPlansScreen());
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeReadingJourneyProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('2 Months'));
    await tester.tap(find.text('2 Months'));
    await tester.pump();
    expect(find.text('2 Months'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Chronological'), findsOneWidget);
    await tester.tap(find.text('Chronological').first);
    await tester.pump();
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
    expect(
      find.text(
        'Chronological selection is available, but a verified chapter-order '
        'source is not included yet. No schedule will be invented.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('preview shows generated readings and activates configured plan',
      (tester) async {
    final repository = _TestReadingPlanRepository();
    final scheduleService = _TestReadingPlanScheduleService();
    final router = _testRouter(
      const ReadingPlanPreviewScreen(
        duration: ReadingPlanDuration.twoMonths,
        arrangement: ReadingArrangement.canonical,
      ),
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeReadingJourneyProvider.overrideWith((ref) async => null),
          readingPlanPreviewProvider.overrideWith((ref, request) async {
            return const ReadingScheduleEngine().generate(
              duration: request.duration,
              arrangement: request.arrangement,
              startDate: request.startDate,
              canonicalChapters: _testCatalog(),
            );
          }),
          readingPlanScheduleServiceProvider.overrideWithValue(scheduleService),
          readingPlanRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review Your Journey'), findsOneWidget);
    expect(find.text('Total chapters'), findsOneWidget);
    expect(find.text('1,189'), findsOneWidget);
    await tester.tap(find.text('Daily reminder'));
    await tester.pump();

    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.text('First Seven Days'), findsOneWidget);
    expect(find.textContaining('Book 1 1'), findsWidgets);

    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start My Reading Journey'));
    await tester.tap(find.text('Start My Reading Journey'));
    await tester.pumpAndSettle();
    expect(find.text('Start this reading journey?'), findsOneWidget);
    await tester.tap(find.text('Start journey'));
    await tester.pumpAndSettle();

    expect(scheduleService.wasValidated, isTrue);
    expect(repository.activatedConfiguration, isNotNull);
    expect(
      repository.activatedConfiguration!.preferences.dailyReminderEnabled,
      isTrue,
    );
    expect(find.text('Active journey route'), findsOneWidget);
  });
}

GoRouter _testRouter(Widget home) => GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, __) => Scaffold(body: home),
        ),
        GoRoute(
          path: '/reading-plans',
          builder: (_, __) => const Scaffold(
            body: Center(child: Text('Reading plans route')),
          ),
        ),
        GoRoute(
          path: '/reading-plans/active',
          builder: (_, __) => const Scaffold(
            body: Center(child: Text('Active journey route')),
          ),
        ),
      ],
    );

ReadingPlanJourney _activeJourney() {
  final today = DateTime.now();
  final startDate = DateTime(today.year, today.month, today.day);
  final chapters = const [
    ReadingPlanChapter(
      bookId: '1',
      bookOrder: 1,
      bookName: 'Genesis',
      chapterNumber: 1,
      verseCount: 31,
    ),
  ];
  return ReadingPlanJourney(
    id: 'journey-1',
    userId: 'user-1',
    duration: ReadingPlanDuration.twoMonths,
    arrangement: ReadingArrangement.balanced,
    startDate: startDate,
    expectedCompletionDate: DateTime(today.year, today.month + 2, today.day),
    status: ReadingJourneyStatus.active,
    preferences: const ReadingPlanPreferences(),
    days: [
      ReadingDayAssignment(
        dayNumber: 1,
        date: startDate,
        chapters: chapters,
        estimatedVerses: 31,
      ),
      ReadingDayAssignment(
        dayNumber: 2,
        date: startDate.add(const Duration(days: 1)),
        chapters: const [
          ReadingPlanChapter(
            bookId: '1',
            bookOrder: 1,
            bookName: 'Genesis',
            chapterNumber: 2,
            verseCount: 25,
          ),
        ],
        estimatedVerses: 31,
      ),
    ],
    completedChapterCount: 1,
    totalChapters: 2,
  );
}

ReadingJourneyProgress _activeProgress(ReadingPlanJourney journey) =>
    ReadingJourneyProgress.fromRecords(
      journey: journey,
      openings: const [],
      completions: [
        ChapterCompletionRecord(
          journeyId: journey.id,
          bookOrder: 1,
          chapterNumber: 1,
          completedAt: DateTime.now(),
        ),
      ],
    );

List<ReadingPlanChapter> _testCatalog() => [
      for (var bookOrder = 1; bookOrder <= 66; bookOrder++)
        for (var chapter = 1; chapter <= (bookOrder == 1 ? 19 : 18); chapter++)
          ReadingPlanChapter(
            bookId: 'book-$bookOrder',
            bookOrder: bookOrder,
            bookName: 'Book $bookOrder',
            chapterNumber: chapter,
            verseCount: 10 + (bookOrder * 7 + chapter * 11) % 70,
          ),
    ];

class _TestReadingPlanScheduleService extends ReadingPlanScheduleService {
  _TestReadingPlanScheduleService()
      : super(BibleSearchRepository(EdenDatabaseService()));

  bool wasValidated = false;

  @override
  Future<void> validate(ReadingPlanSchedule schedule) async {
    wasValidated = true;
  }
}

class _TestReadingPlanRepository extends ReadingPlanRepository {
  _TestReadingPlanRepository()
      : super(UserDatabaseService(), userId: 'test-user');

  ReadingPlanConfiguration? activatedConfiguration;

  @override
  Future<ReadingPlanJourney> activate(
    ReadingPlanSchedule schedule, {
    required ReadingPlanConfiguration configuration,
  }) async {
    activatedConfiguration = configuration;
    return ReadingPlanJourney(
      id: 'test-journey',
      userId: 'test-user',
      duration: schedule.duration,
      arrangement: schedule.arrangement,
      startDate: schedule.startDate,
      expectedCompletionDate: schedule.expectedCompletionDate,
      status: ReadingJourneyStatus.active,
      preferences: configuration.preferences,
      days: schedule.days,
      completedChapterCount: 0,
      totalChapters: schedule.totalChapters,
    );
  }
}
