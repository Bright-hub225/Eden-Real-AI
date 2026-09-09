import 'package:eden_bible/app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';

ProviderScope _testScope() => ProviderScope(overrides: [
  homeDashboardProvider.overrideWith((ref) async => const HomeDashboardData(dailyVerse: null, studySummary: UserStudySummary(progress: null, bookmarkCount: 0, highlightCount: 0, noteCount: 0), isOffline: true)),
], child: const EdenApp());

void main() {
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

  testWidgets('Eden AI opens its authentication gate', (tester) async {
    await tester.pumpWidget(_testScope());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eden AI'));
    await tester.pumpAndSettle();

    expect(find.text('Eden AI requires an account'), findsOneWidget);
    expect(find.text('Create an Eden account'), findsOneWidget);
  });
}
