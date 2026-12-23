import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_account_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _AccountMenuHost extends StatefulWidget {
  const _AccountMenuHost({
    this.isIncognito = false,
    this.incognitoDarkBackground = true,
  });

  final bool isIncognito;
  final bool incognitoDarkBackground;

  @override
  State<_AccountMenuHost> createState() => _AccountMenuHostState();
}

class _AccountMenuHostState extends State<_AccountMenuHost> {
  String? _selected;

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: EdenTheme.light,
        darkTheme: EdenTheme.dark,
        home: Scaffold(
          appBar: AppBar(
            actions: [
              EdenAiAccountMenu(
                email: 'long.reader.account.name@example.com',
                isIncognito: widget.isIncognito,
                incognitoDarkBackground: widget.incognitoDarkBackground,
                onSelected: (value) => setState(() => _selected = value),
              ),
            ],
          ),
          body: Text('Selected: ${_selected ?? 'none'}'),
        ),
      );
}

void main() {
  testWidgets('menu sizes to its content and stays inside portrait/landscape',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final size in [const Size(360, 800), const Size(800, 360)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const _AccountMenuHost());
      await tester.tap(find.byTooltip('Eden AI options'));
      await tester.pumpAndSettle();

      expect(find.text('Signed in as'), findsOneWidget);
      const email = 'long.reader.account.name@example.com';
      final emailFinder = find.text(email);
      expect(emailFinder, findsOneWidget);
      final emailLabel = tester.widget<Text>(emailFinder);
      expect(emailLabel.maxLines, 1);
      expect(emailLabel.softWrap, isFalse);
      expect(emailLabel.overflow, TextOverflow.ellipsis);
      expect(find.text('Incognito mode'), findsOneWidget);
      expect(find.text('Bible translation'), findsNothing);
      expect(find.text('Study context'), findsNothing);
      expect(find.text('Log out'), findsOneWidget);

      final accountItem = find.byType(PopupMenuItem<String>).first;
      final menuRect = tester.getRect(accountItem);
      final emailRect = tester.getRect(emailFinder);
      expect(emailRect.width, lessThan(menuRect.width));
      expect(emailRect.height, lessThan(24));
      expect(menuRect.width, lessThan(280));
      expect(menuRect.width, greaterThan(112));
      expect(menuRect.left, greaterThanOrEqualTo(8));
      expect(menuRect.right, lessThanOrEqualTo(size.width - 8));
      expect(menuRect.top, greaterThanOrEqualTo(0));
      expect(menuRect.bottom, lessThanOrEqualTo(size.height));

      final popup = tester.widget<PopupMenuButton<String>>(
        find.byType(PopupMenuButton<String>),
      );
      expect(popup.menuPadding, const EdgeInsets.symmetric(vertical: 4));
      expect(
        popup.constraints,
        const BoxConstraints(minWidth: 0, maxWidth: 4 * 56),
      );
      expect(
        tester
            .widgetList<PopupMenuDivider>(find.byType(PopupMenuDivider))
            .every((divider) => divider.height == 4),
        isTrue,
      );
      final incognitoItem = find.ancestor(
        of: find.text('Incognito mode'),
        matching: find.byWidgetPredicate(
          (widget) => widget is PopupMenuItem<String>,
        ),
      );
      expect(tester.getSize(incognitoItem).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);

      await tester.tap(incognitoItem);
      await tester.pumpAndSettle();
      expect(find.text('Selected: incognito'), findsOneWidget);
    }
  });

  testWidgets('incognito background options remain available and selectable',
      (tester) async {
    await tester.pumpWidget(
      const _AccountMenuHost(
        isIncognito: true,
        incognitoDarkBackground: true,
      ),
    );
    await tester.tap(find.byTooltip('Eden AI options'));
    await tester.pumpAndSettle();

    expect(find.text('Incognito mode'), findsOneWidget);
    expect(find.text('Black background'), findsOneWidget);
    expect(find.text('White background'), findsOneWidget);

    await tester.tap(_menuItemFor(tester, 'White background'));
    await tester.pumpAndSettle();
    expect(find.text('Selected: incognito_white'), findsOneWidget);
  });

  testWidgets('each standard menu option returns its original value',
      (tester) async {
    await tester.pumpWidget(const _AccountMenuHost());

    for (final option in {
      'Incognito mode': 'incognito',
      'Log out': 'log_out',
    }.entries) {
      await tester.tap(find.byTooltip('Eden AI options'));
      await tester.pumpAndSettle();
      await tester.tap(_menuItemFor(tester, option.key));
      await tester.pumpAndSettle();
      expect(find.text('Selected: ${option.value}'), findsOneWidget);
    }
  });
}

Finder _menuItemFor(WidgetTester tester, String label) => find.ancestor(
      of: find.text(label).first,
      matching: find.byWidgetPredicate(
        (widget) => widget is PopupMenuItem<String>,
      ),
    );
