import '../../bible/domain/bible_reference_parser.dart';
import '../../bible/domain/bible_retrieval_planner.dart';
import 'eden_ai_models.dart';

enum EdenAiQuestionIntent {
  biblical,
  lexical,
  mixed,
  historical,
  currentInformation,
  general,
  unknown,
}

enum EdenAiStudyInvestigation {
  passage,
  verseByVerse,
  wordStudy,
  originalLanguage,
  strongs,
  personality,
  event,
  historical,
  geography,
  theology,
  chronology,
  archaeology,
  manuscript,
  textualCriticism,
  crossReferences,
  contradiction,
  comparison,
  general,
}

enum EdenAiResearchInvestigation {
  biblicalHistory,
  worldHistory,
  civilization,
  dynasty,
  city,
  geography,
  archaeology,
  manuscript,
  textualCriticism,
  theology,
  churchHistory,
  religiousMovement,
  comparativeHistory,
  chronology,
  literature,
  primarySources,
  academicResearch,
  prophecyFulfilment,
  general,
}

class EdenAiRetrievalQuery {
  const EdenAiRetrievalQuery(
    this.query, {
    required this.limit,
    this.subject,
    this.contextBefore = 0,
    this.contextAfter = 0,
  });

  final String query;
  final int limit;
  final String? subject;
  final int contextBefore;
  final int contextAfter;
}

class EdenAiResearchQuery {
  const EdenAiResearchQuery({
    required this.category,
    required this.query,
    required this.limit,
  });

  final String category;
  final String query;
  final int limit;
}

class EdenAiModeWorkflowPlan {
  const EdenAiModeWorkflowPlan({
    required this.intent,
    required this.queries,
    this.researchQueries = const [],
    this.studyInvestigations = const [],
    this.researchInvestigations = const [],
    required this.maxItems,
    required this.depth,
    this.researchOption,
    required this.bibleRetrievalPlan,
  });

  final EdenAiQuestionIntent intent;
  final List<EdenAiRetrievalQuery> queries;
  final List<EdenAiResearchQuery> researchQueries;
  final List<EdenAiStudyInvestigation> studyInvestigations;
  final List<EdenAiResearchInvestigation> researchInvestigations;
  final int maxItems;
  final EdenAiStudyDepth depth;
  final EdenAiResearchOption? researchOption;
  final BibleRetrievalPlan bibleRetrievalPlan;
}

class EdenAiModeWorkflowPlanner {
  const EdenAiModeWorkflowPlanner();

