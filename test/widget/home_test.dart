import 'package:eden_bible/app/app.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Home presents the Scripture-first hierarchy with real dashboard data', (tester) async {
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

    expect(find.text('Daily Verse'), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('For God so loved the world'), findsOneWidget);
    expect(find.text('Continue Reading'), findsOneWidget);
    expect(find.text('John 3 · Pick up where you left off'), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('Ask Eden AI'), findsNWidgets(2));
  });
}
