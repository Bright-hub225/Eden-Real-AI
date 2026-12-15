import 'package:eden_bible/features/settings/presentation/contact_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  testWidgets('contact options launch their expected external links',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final launches = <({Uri uri, LaunchMode mode})>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ContactScreen(
          urlLauncher: (uri, mode) async {
            launches.add((uri: uri, mode: mode));
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Developed by Pishon'), findsOneWidget);
    const options = [
      (
        key: 'contact_call',
        label: 'Call',
        url: 'tel:+2348148848290',
      ),
      (
        key: 'contact_email',
        label: 'Email',
        url: 'mailto:info@awakeningchristian.org',
      ),
      (
        key: 'contact_whatsapp',
        label: 'WhatsApp',
        url: 'https://wa.me/2348148848290',
      ),
      (
        key: 'contact_telegram',
        label: 'Telegram',
        url: 'https://t.me/BrightThomasACG',
      ),
      (
        key: 'contact_facebook',
        label: 'Facebook',
        url: 'https://www.facebook.com/profile.php?id=100064556538389',
      ),
      (
        key: 'contact_website',
        label: 'Website',
        url: 'https://www.awakeningchristian.org',
      ),
    ];

    for (final option in options) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(option.key)),
        180,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text(option.label), findsOneWidget);
      if (option.key == 'contact_facebook') {
        expect(find.text('Awakening Christian Gathering'), findsOneWidget);
      }
      await tester.tap(find.byKey(ValueKey(option.key)));
      await tester.pumpAndSettle();

      expect(launches.last.uri.toString(), option.url);
      expect(launches.last.mode, LaunchMode.externalApplication);
    }
  });

  testWidgets('web links fall back to the platform default launch mode',
      (tester) async {
    final modes = <LaunchMode>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ContactScreen(
          urlLauncher: (uri, mode) async {
            modes.add(mode);
            return modes.length == 2;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('contact_website')),
      180,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(find.byKey(const ValueKey('contact_website')));
    await tester.pumpAndSettle();

    expect(
      modes,
      [LaunchMode.externalApplication, LaunchMode.platformDefault],
    );
    expect(find.textContaining('could not be opened'), findsNothing);
  });

  testWidgets('contact link failures show a message without closing the screen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ContactScreen(
          urlLauncher: (uri, mode) async =>
              throw StateError('no application can open this link'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('contact_call')));
    await tester.pumpAndSettle();

    expect(find.text('Contact'), findsOneWidget);
    expect(
      find.text('Call could not be opened. Please try again.'),
      findsOneWidget,
    );
  });
}
