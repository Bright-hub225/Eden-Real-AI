import 'dart:async';

import 'package:eden_bible/features/eden_ai/data/bible_context_retriever.dart';
import 'package:eden_bible/features/eden_ai/domain/ai_context_builder.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_mode_workflow.dart';
import 'package:eden_bible/features/bible/data/bible_research_repository.dart';
import 'package:eden_bible/features/bible/domain/bible_concept_retrieval.dart';
import 'package:eden_bible/features/bible/domain/bible_retrieval_planner.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRetriever
    implements
        BibleContextRetriever,
        TranslationAwareBibleContextRetriever,
        BibleTranslationCatalog {
  final queries = <String>[];
  final limits = <int>[];
  bool returnItemsUpToLimit = false;
  List<EdenAiContextItem>? itemsToReturn;

  @override
  Future<List<String>> availableTranslations() async => const ['KJV'];

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) =>
      _retrieve(query, limit: limit);

  @override
  Future<BibleRetrievalResult> retrieveForTranslation(String query,
          {required String translation, int limit = 8}) =>
      _retrieve(query, limit: limit, translation: translation);

  Future<BibleRetrievalResult> _retrieve(String query,
      {required int limit, String? translation}) async {
    queries.add(query);
    limits.add(limit);
    final normalizedQuery = query.toLowerCase();
    return BibleRetrievalResult(
      query: query,
      referenceDetected: normalizedQuery.contains('john 3') ||
          normalizedQuery.contains('genesis 6'),
      items: itemsToReturn ??
          [
            for (var index = 0;
                index < (returnItemsUpToLimit ? limit : 1);
                index++)
              EdenAiContextItem(
                sourceType: EdenAiSourceType.scripture,
                label: returnItemsUpToLimit
                    ? '$query result ${index + 1}'
                    : normalizedQuery.contains('john 3')
                        ? 'John 3:16'
                        : normalizedQuery.contains('genesis 6')
                            ? 'Genesis 6:1'
                            : query,
                content: returnItemsUpToLimit
                    ? 'Verified verse ${index + 1} for $query'
                    : 'Verified verse for $query',
                translation: translation,
              ),
          ],
    );
  }
}

class _OverflowScriptureRetriever
    implements
        BibleContextRetriever,
        TranslationAwareBibleContextRetriever,
        BibleTranslationCatalog {
  @override
  Future<List<String>> availableTranslations() async => const ['KJV'];

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) =>
      _result(query, 'KJV');

  @override
  Future<BibleRetrievalResult> retrieveForTranslation(
    String query, {
    required String translation,
    int limit = 8,
  }) =>
      _result(query, translation);

  Future<BibleRetrievalResult> _result(
    String query,
    String translation,
  ) async =>
      BibleRetrievalResult(
        query: query,
        referenceDetected: true,
        items: [
          for (var verse = 16; verse <= 18; verse++)
            EdenAiContextItem(
              sourceType: EdenAiSourceType.scripture,
              label: 'John 3:$verse',
              content: 'Verified verse $verse.',
              translation: translation,
              verified: true,
              source: 'local Bible database',
            ),
        ],
      );
}

class _UnavailableRetriever
    implements BibleContextRetriever, BibleTranslationCatalog {
  @override
  Future<List<String>> availableTranslations() async => const ['KJV'];

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    throw Exception('Local database is unavailable.');
  }
}

class _EmptyResultRetriever
    implements BibleContextRetriever, BibleTranslationCatalog {
  @override
  Future<List<String>> availableTranslations() async => const ['KJV'];

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async =>
      BibleRetrievalResult(
        items: const [],
        query: query,
        referenceDetected: true,
      );
}

class _ConcurrentRetriever implements BibleContextRetriever {
  final queries = <String>[];
  var activeRequests = 0;
  var maximumConcurrentRequests = 0;

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    queries.add(query);
    activeRequests++;
    if (activeRequests > maximumConcurrentRequests) {
      maximumConcurrentRequests = activeRequests;
    }
    await Future<void>.delayed(
      Duration(milliseconds: query == 'faith' ? 20 : 1),
    );
    activeRequests--;
    return BibleRetrievalResult(
      query: query,
      referenceDetected: false,
      items: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: query,
          content: 'Evidence for $query',
          verified: true,
          source: 'local Bible database',
        ),
      ],
    );
  }
}

class _FallbackPartialRetriever
    implements
        BibleContextRetriever,
        TranslationAwareBibleContextRetriever,
        BibleTranslationCatalog {
  var activeFallbacks = 0;
  var maximumConcurrentFallbacks = 0;

  @override
  Future<List<String>> availableTranslations() async => const ['KJV'];

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) =>
      retrieveForTranslation(query, translation: 'KJV', limit: limit);

  @override
  Future<BibleRetrievalResult> retrieveForTranslation(
    String query, {
    required String translation,
    int limit = 8,
  }) async {
    if (query.toLowerCase() == 'faith') {
      activeFallbacks++;
      if (activeFallbacks > maximumConcurrentFallbacks) {
        maximumConcurrentFallbacks = activeFallbacks;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
      activeFallbacks--;
      throw Exception('faith fallback failed');
    }
    if (query.toLowerCase() == 'hope') {
      activeFallbacks++;
      if (activeFallbacks > maximumConcurrentFallbacks) {
        maximumConcurrentFallbacks = activeFallbacks;
      }
      await Future<void>.delayed(const Duration(milliseconds: 1));
      activeFallbacks--;
      return BibleRetrievalResult(
        query: query,
        referenceDetected: false,
        items: [
          EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label: 'Romans 5:2',
            content: 'Hope from the successful fallback.',
            translation: translation,
            verified: true,
            source: 'local Bible database',
          ),
        ],
      );
    }
    return BibleRetrievalResult(
      query: query,
      referenceDetected: false,
      items: const [],
    );
  }
}

class _WaitForResearchRetriever implements BibleContextRetriever {
  _WaitForResearchRetriever(this.researchLookupsStarted);

  final Future<void> researchLookupsStarted;

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    await researchLookupsStarted.timeout(const Duration(seconds: 2));
    return BibleRetrievalResult(
      query: query,
      referenceDetected: false,
      items: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: query,
          content: 'Evidence for $query',
          verified: true,
        ),
      ],
    );
  }
}

class _SignalingResearchDataSource implements BibleResearchDataSource {
  final searchStarted = Completer<void>();
  final deepResearchStarted = Completer<void>();

  @override
  Future<List<BibleResearchItem>> search(String category, String query,
      {int limit = 20}) async {
    if (!searchStarted.isCompleted) searchStarted.complete();
    return const [];
  }

  @override
  Future<List<BibleResearchItem>> deepResearch(String query,
      {int limit = 8}) async {
    if (!deepResearchStarted.isCompleted) deepResearchStarted.complete();
    return const [];
  }
}

class _PartiallyUnavailableRetriever implements BibleContextRetriever {
  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    if (query == 'hope') throw Exception('One lookup failed.');
    return BibleRetrievalResult(
      query: query,
      referenceDetected: false,
      items: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: query,
          content: 'Evidence for $query',
          verified: true,
          source: 'local Bible database',
        ),
      ],
    );
  }
}

class _CompoundPartialRetriever implements BibleContextRetriever {
  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    if (query.toLowerCase().contains('ephesians')) {
      throw Exception('One passage lookup failed.');
    }
    return BibleRetrievalResult(
      query: query,
      referenceDetected: true,
      items: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: query,
          content: 'Verified verse for $query',
          verified: true,
          source: 'local Bible database',
          translation: 'KJV',
        ),
      ],
    );
  }
}

