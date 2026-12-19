import 'package:eden_bible/features/settings/application/settings_controller.dart';
import 'package:eden_bible/features/settings/domain/settings_state.dart';
import 'package:eden_bible/features/settings/presentation/contact_screen.dart';
import 'package:eden_bible/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState(
      themeMode: ThemeMode.dark,
      showVerseNumbers: false,
      rememberLastPosition: true,
      dailyScriptureReminders: true);

  @override
  Future<void> setReaderFontSize(double value) async {
    state = AsyncData(
      (state.valueOrNull ?? const SettingsState())
          .copyWith(readerFontSize: value),
    );
  }

  @override
  Future<void> setReaderLineSpacing(ReaderLineSpacing value) async {
    state = AsyncData(
      (state.valueOrNull ?? const SettingsState())
          .copyWith(readerLineSpacing: value),
    );
  }

  @override
  Future<void> setScriptureFontStyle(ScriptureFontStyle value) async {
    state = AsyncData(
      (state.valueOrNull ?? const SettingsState())
          .copyWith(scriptureFontStyle: value),
    );
  }

  @override
  Future<void> setReaderBackground(ReaderBackground value) async {
    state = AsyncData(
      (state.valueOrNull ?? const SettingsState())
          .copyWith(readerBackground: value),
    );
  }

  @override
  Future<void> setLearningCenterNewBookNotifications(bool value) async {
    state = AsyncData(
      (state.valueOrNull ?? const SettingsState())
          .copyWith(learningCenterNewBookNotifications: value),
    );
  }
}

class _FailingSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => throw StateError('storage failure');
}

void main() {
  testWidgets('Settings Contact entry opens the dedicated Contact screen',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(
          path: '/settings',
          builder: (_, __) => const Scaffold(body: SettingsScreen()),
        ),
        GoRoute(
          path: '/contact',
          builder: (_, __) => const ContactScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(_FakeSettingsController.new)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('settingsContactTile')),
      240,
      scrollable: find.byType(Scrollable),
    );
    expect(
      find.text('Call, email, or message Awakening Christian Gathering.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('settingsContactTile')));
    await tester.pumpAndSettle();

    expect(find.text('Developed by Pishon'), findsOneWidget);
    expect(find.byKey(const ValueKey('contact_call')), findsOneWidget);
  });

  testWidgets('Settings controls reflect provider state', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(_FakeSettingsController.new)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RadioListTile<ThemeMode>), findsNWidgets(3));
    expect(find.widgetWithText(SwitchListTile, 'Show verse numbers'),
        findsOneWidget);
    expect(
        tester
            .widget<SwitchListTile>(
                find.widgetWithText(SwitchListTile, 'Show verse numbers'))
            .value,
        isFalse);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('learningCenterNewBookNotifications')),
      300,
      scrollable: find.byType(Scrollable),
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(
              const ValueKey('learningCenterNewBookNotifications'),
            ),
          )
          .value,
      isTrue,
    );

    await tester.scrollUntilVisible(find.text('Daily Scripture reminders'), 300,
        scrollable: find.byType(Scrollable));
    expect(find.widgetWithText(SwitchListTile, 'Daily Scripture reminders'),
        findsOneWidget);
    expect(
        tester
            .widget<SwitchListTile>(find.widgetWithText(
                SwitchListTile, 'Daily Scripture reminders'))
            .onChanged,
        isNull);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('settingsResetTile')), 300,
        scrollable: find.byType(Scrollable));
    expect(find.byKey(const ValueKey('settingsResetTile')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('About'), 300,
        scrollable: find.byType(Scrollable));
    expect(find.text('Synchronization'), findsNothing);
    expect(find.text('Local-only settings'), findsNothing);
    expect(
      find.text(
        'Cloud synchronization is unavailable until local account isolation is implemented.',
      ),
      findsNothing,
    );
  });

  testWidgets('reader text size can be changed in Settings', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(_FakeSettingsController.new)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('readerFontSizeSlider')));

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('readerFontSizeSlider')),
    );
    slider.onChanged!(24);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('readerFontSizeSlider')))
          .value,
      24,
    );
  });

  testWidgets('reader appearance options can be changed in Settings',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(_FakeSettingsController.new)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    final spacingFinder = find.descendant(
      of: find.byKey(const ValueKey('readerLineSpacingDropdown')),
      matching: find.byType(DropdownButtonFormField<ReaderLineSpacing>),
    );
    final spacing = tester.widget<DropdownButtonFormField<ReaderLineSpacing>>(
      spacingFinder,
    );
    spacing.onChanged!(ReaderLineSpacing.relaxed);

    final fontStyleFinder = find.descendant(
      of: find.byKey(const ValueKey('scriptureFontStyleDropdown')),
      matching: find.byType(DropdownButtonFormField<ScriptureFontStyle>),
    );
    final fontStyle =
        tester.widget<DropdownButtonFormField<ScriptureFontStyle>>(
      fontStyleFinder,
    );
    fontStyle.onChanged!(ScriptureFontStyle.serif);

    final backgroundFinder = find.descendant(
      of: find.byKey(const ValueKey('readerBackgroundDropdown')),
      matching: find.byType(DropdownButtonFormField<ReaderBackground>),
    );
    final background = tester.widget<DropdownButtonFormField<ReaderBackground>>(
      backgroundFinder,
    );
    background.onChanged!(ReaderBackground.sepia);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<DropdownButtonFormField<ReaderLineSpacing>>(
            spacingFinder,
          )
          .initialValue,
      ReaderLineSpacing.relaxed,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<ScriptureFontStyle>>(
            fontStyleFinder,
          )
          .initialValue,
      ScriptureFontStyle.serif,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<ReaderBackground>>(
            backgroundFinder,
          )
          .initialValue,
      ReaderBackground.sepia,
    );
  });

  testWidgets('Settings load errors are visible and can be retried',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(_FailingSettingsController.new),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings could not be loaded.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
