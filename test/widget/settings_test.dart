import 'package:eden_bible/features/settings/application/settings_controller.dart';
import 'package:eden_bible/features/settings/domain/settings_state.dart';
import 'package:eden_bible/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState(themeMode: ThemeMode.dark, showVerseNumbers: false, rememberLastPosition: true, dailyScriptureReminders: true);
}

void main() {
  testWidgets('Settings controls reflect provider state', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(_FakeSettingsController.new)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RadioListTile<ThemeMode>), findsNWidgets(3));
    expect(find.widgetWithText(SwitchListTile, 'Show verse numbers'), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'Daily Scripture reminders'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('settingsResetTile')), 300, scrollable: find.byType(Scrollable));
    expect(find.byKey(const ValueKey('settingsResetTile')), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Show verse numbers')).value, isFalse);
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Daily Scripture reminders')).value, isFalse);
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Daily Scripture reminders')).onChanged, isNull);
  });
}