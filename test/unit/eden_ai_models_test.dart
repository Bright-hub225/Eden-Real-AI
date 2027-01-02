import 'dart:typed_data';

import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_sources.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_mode_workflow.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_evidence_normalizer.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_evidence_evaluator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('request correlation ID stays out of the gateway payload', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'A private question.',
      requestId: '123e4567-e89b-42d3-a456-426614174000',
    );

    expect(request.requestId, isNotNull);
    expect(request.toJson().containsKey('requestId'), isFalse);
  });

  test('Ask Bible retrieval status serializes canonically', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Explain John 3:16.',
      translation: 'KJV',
      bibleRetrievalStatus: EdenAiBibleRetrievalStatus.partial,
    );
    expect(request.toJson()['bibleRetrievalStatus'], 'partial');
  });

  test('Ask depth adapts to explicit brevity and deeper questions', () {
    const concise = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Who was Noah? In one sentence.',
    );
    const deep = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage:
          'Explain the historical and theological implications of the flood, including ancient Near Eastern traditions.',
    );
    final planner = const EdenAiModeWorkflowPlanner();
    expect(planner.plan(concise).depth, EdenAiStudyDepth.standard);
    expect(planner.plan(deep).depth, EdenAiStudyDepth.deep);
  });

  test('four public AI modes serialize canonically', () {
    expect(EdenAiMode.values, hasLength(4));
    expect(
      EdenAiMode.values.map((mode) => mode.apiValue),
      containsAll(<String>[
        'ask',
        'study',
        'research',
        'compare',
      ]),
    );
  });

  test('removed mode values restore to their closest supported mode', () {
    expect(
      EdenAiModeContract.fromStoredValue('compare'),
      EdenAiMode.compare,
    );
    expect(
      EdenAiModeContract.fromStoredValue('deep_study'),
      EdenAiMode.study,
    );
    expect(
      EdenAiModeContract.fromStoredValue('deepStudy'),
      EdenAiMode.study,
    );
    expect(
        EdenAiModeContract.fromStoredValue('word_study'), EdenAiMode.research);
    expect(
        EdenAiModeContract.fromStoredValue('wordStudy'), EdenAiMode.research);
  });

  test('Compare and deep Study use supported mode and depth contracts', () {
    const planner = EdenAiModeWorkflowPlanner();
    const compare = EdenAiRequest(
      mode: EdenAiMode.compare,
      userMessage: 'Compare Romans 8:28 and James 2:17',
      translation: 'KJV',
    );
    const deepStudy = EdenAiRequest(
      mode: EdenAiMode.study,
      depth: EdenAiStudyDepth.deep,
      userMessage: 'Study the biblical understanding of the Abrahamic covenant',
      translation: 'KJV',
    );

    final comparePlan = planner.plan(compare);
    final deepPlan = planner.plan(deepStudy);

    expect(comparePlan.queries.map((query) => query.query), isNotEmpty);
    expect(deepPlan.queries.map((query) => query.query), isNotEmpty);
    expect(deepPlan.depth, EdenAiStudyDepth.deep);
  });

  test('diagram requests force bounded Bible evidence retrieval', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Draw Noah’s ark from Genesis 6:15.',
      translation: 'KJV',
      diagramRequest: true,
    );

    final plan = const EdenAiModeWorkflowPlanner().plan(request);

    expect(plan.intent, EdenAiQuestionIntent.biblical);
    expect(plan.queries.map((query) => query.query), contains('Genesis 6:15'));
    expect(plan.depth, EdenAiStudyDepth.deep);
  });
  test('every exposed AI mode serializes to its canonical server identifier',
      () {
    for (final mode in EdenAiMode.values) {
      final request = EdenAiRequest(mode: mode, userMessage: 'Question');
      expect(request.toJson()['mode'], mode.apiValue);
    }
  });

  test('serializes the Research operation and depth independently from mode',
      () {
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      researchOption: EdenAiResearchOption.themeAnalysis,
      depth: EdenAiStudyDepth.deep,
      userMessage: 'Theme analysis of prayer',
    );

    expect(request.toJson()['mode'], 'research');
    expect(request.toJson()['researchOption'], 'theme_analysis');
    expect(request.toJson()['depth'], 'deep');
  });

  test('AI request preserves typed mode and bounded context', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Study this passage',
      context: [
        EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label: 'John 3:16',
            content: 'Verified local verse')
      ],
      incognito: true,
    );

    expect(request.mode, EdenAiMode.research);
    expect(request.context.single.sourceType, EdenAiSourceType.scripture);
    expect(request.incognito, isTrue);
  });

  test('AI request omits null optional fields from JSON', () {
    const request = EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Who is Jesus?',
        conversationId: null);

    final json = request.toJson();

    expect(json, isNot(contains('conversationId')));
    expect(json, isNot(contains('translation')));
    expect(json, isNot(contains('researchOption')));
  });

  test('AI request preserves non-null optional fields in JSON', () {
    const request = EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Who is Jesus?',
        conversationId: 'abc',
        translation: 'KJV');

    final json = request.toJson();

    expect(json['conversationId'], 'abc');
    expect(json['translation'], 'KJV');
  });

  test('serializes selected attachment bytes and diagram intent', () {
    final request = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Explain this plan.',
      diagramRequest: true,
      translation: 'KJV',
      attachments: [
        EdenAiAttachment(
          name: 'plan.txt',
          mimeType: 'text/plain',
          bytes: Uint8List.fromList([65, 66]),
        ),
      ],
    );

    final json = request.toJson();
    final attachment = (json['attachments'] as List).single as Map;

    expect(json['diagramRequest'], isTrue);
    expect(json['translation'], 'KJV');
    expect(attachment['name'], 'plan.txt');
    expect(attachment['mimeType'], 'text/plain');
    expect(attachment['sizeBytes'], 2);
    expect(attachment['base64'], 'QUI=');
  });

  test('AI request serializes the original sequence for an edited turn', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Edited question',
      conversationId: '00000000-0000-4000-8000-000000000001',
      replaceSequenceNumber: 3,
    );

    expect(request.toJson()['replaceSequenceNumber'], 3);
  });

  test('AI request serializes Bible retrieval failure only when present', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Who is Jesus?',
      bibleRetrievalFailed: true,
    );

    expect(request.toJson()['bibleRetrievalFailed'], isTrue);
    expect(
      const EdenAiRequest(mode: EdenAiMode.ask, userMessage: 'Who is Jesus?')
          .toJson(),
      isNot(contains('bibleRetrievalFailed')),
    );
  });

  test('AI context omits a null translation and preserves a selected one', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study these passages',
      context: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:16',
          content: 'Verse text',
        ),
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:17',
          content: 'Verse text',
          translation: 'KJV',
        ),
      ],
    );

    final context = request.toJson()['context'] as List<Map<String, dynamic>>;

    expect(context[0], isNot(contains('translation')));
    expect(context[1]['translation'], 'KJV');
  });

  test('preserves comparison subject attribution through request serialization',
      () {
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Compare faith and works',
      context: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'James 2:17',
          content: 'Faith, if it hath not works, is dead...',
          subject: 'faith',
        ),
      ],
    );

    final context = request.toJson()['context'] as List<Map<String, dynamic>>;
    expect(context.single['subject'], 'faith');
  });

  test('Phase 1C creates structured preliminary interpretation', () {
    const planner = EdenAiModeWorkflowPlanner();
    const bibleRequest = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage:
          'Explain Romans 8:28 briefly and do not include Bible references.',
      depth: EdenAiStudyDepth.standard,
    );
    final bibleInterpretation = planner.interpret(bibleRequest);

    expect(bibleInterpretation.primaryIntent, 'passage_study');
    expect(bibleInterpretation.requestedDepth, EdenAiStudyDepth.standard);
    expect(bibleInterpretation.explicitConstraints,
        containsAll(<String>['brief', 'no_bible_references']));
    expect(bibleInterpretation.passageTargets, contains('Romans 8:28'));
    expect(bibleInterpretation.source, 'flutter_preliminary');

    final json = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: bibleRequest.userMessage,
      preliminaryInterpretation: bibleInterpretation,
    ).toJson();
    expect(json['preliminaryInterpretation'], isA<Map<String, dynamic>>());
  });

  test('Phase 1C preserves general linguistic intent without Bible forcing',
      () {
    const planner = EdenAiModeWorkflowPlanner();
    const request = EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What does morphology mean?',
    );
    final interpretation = planner.interpret(request);

    expect(interpretation.primaryIntent, 'direct_answer');
    expect(interpretation.knowledgeDomains, contains('linguistic'));
    expect(interpretation.knowledgeDomains, isNot(contains('biblical')));
  });

  test(
      'Phase 1C represents multi-part historical and linguistic Study requests',
      () {
    const planner = EdenAiModeWorkflowPlanner();
    const request = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage:
          'Explain the historical background of Acts 13 and identify the significance of the Greek terminology.',
      depth: EdenAiStudyDepth.deep,
    );
    final interpretation = planner.interpret(request);

    expect(interpretation.knowledgeDomains,
        containsAll(<String>['biblical', 'linguistic', 'historical']));
    expect(interpretation.secondaryIntents, contains('multi_domain'));
  });

  test('Phase 1D resolves a supported parousia pronoun follow-up', () {
    final state = deriveEdenConversationState(
      question: 'Where else is it used?',
      history: const [
        EdenAiMessage(text: 'Explain the meaning of parousia.', fromUser: true),
        EdenAiMessage(
          text: 'Parousia means presence or arrival.',
          fromUser: false,
        ),
      ],
    );

    expect(state.activeSubject, 'parousia');
    expect(state.resolution?.status, EdenReferenceResolutionStatus.resolved);
    expect(state.resolution?.selectedEntity, 'parousia');
  });

  test('Phase 1D resolves an ordinal Bible verse reference', () {
    const history = [
      EdenAiMessage(
        text: 'Explain Acts 13:10 and Acts 13:16.',
        fromUser: true,
      ),
    ];
    final previous = deriveEdenConversationState(
      question: history.single.text,
      history: history,
    );
    final state = deriveEdenConversationState(
      question: 'What does the second verse mean?',
      history: history,
      previous: previous,
    );

    expect(state.resolution?.status, EdenReferenceResolutionStatus.resolved);
    expect(state.resolution?.selectedEntity, 'Acts 13:16');
  });

  test('Phase 1D marks an ambiguous person pronoun instead of guessing', () {
    final state = deriveEdenConversationState(
      question: 'Where did he die?',
      history: const [
        EdenAiMessage(
          text: 'Compare Moses and Elijah.',
          fromUser: true,
        ),
        EdenAiMessage(text: 'Both figures are significant.', fromUser: false),
      ],
    );

    expect(state.resolution?.status, EdenReferenceResolutionStatus.ambiguous);
    expect(state.resolution?.clarificationRequired, isTrue);
  });

  test('Phase 1D handles explicit correction and topic transition', () {
    final corrected = deriveEdenConversationState(
      question: 'I meant Elijah.',
      history: const [
        EdenAiMessage(text: 'Compare Moses and Elijah.', fromUser: true),
      ],
    );
    expect(
        corrected.resolution?.status, EdenReferenceResolutionStatus.corrected);
    expect(corrected.resolution?.selectedEntity, 'Elijah');

    final japan = deriveEdenConversationState(
      question: 'What is the capital of Japan?',
      history: const [
        EdenAiMessage(text: 'Explain Genesis 6.', fromUser: true),
      ],
    );
    expect(japan.activeSubject, 'Japan');
    expect(japan.topicLifecycle, 'changing');

    final population = deriveEdenConversationState(
      question: 'What is its population?',
      history: const [
        EdenAiMessage(text: 'What is the capital of Japan?', fromUser: true),
        EdenAiMessage(text: 'Tokyo is the capital of Japan.', fromUser: false),
      ],
      previous: japan,
    );
    expect(
        population.resolution?.status, EdenReferenceResolutionStatus.resolved);
    expect(population.resolution?.selectedEntity, 'Japan');
  });

  test('new self-contained topic drops unrelated active evidence state', () {
    const previous = EdenConversationState(
      activeSubject: 'Genesis 6:1',
      activeEntities: ['Genesis 6:1', 'Moses'],
      activePassages: ['Genesis 6:1'],
      recentSubjects: ['Genesis 6:1'],
      relatedSubjects: ['Moses'],
      openQuestions: ['Old topic question'],
      relevantConstraints: ['brief'],
      establishedClaims: [
        EdenEstablishedClaim(
          text: 'An earlier assistant claim.',
          origin: 'assistant',
        ),
      ],
      evidenceReferences: ['Genesis 6:1'],
    );

    final state = deriveEdenConversationState(
      question: 'Explain John 3:16.',
      history: const [
        EdenAiMessage(text: 'Explain Genesis 6:1.', fromUser: true),
      ],
      previous: previous,
    );

    expect(state.activeSubject, 'John 3:16');
    expect(state.activePassages, ['John 3:16']);
    expect(state.activeEntities, ['John 3:16']);
    expect(state.relatedSubjects, isEmpty);
    expect(state.openQuestions, isEmpty);
    expect(state.relevantConstraints, isEmpty);
    expect(state.establishedClaims, isEmpty);
    expect(state.evidenceReferences, isEmpty);
    expect(state.recentSubjects.take(2), ['John 3:16', 'Genesis 6:1']);

    final returned = deriveEdenConversationState(
      question: 'Return to the previous topic.',
      history: const [
        EdenAiMessage(text: 'Explain Genesis 6:1.', fromUser: true),
      ],
      previous: state,
    );
    expect(returned.activeSubject, 'Genesis 6:1');
    expect(returned.topicLifecycle, 'returning');

    final newPassage = deriveEdenConversationState(
      question: 'Explain Romans 8:1 in the previous chapter context.',
      history: const [
        EdenAiMessage(text: 'Explain Genesis 6:1.', fromUser: true),
      ],
      previous: state,
    );
    expect(newPassage.activeSubject, 'Romans 8:1');
    expect(newPassage.activePassages, ['Romans 8:1']);
  });

  test('standalone general question does not retain earlier Bible evidence',
      () {
    const previous = EdenConversationState(
      activeSubject: 'Genesis 6:1',
      activeEntities: ['Genesis 6:1'],
      activePassages: ['Genesis 6:1'],
      establishedClaims: [
        EdenEstablishedClaim(
          text: 'An earlier biblical answer.',
          origin: 'assistant',
        ),
      ],
      evidenceReferences: ['Genesis 6:1'],
    );

    final state = deriveEdenConversationState(
      question: 'How does photosynthesis work?',
      history: const [
        EdenAiMessage(text: 'Explain Genesis 6:1.', fromUser: true),
      ],
      previous: previous,
    );

    expect(state.activePassages, isEmpty);
    expect(state.activeEntities, isEmpty);
    expect(state.establishedClaims, isEmpty);
    expect(state.evidenceReferences, isEmpty);
  });

  test('resolved follow-up retains its prior subject and evidence state', () {
    const previous = EdenConversationState(
      activeSubject: 'parousia',
      activeEntities: ['parousia'],
      establishedClaims: [
        EdenEstablishedClaim(
          text: 'Prior discussion of parousia.',
          origin: 'assistant',
        ),
      ],
      evidenceReferences: ['Greek lexicon record'],
    );

    final state = deriveEdenConversationState(
      question: 'Where else is it used?',
      history: const [
        EdenAiMessage(text: 'Explain parousia.', fromUser: true),
      ],
      previous: previous,
    );

    expect(state.activeSubject, 'parousia');
    expect(state.resolution?.selectedEntity, 'parousia');
    expect(state.establishedClaims, hasLength(1));
    expect(state.evidenceReferences, ['Greek lexicon record']);
  });

  test('Phase 1D rejects unresolved pronouns and serializes bounded state', () {
    final state = deriveEdenConversationState(
      question: 'What does it mean?',
      history: const [],
    );

    expect(state.resolution?.status, EdenReferenceResolutionStatus.unresolved);
    expect(state.resolution?.clarificationRequired, isTrue);

    final json = state.toJson();
    expect(json['activeSubject'], isA<String>());
    expect(json['recentSubjects'], isA<List>());
  });

  test('preserves retrieval method and classification in context JSON', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Explain this passage',
      context: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'Romans 5:1',
          content: 'Therefore being justified by faith...',
          retrievalMethod: 'KJV phrase/full-text search',
          retrievalClassification: 'phrase',
        ),
      ],
    );

    final context = request.toJson()['context'] as List<Map<String, dynamic>>;
    expect(context.single['retrievalMethod'], 'KJV phrase/full-text search');
    expect(context.single['retrievalClassification'], 'phrase');
  });

  test('Phase 1E serializes and parses a versioned evidence envelope', () {
    const envelope = EdenAiEvidenceEnvelope(
      id: 'EV1-1234567890abcdef',
      category: EdenAiEvidenceCategory.scripture,
      sourceIdentity: 'local_bible_database',
      sourceName: 'Bundled KJV Bible',
      retrievalMethod: 'passage_retrieval',
      retrievalStatus: 'retrieved',
      verification: EdenAiEvidenceVerification.locallyVerified,
      completeness: EdenAiEvidenceCompleteness.fullRecord,
      relatedPassages: ['John 3:16'],
      sourceSpecific: {'translation': 'KJV'},
    );

    expect(envelope.toJson()['contractVersion'], 1);
    expect(EdenAiEvidenceEnvelope.tryParse(envelope.toJson())?.id,
        'EV1-1234567890abcdef');

    final unsupportedVersion = <String, Object?>{
      ...envelope.toJson(),
      'contractVersion': 99,
    };
    expect(EdenAiEvidenceEnvelope.tryParse(unsupportedVersion), isNull);
  });

  test('Phase 1F ranks direct complete evidence above indirect snippets', () {
    const normalizer = EdenAiEvidenceNormalizer();
    const evaluator = EdenAiEvidenceEvaluator();
    final direct = normalizer.normalize(const EdenAiContextItem(
      sourceType: EdenAiSourceType.scripture,
      label: 'John 3:16',
      content: 'For God so loved the world.',
      translation: 'KJV',
      verified: true,
      source: 'local Bible database',
    ));
    final snippet = normalizer.normalize(const EdenAiContextItem(
      sourceType: EdenAiSourceType.research,
      label: 'John overview',
      content: 'A search snippet mentions John 3:16.',
      source: 'Tavily search result',
      verified: false,
    ));

    final result = evaluator.evaluate(
      mode: EdenAiMode.ask,
      question: 'Explain John 3:16.',
      items: [snippet, direct],
    );

    final directResult =
        result.keptItems.singleWhere((item) => item.label == 'John 3:16');
    final snippetResult =
        result.keptItems.singleWhere((item) => item.label == 'John overview');
    expect(directResult.evidence?.evaluation?.totalScore,
        greaterThan(snippetResult.evidence?.evaluation?.totalScore ?? 0));
  });

  test(
      'Phase 1F deduplicates exact external URLs without merging distinct sources',
      () {
    const normalizer = EdenAiEvidenceNormalizer();
    const evaluator = EdenAiEvidenceEvaluator();
    EdenAiContextItem external(String title) => normalizer.normalize(
          EdenAiContextItem(
            sourceType: EdenAiSourceType.research,
            label: title,
            content: 'The same historical report excerpt.',
            source: 'Tavily search result',
            verified: false,
          ),
        );
    final first = external('Nineveh');
    final second = external('Nineveh');
    final firstEnvelope = first.evidence!;
    final normalizedFirst = EdenAiContextItem(
      sourceType: first.sourceType,
      label: first.label,
      content: first.content,
      source: first.source,
      verified: first.verified,
      evidence: EdenAiEvidenceEnvelope(
        id: firstEnvelope.id,
        category: firstEnvelope.category,
        sourceIdentity: 'https://example.org/nineveh',
        sourceName: firstEnvelope.sourceName,
        retrievalMethod: firstEnvelope.retrievalMethod,
        retrievalStatus: firstEnvelope.retrievalStatus,
        verification: firstEnvelope.verification,
        completeness: firstEnvelope.completeness,
        relatedEntities: firstEnvelope.relatedEntities,
        relatedPassages: firstEnvelope.relatedPassages,
        limitations: firstEnvelope.limitations,
        sourceSpecific: const {'url': 'https://example.org/nineveh'},
      ),
    );
    final secondEnvelope = second.evidence!;
    final normalizedSecond = EdenAiContextItem(
      sourceType: second.sourceType,
      label: second.label,
      content: second.content,
      source: second.source,
      verified: second.verified,
      evidence: EdenAiEvidenceEnvelope(
        id: 'EV1-different',
        category: secondEnvelope.category,
        sourceIdentity: 'https://example.org/nineveh?utm_source=eden',
        sourceName: secondEnvelope.sourceName,
        retrievalMethod: secondEnvelope.retrievalMethod,
        retrievalStatus: secondEnvelope.retrievalStatus,
        verification: secondEnvelope.verification,
        completeness: secondEnvelope.completeness,
        relatedEntities: secondEnvelope.relatedEntities,
        relatedPassages: secondEnvelope.relatedPassages,
        limitations: secondEnvelope.limitations,
        sourceSpecific: const {
          'url': 'https://example.org/nineveh?utm_source=eden',
        },
      ),
    );

    final result = evaluator.evaluate(
      mode: EdenAiMode.research,
      question: 'Investigate Nineveh.',
      items: [normalizedFirst, normalizedSecond],
    );

    expect(result.keptItems, hasLength(1));
    expect(result.duplicatePairs, isNotEmpty);
  });

  test('Phase 1F preserves different Scripture translations', () {
    const normalizer = EdenAiEvidenceNormalizer();
    const evaluator = EdenAiEvidenceEvaluator();
    final kjv = normalizer.normalize(const EdenAiContextItem(
      sourceType: EdenAiSourceType.scripture,
      label: 'John 3:16',
      content: 'For God so loved the world.',
      translation: 'KJV',
      verified: true,
      source: 'local Bible database',
    ));
    final esv = normalizer.normalize(const EdenAiContextItem(
      sourceType: EdenAiSourceType.scripture,
      label: 'John 3:16',
      content: 'For God so loved the world.',
      translation: 'ESV',
      verified: true,
      source: 'local Bible database',
    ));

    final result = evaluator.evaluate(
      mode: EdenAiMode.study,
      question: 'Explain John 3:16.',
      items: [kjv, esv],
    );

    expect(result.keptItems, hasLength(2));
    expect(result.duplicatePairs, isEmpty);
  });

  test(
      'Phase 1F identifies different historical reconstructions without adjudication',
      () {
    const normalizer = EdenAiEvidenceNormalizer();
    const evaluator = EdenAiEvidenceEvaluator();
    final earlier = normalizer.normalize(const EdenAiContextItem(
      sourceType: EdenAiSourceType.research,
      label: 'Exodus chronology',
      content: 'One reconstruction dates the Exodus to 1500 BCE.',
      subject: 'Exodus',
      source: 'External source A',
      verified: false,
    ));
    final later = normalizer.normalize(const EdenAiContextItem(
      sourceType: EdenAiSourceType.research,
      label: 'Exodus chronology',
      content: 'Another reconstruction dates the Exodus to 1400 BCE.',
      subject: 'Exodus',
      source: 'External source B',
      verified: false,
    ));

    final result = evaluator.evaluate(
      mode: EdenAiMode.research,
      question: 'Investigate the Exodus chronology.',
      items: [earlier, later],
    );

    expect(
      result.conflicts.any((conflict) =>
          conflict.status ==
          EdenAiEvidenceConflictStatus.differentHistoricalReconstructions),
      isTrue,
    );
  });

  test('Phase 1E normalizes supported evidence without changing source text',
      () {
    const item = EdenAiContextItem(
      sourceType: EdenAiSourceType.scripture,
      label: 'John 3:16',
      content: 'For God so loved the world.',
      translation: 'KJV',
      verified: true,
      source: 'local Bible database',
      retrievalMethod: 'KJV passage retrieval',
    );
    final normalized = const EdenAiEvidenceNormalizer().normalize(item);

    expect(normalized.evidence?.category, EdenAiEvidenceCategory.scripture);
    expect(normalized.evidence?.completeness,
        EdenAiEvidenceCompleteness.fullRecord);
    expect(normalized.evidence?.verification,
        EdenAiEvidenceVerification.locallyVerified);
    expect(normalized.content, item.content);
    expect(normalized.label, item.label);
  });

  test('source bundles reject unknown provenance metadata values', () {
    final bundle = EdenAiSourceBundle.tryParse({
      'status': 'available',
      'sources': [
        {
          'id': 'S1',
          'title': 'Source',
          'url': 'https://example.org/source',
          'excerpt': 'Evidence',
          'sourceFormat': 'full_publication',
          'sourceCategory': 'definitely_primary',
        },
      ],
    });

    expect(bundle, isNotNull);
    expect(bundle!.sources.single.sourceFormat, isNull);
    expect(bundle.sources.single.sourceCategory, isNull);
  });

  test('stored legacy review disclosure is removed from answer text', () {
    final decoded = EdenAiSourceBundle.decodeStoredAnswer(
      'Answer body\n\n'
      'Note: Independent source and answer-quality review was unavailable; '
      'material claims should be treated as unverified.',
    );

    expect(decoded.content, 'Answer body');
  });

  test('source bundle preserves unavailable independent review status', () {
    final bundle = EdenAiSourceBundle.tryParse({
      'status': 'available',
      'sources': const <Object?>[],
      'review': {
        'available': false,
        'status': 'unavailable',
        'claims': const <Object?>[],
      },
    });

    expect(bundle, isNotNull);
    expect(
      bundle!.reviewStatus,
      EdenAiAnswerReviewStatus.unavailable,
    );
  });

  test(
      'stores source links with answers without exposing metadata in answer text',
      () {
    const bundle = EdenAiSourceBundle(
      status: EdenAiSourceLookupStatus.available,
      checkedAt: '2026-01-02T03:04:05.000Z',
      sources: [
        EdenAiExternalSource(
          id: 'S1',
          title: 'Institutional source',
          url: 'https://example.org/research',
          publisher: 'Example Institute',
          excerpt: 'The source states that the archive was founded in 1680.',
          sourceFormat: 'search_snippet',
          sourceCategory: 'institutional',
        ),
      ],
      reviewStatus: EdenAiAnswerReviewStatus.pass,
      reviewedClaims: [
        EdenAiReviewedClaim(
          text: 'The archive was founded in 1680.',
          sourceIds: ['S1'],
          status: EdenAiClaimVerificationStatus.supported,
          verificationStrength: 'exact_excerpt_checked',
        ),
      ],
    );

    final stored = bundle.attachToStoredAnswer('Answer body');
    final decoded = EdenAiSourceBundle.decodeStoredAnswer(stored);

    expect(decoded.content, 'Answer body');
    expect(decoded.sourceBundle?.sources.single.url,
        'https://example.org/research');
    expect(decoded.sourceBundle?.sources.single.excerpt,
        'The source states that the archive was founded in 1680.');
    expect(decoded.sourceBundle?.sources.single.sourceFormat, 'search_snippet');
    expect(
        decoded.sourceBundle?.sources.single.sourceCategory, 'institutional');
    expect(decoded.sourceBundle?.status, EdenAiSourceLookupStatus.available);
    expect(decoded.sourceBundle?.reviewStatus, EdenAiAnswerReviewStatus.pass);
    expect(decoded.sourceBundle?.reviewedClaims.single.status,
        EdenAiClaimVerificationStatus.supported);
  });
}