class _FakeResearchDataSource
    implements
        BibleResearchDataSource,
        BibleOccurrenceSummaryDataSource,
        BibleEnglishOccurrenceDataSource {
  final searches = <String>[];
  final deepQueries = <String>[];
  final occurrenceLookups = <String>[];
  final englishWordLookups = <String>[];
  final englishPhraseLookups = <String>[];
  final responses = <String, List<BibleResearchItem>>{};
  final deepResponses = <BibleResearchItem>[];
  final occurrenceSummaries = <String, BibleResearchItem>{};
  final englishWordSummaries = <String, BibleResearchItem>{};
  final englishPhraseSummaries = <String, BibleResearchItem>{};
  bool throwOnSearch = false;
  bool throwOnDeepResearch = false;

  @override
  Future<List<BibleResearchItem>> search(String category, String query,
      {int limit = 20}) async {
    if (throwOnSearch) throw Exception('Local category query failed.');
    searches.add('$category:$query:$limit');
    return responses[category] ?? const [];
  }

  @override
  Future<List<BibleResearchItem>> deepResearch(String query,
      {int limit = 8}) async {
    if (throwOnDeepResearch) {
      throw Exception('Local deep-research query failed.');
    }
    deepQueries.add('$query:$limit');
    return deepResponses;
  }

  @override
  Future<BibleResearchItem?> occurrenceSummary(String strongNumber) async {
    occurrenceLookups.add(strongNumber);
    return occurrenceSummaries[strongNumber];
  }

  @override
  Future<BibleResearchItem?> englishWordOccurrenceSummary(
    String word, {
    String? translation,
    int limit = 8,
  }) async {
    englishWordLookups.add('$word:$translation:$limit');
    return englishWordSummaries[word];
  }

  @override
  Future<BibleResearchItem?> englishPhraseOccurrenceSummary(
    String phrase, {
    String? translation,
    int limit = 8,
  }) async {
    englishPhraseLookups.add('$phrase:$translation:$limit');
    return englishPhraseSummaries[phrase];
  }
}

class _ObjectFailureOriginalLanguageDataSource extends _FakeResearchDataSource
    implements BibleOriginalLanguageEvidenceDataSource {
  var failuresBeforeRecovery = 1;
  var loadCount = 0;

  @override
  Future<BibleOriginalLanguageEvidence> loadOriginalLanguageEvidence({
    String? strongIdentifier,
    String? word,
    String? book,
    int? chapter,
    int? verse,
  }) async {
    loadCount++;
    if (failuresBeforeRecovery > 0) {
      failuresBeforeRecovery--;
      return const BibleOriginalLanguageEvidence(
        completeness: BibleOriginalLanguageCompleteness.unknown,
        lookupStatus: BibleOriginalLanguageLookupStatus.failed,
      );
    }
    return BibleOriginalLanguageEvidence(
      strongIdentifier: strongIdentifier,
      lemma: 'agape',
      language: strongIdentifier?.startsWith('G') == true ? 'Greek' : 'Hebrew',
      completeness: BibleOriginalLanguageCompleteness.complete,
      lookupStatus: BibleOriginalLanguageLookupStatus.resolved,
    );
  }
}