  EdenAiModeWorkflowPlan plan(EdenAiRequest request, {int? maxItems}) {
    final question = request.userMessage.trim();
    final studyQuestion = request.mode == EdenAiMode.study
        ? _contextualStudyQuestion(request, question)
        : question;
    final studyReference = _findReference(studyQuestion);
    final depth = switch (request.mode) {
      EdenAiMode.ask => _requiresDeepAnalysis(question)
          ? EdenAiStudyDepth.deep
          : EdenAiStudyDepth.standard,
      EdenAiMode.study => _studyDepth(question, studyReference),
      EdenAiMode.research ||
      EdenAiMode.compare =>
        _requestsConciseAnswer(question)
            ? EdenAiStudyDepth.standard
            : EdenAiStudyDepth.deep,
    };
    const maximumStudyContextItems = 100;
    final requestedBudget = maxItems ??
        (request.mode == EdenAiMode.study
            ? maximumStudyContextItems
            : 1 << 30);
    final evidenceBudget = request.mode == EdenAiMode.study
        ? requestedBudget.clamp(0, maximumStudyContextItems).toInt()
        : requestedBudget < 0
            ? 0
            : requestedBudget;
    final attachedReference = _attachedReference(request.context);
    final reference =
        _findReference(question) ?? studyReference ?? attachedReference;
    final studyInvestigations = request.mode == EdenAiMode.study
        ? _detectStudyInvestigations(
            studyQuestion,
            reference,
            _extractWordTarget(studyQuestion),
          )
        : const <EdenAiStudyInvestigation>[];
    final researchInvestigations = request.mode == EdenAiMode.research
        ? _detectResearchInvestigations(question)
        : const <EdenAiResearchInvestigation>[];
    final writingWithoutEvidenceRequest =
        _writingRequestPattern.hasMatch(question) &&
            reference == null &&
            !_explicitBibleEvidenceRequestPattern.hasMatch(question);
    final bibleRetrievalPlan = const BibleRetrievalPlanner().plan(
      [
        studyQuestion,
        if (attachedReference != null && reference == attachedReference)
          attachedReference,
      ].join(' '),
      queryBudget: evidenceBudget,
      resultLimit: evidenceBudget,
    );
    if (request.diagramRequest) {
      final diagramReferences = _findReferences(question);
      final diagramQueries = diagramReferences.isNotEmpty
          ? diagramReferences
              .take(evidenceBudget < 1 ? 1 : evidenceBudget)
              .map((reference) => EdenAiRetrievalQuery(
                    reference,
                    limit: _min(evidenceBudget, 8),
                  ))
              .toList()
          : [
              EdenAiRetrievalQuery(
                _topicQuery(question),
                limit: _min(evidenceBudget, 8),
              ),
            ];
      return EdenAiModeWorkflowPlan(
        intent: EdenAiQuestionIntent.biblical,
        queries: diagramQueries,
        studyInvestigations: studyInvestigations,
        researchInvestigations: researchInvestigations,
        maxItems: evidenceBudget,
        depth: EdenAiStudyDepth.deep,
        bibleRetrievalPlan: bibleRetrievalPlan,
      );
    }
    if (writingWithoutEvidenceRequest) {
      return EdenAiModeWorkflowPlan(
        intent: EdenAiQuestionIntent.general,
        queries: const [],
        studyInvestigations: studyInvestigations,
        researchInvestigations: researchInvestigations,
        maxItems: request.mode == EdenAiMode.ask
            ? _min(evidenceBudget, 3)
            : evidenceBudget,
        depth: depth,
        bibleRetrievalPlan: bibleRetrievalPlan,
      );
    }
    final hasBiblicalSignal = (request.mode == EdenAiMode.ask
            ? _hasBiblicalAskSignal(question)
            : _hasBiblicalSignal(
                request.mode == EdenAiMode.study ? studyQuestion : question,
              )) ||
        (attachedReference != null &&
            (request.mode == EdenAiMode.ask
                ? _hasBiblicalAskSignal(attachedReference)
                : _hasBiblicalSignal(attachedReference))) ||
        bibleRetrievalPlan.bookReferences.isNotEmpty ||
        bibleRetrievalPlan.chapterRanges.isNotEmpty;
    final isAskCasualConversation = request.mode == EdenAiMode.ask &&
        _askCasualConversationPattern.hasMatch(question);
    final needsCurrentSources = !isAskCasualConversation &&
        _currentInformationPattern.hasMatch(question);
    final retrievalQuestion =
        request.mode == EdenAiMode.study ? studyQuestion : question;
    final requestsHistoricalEvidence = !isAskCasualConversation &&
        _historicalInformationPattern.hasMatch(retrievalQuestion);
    final wordTarget = (request.mode == EdenAiMode.research ||
            request.mode == EdenAiMode.study)
        ? _extractWordTarget(retrievalQuestion)
        : null;
    final isResearchLexicalRequest = (request.mode == EdenAiMode.research ||
            request.mode == EdenAiMode.study) &&
        wordTarget != null &&
        (_explicitLexicalIntentPattern.hasMatch(retrievalQuestion) ||
            RegExp(r'\b[HG]\d+\b', caseSensitive: false)
                .hasMatch(retrievalQuestion) ||
            _hasGreekScript(wordTarget) ||
            _hasHebrewScript(wordTarget));
    final hasLexicalSignal = isResearchLexicalRequest;
    final intent = isResearchLexicalRequest
        ? EdenAiQuestionIntent.lexical
        : needsCurrentSources
            ? (hasBiblicalSignal
                ? EdenAiQuestionIntent.mixed
                : EdenAiQuestionIntent.currentInformation)
            : requestsHistoricalEvidence
                ? EdenAiQuestionIntent.historical
                : hasBiblicalSignal
                    ? EdenAiQuestionIntent.biblical
                    : hasLexicalSignal
                        ? EdenAiQuestionIntent.lexical
                        : question.isEmpty
                            ? EdenAiQuestionIntent.unknown
                            : EdenAiQuestionIntent.general;

    final isModeSpecificResearch = request.mode == EdenAiMode.research ||
        request.mode == EdenAiMode.compare;
    final useBible = hasBiblicalSignal || hasLexicalSignal;
    if ((!useBible && !isModeSpecificResearch) || evidenceBudget == 0) {
      return EdenAiModeWorkflowPlan(
        intent: intent,
        queries: const [],
        studyInvestigations: studyInvestigations,
        researchInvestigations: researchInvestigations,
        maxItems: evidenceBudget,
        depth: depth,
        bibleRetrievalPlan: bibleRetrievalPlan,
      );
    }
    final references = _findReferences(question).where((reference) {
      return !bibleRetrievalPlan.chapterRanges.any((range) =>
          reference.toLowerCase() ==
          '${range.book} ${range.startChapter}'.toLowerCase());
    }).toList();
    if (attachedReference != null && !references.contains(attachedReference)) {
      references.add(attachedReference);
    }
    final researchOption =
        request.mode == EdenAiMode.research && !isResearchLexicalRequest
            ? _selectResearchOption(question, references)
            : null;
    if (references.isEmpty &&
        (bibleRetrievalPlan.bookReferences.isNotEmpty ||
            bibleRetrievalPlan.chapterRanges.isNotEmpty)) {
      return EdenAiModeWorkflowPlan(
        intent: intent,
        queries: const [],
        studyInvestigations: studyInvestigations,
        researchInvestigations: researchInvestigations,
        maxItems: request.mode == EdenAiMode.ask
            ? _min(evidenceBudget, 3)
            : evidenceBudget,
        depth: depth,
        researchOption: researchOption,
        bibleRetrievalPlan: bibleRetrievalPlan,
      );
    }
    final compareSubjects = request.mode == EdenAiMode.research &&
            researchOption == EdenAiResearchOption.compare
        ? _extractComparisonSubjects(question, references)
        : const <String>[];
    final queries = <EdenAiRetrievalQuery>[];
    final researchQueries = <EdenAiResearchQuery>[];
    final isDeep = depth == EdenAiStudyDepth.deep;

    switch (request.mode) {
      case EdenAiMode.ask:
        if (useBible) {
          if (references.length > 1) {
            for (final passage in references.take(evidenceBudget)) {
              queries.add(EdenAiRetrievalQuery(passage, limit: 1));
            }
          } else {
            queries.add(EdenAiRetrievalQuery(
              reference ?? _topicQuery(question),
              limit: _min(evidenceBudget, isDeep ? 6 : 3),
            ));
          }
        }
      case EdenAiMode.study:
        if (useBible) {
          if (isResearchLexicalRequest) {
            if (reference != null) {
              queries.add(EdenAiRetrievalQuery(
                reference,
                limit: reference.contains(':') && isDeep ? 3 : 1,
                contextBefore: isDeep ? 2 : 0,
                contextAfter: isDeep ? 2 : 0,
              ));
            }
            _addLexicalResearchQueries(
              researchQueries,
              wordTarget,
              isDeep: isDeep,
            );
          } else {
            _addPassageQueries(
                queries, studyQuestion, reference, evidenceBudget,
                includeTopicQuery: true,
                includeAdditionalPassages: isDeep,
                topicCount: isDeep ? 4 : 2);
            if (_requestsCrossReferences(studyQuestion) && reference != null) {
              researchQueries.add(EdenAiResearchQuery(
                category: 'cross_references',
                query: reference,
                limit: isDeep ? 12 : 5,
              ));
            }
          }
        }
      case EdenAiMode.research:
        if (isResearchLexicalRequest) {
          if (reference != null) {
            queries.add(EdenAiRetrievalQuery(reference, limit: 1));
            researchQueries.add(EdenAiResearchQuery(
              category: 'strongs',
              query: reference,
              limit: 4,
            ));
          }
          _addLexicalResearchQueries(
            researchQueries,
            wordTarget,
            isDeep: isDeep,
          );
        } else {
          switch (researchOption) {
            case EdenAiResearchOption.compare:
              if (compareSubjects.length < 2) {
                if (useBible) {
                  _addPassageQueries(
                    queries,
                    question,
                    reference,
                    evidenceBudget,
                    includeTopicQuery: true,
                    includeAdditionalPassages: true,
                    topicCount: 4,
                  );
                }
              } else {
                final biblicalSubjects =
                    compareSubjects.where(_hasBiblicalSignal).toList();
                var remainingComparisonBudget =
                    evidenceBudget - _min(2, request.context.length);
                for (var index = 0; index < biblicalSubjects.length; index++) {
                  final subjectsLeft = biblicalSubjects.length - index;
                  final perSubjectBudget = _min(
                    isDeep ? 6 : 4,
                    (remainingComparisonBudget / subjectsLeft).ceil(),
                  );
                  if (perSubjectBudget == 0) break;
                  final subject = biblicalSubjects[index];
                  queries.add(EdenAiRetrievalQuery(
                    subject,
                    limit: perSubjectBudget,
                    subject: subject,
                  ));
                  remainingComparisonBudget -= perSubjectBudget;
                }
              }
            case EdenAiResearchOption.crossReference:
              if (reference != null && reference.contains(':')) {
                queries.add(
                    EdenAiRetrievalQuery(reference, limit: isDeep ? 3 : 1));
                researchQueries.add(EdenAiResearchQuery(
                  category: 'cross_references',
                  query: reference,
                  limit: isDeep ? 12 : 5,
                ));
              } else if (useBible) {
                _addPassageQueries(
                  queries,
                  question,
                  reference,
                  evidenceBudget,
                  includeTopicQuery: true,
                  includeAdditionalPassages: true,
                  topicCount: 4,
                );
              }
            case EdenAiResearchOption.themeAnalysis:
              final themes = hasBiblicalSignal
                  ? _topicTerms(question).take(isDeep ? 3 : 1).toList()
                  : const <String>[];
              if (themes.isEmpty) {
                if (!hasBiblicalSignal) {
                  break;
                }
                if (reference != null) {
                  queries.add(EdenAiRetrievalQuery(
                    reference,
                    limit: reference.contains(':') ? (isDeep ? 4 : 3) : 8,
                  ));
                }
              } else {
                for (final theme in themes) {
                  queries.add(EdenAiRetrievalQuery(
                    theme,
                    limit: isDeep ? 4 : 3,
                    subject: theme,
                  ));
                }
              }
            case null:
              if (useBible) {
                _addPassageQueries(
                  queries,
                  question,
                  reference,
                  evidenceBudget,
                  includeTopicQuery: true,
                  includeAdditionalPassages: true,
                  topicCount: 4,
                );
              }
          }
        }
      case EdenAiMode.compare:
        final subjects = _extractComparisonSubjects(question, references);
        if (subjects.length >= 2) {
          var remaining = evidenceBudget;
          for (final subject in subjects.take(2)) {
            if (remaining <= 0) break;
            final limit = remaining >= 4 ? 4 : remaining;
            queries.add(EdenAiRetrievalQuery(
              subject,
              limit: limit,
              subject: subject,
            ));
            remaining -= limit;
          }
        } else if (useBible) {
          _addPassageQueries(
            queries,
            question,
            reference,
            evidenceBudget,
            includeTopicQuery: true,
            includeAdditionalPassages: true,
            topicCount: 4,
          );
        }
    }

    return EdenAiModeWorkflowPlan(
      intent: intent,
      queries: queries,
      researchQueries: researchQueries,
      studyInvestigations: studyInvestigations,
      researchInvestigations: researchInvestigations,
      depth: depth,
      researchOption: researchOption,
      bibleRetrievalPlan: bibleRetrievalPlan,
      maxItems: request.mode == EdenAiMode.ask && !isDeep
          ? _min(evidenceBudget, 3)
          : evidenceBudget,
    );
  }

