import 'dart:async';

import 'package:eden_bible/app/app.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/home/presentation/widgets/home_widgets.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Home compacts on phones and keeps tablet sizing',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeDashboardProvider.overrideWith(
            (ref) async => HomeDashboardData(
              dailyVerse: const BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 16,
                text: 'For God so loved the world',
              ),
              studySummary: UserStudySummary(
                progress: null,
                bookmarkCount: 0,
                highlightCount: 0,
                noteCount: 0,
              ),
              isOffline: true,
            ),
          ),
        ],
        child: const EdenApp(),
      ),
    );
    await tester.pumpAndSettle();

    final greeting = find.byWidgetPredicate(
      (widget) => widget is Text && (widget.data?.startsWith('Good ') ?? false),
    );
    final phoneGreetingSize = tester.widget<Text>(greeting).style!.fontSize!;
    expect(phoneGreetingSize, 24);
    expect(tester.widget<DailyVerseCard>(find.byType(DailyVerseCard)).compact,
        isTrue);
    expect(
        tester.widget<QuickActions>(find.byType(QuickActions)).compact, isTrue);
    expect(find.text('For God so loved the world'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 1024);
    await tester.pumpAndSettle();

    final tabletGreetingSize = tester.widget<Text>(greeting).style!.fontSize!;
    expect(tabletGreetingSize, greaterThan(phoneGreetingSize));
    expect(tester.widget<DailyVerseCard>(find.byType(DailyVerseCard)).compact,
        isFalse);
    expect(tester.widget<QuickActions>(find.byType(QuickActions)).compact,
        isFalse);
    expect(find.text('For God so loved the world'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home shows progress while the Bible database is copied',
      (tester) async {
    final dashboard = Completer<HomeDashboardData>();
    EdenDatabaseService.databaseCopyProgress.value = 0;
    addTearDown(() => EdenDatabaseService.databaseCopyProgress.value = null);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeDashboardProvider.overrideWith((ref) => dashboard.future),
        ],
        child: const EdenApp(),
      ),
    );
    await tester.pump();

    expect(find.text('Preparing the Bible database'), findsOneWidget);
    expect(find.text('0 MiB copied'), findsOneWidget);

    EdenDatabaseService.databaseCopyProgress.value = 16 * 1024 * 1024;
    await tester.pump();
    expect(find.text('16 MiB copied'), findsOneWidget);

    dashboard.complete(
      HomeDashboardData(
        dailyVerse: null,
        studySummary: UserStudySummary(
          progress: null,
          bookmarkCount: 0,
          highlightCount: 0,
          noteCount: 0,
        ),
        isOffline: true,
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Home presents the Scripture-first hierarchy with real dashboard data',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeDashboardProvider.overrideWith(
            (ref) async => HomeDashboardData(
              dailyVerse: const BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 16,
                text: 'For God so loved the world',
              ),
              studySummary: UserStudySummary(
                progress: ReadingProgress(
                  book: 'John',
                  chapter: 3,
                  lastOpenedAt: DateTime(2026, 9, 17),
                ),
                bookmarkCount: 1,
                highlightCount: 0,
                noteCount: 0,
              ),
              isOffline: true,
            ),
          ),
        ],
        child: const EdenApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Offline mode · Bible and saved study remain available.'),
      findsNothing,
    );
    expect(find.text('Daily Verse'), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('For God so loved the world'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DailyVerseCard),
        matching: find.byTooltip('Ask Eden AI'),
      ),
      findsNothing,
    );

    final homeScroll = find.descendant(
        of: find.byType(ListView), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.text('Continue Reading'), 300,
        scrollable: homeScroll, maxScrolls: 10);
    expect(find.text('Continue Reading'), findsOneWidget);
    expect(find.text('John 3 · Pick up where you left off'), findsOneWidget);
    expect(find.text('Continue reading John 3'), findsNothing);

    await tester.scrollUntilVisible(find.text('Study'), 300,
        scrollable: homeScroll, maxScrolls: 10);
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('Research'), findsNothing);
    expect(find.text('Take one passage deeper'), findsNothing);

    await tester.scrollUntilVisible(
        find.widgetWithText(OutlinedButton, 'Ask Eden AI'), 300,
        scrollable: homeScroll, maxScrolls: 10);
    expect(find.widgetWithText(OutlinedButton, 'Ask Eden AI'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Notifications'), findsNothing);

    final askAiCard = find.widgetWithText(ListTile, 'Ask Eden AI');
    await tester.scrollUntilVisible(askAiCard, 300,
        scrollable: homeScroll, maxScrolls: 10);
    expect(askAiCard, findsOneWidget);
  });
}