class _ConcurrentOriginalLanguageResearchDataSource
    extends _FakeResearchDataSource
    implements BibleOriginalLanguageEvidenceDataSource {
  var activeLoads = 0;
  var maximumConcurrentLoads = 0;
  final originalLanguageLoadCounts = <String, int>{};

  @override
  Future<BibleOriginalLanguageEvidence> loadOriginalLanguageEvidence({
    String? strongIdentifier,
    String? word,
    String? book,
    int? chapter,
    int? verse,
  }) async {
    final key = strongIdentifier ?? word ?? '';
    originalLanguageLoadCounts[key] =
        (originalLanguageLoadCounts[key] ?? 0) + 1;
    activeLoads++;
    if (activeLoads > maximumConcurrentLoads) {
      maximumConcurrentLoads = activeLoads;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
    activeLoads--;
    return BibleOriginalLanguageEvidence(
      strongIdentifier: strongIdentifier,
      language: strongIdentifier?.startsWith('G') == true ? 'Greek' : 'Hebrew',
      lemma: strongIdentifier == 'G25' ? 'ἀγαπάω' : 'love',
      completeness: BibleOriginalLanguageCompleteness.complete,
      lookupStatus: BibleOriginalLanguageLookupStatus.resolved,
    );
  }
}

class _FakeConceptResearchDataSource extends _FakeResearchDataSource
    implements BibleConceptEvidenceDataSource {
  final concepts = <String>[];
  final translations = <String>[];
  final depths = <BibleConceptRetrievalDepth>[];

  @override
  Future<List<BibleResearchItem>> searchConceptEvidence(
    String concept, {
    required String translation,
    required BibleConceptRetrievalDepth depth,
    int limit = 8,
  }) async {
    concepts.add(concept);
    translations.add(translation);
    depths.add(depth);
    return const [
      BibleResearchItem(
        title: 'Romans 5:1',
        description: 'Therefore being justified by faith.',
        provenance: 'KJV Scripture · layered concept retrieval',
        fields: {
          'Retrieval classification': 'phrase',
          'Retrieval method': 'KJV phrase/full-text search',
          'Concept relationship': 'direct wording',
          'Reason': 'A directly matching phrase was found.',
        },
      ),
    ];
  }
}

class _ContextAroundResearchDataSource extends _FakeConceptResearchDataSource {
  @override
  Future<List<BibleResearchItem>> searchConceptEvidence(
    String concept, {
    required String translation,
    required BibleConceptRetrievalDepth depth,
    int limit = 8,
  }) async =>
      const [
        BibleResearchItem(
          title: 'Matthew 1:1',
          description: 'The book of the generation of Jesus Christ.',
          provenance: 'KJV Scripture · layered concept retrieval',
          fields: {
            'Concept relationship': 'context around Matthew 1:1',
          },
        ),
      ];
}

void main() {
  test('Study bounds default Scripture context without dropping plan depth',
      () async {
    final retriever = _FakeRetriever()..returnItemsUpToLimit = true;
    final result = await AIContextBuilder(retriever).build(
      const EdenAiRequest(
        mode: EdenAiMode.study,
        userMessage:
            'Study the biblical themes of faith and covenant comprehensively.',
        translation: 'KJV',
      ),
    );

    expect(result.request.depth, EdenAiStudyDepth.deep);
    expect(retriever.limits, isNotEmpty);
    expect(
        retriever.limits.every((limit) => limit > 0 && limit <= 100), isTrue);
    expect(retriever.limits.reduce((left, right) => left + right),
        lessThanOrEqualTo(100));
    expect(
      result.request.context
          .where((item) => item.sourceType == EdenAiSourceType.scripture)
          .length,
      lessThanOrEqualTo(100),
    );
  });

  test(
      'Study keeps the highest-ranked Scripture when the context budget overflows',
      () async {
    final retriever = _FakeRetriever()
      ..itemsToReturn = const [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:17',
          content:
              'A genealogical list recording names in an unrelated family.',
          translation: 'KJV',
          verified: true,
          source: 'local Bible database',
        ),
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:18',
          content:
              'A genealogical list recording names in an unrelated family.',
          translation: 'KJV',
          verified: true,
          source: 'local Bible database',
        ),
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:16',
          content:
              'For God so loved the world, that he gave his only begotten Son.',
          translation: 'KJV',
          verified: true,
          source: 'local Bible database',
        ),
      ];
    final result = await AIContextBuilder(retriever).build(
      const EdenAiRequest(
        mode: EdenAiMode.study,
        userMessage:
            'Study John 3:16 and explain the Father’s gift of the Son.',
        translation: 'KJV',
      ),
      maxItems: 2,
    );

    expect(result.request.context, hasLength(2));
    expect(
      result.request.context.any((item) => item.label == 'John 3:16'),
      isTrue,
    );
    expect(
      result.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.partial,
    );
  });

  test('linked Scripture references are parsed and reused without bad queries',
      () async {
    final retriever = _FakeRetriever();
    await AIContextBuilder(
      retriever,
      researchDataSource: _ContextAroundResearchDataSource(),
    ).build(
      const EdenAiRequest(
        mode: EdenAiMode.study,
        userMessage: 'Study the biblical theme of faith.',
        translation: 'KJV',
      ),
    );

    expect(retriever.queries, contains('Matthew 1:1'));
    expect(retriever.queries, isNot(contains('context around Matthew 1:1')));
  });

  test('Research detects multi-dimensional historical investigation types', () {
    const planner = EdenAiModeWorkflowPlanner();
    final plan = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage:
          'Investigate the Babylonian exile, Jerusalem geography, archaeology and competing scholarly chronologies.',
      translation: 'KJV',
    ));

    expect(
      plan.researchInvestigations,
      containsAll(<EdenAiResearchInvestigation>[
        EdenAiResearchInvestigation.worldHistory,
        EdenAiResearchInvestigation.city,
        EdenAiResearchInvestigation.geography,
        EdenAiResearchInvestigation.archaeology,
        EdenAiResearchInvestigation.chronology,
        EdenAiResearchInvestigation.academicResearch,
      ]),
    );
  });

  test('Ask reports distinct typed Scripture retrieval outcomes', () async {
    final notRequested = await AIContextBuilder(_FakeRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'How does photosynthesis work?',
        translation: 'KJV',
      ),
    );
    expect(
      notRequested.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.notRequested,
    );

    final defaultKjv = await AIContextBuilder(_FakeRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Explain Genesis 6:1.',
      ),
    );
    expect(
      defaultKjv.request.translation,
      'KJV',
    );
    expect(
      defaultKjv.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.complete,
    );
    expect(
      defaultKjv.request.context.any(
        (item) =>
            item.sourceType == EdenAiSourceType.scripture &&
            item.translation == 'KJV',
      ),
      isTrue,
    );

    final empty = await AIContextBuilder(_EmptyResultRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Explain Genesis 6:1.',
      ),
    );
    expect(
      empty.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.empty,
    );
    expect(empty.request.translation, 'KJV');

    final failed = await AIContextBuilder(_UnavailableRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Explain Genesis 6:1.',
      ),
    );
    expect(
      failed.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.failed,
    );
    expect(failed.request.bibleRetrievalFailed, isTrue);

    final complete = await AIContextBuilder(_FakeRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Explain John 3:16.',
        translation: 'KJV',
      ),
    );
    expect(
      complete.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.complete,
    );

    final partial = await AIContextBuilder(
      _CompoundPartialRetriever(),
    ).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Compare Romans 5:1 and Ephesians 2:8-9.',
        translation: 'KJV',
      ),
    );
    expect(
      partial.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.partial,
    );
  });

  test(
    'Ask marks Scripture coverage partial when context selection drops verses',
    () async {
      final result = await AIContextBuilder(
        _OverflowScriptureRetriever(),
      ).build(
        const EdenAiRequest(
          mode: EdenAiMode.ask,
          userMessage: 'Explain John 3:16.',
          translation: 'KJV',
        ),
        maxItems: 2,
      );

      expect(
        result.request.bibleRetrievalStatus,
        EdenAiBibleRetrievalStatus.partial,
      );
      expect(result.request.relevantScriptureContextIncomplete, isTrue);
      expect(result.request.context, hasLength(2));
      expect(
        result.request.context.any(
          (item) => item.label == 'Context selection',
        ),
        isFalse,
      );
      expect(
        result.request.toJson()['relevantScriptureContextIncomplete'],
        isTrue,
      );
    },
  );

  test('unrelated omitted context does not mark Scripture evidence incomplete',
      () async {
    final result = await AIContextBuilder(_FakeRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'What is photosynthesis?',
        context: [
          EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label: 'Genesis 1:1',
            content: 'In the beginning God created the heaven and the earth.',
            translation: 'KJV',
          ),
          EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label: 'Psalm 23:1',
            content: 'The Lord is my shepherd; I shall not want.',
            translation: 'KJV',
          ),
        ],
      ),
      maxItems: 1,
    );

    expect(result.request.relevantScriptureContextIncomplete, isFalse);
    expect(
      result.request.toJson().containsKey(
            'relevantScriptureContextIncomplete',
          ),
      isFalse,
    );
  });

  test('keeps supplied passage text with the default KJV translation',
      () async {
    const passage =
        'Acts 13:10 [selected verse]: And said, O full of all subtilty and all mischief.';
    final result = await AIContextBuilder(_FakeRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.research,
        researchOption: EdenAiResearchOption.themeAnalysis,
        userMessage: 'Analyze the themes in Acts 13:10.',
        context: [
          EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label: 'Selected verse and surrounding passage',
            content: passage,
            verified: true,
            source: 'local Bible database; reader-selected text',
          ),
        ],
      ),
    );

    expect(
      result.request.bibleRetrievalStatus,
      EdenAiBibleRetrievalStatus.complete,
    );
    expect(result.request.translation, 'KJV');
    expect(
      result.request.context.any((item) => item.content == passage),
      isTrue,
    );
    expect(
      result.request.context.any(
        (item) => item.label == 'Bible text not supplied',
      ),
      isFalse,
    );
  });

  test('all four AI modes carry a typed, passage-aware retrieval plan',
      () async {
    for (final mode in EdenAiMode.values) {
      final result = await AIContextBuilder(_FakeRetriever()).build(
        EdenAiRequest(
          mode: mode,
          userMessage: 'John 3:16',
          translation: 'KJV',
        ),
      );

      expect(
        result.retrievalPlan?.intents,
        contains(BibleRetrievalIntent.exactPassage),
        reason: mode.name,
      );
      expect(result.request.context, isNotEmpty, reason: mode.name);
      expect(result.evidencePackage.primaryScripture, isNotEmpty,
          reason: mode.name);
      expect(result.evidencePackage.uniqueScriptureReferences, greaterThan(0),
          reason: mode.name);
    }
  });

  test(
      'topic evidence selection differs across Ask, Study, Research and Compare',
      () async {
    for (final scenario in [
      (
        mode: EdenAiMode.ask,
        depth: BibleConceptRetrievalDepth.focused,
        question: 'What is justification by faith?',
      ),
      (
        mode: EdenAiMode.study,
        depth: BibleConceptRetrievalDepth.study,
        question: 'Study justification by faith.',
      ),
      (
        mode: EdenAiMode.research,
        depth: BibleConceptRetrievalDepth.research,
        question: 'Research justification by faith across Scripture.',
      ),
    ]) {
      final source = _FakeConceptResearchDataSource();
      final result = await AIContextBuilder(
        _FakeRetriever(),
        researchDataSource: source,
      ).build(EdenAiRequest(
        mode: scenario.mode,
        userMessage: scenario.question,
        translation: 'KJV',
      ));

      expect(source.concepts, [scenario.question], reason: scenario.mode.name);
      expect(source.translations, ['KJV'], reason: scenario.mode.name);
      expect(source.depths, [scenario.depth], reason: scenario.mode.name);
      expect(
        result.evidencePackage.researchRecords
            .any((item) => item.content.contains('phrase/full-text search')),
        isTrue,
        reason: scenario.mode.name,
      );
      expect(
        result.request.context.any((item) =>
            item.label == 'Romans 5:1' &&
            item.retrievalMethod == 'KJV phrase/full-text search' &&
            item.retrievalClassification == 'phrase'),
        isTrue,
        reason: scenario.mode.name,
      );
    }

    final lexicalResearchSource = _FakeConceptResearchDataSource();
    await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: lexicalResearchSource,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Word study of G4102 and justification by faith.',
      translation: 'KJV',
    ));
    expect(lexicalResearchSource.concepts, isEmpty);
    expect(
        lexicalResearchSource.searches, contains(startsWith('strongs:G4102:')));
  });

  test('ordinary writing requests do not trigger Bible retrieval in any mode',
      () async {
    for (final mode in EdenAiMode.values) {
      final retriever = _FakeRetriever();
      final source = _FakeConceptResearchDataSource();
      final result = await AIContextBuilder(
        retriever,
        researchDataSource: source,
      ).build(EdenAiRequest(
        mode: mode,
        userMessage: 'Write a short poem about hope.',
        translation: 'KJV',
      ));

      expect(retriever.queries, isEmpty, reason: mode.name);
      expect(source.concepts, isEmpty, reason: mode.name);
      expect(source.deepQueries, isEmpty, reason: mode.name);
      expect(source.searches, isEmpty, reason: mode.name);
      expect(result.evidencePackage.primaryScripture, isEmpty,
          reason: mode.name);
    }
  });

  test('preserves long supplied context without a character ceiling', () async {
    final longNote = List.filled(10001, 'x').join();
    final result = await AIContextBuilder(_FakeRetriever()).build(
      EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Tell me something encouraging.',
        context: [
          EdenAiContextItem(
            sourceType: EdenAiSourceType.note,
            label: 'Long note',
            content: longNote,
          ),
        ],
      ),
    );

    expect(result.request.context, hasLength(1));
    expect(result.request.context.single.label, 'Long note');
    expect(result.request.context.single.content, longNote);
  });

  test('Ask retrieves every explicit passage in a compound request', () async {
    final retriever = _FakeRetriever();
    final result = await AIContextBuilder(retriever).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Compare Romans 5:1 and Ephesians 2:8-9.',
        translation: 'KJV',
      ),
    );

    expect(retriever.queries, ['Romans 5:1', 'Ephesians 2:8-9']);
    expect(
      result.retrievalPlan?.passageReferences,
      ['Romans 5:1', 'Ephesians 2:8-9'],
    );
    expect(
        result.researchTrail, contains(startsWith('Bible retrieval intents:')));
  });

  test('Ask makes one focused retrieval request with a small evidence budget',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What does John 3:16 mean?',
      translation: 'KJV',
    );
    final result = await AIContextBuilder(retriever).build(request);

    expect(result.request.mode, EdenAiMode.ask);
    expect(retriever.queries, ['John 3:16']);
    expect(retriever.limits, [3]);
    expect(result.request.context.single.label, 'John 3:16');
    expect(result.researchTrail, contains('Bible reference detected'));
  });

  test('Ask retrieves Scripture for explicit Bible topics, not ambiguous words',
      () {
    const planner = EdenAiModeWorkflowPlanner();

    final general = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What is love?',
    ));
    final scientific = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What is the God particle?',
    ));
    final biblical = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What does the Bible say about love?',
    ));

    expect(general.intent, EdenAiQuestionIntent.general);
    expect(general.queries, isEmpty);
    expect(scientific.intent, EdenAiQuestionIntent.general);
    expect(scientific.queries, isEmpty);
    expect(biblical.intent, EdenAiQuestionIntent.biblical);
    expect(biblical.queries, isNotEmpty);
  });

  test('Ask keeps ordinary conversation out of unnecessary source retrieval',
      () {
    const planner = EdenAiModeWorkflowPlanner();
    final plan = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'How are you today?',
    ));

    expect(plan.intent, EdenAiQuestionIntent.general);
    expect(plan.queries, isEmpty);
  });

  test('Study requests verse-centered context for the identified passage',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study John 3:16 in context.',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(
      retriever.queries,
      ['John 3:16', 'John 3:16'],
    );
    expect(retriever.limits, [1, 5]);
    expect(result.request.context, hasLength(2));
    expect(result.request.context.first.label, 'Deep research');
    expect(result.retrievalPlan?.contextRequirement,
        BibleContextRequirement.surroundingVerses);
    expect(result.request.mode, EdenAiMode.study);
    expect(result.researchTrail, contains('Bible reference detected'));
  });

  test(
      'Study retrieves a passage without treating its book as a lexical target',
      () async {
    final retriever = _FakeRetriever();
    final research = _FakeResearchDataSource()
      ..responses['strongs'] = [
        const BibleResearchItem(
          title: 'Genesis 6:1 Greek lexical evidence',
          description: 'Passage-linked original-language records.',
          provenance: 'local Bible research data',
          fields: {
            'Language': 'Greek',
            'Lemma': 'logos',
            'Strong identifier': 'G3056',
          },
        ),
      ]
      ..occurrenceSummaries['G3056'] = const BibleResearchItem(
        title: 'G3056 occurrence summary',
        description: 'Counts from packaged Strong-linked records.',
        provenance: 'Packaged Strong-linked occurrence table',
        fields: {
          'Occurrence records in packaged database': '330',
          'Distinct verse records in packaged database': '300',
        },
      );

    final result = await AIContextBuilder(
      retriever,
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Explain Genesis 6',
      translation: 'KJV',
    ));

    expect(result.request.mode, EdenAiMode.study);
    expect(retriever.queries, contains('Genesis 6'));
    expect(research.searches, isEmpty);
  });

  test('Study gathers lexical evidence for an explicit word question',
      () async {
    final research = _FakeResearchDataSource();
    final result = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'What does the Greek word translated as agape mean?',
      translation: 'KJV',
    ));

    expect(result.retrievalPlan, isNotNull);
    expect(
      result.researchTrail,
      contains(startsWith('Question intent:')),
    );
    expect(
      research.searches,
      containsAll(<Matcher>[
        contains('strongs:agape'),
        contains('hebrew_lexicon:agape'),
        contains('greek_lexicon:agape'),
      ]),
    );
  });

  test(
      'Study limits concurrent original-language enrichment and deduplicates identifiers',
      () async {
    final research = _ConcurrentOriginalLanguageResearchDataSource()
      ..responses['strongs'] = [
        const BibleResearchItem(
          title: 'G25 · Greek',
          description: 'First lexical record.',
          provenance: 'test',
          fields: {
            'Language': 'Greek',
            'Lemma': 'ἀγαπάω',
            'Strong identifier': 'G25',
          },
        ),
        const BibleResearchItem(
          title: 'G25 · Greek duplicate',
          description: 'Duplicate lexical record.',
          provenance: 'test',
          fields: {
            'Language': 'Greek',
            'Lemma': 'ἀγαπάω',
            'Strong identifier': 'G25',
          },
        ),
        const BibleResearchItem(
          title: 'G26 · Greek',
          description: 'Second lexical record.',
          provenance: 'test',
          fields: {
            'Language': 'Greek',
            'Lemma': 'love',
            'Strong identifier': 'G26',
          },
        ),
      ];

    await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study Strong G25 and G26 in John 3:16.',
      translation: 'KJV',
    ));

    expect(research.maximumConcurrentLoads, greaterThan(0));
    expect(research.maximumConcurrentLoads, lessThanOrEqualTo(4));
    expect(research.originalLanguageLoadCounts['G25'], 1);
  });

  test(
      'Study cache separates identical text across Greek and Hebrew lexical categories',
      () async {
    final research = _ConcurrentOriginalLanguageResearchDataSource()
      ..responses['strongs'] = [
        const BibleResearchItem(
          title: 'G25 · Greek',
          description: 'Strong record.',
          provenance: 'test',
          fields: {
            'Language': 'Greek',
            'Lemma': 'agape',
            'Strong identifier': 'G25',
          },
        ),
      ]
      ..responses['greek_lexicon'] = [
        const BibleResearchItem(
          title: 'G25 · Greek',
          description: 'Greek lexical record.',
          provenance: 'test',
          fields: {
            'Language': 'Greek',
            'Lemma': 'agape',
            'Strong identifier': 'G25',
          },
        ),
      ]
      ..responses['hebrew_lexicon'] = [
        const BibleResearchItem(
          title: 'H25 · Hebrew',
          description: 'Hebrew lexical record.',
          provenance: 'test',
          fields: {
            'Language': 'Hebrew',
            'Lemma': 'agape',
            'Strong identifier': 'G25',
          },
        ),
      ];

    await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'What does the Greek word translated as agape mean?',
      translation: 'KJV',
    ));

    expect(research.originalLanguageLoadCounts['G25'], greaterThan(1));
  });

  test('Study object-reported original-language failure permits later recovery',
      () async {
    final research = _ObjectFailureOriginalLanguageDataSource()
      ..responses['strongs'] = [
        const BibleResearchItem(
          title: 'G25 · Greek',
          description: 'Lexical record.',
          provenance: 'test',
          fields: {
            'Language': 'Greek',
            'Lemma': 'agape',
            'Strong identifier': 'G25',
          },
        ),
      ];
    final builder = AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    );
    const request = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study Strong G25 in John 3:16.',
      translation: 'KJV',
    );

    await builder.build(request);
    final recovered = await builder.build(request);

    expect(research.loadCount, 2);
    expect(
      recovered.request.context.any(
        (item) => item.originalLanguageEvidence?.lookupStatus == 'resolved',
      ),
      isTrue,
    );
  });

  test('Study failed local research can recover on a later request', () async {
    final research = _FakeResearchDataSource()..throwOnSearch = true;
    final builder = AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    );

    final failed = await builder.build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study Strong G26 in John 3:16.',
      translation: 'KJV',
    ));
    expect(failed.request.researchRetrievalFailed, isTrue);

    research.throwOnSearch = false;
    research.responses['strongs'] = [
      const BibleResearchItem(
        title: 'G26 · Greek',
        description: 'Recovered lexical record.',
        provenance: 'test',
        fields: {
          'Language': 'Greek',
          'Lemma': 'agape',
          'Strong identifier': 'G26',
        },
      ),
    ];

    final recovered = await builder.build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study Strong G26 in John 3:16.',
      translation: 'KJV',
    ));

    expect(recovered.request.researchRetrievalFailed, isFalse);
    expect(
      recovered.request.context.any(
        (item) => item.label.contains('G26'),
      ),
      isTrue,
    );
  });

  test('Study Strong lookup uses the exact identifier', () async {
    final research = _FakeResearchDataSource();
    await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study Strong G26 in John 3:16.',
      translation: 'KJV',
    ));

    expect(research.searches, contains(startsWith('strongs:G26')));
  });

  test('Study Cross-Reference requests route cross-reference retrieval',
      () async {
    final research = _FakeResearchDataSource();
    await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Give me cross-references for John 3:16.',
      translation: 'KJV',
    ));

    expect(
        research.searches, contains(startsWith('cross_references:John 3:16')));
  });

  test(
      'Study plans multiple investigation types for a multi-dimensional question',
      () {
    const planner = EdenAiModeWorkflowPlanner();
    final plan = planner.plan(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage:
          'Explain John 8:58 in its Greek, historical, and theological context, with cross-references.',
      translation: 'KJV',
    ));

    expect(
      plan.studyInvestigations,
      containsAll(<EdenAiStudyInvestigation>[
        EdenAiStudyInvestigation.passage,
        EdenAiStudyInvestigation.originalLanguage,
        EdenAiStudyInvestigation.historical,
        EdenAiStudyInvestigation.theology,
        EdenAiStudyInvestigation.crossReferences,
      ]),
    );
  });

  test('Study recognizes manuscript and textual criticism investigations', () {
    final plan = const EdenAiModeWorkflowPlanner().plan(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage:
          'Compare the Dead Sea Scrolls, Septuagint and Masoretic textual traditions.',
    ));

    expect(
      plan.studyInvestigations,
      containsAll(<EdenAiStudyInvestigation>[
        EdenAiStudyInvestigation.manuscript,
        EdenAiStudyInvestigation.textualCriticism,
        EdenAiStudyInvestigation.comparison,
      ]),
    );
  });

  test('Study adaptive depth distinguishes direct, focused and deep requests',
      () {
    const planner = EdenAiModeWorkflowPlanner();
    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.study,
            userMessage: 'Who was Moses?',
          ))
          .depth,
      EdenAiStudyDepth.standard,
    );
    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.study,
            userMessage: 'What does the Greek word agape mean?',
          ))
          .depth,
      EdenAiStudyDepth.standard,
    );
    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.study,
            userMessage: 'Explain John 3:16 briefly.',
          ))
          .depth,
      EdenAiStudyDepth.standard,
    );
    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.study,
            userMessage:
                'Investigate in full detail the historical, theological and literary context of Romans 10.',
          ))
          .depth,
      EdenAiStudyDepth.deep,
    );
  });

  test('Study retrieval resolves a short follow-up from the conversation',
      () async {
    final retriever = _FakeRetriever();
    await AIContextBuilder(retriever).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'What happened after that?',
      previousMessages: [
        EdenAiMessage(
          text: 'Explain the Babylonian exile.',
          fromUser: true,
        ),
        EdenAiMessage(
          text: 'The exile followed Jerusalem’s conquest.',
          fromUser: false,
        ),
      ],
      translation: 'KJV',
    ));

    expect(
      retriever.queries.any(
        (query) =>
            query.toLowerCase().contains('babylonian') ||
            query.toLowerCase().contains('exile'),
      ),
      isTrue,
    );
  });

  test('Study retrieval does not reuse history for an unrelated new question',
      () async {
    final retriever = _FakeRetriever();
    await AIContextBuilder(retriever).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Explain photosynthesis.',
      previousMessages: [
        EdenAiMessage(
          text: 'Explain the Babylonian exile.',
          fromUser: true,
        ),
        EdenAiMessage(
          text: 'The exile followed Jerusalem’s conquest.',
          fromUser: false,
        ),
      ],
      translation: 'KJV',
    ));

    expect(retriever.queries, isEmpty);
  });

  test('Research gathers lexical evidence for an explicit word question',
      () async {
    final research = _FakeResearchDataSource();
    await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Word study of love in John 3:16',
      translation: 'KJV',
    ));

    expect(research.searches, contains('strongs:John 3:16:4'));
    expect(research.searches, contains('hebrew_lexicon:love:4'));
    expect(research.searches, contains('greek_lexicon:love:4'));
    expect(research.deepQueries, isEmpty);
  });

  test('Research writing does not require or retrieve a lexical target',
      () async {
    for (final writingRequest in [
      'Write a Facebook post about my new bakery.',
      'Improve my English: I has a new bakery.',
      'Make this sound more professional.',
      'Turn these notes into an article.',
    ]) {
      final retriever = _FakeRetriever();
      final research = _FakeResearchDataSource();
      final result = await AIContextBuilder(
        retriever,
        researchDataSource: research,
      ).build(EdenAiRequest(
        mode: EdenAiMode.research,
        userMessage: writingRequest,
      ));

      expect(result.request.mode, EdenAiMode.research, reason: writingRequest);
      expect(result.request.context, isEmpty, reason: writingRequest);
      expect(retriever.queries, isEmpty, reason: writingRequest);
      expect(research.searches, isEmpty, reason: writingRequest);
    }
  });

  test('Study passage summaries retrieve Scripture without lexical lookup',
      () async {
    final retriever = _FakeRetriever();
    final research = _FakeResearchDataSource();

    final result = await AIContextBuilder(
      retriever,
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Summarize Genesis 6.',
      translation: 'KJV',
    ));

    expect(result.request.mode, EdenAiMode.study);
    expect(retriever.queries, contains('Genesis 6'));
    expect(research.searches, isEmpty);
  });

  test('unexpected local research exceptions are surfaced as retrieval status',
      () async {
    final research = _FakeResearchDataSource()..throwOnDeepResearch = true;
    final result = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study John 3:16 in context',
      translation: 'KJV',
    ));

    expect(result.request.researchRetrievalFailed, isTrue);
    expect(
      result.request.context.any(
        (item) => item.label == 'Deep research dataset',
      ),
      isTrue,
    );
    expect(
      result.researchTrail,
      contains(
          'At least one requested local research query could not be completed'),
    );
  });

  test('clearly general and current questions do not trigger Bible retrieval',
      () async {
    for (final question in [
      'How does photosynthesis work?',
      'What is 25 percent of 800?',
      'What are the latest developments in space exploration?',
    ]) {
      final retriever = _FakeRetriever();
      final result = await AIContextBuilder(retriever).build(EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: question,
      ));

      expect(retriever.queries, isEmpty);
      expect(result.request.context, isEmpty);
      expect(result.researchTrail,
          contains('Local Bible retrieval was not used for this question'));
    }
  });

  test('chooses focused or deeper response depth from the request', () async {
    final builder = AIContextBuilder(_FakeRetriever());
    final direct = await builder.build(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What is hope?',
    ));
    final analytical = await builder.build(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage:
          'Compare the arguments for and against divine sovereignty and human responsibility.',
    ));
    final conciseStudy = await builder.build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Explain John 3:16 briefly.',
    ));

    expect(direct.request.depth, EdenAiStudyDepth.standard);
    expect(analytical.request.depth, EdenAiStudyDepth.deep);
    expect(conciseStudy.request.depth, EdenAiStudyDepth.standard);
  });

  test('reports retrieval failure and preserves a provider-ready request',
      () async {
    final result = await AIContextBuilder(_UnavailableRetriever()).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Who is Jesus?',
        translation: 'KJV',
      ),
    );

    expect(result.request.context, isEmpty);
    expect(result.request.bibleRetrievalFailed, isTrue);
    expect(
      result.researchTrail,
      contains('Local Bible retrieval failed; no search result is available'),
    );
    expect(
      result.researchTrail,
      isNot(contains('No matching local Scripture record found')),
    );
  });

  test(
      'Research deep-research KJV records are used with the default KJV translation',
      () async {
    final research = _FakeResearchDataSource()
      ..deepResponses.add(const BibleResearchItem(
        title: 'John 3:16',
        description: 'KJV-only text',
        provenance: 'KJV Scripture',
      ));

    final result = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Investigate the historical evidence for John 3:16',
    ));

    expect(result.request.translation, 'KJV');
    expect(research.deepQueries, isNotEmpty);
    expect(
      result.request.context.any((item) => item.content == 'KJV-only text'),
      isTrue,
    );
    expect(
      result.request.context.any(
        (item) => item.label == 'Bible text not supplied',
      ),
      isFalse,
    );
  });

  test('reserves evidence space for fresh Scripture when study context exists',
      () async {
    final retriever = _FakeRetriever();
    final request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Who is Jesus?',
      translation: 'KJV',
      context: [
        for (var index = 0; index < 5; index++)
          EdenAiContextItem(
            sourceType: EdenAiSourceType.note,
            label: 'Note $index',
            content: 'Study note $index',
          ),
      ],
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(result.request.context, hasLength(3));
    expect(
      result.request.context.map((item) => item.label),
      ['Note 0', 'Note 1', 'jesus'],
    );
    expect(result.request.context.last.sourceType, EdenAiSourceType.scripture);
    expect(retriever.limits, [1]);
  });

  test('runs independent lookups concurrently and keeps plan ordering',
      () async {
    final retriever = _ConcurrentRetriever();

    final result = await AIContextBuilder(retriever).build(
      const EdenAiRequest(
        mode: EdenAiMode.study,
        userMessage: 'Study the biblical themes of faith and hope',
        translation: 'KJV',
      ),
    );

    expect(retriever.maximumConcurrentRequests, 2);
    expect(retriever.queries, ['faith', 'hope']);
    expect(
      result.request.context.map((item) => item.label),
      ['Deep research', 'faith', 'hope'],
    );
  });

  test('runs local Scripture retrieval with concurrent research evidence',
      () async {
    final researchDataSource = _SignalingResearchDataSource();
    final researchLookupsStarted = Future.wait([
      researchDataSource.searchStarted.future,
      researchDataSource.deepResearchStarted.future,
    ]).then<void>((_) {});
    final result = await AIContextBuilder(
      _WaitForResearchRetriever(researchLookupsStarted),
      researchDataSource: researchDataSource,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.themeAnalysis,
      userMessage: 'Analyze the theme of love in John 3:16',
      translation: 'KJV',
    ));

    expect(result.request.context, isNotEmpty);
  });

  test('Study passage fallback preserves success when one fallback throws',
      () async {
    final retriever = _FallbackPartialRetriever();
    final result = await AIContextBuilder(retriever).build(
      const EdenAiRequest(
        mode: EdenAiMode.study,
        userMessage: 'faith hope',
        translation: 'KJV',
      ),
    );

    expect(
      result.request.context.any((item) => item.label == 'Romans 5:2'),
      isTrue,
    );
    expect(retriever.maximumConcurrentFallbacks, lessThanOrEqualTo(3));
  });

  test('keeps successful evidence when another concurrent lookup fails',
      () async {
    final result = await AIContextBuilder(_PartiallyUnavailableRetriever())
        .build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study the biblical themes of faith and hope',
      translation: 'KJV',
    ));

    expect(result.request.context.map((item) => item.label),
        ['Deep research', 'faith']);
    expect(result.request.bibleRetrievalFailed, isTrue);
    expect(
      result.researchTrail,
      contains(
          '1 local KJV Scripture record(s) supplied before a retrieval failure; evidence may be incomplete'),
    );
  });

  test('recognizes a biblical-person question as suitable for Bible retrieval',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What does Moses teach about the law?',
      translation: 'KJV',
    );

    await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, ['moses OR law']);
  });

  test('Research Compare retrieves each explicit passage separately', () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Research John 3:16 and Romans 8:1',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(
      retriever.queries,
      ['John 3:16', 'Romans 8:1'],
    );
    expect(retriever.limits, [6, 6]);
    expect(
      result.request.context
          .where((item) => item.sourceType == EdenAiSourceType.scripture)
          .map((item) => item.subject),
      ['John 3:16', 'Romans 8:1'],
    );
  });

  test('Research Compare gathers balanced evidence separately for references',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Compare John 3:16 with Romans 8:1',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, ['John 3:16', 'Romans 8:1']);
    expect(retriever.limits, [6, 6]);
    expect(
      result.request.context
          .where((item) => item.sourceType == EdenAiSourceType.scripture)
          .map((item) => item.subject),
      ['John 3:16', 'Romans 8:1'],
    );
  });

  test('Research Compare reserves a bounded slot for existing study context',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Compare John 3:16 with Romans 8:1',
      translation: 'KJV',
      context: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.note,
          label: 'My note',
          content: 'Keep my study note.',
        ),
      ],
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(retriever.limits, [6, 6]);
    expect(result.request.context, hasLength(4));
    expect(
      result.request.context.any((item) => item.label == 'My note'),
      isTrue,
    );
  });

  test('Research Compare extracts and retains two named subjects independently',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Compare faith and works',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, ['faith', 'works']);
    expect(retriever.limits, [6, 6]);
    expect(
      result.request.context
          .where((item) => item.sourceType == EdenAiSourceType.scripture)
          .map((item) => item.subject),
      ['faith', 'works'],
    );
  });

  test('Research Compare does not search the Bible corpus for general subjects',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Compare the Apollo program and the Artemis program',
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, isEmpty);
    expect(
      result.researchTrail,
      contains('Local Bible retrieval was not used for this question'),
    );
    expect(result.request.context, isEmpty);
  });

  test('Research Compare searches only biblical subjects in mixed comparisons',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Compare Abraham and the Roman Republic',
      translation: 'KJV',
    );

    await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, ['Abraham']);
  });

  test('general Deep Theme Analysis does not query Bible-only topic data',
      () async {
    final retriever = _FakeRetriever();
    final research = _FakeResearchDataSource();

    final result = await AIContextBuilder(
      retriever,
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.themeAnalysis,
      depth: EdenAiStudyDepth.deep,
      userMessage: 'Analyze the themes of Hamlet',
    ));

    expect(retriever.queries, isEmpty);
    expect(research.searches, isEmpty);
    expect(research.deepQueries, isEmpty);
    expect(result.request.context, isEmpty);
  });

  test('Research Compare retrieves every named subject', () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage:
          'Compare faith versus hope versus grace versus mercy in the Bible',
      translation: 'KJV',
    );

    await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, ['faith', 'hope', 'grace', 'mercy']);
  });

  test('Research Compare understands difference and compare-to phrasings',
      () async {
    final differenceRetriever = _FakeRetriever();
    final compareToRetriever = _FakeRetriever();

    await AIContextBuilder(differenceRetriever).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'What is the difference between faith and works?',
      translation: 'KJV',
    ));
    await AIContextBuilder(compareToRetriever).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'How does grace compare to law?',
      translation: 'KJV',
    ));

    expect(differenceRetriever.queries, ['faith', 'works']);
    expect(compareToRetriever.queries, ['grace', 'law']);
  });

  test('Research automatically handles an underspecified comparison', () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.compare,
      userMessage: 'Compare Jesus’ message',
      translation: 'KJV',
    );

    await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, isNotEmpty);
  });

  test('Research lexical requests retrieve lexical records and linked passage',
      () async {
    final retriever = _FakeRetriever();
    final research = _FakeResearchDataSource()
      ..responses['strongs'] = [
        const BibleResearchItem(
          title: 'H157 · Hebrew',
          description: 'To love',
          provenance:
              'Strong-linked KJV occurrence; no verified Strong’s definition matched',
          fields: {
            'Language': 'Hebrew',
            'Lemma': 'אָהַב',
            'Strong identifier': 'H157',
            'Transliteration': 'ahab',
          },
          references: [
            BibleResearchReference(
              book: 'John',
              chapter: 3,
              verse: 16,
              text: 'For God so loved the world...',
            ),
          ],
        ),
      ]
      ..responses['hebrew_lexicon'] = [
        const BibleResearchItem(
          title: 'אָהַב',
          description: 'To love',
          provenance: 'Hebrew lexicon · verified database record',
          fields: {
            'Language': 'Hebrew',
            'Lemma': 'אָהַב',
            'Strong identifiers': 'H157',
            'Transliteration': 'ahab',
          },
        ),
      ];
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Word study of love',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(
      retriever,
      researchDataSource: research,
    ).build(request);

    expect(retriever.queries, ['John 3:16']);
    expect(
      research.searches.map((entry) => entry.split(':').first),
      containsAll(['strongs', 'hebrew_lexicon', 'greek_lexicon']),
    );
    expect(research.searches, isNot(contains(startsWith('morphology:'))));
    expect(
      research.searches,
      contains('hebrew_lexicon:love:4'),
    );
    expect(
      result.request.context.any(
        (item) =>
            item.sourceType == EdenAiSourceType.research &&
            item.label.contains('H157'),
      ),
      isTrue,
    );
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.research &&
          item.label == 'אָהַב'),
      isTrue,
    );
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.label == 'John 3:16' &&
          item.translation == 'KJV'),
      isTrue,
    );
    expect(result.request.researchRetrievalFailed, isFalse);
  });

  test('Research retrieves Greek lexicon and contextual usage for a named word',
      () async {
    final research = _FakeResearchDataSource()
      ..responses['strongs'] = [
        const BibleResearchItem(
          title: 'G3056 · Greek · λόγος',
          description: 'KJV usage of the attested Greek form.',
          provenance: 'Greek word morphology and Strong-linked KJV usage',
          fields: {
            'Language': 'Greek',
            'Lemma': 'λόγος',
            'Strong identifier': 'G3056',
          },
        ),
      ]
      ..responses['greek_lexicon'] = [
        const BibleResearchItem(
          title: 'G3056 · λόγος',
          description: 'Source-reported lexical definition.',
          provenance: 'Updated Greek lexicon',
        ),
      ];

    final result = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage:
          'Explain the Greek word λόγος in John 1:1 and its usage in context.',
      translation: 'KJV',
    ));

    expect(
      research.searches.map((entry) => entry.split(':').first),
      containsAll(['strongs', 'greek_lexicon']),
    );
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.research &&
          item.label == 'G3056 · λόγος'),
      isTrue,
    );
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.label == 'John 1:1'),
      isTrue,
    );
    expect(result.request.researchRetrievalFailed, isFalse);
  });

  test('AI context includes exact translation-aware word and phrase evidence',
      () async {
    final wordResearch = _FakeResearchDataSource()
      ..englishWordSummaries['love'] = const BibleResearchItem(
        title: 'love · exact English occurrences',
        description: '3 stored token occurrence(s) in 3 distinct verse(s).',
        provenance: 'KJV word_occurrence',
        fields: {
          'Translation': 'KJV',
          'Occurrence records in packaged database': '3',
        },
      );
    final wordResult = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: wordResearch,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Word study of love',
      translation: 'KJV',
    ));

    expect(wordResearch.englishWordLookups, ['love:KJV:8']);
    expect(
      wordResult.evidencePackage.researchRecords
          .any((item) => item.label == 'love · exact English occurrences'),
      isTrue,
    );

    final phraseResearch = _FakeResearchDataSource()
      ..englishPhraseSummaries['new birth'] = const BibleResearchItem(
        title: 'new birth · exact phrase occurrences',
        description: '2 stored phrase occurrence(s) in 2 distinct verse(s).',
        provenance: 'KJV exact phrase',
      );
    final phraseResult = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: phraseResearch,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Show every occurrence of "new birth"',
      translation: 'KJV',
    ));

    expect(phraseResearch.englishPhraseLookups, ['new birth:KJV:8']);
    expect(
      phraseResult.evidencePackage.researchRecords
          .any((item) => item.label == 'new birth · exact phrase occurrences'),
      isTrue,
    );
  });

  test(
      'exact English occurrences default to KJV when no translation is selected',
      () async {
    final research = _FakeResearchDataSource();
    final result = await AIContextBuilder(
      _FakeRetriever(),
      researchDataSource: research,
    ).build(const EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Word study of love',
    ));

    expect(research.englishWordLookups, ['love:KJV:8']);
    expect(result.request.researchRetrievalFailed, isFalse);
    expect(result.request.translation, 'KJV');
    expect(
      result.evidencePackage.coverageWarnings,
      isNot(contains(contains('no Bible translation is selected'))),
    );
  });

  test(
      'Research identifies explicit natural-language and original-script terms',
      () async {
    for (final (question, target) in [
      ('Word study of love', 'love'),
      ('λόγος', 'λόγος'),
      ('What does the Greek word λόγος mean?', 'λόγος'),
      ('אֱלֹהִים', 'אֱלֹהִים'),
      ('What does the Hebrew word אֱלֹהִים mean?', 'אֱלֹהִים'),
      ('What does agape mean?', 'agape'),
    ]) {
      final research = _FakeResearchDataSource();
      await AIContextBuilder(
        _FakeRetriever(),
        researchDataSource: research,
      ).build(EdenAiRequest(
        mode: EdenAiMode.research,
        userMessage: question,
      ));

      final categories =
          research.searches.map((entry) => entry.split(':').first).toSet();
      final hasGreekScript =
          RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(target);
      final hasHebrewScript = RegExp(r'[\u0590-\u05FF]').hasMatch(target);
      if (hasGreekScript) {
        expect(research.searches, isNot(contains('strongs:$target:6')),
            reason: question);
        expect(categories, isNot(contains('hebrew_lexicon')), reason: question);
        expect(categories, contains('greek_lexicon'), reason: question);
      }
      if (hasHebrewScript) {
        expect(research.searches, isNot(contains('strongs:$target:6')),
            reason: question);
        expect(categories, isNot(contains('greek_lexicon')), reason: question);
        expect(categories, contains('hebrew_lexicon'), reason: question);
      }
      if (!hasGreekScript && !hasHebrewScript) {
        expect(
          research.searches,
          contains('strongs:$target:6'),
          reason: question,
        );
        expect(categories, contains('hebrew_lexicon'), reason: question);
        expect(categories, contains('greek_lexicon'), reason: question);
      }
    }
  });

  test('Cross-Reference uses stored derived cross-reference records', () async {
    final retriever = _FakeRetriever();
    final research = _FakeResearchDataSource()
      ..responses['cross_references'] = [
        const BibleResearchItem(
          title: 'Romans 8:1',
          description: 'There is therefore now no condemnation...',
          provenance:
              'Derived lexical Strong’s overlap; not a published cross-reference source',
          fields: {
            'Relationship': 'LEXICAL_STRONG_OVERLAP',
            'Shared Strong-linked terms': '2',
          },
          references: [
            BibleResearchReference(
              book: 'Romans',
              chapter: 8,
              verse: 1,
              text: 'There is therefore now no condemnation...',
            ),
          ],
        ),
      ];
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.crossReference,
      userMessage: 'Find cross references for John 3:16',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(
      retriever,
      researchDataSource: research,
    ).build(request);

    expect(research.searches.single, startsWith('cross_references:John 3:16:'));
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.research &&
          item.source.contains('not a published cross-reference source')),
      isTrue,
    );
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.label == 'Romans 8:1'),
      isTrue,
    );
  });

  test('Theme Analysis retrieves a verse when its theme is not named yet',
      () async {
    final retriever = _FakeRetriever();
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.themeAnalysis,
      userMessage: 'Analyze the themes in John 3:16',
      translation: 'KJV',
    );

    final result = await AIContextBuilder(retriever).build(request);

    expect(retriever.queries, ['John 3:16']);
    expect(
      result.request.context.any((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.label == 'John 3:16'),
      isTrue,
    );
    expect(
      result.researchTrail,
      contains('Automatically selected local research strategy: themeAnalysis'),
    );
  });

  test(
      'structured original-language evidence preserves status and missing fields',
      () {
    const evidence = EdenAiOriginalLanguageEvidence(
      strongIdentifier: 'G25',
      language: 'Greek',
      lemma: 'ἀγαπάω',
      transliteration: 'agapaō',
      morphologyCode: 'V-PAI-1S',
      strongDefinition: 'to love',
      englishAlignmentGloss: 'love',
      book: 'John',
      chapter: 21,
      verse: 15,
      immediateContext: 'Simon, son of Jonah, do you love me?',
      completeness: 'partial',
      lookupStatus: 'resolved',
      sourceRecordIds: ['STRONGS_WORD:G25', 'INTERLINEAR_WORD:G25'],
    );
    final json = evidence.toJson();

    expect(json['strongIdentifier'], 'G25');
    expect(json['language'], 'Greek');
    expect(json['lemma'], 'ἀγαπάω');
    expect(json['morphologyCode'], 'V-PAI-1S');
    expect(json['lookupStatus'], 'resolved');
    expect(json['completeness'], 'partial');
  });

  test('missing original-language evidence remains backward compatible', () {
    const item = EdenAiContextItem(
      sourceType: EdenAiSourceType.scripture,
      label: 'John 3:16',
      content: 'For God so loved the world.',
    );
    final json = item.evidence?.toJson();

    expect(json, isNull);
    expect(item.originalLanguageEvidence, isNull);
  });

  test('missing and unresolved original-language fields stay unavailable', () {
    const unresolved = EdenAiOriginalLanguageEvidence(
      strongIdentifier: 'G999999',
      completeness: 'missing',
      lookupStatus: 'unresolved',
      sourceRecordIds: [],
    );
    final json = unresolved.toJson();

    expect(json['strongIdentifier'], 'G999999');
    expect(json['lookupStatus'], 'unresolved');
    expect(json['completeness'], 'missing');
    expect(json.containsKey('lemma'), isFalse);
    expect(json.containsKey('transliteration'), isFalse);
    expect(json.containsKey('morphologyCode'), isFalse);

    const failed = EdenAiOriginalLanguageEvidence(
      completeness: 'unknown',
      lookupStatus: 'failed',
      sourceRecordIds: [],
    );
    expect(failed.toJson()['lookupStatus'], 'failed');
  });

  test('mode determines depth without a separate depth selection', () {
    const planner = EdenAiModeWorkflowPlanner();

    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.ask,
            depth: EdenAiStudyDepth.deep,
            userMessage: 'Who is Jesus?',
          ))
          .depth,
      EdenAiStudyDepth.standard,
    );
    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.study,
            userMessage: 'Study faith',
          ))
          .depth,
      EdenAiStudyDepth.deep,
    );
    expect(
      planner
          .plan(const EdenAiRequest(
            mode: EdenAiMode.research,
            userMessage: 'Study faith',
          ))
          .depth,
      EdenAiStudyDepth.deep,
    );
  });
}
