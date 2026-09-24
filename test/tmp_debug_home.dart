import 'package:eden_bible/app/app.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('debug home texts', (tester) async {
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
    final texts = tester.widgetList<Text>(find.byType(Text)).map((w) => w.data).whereType<String>().toList();
    expect(texts, isNotEmpty);
  });
}
