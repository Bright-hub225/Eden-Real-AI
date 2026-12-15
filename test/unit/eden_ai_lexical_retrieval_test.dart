import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_mode_workflow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const planner = EdenAiModeWorkflowPlanner();

  test('Research requests lexical evidence and source usage for a Greek word',
      () {
    final plan = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage:
          'Explain the Greek word λόγος in John 1:1 and its usage in context.',
    ));

    expect(plan.intent, EdenAiQuestionIntent.lexical);
    expect(plan.researchOption, isNull);
    expect(
      plan.researchQueries.map((query) => query.category),
      containsAll(['strongs', 'greek_lexicon']),
    );
    expect(
      plan.researchQueries,
      contains(
        isA<EdenAiResearchQuery>()
            .having((query) => query.category, 'category', 'strongs')
            .having((query) => query.query, 'passage usage query', 'John 1:1'),
      ),
    );
    expect(plan.queries.map((query) => query.query), contains('John 1:1'));
  });

  test('Research requests source usage for an original-script Hebrew word', () {
    final plan = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Study the Hebrew word אָהַב in Genesis 22:2.',
    ));

    expect(
      plan.researchQueries.map((query) => query.category),
      containsAll(['strongs', 'hebrew_lexicon']),
    );
    expect(
      plan.researchQueries,
      contains(
        isA<EdenAiResearchQuery>()
            .having((query) => query.category, 'category', 'strongs')
            .having(
                (query) => query.query, 'passage usage query', 'Genesis 22:2'),
      ),
    );
    expect(plan.queries.map((query) => query.query), contains('Genesis 22:2'));
  });

  test('Research does not treat an ordinary use of the word as lexical intent',
      () {
    final plan = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Research the phrase word of God in church history.',
    ));

    expect(plan.intent, isNot(EdenAiQuestionIntent.lexical));
    expect(
      plan.researchQueries.where((query) =>
          query.category == 'strongs' ||
          query.category == 'hebrew_lexicon' ||
          query.category == 'greek_lexicon'),
      isEmpty,
    );
  });
}
