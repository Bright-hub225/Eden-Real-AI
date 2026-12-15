import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_mode_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ControlsHarness extends StatefulWidget {
  const _ControlsHarness();

  @override
  State<_ControlsHarness> createState() => _ControlsHarnessState();
}

class _ControlsHarnessState extends State<_ControlsHarness> {
  EdenAiMode _mode = EdenAiMode.ask;

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              EdenAiModeControls(
                mode: _mode,
                enabled: true,
                onModeChanged: (value) => setState(() => _mode = value),
              ),
              Text('Current mode: ${edenAiModeLabel(_mode)}'),
            ],
          ),
        ),
      );
}

void main() {
  testWidgets('shows only Ask, Study, and Research modes', (tester) async {
    await tester.pumpWidget(const _ControlsHarness());

    expect(find.text('Ask'), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('Research'), findsOneWidget);
    expect(find.text('Compare'), findsNothing);
    expect(find.text('Word Study'), findsNothing);
    expect(find.text('Deep Study'), findsNothing);
    expect(find.byType(ChoiceChip), findsNWidgets(3));

    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();

    expect(find.text('Current mode: Study'), findsOneWidget);
    final studyChip = tester.widget<ChoiceChip>(
      find.ancestor(
        of: find.text('Study'),
        matching: find.byType(ChoiceChip),
      ),
    );
    expect(studyChip.selected, isTrue);
  });

  testWidgets('only exposes the three public mode selection controls',
      (tester) async {
    await tester.pumpWidget(const _ControlsHarness());

    await tester.tap(find.text('Research'));
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.text('Compare'), findsNothing);
    expect(find.text('Word Study'), findsNothing);
    expect(find.text('Deep Study'), findsNothing);
    expect(find.text('Cross-Reference'), findsNothing);
    expect(find.text('Theme Analysis'), findsNothing);
    expect(find.text('Standard'), findsNothing);
    expect(find.text('Deep'), findsNothing);
  });

  testWidgets('mode controls remain scrollable without narrow-screen overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _ControlsHarness());
    await tester.scrollUntilVisible(
      find.text('Research'),
      300,
      scrollable: find.descendant(
        of: find.bySemanticsLabel('AI mode'),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('Research'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.text('Compare'), findsNothing);
    expect(find.text('Current mode: Research'), findsOneWidget);
  });
}
