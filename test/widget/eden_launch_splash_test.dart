import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/app/eden_launch_splash.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('launch splash follows system $brightness mode',
        (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(
        MaterialApp(
          theme: EdenTheme.light,
          darkTheme: EdenTheme.dark,
          themeMode: ThemeMode.system,
          home: EdenLaunchSplash(
            homeReady: false,
            child: const Scaffold(body: Text('Home content')),
          ),
        ),
      );
      await tester.pump();

      final logoClip = tester.widget<ClipRRect>(
        find.byKey(const ValueKey('eden-launch-logo-clip')),
      );
      expect(logoClip.borderRadius, BorderRadius.circular(24));
      final background = tester.widget<ColoredBox>(find.byKey(const ValueKey(
        'eden-launch-background',
      )));
      expect(
        background.color,
        brightness == Brightness.dark
            ? EdenColors.darkBackground
            : EdenColors.background,
      );
      expect(find.byKey(const ValueKey('eden-launch-logo')), findsOneWidget);
      expect(find.text('Home content'), findsOneWidget);

      for (var sweep = 0; sweep < 3; sweep++) {
        await tester.pump(const Duration(milliseconds: 850));
        await tester.pump();
        expect(
          find.byType(CircularProgressIndicator),
          sweep == 2 ? findsOneWidget : findsNothing,
        );
      }

      expect(find.byKey(const ValueKey('eden-launch-logo')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: EdenTheme.light,
          darkTheme: EdenTheme.dark,
          themeMode: ThemeMode.system,
          home: EdenLaunchSplash(
            homeReady: true,
            child: const Scaffold(body: Text('Home content')),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('eden-launch-logo')), findsNothing);
      expect(find.text('Home content'), findsOneWidget);
    });
  }
}
