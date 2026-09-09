// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:eden_bible/app/app.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';

void main() {
  testWidgets('Eden app renders the home shell', (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      homeDashboardProvider.overrideWith((ref) async => const HomeDashboardData(dailyVerse: null, studySummary: UserStudySummary(progress: null, bookmarkCount: 0, highlightCount: 0, noteCount: 0), isOffline: true)),
    ], child: const EdenApp()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Good '), findsOneWidget);
    expect(find.text('Eden Bible'), findsOneWidget);
  });
}
