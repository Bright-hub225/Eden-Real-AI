import 'package:eden_bible/features/eden_ai/presentation/eden_ai_research_trail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('resumes a saved incomplete investigation', (tester) async {
    var resumed = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EdenAiResearchTrailPanel(
          steps: const [],
          isLoading: false,
          investigationStatus: 'interrupted',
          evidenceCount: 7,
          findingCount: 3,
          unresolvedQuestionCount: 2,
          canResume: true,
          onResume: () => resumed = true,
        ),
      ),
    ));

    expect(find.text('Investigation interrupted'), findsOneWidget);
    expect(
      find.text(
        '7 evidence records, 3 findings, 2 unresolved questions, 0 contradiction assessments',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Investigation interrupted'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume investigation'));
    expect(resumed, isTrue);
  });

  testWidgets(
      'shows user-facing progress without exposing internal event names',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: EdenAiResearchTrailPanel(
          steps: [
            'Question intent: biblical',
            'task_planning_completed',
            'investigation_evidence_stored',
            'investigation_awaiting_additional_retrieval',
            'research_follow_up_search_completed',
            'research_action_planned: Check Ephesus chronology',
            'research_action_started: Check Ephesus chronology',
            'research_action_completed: Check Ephesus chronology',
            'research_action_blocked: Find a primary source',
            'source_markers_unmatched',
          ],
          isLoading: false,
        ),
      ),
    ));

    expect(find.text('Evidence and progress'), findsOneWidget);
    await tester.tap(find.text('Evidence and progress'));
    await tester.pumpAndSettle();

    expect(find.text('Identified the subject of your request'), findsOneWidget);
    expect(find.text('Clarified the task and response requirements'),
        findsOneWidget);
    expect(find.text('Stored discovered evidence and its provenance'),
        findsOneWidget);
    expect(
        find.text('More relevant evidence retrieval remains'), findsOneWidget);
    expect(find.text('Completed the follow-up search'), findsOneWidget);
    expect(
      find.text('Planned next: Check Ephesus chronology'),
      findsOneWidget,
    );
    expect(
      find.text('Retrieving evidence for: Check Ephesus chronology'),
      findsOneWidget,
    );
    expect(
      find.text('Retrieved additional evidence for: Check Ephesus chronology'),
      findsOneWidget,
    );
    expect(
      find.text('Could not retrieve evidence for: Find a primary source'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.pending_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(
      find.text(
        'Some source markers do not match retrieved results',
      ),
      findsOneWidget,
    );
    expect(find.text('source_markers_unmatched'), findsNothing);
  });
}