  EdenAiRequestUnderstanding interpret(
    EdenAiRequest request, {
    EdenAiModeWorkflowPlan? plan,
  }) {
    final effectivePlan = plan ?? this.plan(request);
    final question = request.userMessage.trim();
    final lower = question.toLowerCase();
    final references = _findReferences(question);
    final wordTarget = _extractWordTarget(question);
    final explicitConstraints = <String>[];
    var responseFormat = 'natural';
    var requestedDepth = effectivePlan.depth;

    if (RegExp(r'\bone\s+sentence\b|in\s+one\s+sentence', caseSensitive: false)
        .hasMatch(question)) {
      explicitConstraints.add('one_sentence');
      responseFormat = 'one_sentence';
    }
    if (RegExp(r'\bone\s+line\b|in\s+one\s+line', caseSensitive: false)
        .hasMatch(question)) {
      explicitConstraints.add('one_line');
      responseFormat = 'one_line';
    }
    if (RegExp(r'\bbrief(?:ly)?\b|\bshort\s+answer\b|\bonly\s+the\s+answer\b',
            caseSensitive: false)
        .hasMatch(question)) {
      explicitConstraints.add('brief');
      responseFormat = 'brief';
      requestedDepth = EdenAiStudyDepth.standard;
    }
    if (RegExp(r'\b(?:in\s+detail|explain\s+deeply|comprehensive|thorough)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      explicitConstraints.add('deep');
      requestedDepth = EdenAiStudyDepth.deep;
    }
    if (RegExp(
            r'\b(?:without|no)\s+(?:bible|biblical|scripture)\s+(?:references?|passages?|verses?)\b|'
            r'\b(?:do\s+not|don(?:\x27)?t)\s+(?:include|add|use)\s+(?:bible|biblical|scripture)\s+(?:references?|passages?|verses?)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      explicitConstraints.add('no_bible_references');
    }
    if (RegExp(r'\bcompare\b|\bcontrast\b|\bdifference\s+between\b',
            caseSensitive: false)
        .hasMatch(question)) {
      explicitConstraints.add('comparison');
      responseFormat =
          responseFormat == 'natural' ? 'comparison' : responseFormat;
    }

    final knowledgeDomains = <String>[];
    if (_hasBiblicalSignal(question)) knowledgeDomains.add('biblical');
    final isExplicitLinguisticRequest =
        effectivePlan.intent == EdenAiQuestionIntent.lexical ||
            request.mode != EdenAiMode.ask &&
                _explicitLexicalIntentPattern.hasMatch(question) ||
            wordTarget != null &&
                (_hasGreekScript(wordTarget) || _hasHebrewScript(wordTarget));
    if (isExplicitLinguisticRequest) {
      knowledgeDomains.add('linguistic');
    }
    if (RegExp(
            r'\b(?:terminology|morphology|lexical|lemma|grammar|linguistic)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      knowledgeDomains.add('linguistic');
    }
    if (_historicalInformationPattern.hasMatch(question) ||
        lower.contains('empire') ||
        lower.contains('kingdom')) {
      knowledgeDomains.add('historical');
    }
    if (RegExp(r'\b(?:geography|location|city|town|mountain|river|sea)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      knowledgeDomains.add('geographical');
    }
    if (RegExp(r'\b(?:theology|doctrine|interpretation|denomination)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      knowledgeDomains.add('theological');
    }
    if (knowledgeDomains.isEmpty) knowledgeDomains.add('general');

    String primaryIntent;
    String taskCategory;
    final secondaryIntents = <String>[];
    if (explicitConstraints.contains('comparison')) {
      primaryIntent = 'comparison';
      taskCategory = 'comparison';
    } else if (isExplicitLinguisticRequest) {
      primaryIntent = 'word_study';
      taskCategory = 'word_study';
    } else if (references.isNotEmpty &&
        (request.mode == EdenAiMode.study ||
            lower.contains('passage') ||
            lower.contains('verse'))) {
      primaryIntent = 'passage_study';
      taskCategory = 'passage_study';
    } else if (request.mode == EdenAiMode.research) {
      primaryIntent = 'academic_investigation';
      taskCategory = 'academic_investigation';
    } else if (effectivePlan.intent == EdenAiQuestionIntent.historical) {
      primaryIntent = 'historical_investigation';
      taskCategory = 'historical_investigation';
    } else if (RegExp(r'\b(?:explain|describe|teach|meaning|why)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      primaryIntent = 'explanation';
      taskCategory = 'explanation';
    } else if (RegExp(r'\b(?:write|draft|edit|rewrite|summarize)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      primaryIntent = 'writing';
      taskCategory = 'writing';
    } else {
      primaryIntent = 'direct_answer';
      taskCategory = 'direct_answer';
    }

    if (references.length > 1) secondaryIntents.add('multi_passage');
    if (knowledgeDomains.length > 1) {
      secondaryIntents.add('multi_domain');
    }
    if (RegExp(
            r'\b(?:explain that further|what does it mean|compare the two|continue|another example|why did you say that)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      secondaryIntents.add('follow_up');
    }

    final requiredEvidence = <String>[];
    if (_hasBiblicalSignal(question) || references.isNotEmpty) {
      requiredEvidence.add('bible_context');
    }
    if (isExplicitLinguisticRequest) {
      requiredEvidence.add('original_language');
    }
    if (_historicalInformationPattern.hasMatch(question)) {
      requiredEvidence.add('historical_sources');
    }
    if (knowledgeDomains.contains('geographical')) {
      requiredEvidence.add('biblical_geography');
    }
    if (knowledgeDomains.contains('theological')) {
      requiredEvidence.add('theological_context');
    }
    if (request.previousMessages.isNotEmpty) {
      requiredEvidence.add('conversation_context');
    }

    final ambiguities = <String>[];
    if (RegExp(r'\b(?:it|that|the first|the second|the two|he|she)\b',
                caseSensitive: false)
            .hasMatch(question) &&
        request.previousMessages.isEmpty) {
      ambiguities.add('pronoun_or_reference_without_history');
    }
    if (references.isEmpty &&
        effectivePlan.intent == EdenAiQuestionIntent.unknown) {
      ambiguities.add('subject_not_resolved');
    }

    final resolvedEntities = <String>[
      ...references,
      if (wordTarget != null && wordTarget.isNotEmpty) wordTarget,
    ];
    final subject = resolvedEntities.isNotEmpty
        ? resolvedEntities.join(', ')
        : question
            .replaceFirst(
              RegExp(
                r'^(?:please\s+)?(?:explain|describe|analy(?:se|ze)|compare|study|research|investigate)\s+',
                caseSensitive: false,
              ),
              '',
            )
            .trim();

    return EdenAiRequestUnderstanding(
      primaryIntent: primaryIntent,
      secondaryIntents: secondaryIntents,
      subject: subject.isEmpty ? 'unknown' : subject,
      resolvedEntities: resolvedEntities,
      knowledgeDomains: knowledgeDomains,
      taskCategory: taskCategory,
      explicitConstraints: explicitConstraints,
      responseFormat: responseFormat,
      requestedDepth: requestedDepth,
      passageTargets: references,
      followUpStatus: secondaryIntents.contains('follow_up')
          ? 'explicit_follow_up'
          : request.previousMessages.isNotEmpty &&
                  (lower.contains('that') ||
                      lower.contains('it') ||
                      lower.contains('continue'))
              ? 'possible_follow_up'
              : 'none',
      requiredEvidence: requiredEvidence,
      ambiguities: ambiguities,
      confidence: ambiguities.isNotEmpty
          ? 0.55
          : resolvedEntities.isNotEmpty
              ? 0.9
              : 0.75,
      clarificationRequired: false,
      source: 'flutter_preliminary',
    );
  }

  void _addLexicalResearchQueries(
    List<EdenAiResearchQuery> queries,
    String wordTarget, {
    required bool isDeep,
  }) {
    final limit = isDeep ? 6 : 3;
    final isStrongNumber =
        RegExp(r'^[HG]\d+$', caseSensitive: false).hasMatch(wordTarget);
    if (isStrongNumber) {
      queries.add(EdenAiResearchQuery(
        category: 'strongs',
        query: wordTarget,
        limit: limit,
      ));
      return;
    }

    final hasGreekScript = _hasGreekScript(wordTarget);
    final hasHebrewScript = _hasHebrewScript(wordTarget);
    if (hasGreekScript) {
      queries.add(EdenAiResearchQuery(
        category: 'greek_lexicon',
        query: wordTarget,
        limit: isDeep ? 4 : 2,
      ));
    } else if (hasHebrewScript) {
      queries.add(EdenAiResearchQuery(
        category: 'hebrew_lexicon',
        query: wordTarget,
        limit: isDeep ? 4 : 2,
      ));
    } else {
      queries
        ..add(EdenAiResearchQuery(
          category: 'strongs',
          query: wordTarget,
          limit: limit,
        ))
        ..add(EdenAiResearchQuery(
          category: 'hebrew_lexicon',
          query: wordTarget,
          limit: isDeep ? 4 : 2,
        ))
        ..add(EdenAiResearchQuery(
          category: 'greek_lexicon',
          query: wordTarget,
          limit: isDeep ? 4 : 2,
        ));
    }
  }

  String? _attachedReference(List<EdenAiContextItem> context) {
    for (final item in context) {
      if (item.label != 'Attached Bible reference') continue;
      final reference = _findReference(item.content);
      if (reference != null) return reference;
    }
    return null;
  }

  EdenAiResearchOption? _selectResearchOption(
    String question,
    List<String> references,
  ) {
    if (RegExp(
      r'\b(cross[- ]references?|related passages?|related verses?|parallel passages?)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      return EdenAiResearchOption.crossReference;
    }
    if (references.length > 1 ||
        RegExp(r'\b(compare|contrast|difference between)\b',
                caseSensitive: false)
            .hasMatch(question)) {
      return EdenAiResearchOption.compare;
    }
    if (RegExp(r'\b(themes?|topic analysis|thematic)\b', caseSensitive: false)
            .hasMatch(question) ||
        _hasBiblicalSignal(question)) {
      return EdenAiResearchOption.themeAnalysis;
    }
    return null;
  }

  void _addPassageQueries(
    List<EdenAiRetrievalQuery> queries,
    String question,
    String? reference,
    int budget, {
    required bool includeTopicQuery,
    bool includeAdditionalPassages = false,
    int topicCount = 1,
  }) {
    var remaining = budget;
    if (reference != null) {
      final exactLimit = reference.contains(':') ? 1 : _min(4, remaining);
      if (exactLimit > 0) {
        queries.add(EdenAiRetrievalQuery(reference, limit: exactLimit));
        remaining -= exactLimit;
      }
      if (reference.contains(':') && remaining > 0) {
        final contextLimit = _min(5, remaining);
        queries.add(EdenAiRetrievalQuery(
          reference,
          limit: contextLimit,
          contextBefore: 2,
          contextAfter: 2,
        ));
        remaining -= contextLimit;
      }
    }
    if (includeAdditionalPassages && remaining > 0) {
      final additional = _findReferences(question)
          .where((item) => item != reference)
          .take(2)
          .toList();
      for (final item in additional) {
        if (remaining == 0) break;
        queries.add(EdenAiRetrievalQuery(item, limit: 1));
        remaining -= 1;
      }
    }
    if (includeTopicQuery && remaining > 0 && reference != question) {
      _addTopicQueries(queries, question, remaining, topicCount);
    }
  }

  void _addTopicQueries(
    List<EdenAiRetrievalQuery> queries,
    String question,
    int budget,
    int maxTerms,
  ) {
    final terms = _topicTerms(question).take(maxTerms).toList();
    if (terms.isEmpty) return;
    var remaining = budget;
    for (var index = 0; index < terms.length && remaining > 0; index++) {
      final termsLeft = terms.length - index;
      final limit = (remaining / termsLeft).ceil();
      queries.add(EdenAiRetrievalQuery(terms[index], limit: limit));
      remaining -= limit;
    }
  }

  List<String> _topicTerms(String question) {
    var withoutReferences = question;
    for (final reference in _findReferences(question)) {
      withoutReferences = withoutReferences.replaceFirst(reference, ' ');
    }
    final terms = withoutReferences
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((term) =>
            term.length > 2 &&
            !_stopWords.contains(term) &&
            !_bibleBookNamePattern.hasMatch(term))
        .toSet()
        .toList();
    return terms;
  }

  String _topicQuery(String question) {
    final terms = _topicTerms(question);
    return terms.isEmpty ? question : terms.join(' OR ');
  }

  List<EdenAiResearchInvestigation> _detectResearchInvestigations(
    String question,
  ) {
    final investigations = <EdenAiResearchInvestigation>{};
    if (RegExp(
      r'\b(?:biblical|bible|scripture|canonical|church|theology|doctrine|council|reformation)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.biblicalHistory);
    }
    if (RegExp(
      r'\b(?:world history|empire|kingdom|dynasty|civilization|civilizations|war|migration|colonial|nation|government|babylonian|assyrian|persian|egyptian|roman|greek)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.worldHistory);
    }
    if (RegExp(r'\b(?:civilization|society|culture)\b', caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.civilization);
    }
    if (RegExp(r'\b(?:dynasty|dynasties|succession|ruler|king|queen)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.dynasty);
    }
    if (RegExp(
            r'\b(?:city|cities|town|village|location|geography|territory|border|route)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.city);
      investigations.add(EdenAiResearchInvestigation.geography);
    }
    if (RegExp(
            r'\b(?:archaeology|archaeological|excavation|artifact|inscription|stratigraphy)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.archaeology);
    }
    if (RegExp(
            r'\b(?:manuscript|palaeography|paleography|textual criticism|textual variant|canon)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.manuscript);
      if (RegExp(r'\b(?:textual|variant|criticism)\b', caseSensitive: false)
          .hasMatch(question)) {
        investigations.add(EdenAiResearchInvestigation.textualCriticism);
      }
    }
    if (RegExp(
            r'\b(?:doctrine|theology|theological|trinity|atonement|eschatology|council|denomination)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.theology);
    }
    if (RegExp(
            r'\b(?:church history|reform|revival|movement|missionary|preacher|theologian|denomination)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.churchHistory);
      investigations.add(EdenAiResearchInvestigation.religiousMovement);
    }
    if (RegExp(
            r'\b(?:compare|comparison|contrast|different positions|scholarly debate|competing interpretation)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.comparativeHistory);
    }
    if (RegExp(
            r'\b(?:chronology|chronologies|chronological|timeline|period|date|dates|before|after)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.chronology);
    }
    if (RegExp(
            r'\b(?:primary source|document|inscription|eyewitness|archive|manuscript)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.primarySources);
    }
    if (RegExp(
            r'\b(?:academic|scholar|scholarly|peer[- ]review|university|dissertation|thesis|literature)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.academicResearch);
      investigations.add(EdenAiResearchInvestigation.literature);
    }
    if (RegExp(
            r'\b(?:prophecy|fulfilment|fulfillment|eschatological|end[- ]times)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiResearchInvestigation.prophecyFulfilment);
    }
    if (investigations.isEmpty) {
      investigations.add(EdenAiResearchInvestigation.general);
    }
    return investigations.toList(growable: false);
  }

  bool _requiresFocusedStudy(String question) {
    if (_requiresComprehensiveStudy(question)) return false;
    if (_requestsConciseAnswer(question)) return false;
    final wordTarget = _extractWordTarget(question);
    return wordTarget != null &&
        _explicitLexicalIntentPattern.hasMatch(question) &&
        !_requiresDeepAnalysis(question);
  }

  EdenAiStudyDepth _studyDepth(String question, String? reference) {
    if (_requestsConciseAnswer(question) || _requiresFocusedStudy(question)) {
      return EdenAiStudyDepth.standard;
    }
    if (_requiresComprehensiveStudy(question) ||
        _requiresDeepAnalysis(question) ||
        question.split(RegExp(r'\s+')).length >= 24) {
      return EdenAiStudyDepth.deep;
    }
    if (question.split(RegExp(r'\s+')).length <= 18 &&
        _studyFollowUpPattern.hasMatch(question)) {
      return EdenAiStudyDepth.standard;
    }
    if (RegExp(r'^\s*(?:please\s+)?study\b', caseSensitive: false)
        .hasMatch(question)) {
      return EdenAiStudyDepth.deep;
    }
    final domains = _detectStudyInvestigations(
      question,
      _findReference(question) ?? reference,
      _extractWordTarget(question),
    )
        .where((investigation) => const {
              EdenAiStudyInvestigation.event,
              EdenAiStudyInvestigation.historical,
              EdenAiStudyInvestigation.geography,
              EdenAiStudyInvestigation.theology,
              EdenAiStudyInvestigation.chronology,
              EdenAiStudyInvestigation.archaeology,
              EdenAiStudyInvestigation.manuscript,
              EdenAiStudyInvestigation.textualCriticism,
              EdenAiStudyInvestigation.contradiction,
              EdenAiStudyInvestigation.comparison,
              EdenAiStudyInvestigation.verseByVerse,
              EdenAiStudyInvestigation.crossReferences,
            }.contains(investigation))
        .toSet();
    return domains.length >= 2
        ? EdenAiStudyDepth.deep
        : EdenAiStudyDepth.standard;
  }

  String _contextualStudyQuestion(EdenAiRequest request, String question) {
    if (question.split(RegExp(r'\s+')).length > 18 ||
        !_studyFollowUpPattern.hasMatch(question)) {
      return question;
    }
    final previousUserMessages =
        _previousUserMessages(request.previousMessages);
    if (previousUserMessages.isEmpty) return question;
    final latest = previousUserMessages.first;
    final includeEarlierTopic = previousUserMessages.length > 1 &&
        _studyFollowUpPattern.hasMatch(latest);
    return [
      if (includeEarlierTopic) _limitContext(previousUserMessages[1], 500),
      _limitContext(latest, 500),
      question,
    ].join('\n');
  }

  List<String> _previousUserMessages(List<EdenAiMessage> messages) {
    final result = <String>[];
    for (final message in messages.reversed) {
      final text = message.text.trim();
      if (message.fromUser && text.isNotEmpty) {
        result.add(text);
        if (result.length == 2) break;
      }
    }
    return result;
  }

  String _limitContext(String value, int limit) =>
      value.length <= limit ? value : '${value.substring(0, limit - 3)}...';

  bool _requiresComprehensiveStudy(String question) => RegExp(
        r'\b(?:comprehensive|extensive|full detail|in full detail|'
        r'in-depth investigation|investigate deeply|explain in detail|'
        r'thorough(?:ly)?|extensively)\b',
        caseSensitive: false,
      ).hasMatch(question);

  bool _requestsCrossReferences(String question) => RegExp(
        r'\b(?:cross[- ]references?|related passages?|related verses?|'
        r'parallel passages?|parallel verses?)\b',
        caseSensitive: false,
      ).hasMatch(question);

  List<EdenAiStudyInvestigation> _detectStudyInvestigations(
    String question,
    String? reference,
    String? wordTarget,
  ) {
    final investigations = <EdenAiStudyInvestigation>{};
    if (reference != null) {
      investigations.add(EdenAiStudyInvestigation.passage);
    }
    if (RegExp(r'\b(?:verse[- ]by[- ]verse|each verse|individual verses?)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.verseByVerse);
    }
    if (_explicitLexicalIntentPattern.hasMatch(question) ||
        wordTarget != null ||
        RegExp(
          r'\b(?:Greek|Hebrew|Aramaic)\b.*\b(?:word|wording|lemma|lexical|morphology|meaning)\b',
          caseSensitive: false,
        ).hasMatch(question) ||
        RegExp(r'\b(?:Greek|Hebrew|Aramaic)\b', caseSensitive: false)
            .hasMatch(question) ||
        RegExp(r'\b[HG]\d+\b', caseSensitive: false).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.wordStudy);
      investigations.add(EdenAiStudyInvestigation.originalLanguage);
    }
    if (RegExp(r'\b[HG]\d+\b', caseSensitive: false).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.strongs);
    }
    if (_requestsCrossReferences(question)) {
      investigations.add(EdenAiStudyInvestigation.crossReferences);
    }
    if (RegExp(
      r'\b(?:personality|biography|life of|about (?:the )?(?:king|prophet|apostle)|who was)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.personality);
    }
    if (RegExp(
      r'\b(?:event|happened|battle|exile|conquest|crucifixion|resurrection|migration)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.event);
    }
    if (RegExp(
      r'\b(?:history|historical|historically|culture|civilization|empire|kingdom|ancient)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.historical);
    }
    if (RegExp(
      r'\b(?:geography|location|town|city|village|territory|border|route|mountain|river|sea|desert|map)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.geography);
    }
    if (RegExp(
      r'\b(?:doctrine|theology|theological|salvation|justification|trinity|christology|pneumatology|eschatology|covenant|election|predestination|atonement)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.theology);
    }
    if (RegExp(r'\b(?:chronology|chronological|timeline|before|after)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.chronology);
    }
    if (RegExp(
            r'\b(?:archaeology|archaeological|archaeologists?|excavation|inscription)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.archaeology);
    }
    if (RegExp(
            r'\b(?:manuscripts?|dead sea scrolls?|septuagint|masoretic text|'
            r'apocrypha|pseudepigrapha|canonical(?:ity)?)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.manuscript);
    }
    if (RegExp(
            r'\b(?:textual criticism|textual variant|manuscript tradition|'
            r'textual transmission|textual traditions?)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.textualCriticism);
    }
    if (RegExp(
            r'\b(?:contradiction|contradictory|apparent conflict|apparent inconsistency)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.contradiction);
    }
    if (RegExp(
            r'\b(?:compare|contrast|difference|interpretations?|positions?)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      investigations.add(EdenAiStudyInvestigation.comparison);
    }
    if (investigations.isEmpty) {
      investigations.add(EdenAiStudyInvestigation.general);
    }
    return investigations.toList(growable: false);
  }

  bool _requiresDeepAnalysis(String question) {
    if (_requestsConciseAnswer(question)) return false;
    return question.trim().split(RegExp(r'\s+')).length >= 24 ||
        _deepAnalysisPattern.hasMatch(question);
  }

  bool _requestsConciseAnswer(String question) =>
      _conciseAnswerPattern.hasMatch(question);

  bool _hasBiblicalSignal(String question) =>
      BibleReferenceParser.extractReferenceTexts(question).isNotEmpty ||
      _bibleReferencePattern.hasMatch(question) ||
      _biblicalTermsPattern.hasMatch(question) ||
      _bibleBookNamePattern.hasMatch(question);

  bool _hasBiblicalAskSignal(String question) =>
      BibleReferenceParser.extractReferenceTexts(question).isNotEmpty ||
      _bibleReferencePattern.hasMatch(question) ||
      _bibleBookNamePattern.hasMatch(question) ||
      _explicitBiblicalAskPattern.hasMatch(question);

  String? _findReference(String question) {
    final references = _findReferences(question);
    return references.isEmpty ? null : references.first;
  }

  List<String> _findReferences(String question) =>
      BibleReferenceParser.extractReferenceTexts(question);

  List<String> _extractComparisonSubjects(
      String question, List<String> references) {
    if (references.length >= 2) return references.take(4).toList();
    final prompt = question
        .replaceFirst(
          RegExp(r'^\s*(?:compare(?:\s+and\s+contrast)?|contrast)\s+',
              caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(
              r'^\s*(?:what(?:\x27s| is)\s+)?(?:the\s+)?difference between\s+',
              caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(r'^\s*how\s+(?:does|do)\s+', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(r'\s+compare\s+to\s+', caseSensitive: false),
          ' versus ',
        );
    final subjects = prompt
        .split(_comparisonSeparatorPattern)
        .map(_cleanSubject)
        .where((subject) => subject.isNotEmpty)
        .toList();
    final uniqueSubjects = <String>[];
    for (final subject in subjects) {
      if (!uniqueSubjects
          .any((existing) => existing.toLowerCase() == subject.toLowerCase())) {
        uniqueSubjects.add(subject);
      }
    }
    return uniqueSubjects.length >= 2
        ? uniqueSubjects.take(4).toList()
        : const [];
  }

  String _cleanSubject(String value) => value
      .replaceAll(RegExp(r'^[\s:;,."“”‘’]+|[\s:;,."“”‘’?!]+$'), '')
      .replaceAll(
          RegExp(
              r'\s+(?:in|from|according to|as described in|using|based on|'
              r'regarding|about)\s+.*$',
              caseSensitive: false),
          '')
      .trim();

  String? _extractWordTarget(String question) {
    final strongNumber =
        RegExp(r'\b[HG]\d+\b', caseSensitive: false).firstMatch(question);
    if (strongNumber != null) return strongNumber.group(0)?.toUpperCase();
    final quoted = _quotedExpressionPattern.firstMatch(question);
    if (quoted != null) {
      return (quoted.group(1) ?? quoted.group(2) ?? '').trim();
    }
    final translatedWord = RegExp(
      r'\b(?:the\s+)?(?:Greek|Hebrew|Aramaic)\s+word\s+(?:translated\s+as\s+)?'
      r'[“"‘\x27]?([\p{L}\p{M}-]{2,40})[”"’\x27]?',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(question);
    if (translatedWord != null) {
      return translatedWord.group(1)?.trim();
    }
    if (_findReference(question) != null &&
        !_explicitLexicalIntentPattern.hasMatch(question)) {
      return null;
    }
    final prompted = _wordTargetPattern.firstMatch(question);
    final target = prompted?.group(1)?.trim();
    if (target == null || target.isEmpty) {
      return RegExp(r'^[\p{L}\p{M}][\p{L}\p{M}-]{1,39}$',
                  caseSensitive: false, unicode: true)
              .hasMatch(question)
          ? question
          : null;
    }
    return target
        .replaceAll(RegExp(r'[\s?!.]+$'), '')
        .replaceAll(
            RegExp(r'\s+(?:in|from|at)\s+.*$', caseSensitive: false), '')
        .trim();
  }

  bool _hasGreekScript(String value) =>
      RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(value);

  bool _hasHebrewScript(String value) =>
      RegExp(r'[\u0590-\u05FF]').hasMatch(value);

  int _min(int a, int b) => a < b ? a : b;

  static const _stopWords = {
    'what',
    'which',
    'when',
    'where',
    'who',
    'whom',
    'whose',
    'why',
    'how',
    'does',
    'did',
    'doing',
    'do',
    'is',
    'are',
    'was',
    'were',
    'be',
    'been',
    'being',
    'the',
    'and',
    'for',
    'from',
    'with',
    'about',
    'say',
    'saying',
    'into',
    'onto',
    'upon',
    'through',
    'according',
    'that',
    'this',
    'these',
    'those',
    'their',
    'there',
    'they',
    'them',
    'you',
    'your',
    'our',
    'his',
    'her',
    'its',
    'has',
    'have',
    'had',
    'can',
    'could',
    'would',
    'should',
    'will',
    'shall',
    'may',
    'might',
    'must',
    'not',
    'or',
    'but',
    'then',
    'than',
    'also',
    'such',
    'some',
    'same',
    'very',
    'more',
    'most',
    'many',
    'much',
    'mean',
    'means',
    'meaning',
    'teach',
    'teaches',
    'taught',
    'said',
    'says',
    'tell',
    'tells',
    'explain',
    'study',
    'research',
    'deep',
    'context',
    'passage',
    'bible',
    'biblical',
    'scripture',
    'scriptural',
    'versus',
    'compare',
    'contrast',
    'difference',
    'between',
    'word',
    'theme',
    'themes',
    'analysis',
    'analyze',
    'teaching',
    'teachings',
  };

  static final _comparisonSeparatorPattern = RegExp(
    r'\s+(?:with|and|vs\.?|versus)\s+',
    caseSensitive: false,
  );

  static final _quotedExpressionPattern = RegExp(
    r'["“]([^"”]+)["”]|[‘\x27]([^’\x27]+)[’\x27]',
  );

  static final _wordTargetPattern = RegExp(
    r'\b(?:word\s+study(?:\s+(?:of|on|for))?\s+|'
    r'study\s+(?:the\s+)?word\s+|'
    r'meaning\s+of\s+(?:the\s+)?(?:(?:Greek|Hebrew|Aramaic)\s+)?(?:word\s+)?|'
    r'word(?:\s+for)?\s+|'
    r'what\s+(?:does|is)\s+(?:(?:the\s+)?(?:(?:Greek|Hebrew|Aramaic)\s+)?(?:word\s+)?)?|'
    r'define\s+(?:(?:the\s+)?(?:(?:Greek|Hebrew|Aramaic)\s+)?(?:word\s+)?)?|'
    r'explain\s+(?:(?:the\s+)?(?:(?:Greek|Hebrew|Aramaic)\s+)?(?:word\s+)?)?)'
    r'([\p{L}\p{M}][\p{L}\p{M}-]{1,39})(?=$|[\s?!.;,])',
    caseSensitive: false,
    unicode: true,
  );

  static final _explicitLexicalIntentPattern = RegExp(
    r'\b(?:word\s+study|study\s+(?:the\s+)?word|word\s+for|'
    r'meaning\s+of\s+(?:(?:the\s+)?(?:Greek|Hebrew|Aramaic)\s+)?word|'
    r'what\s+does\s+[\p{L}\p{M}-]{2,40}\s+mean|'
    r'(?:Greek|Hebrew|Aramaic)\s+word|lexical(?:\s+entry)?|lemma)\b',
    caseSensitive: false,
    unicode: true,
  );

  static final _writingRequestPattern = RegExp(
    r'\b(?:write|draft|create|compose|prepare|craft|edit|proofread|correct|'
    r'rewrite|polish|revise|improve|summari[sz]e|translate|transform|turn)\b|'
    r'\bmake\s+(?:this|it|the following)\s+(?:sound|more|clear|professional|natural)\b',
    caseSensitive: false,
  );

  static final _explicitBibleEvidenceRequestPattern = RegExp(
    r'\b(?:bible|scripture|biblical|verse|verses|passage|chapter|study|'
    r'teach|explain|interpret|cite|quote|sermon|devotional|'
    r'cross[- ]references?|hebrew|greek|strong(?:\x27s)?)\b',
    caseSensitive: false,
  );

  static final _conciseAnswerPattern = RegExp(
    r'\b(?:briefly|in\s+(?:one|a few)\s+sentences?|short\s+answer|'
    r'quick\s+(?:answer|summary)|simplify|in\s+simple\s+terms?)\b',
    caseSensitive: false,
  );

  static final _studyFollowUpPattern = RegExp(
    r'\b(?:that|this|it|they|he|she|those|these|there|then)\b|'
    r'\b(?:what happened next|what happened after that|what came next|'
    r'why is that|how does that|can you elaborate|tell me more|'
    r'explain further|go deeper|what about the second one)\b',
    caseSensitive: false,
  );

  static final _deepAnalysisPattern = RegExp(
    r'\b(?:compare|contrast|relationship|development|analy[sz]e|evaluate|'
    r'comprehensive|in[- ]depth|detailed|thorough|historical|academic|'
    r'scholarly|literature review|thesis|dissertation|documentary|'
    r'go deeper|more detail|explain further|'
    r'in context|related passages?|cross[- ]references?|'
    r'for and against|arguments?)\b',
    caseSensitive: false,
  );

  static final _biblicalTermsPattern = RegExp(
    r'\b(?:bible|biblical|scripture|scriptural|kjv|jesus|christ|messiah|'
    r'gospel|old testament|new testament|psalm|proverb|salvation|baptism|'
    r'prayer|resurrection|covenant|sin|heaven|hell|apostle|prophet|'
    r'moses|abraham|isaac|jacob|joseph|david|solomon|elijah|elisha|'
    r'noah|adam|eve|paul|peter|faith|works|law|grace|love|hope|mercy|'
    r'forgiveness|wisdom|humility|obedience|worship|temptation|'
    r'redemption|prophecy|jerusalem|israel|judah|babylon(?:ian)?|bethlehem|'
    r'nazareth|temple|pharisee|disciple|commandment|parable|miracle)\b',
    caseSensitive: false,
  );

  static final _explicitBiblicalAskPattern = RegExp(
    r'\b(?:bible|biblical|scripture|scriptural|christian(?:ity)?|'
    r'theolog(?:y|ical)|doctrine|jesus|christ|messiah|gospel|'
    r'salvation|baptism|prayer(?!\s+plant)|resurrection|covenant|'
    r'original sin|heaven|hell|god(?!\s+particle)|'
    r'apostle|prophet|old testament|new testament|holy spirit|'
    r'church fathers?|moses|abraham|isaac|jacob|joseph|david|solomon|'
    r'elijah|elisha|noah|adam|eve|paul|peter|jerusalem|israel|judah|'
    r'babylon|bethlehem|nazareth|temple|pharisee|disciple|commandment|'
    r'parable|miracle|justification by faith|faith (?:and|versus|vs\.?) works)\b',
    caseSensitive: false,
  );

  static final _askCasualConversationPattern = RegExp(
    r'^\s*(?:(?:hi|hello|hey)[,!\s]+)?(?:hi|hello|hey|good '
    r'(?:morning|afternoon|evening)|how are you(?: doing)?(?: today)?|'
    r'what(?:\x27s| is) up|how(?:\x27s| is) it going)[.!?]?\s*$',
    caseSensitive: false,
  );

  static final _bibleBookNamePattern = RegExp(
    r'\b(?:Genesis|Exodus|Leviticus|Numbers|Deuteronomy|Joshua|Judges|'
    r'Ruth|Samuel|Kings|Chronicles|Ezra|Nehemiah|Esther|Job|Psalms?|'
    r'Proverbs|Ecclesiastes|Isaiah|Jeremiah|Lamentations|Ezekiel|Daniel|'
    r'Hosea|Joel|Amos|Obadiah|Jonah|Micah|Nahum|Habakkuk|Zephaniah|'
    r'Haggai|Zechariah|Malachi|Matthew|Mark|Luke|John|Acts|Romans|'
    r'Corinthians|Galatians|Ephesians|Philippians|Colossians|'
    r'Thessalonians|Timothy|Titus|Philemon|Hebrews|James|Peter|Jude|'
    r'Revelation)\b',
    caseSensitive: false,
  );

  static final _currentInformationPattern = RegExp(
    r'\b(?:today|currently|current|latest|recent|right now|as of|this year|'
    r'breaking news|live updates)\b',
    caseSensitive: false,
  );

  static final _historicalInformationPattern = RegExp(
    r'\b(?:history|historical|historically|archaeology|archaeological|'
    r'ancient evidence|historical sources)\b',
    caseSensitive: false,
  );

  static final _bibleReferencePattern = RegExp(
    r'\b(?:[1-3]\s+)?(?:Genesis|Exodus|Leviticus|Numbers|Deuteronomy|'
    r'Joshua|Judges|Ruth|1\s+Samuel|2\s+Samuel|1\s+Kings|2\s+Kings|'
    r'1\s+Chronicles|2\s+Chronicles|Ezra|Nehemiah|Esther|Job|Psalms?|'
    r'Proverbs|Ecclesiastes|Song\s+of\s+Solomon|Isaiah|Jeremiah|'
    r'Lamentations|Ezekiel|Daniel|Hosea|Joel|Amos|Obadiah|Jonah|Micah|'
    r'Nahum|Habakkuk|Zephaniah|Haggai|Zechariah|Malachi|Matthew|Mark|'
    r'Luke|John|Acts|Romans|1\s+Corinthians|2\s+Corinthians|Galatians|'
    r'Ephesians|Philippians|Colossians|1\s+Thessalonians|'
    r'2\s+Thessalonians|1\s+Timothy|2\s+Timothy|Titus|Philemon|Hebrews|'
    r'James|1\s+Peter|2\s+Peter|1\s+John|2\s+John|3\s+John|Jude|'
    r'Revelation)\s+\d+(?::\d+(?:-\d+)?)?\b',
    caseSensitive: false,
  );
}
