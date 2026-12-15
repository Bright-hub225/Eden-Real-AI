import 'package:eden_bible/features/bible/domain/bible_retrieval_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const planner = BibleRetrievalPlanner();

  test('plans common single, range, chapter, and multi-passage references', () {
    final genesis = planner.plan('Genesis 1:1');
    final john = planner.plan('Jn 3.16');
    final range = planner.plan('Romans 8:28–39');
    final chapter = planner.plan('Romans 8');

    expect(genesis.passageReferences, ['Genesis 1:1']);
    expect(genesis.intents, contains(BibleRetrievalIntent.exactPassage));
    expect(john.passageReferences, ['Jn 3.16']);
    expect(range.intents, contains(BibleRetrievalIntent.passageRange));
    expect(chapter.intents, contains(BibleRetrievalIntent.chapterRetrieval));
  });

  test('plans whole-book and book-comparison requests distinctly', () {
    final genesis = planner.plan('Study the whole book of Genesis.');
    final comparison = planner.plan('Compare Genesis and Romans as books.');
    final passage = planner.plan('Explain Genesis 1:1.');

    expect(genesis.bookReferences, ['Genesis']);
    expect(genesis.intents, contains(BibleRetrievalIntent.bookRetrieval));
    expect(genesis.contextRequirement,
        BibleContextRequirement.boundedBookSample);
    expect(genesis.tasks.first.query, 'Genesis');
    expect(comparison.bookReferences, ['Genesis', 'Romans']);
    expect(passage.bookReferences, isEmpty);
    expect(passage.intents, isNot(contains(BibleRetrievalIntent.bookRetrieval)));
  });

  test('plans chapter ranges separately from verse ranges', () {
    final chapters = planner.plan('Study Genesis 1-3 as a passage range.');
    final verses = planner.plan('Study Romans 8:28-39.');

    expect(chapters.chapterRanges, hasLength(1));
    expect(chapters.chapterRanges.single.normalizedReference, 'Genesis 1-3');
    expect(chapters.passageReferences, isEmpty);
    expect(chapters.contextRequirement,
        BibleContextRequirement.boundedPassageRange);
    expect(verses.chapterRanges, isEmpty);
    expect(verses.passageReferences, ['Romans 8:28-39']);
  });

  test('plans passage, range, comparison, doctrine, and context evidence', () {
    final plan = planner.plan(
      'Explain the relationship between Romans 5:1 and '
      'Ephesians 2:8–9 in relation to justification by faith.',
    );

    expect(
      plan.passageReferences,
      ['Romans 5:1', 'Ephesians 2:8–9'],
    );
    expect(
      plan.intents,
      containsAll([
        BibleRetrievalIntent.multiplePassages,
        BibleRetrievalIntent.exactPassage,
        BibleRetrievalIntent.passageRange,
        BibleRetrievalIntent.doctrineRetrieval,
        BibleRetrievalIntent.comparativePassage,
        BibleRetrievalIntent.contextualPassage,
        BibleRetrievalIntent.mixed,
      ]),
    );
    expect(
      plan.tasks.take(2).map((task) => task.query),
      ['Romans 5:1', 'Ephesians 2:8–9'],
    );
  });

  test('plans word, phrase, Strong, and original-language retrieval', () {
    final wordPlan = planner.plan('Show every occurrence of "new birth".');
    final englishWordStudy = planner.plan('Word study of love.');
    final strongPlan = planner.plan('What does G3056 mean in Greek?');
    final hebrewPlan = planner.plan('Find Hebrew H7225 in the Bible.');

    expect(wordPlan.intents, contains(BibleRetrievalIntent.phraseOccurrence));
    expect(wordPlan.wordTargets, contains('new birth'));
    expect(englishWordStudy.wordTargets, contains('love'));
    expect(
      englishWordStudy.intents,
      contains(BibleRetrievalIntent.wordOccurrence),
    );
    expect(strongPlan.strongIdentifiers, ['G3056']);
    expect(strongPlan.intents, contains(BibleRetrievalIntent.strongLookup));
    expect(
        strongPlan.intents, contains(BibleRetrievalIntent.greekLexicalLookup));
    expect(hebrewPlan.strongIdentifiers, ['H7225']);
  });

  test('bounds task creation and recognizes general questions', () {
    final plan = planner.plan(
      'How should I think about forgiveness, prayer, grace, faith, and hope?',
      queryBudget: 2,
      resultLimit: 500,
    );
    final general = planner.plan('Tell me about this?');

    expect(plan.tasks, hasLength(2));
    expect(plan.queryBudget, 2);
    expect(plan.resultLimit, 100);
    expect(general.intents, [BibleRetrievalIntent.generalBiblicalQuestion]);
    expect(general.tasks.single.source, BibleEvidenceSource.fullText);
  });
}
