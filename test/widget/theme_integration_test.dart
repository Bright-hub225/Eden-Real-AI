import 'package:eden_bible/app/app.dart';
import 'package:eden_bible/app/providers/settings_providers.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderScope _appWithTheme(ThemeMode themeMode) {
  return ProviderScope(
    overrides: [
      settingsProvider.overrideWith(() => _FakeSettingsController(themeMode)),
      homeDashboardProvider.overrideWith((ref) async => const HomeDashboardData(
            dailyVerse: null,
            studySummary: UserStudySummary(progress: null, bookmarkCount: 0, highlightCount: 0, noteCount: 0),
            isOffline: true,
          )),
    ],
    child: const EdenApp(),
  );
}

void main() {
  testWidgets('EdenApp applies light Settings theme', (tester) async {
    await tester.pumpWidget(_appWithTheme(ThemeMode.light));
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.light);
  });

  testWidgets('EdenApp applies dark Settings theme', (tester) async {
    await tester.pumpWidget(_appWithTheme(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
  });

  testWidgets('EdenApp applies system Settings theme', (tester) async {
    await tester.pumpWidget(_appWithTheme(ThemeMode.system));
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.system);
  });
}

class _FakeSettingsController extends SettingsController {
  _FakeSettingsController(this.themeMode);

  final ThemeMode themeMode;

  @override
  Future<SettingsState> build() async => SettingsState(themeMode: themeMode);
}