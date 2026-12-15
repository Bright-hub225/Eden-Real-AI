import 'bible_book_names.dart';
import 'bible_reference_parser.dart';

enum BibleRetrievalIntent {
  exactPassage,
  passageRange,
  multiplePassages,
  chapterRetrieval,
  bookRetrieval,
  topicRetrieval,
  themeRetrieval,
  doctrineRetrieval,
  wordOccurrence,
  phraseOccurrence,
  strongLookup,
  hebrewLexicalLookup,
  greekLexicalLookup,
  crossReferenceDiscovery,
  contextualPassage,
  comparativePassage,
  biblicalCharacter,
  narrativeEvent,
  generalBiblicalQuestion,
  mixed,
}

enum BibleEvidenceSource {
  scripture,
  englishOccurrences,
  originalLanguageOccurrences,
  lexicon,
  topicAssociations,
  crossReferences,
  fullText,
}

enum BibleContextRequirement {
  requestedPassage,
  surroundingVerses,
  completeChapter,
  boundedPassageRange,
  boundedBookSample,
}

class BibleRetrievalTask {
  const BibleRetrievalTask({
    required this.intent,
    required this.query,
    required this.source,
    required this.priority,
    required this.resultLimit,
    this.requiresContext = false,
  });

  final BibleRetrievalIntent intent;
  final String query;
  final BibleEvidenceSource source;
  final int priority;
  final int resultLimit;
  final bool requiresContext;
}

class BibleRetrievalPlan {
  const BibleRetrievalPlan({
    required this.userRequest,
    required this.intents,
    required this.passageReferences,
    this.bookReferences = const [],
    this.chapterRanges = const [],
    required this.topicTerms,
    required this.wordTargets,
    required this.strongIdentifiers,
    required this.contextRequirement,
    required this.requiredSources,
    required this.tasks,
    required this.queryBudget,
    required this.resultLimit,
    required this.rankingSignals,
    required this.deduplicationStrategy,
  });

  final String userRequest;
  final List<BibleRetrievalIntent> intents;
  final List<String> passageReferences;
  final List<String> bookReferences;
  final List<BibleChapterRange> chapterRanges;
  final List<String> topicTerms;
  final List<String> wordTargets;
  final List<String> strongIdentifiers;
  final BibleContextRequirement contextRequirement;
  final List<BibleEvidenceSource> requiredSources;
  final List<BibleRetrievalTask> tasks;
  final int queryBudget;
  final int resultLimit;
  final List<String> rankingSignals;
  final String deduplicationStrategy;
}

class BibleRetrievalPlanner {
  const BibleRetrievalPlanner();

  static const _stopWords = {
    'about',
    'according',
    'and',
    'are',
    'being',
    'between',
    'bible',
    'by',
    'can',
    'chapter',
    'compare',
    'context',
    'does',
    'explain',
    'find',
    'for',
    'from',
    'give',
    'how',
    'in',
    'into',
    'is',
    'it',
    'mean',
    'meaning',
    'me',
    'of',
    'on',
    'or',
    'passage',
    'scripture',
    'show',
    'tell',
    'the',
    'their',
    'them',
    'there',
    'these',
    'this',
    'through',
    'to',
    'verse',
    'verses',
    'what',
    'when',
    'where',
    'which',
    'who',
    'why',
    'with',
  };

  static const _doctrinalTerms = {
    'atonement',
    'baptism',
    'grace',
    'justification',
    'redemption',
    'repentance',
    'righteousness',
    'salvation',
    'sanctification',
    'sin',
    'trinity',
  };

  static const _topicAliases = {
    'holy spirit',
    'kingdom of god',
    'eternal life',
    'new birth',
    'love of god',
    'walking in the spirit',
    'justification by faith',
    'prayer',
    'forgiveness',
    'grace',
    'faith',
    'salvation',
    'resurrection',
  };

  BibleRetrievalPlan plan(
    String userRequest, {
    int queryBudget = 8,
    int resultLimit = 20,
  }) {
    final question = userRequest.trim();
    final boundedQueryBudget = queryBudget.clamp(0, 24).toInt();
    final boundedResultLimit = resultLimit.clamp(0, 100).toInt();
    final chapterRanges = BibleReferenceParser.extractChapterRanges(question);
    final passageReferences = BibleReferenceParser.extractReferenceTexts(
      question,
    ).where((reference) {
      return !chapterRanges.any((range) =>
          reference.toLowerCase() ==
          '${range.book} ${range.startChapter}'.toLowerCase());
    }).toList();
    final bookReferences =
        _findBookRequests(question, passageReferences, chapterRanges);
    final strongIdentifiers = RegExp(
      r'\b[HG]\d{1,5}\b',
      caseSensitive: false,
    )
        .allMatches(question)
        .map((match) => match.group(0)!.toUpperCase())
        .toSet()
        .toList();
    final wordTargets = _findWordTargets(question, strongIdentifiers);
    final topicTerms = _findTopicTerms(question, passageReferences);
    final intents = <BibleRetrievalIntent>[];

    if (passageReferences.isNotEmpty) {
      if (passageReferences.length > 1) {
        intents.add(BibleRetrievalIntent.multiplePassages);
      }
      for (final reference in passageReferences) {
        if (RegExp(r':\d+\s*[-–—]\s*\d+').hasMatch(reference)) {
          if (!intents.contains(BibleRetrievalIntent.passageRange)) {
            intents.add(BibleRetrievalIntent.passageRange);
          }
        } else if (reference.contains(':')) {
          if (!intents.contains(BibleRetrievalIntent.exactPassage)) {
            intents.add(BibleRetrievalIntent.exactPassage);
          }
        } else if (!intents.contains(BibleRetrievalIntent.chapterRetrieval)) {
          intents.add(BibleRetrievalIntent.chapterRetrieval);
        }
      }
    }
    if (bookReferences.isNotEmpty) {
      intents.add(BibleRetrievalIntent.bookRetrieval);
    }
    if (chapterRanges.isNotEmpty) {
      if (!intents.contains(BibleRetrievalIntent.passageRange)) {
        intents.add(BibleRetrievalIntent.passageRange);
      }
    }

    final quotedExpression = _quotedExpression(question);
    final asksForOccurrences = RegExp(
      r'\b(occurrences?|how many times|every time|all instances|frequency|word study)\b',
      caseSensitive: false,
    ).hasMatch(question);
    if (asksForOccurrences && quotedExpression != null) {
      intents.add(BibleRetrievalIntent.phraseOccurrence);
    } else if (asksForOccurrences ||
        RegExp(r'\b(every occurrence|find the word|word occurrences)\b',
                caseSensitive: false)
            .hasMatch(question)) {
      intents.add(BibleRetrievalIntent.wordOccurrence);
    }

    if (strongIdentifiers.isNotEmpty) {
      intents.add(BibleRetrievalIntent.strongLookup);
    }
    if (_containsGreek(question) ||
        RegExp(r'\bgreek\b', caseSensitive: false).hasMatch(question)) {
      intents.add(BibleRetrievalIntent.greekLexicalLookup);
    }
    if (_containsHebrew(question) ||
        RegExp(r'\bhebrew\b', caseSensitive: false).hasMatch(question)) {
      intents.add(BibleRetrievalIntent.hebrewLexicalLookup);
    }
    if (RegExp(
      r'\b(cross[- ]references?|related verses?|parallel passages?)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      intents.add(BibleRetrievalIntent.crossReferenceDiscovery);
    }
    if (RegExp(r'\b(compare|contrast|relationship between|relate)\b',
                caseSensitive: false)
            .hasMatch(question) &&
        passageReferences.length > 1) {
      intents.add(BibleRetrievalIntent.comparativePassage);
    }

    final lowerQuestion = question.toLowerCase();
    if (RegExp(
          r'\b(doctrine|doctrinal|theology|biblical teaching)\b',
          caseSensitive: false,
        ).hasMatch(question) ||
        _doctrinalTerms.any((term) => _hasPhrase(lowerQuestion, term))) {
      intents.add(BibleRetrievalIntent.doctrineRetrieval);
    } else if (RegExp(
          r'\b(themes?|topic|throughout the bible|what does the bible teach)\b',
          caseSensitive: false,
        ).hasMatch(question) ||
        _topicAliases.any((term) => _hasPhrase(lowerQuestion, term))) {
      intents.add(BibleRetrievalIntent.themeRetrieval);
    } else if (topicTerms.isNotEmpty && passageReferences.isEmpty) {
      intents.add(BibleRetrievalIntent.topicRetrieval);
    }

    if (RegExp(r'\b(context|surrounding verses|in context)\b',
                caseSensitive: false)
            .hasMatch(question) ||
        (passageReferences.isNotEmpty &&
            RegExp(r'\b(explain|meaning|why|how)\b', caseSensitive: false)
                .hasMatch(question))) {
      intents.add(BibleRetrievalIntent.contextualPassage);
    }

    if (intents.isEmpty) {
      if (RegExp(r'\bwho is\b', caseSensitive: false).hasMatch(question)) {
        intents.add(BibleRetrievalIntent.biblicalCharacter);
      } else if (RegExp(r'\b(event|story|account|what happened)\b',
              caseSensitive: false)
          .hasMatch(question)) {
        intents.add(BibleRetrievalIntent.narrativeEvent);
      } else if (question.isNotEmpty) {
        intents.add(BibleRetrievalIntent.generalBiblicalQuestion);
      }
    }

    final specificIntents = intents
        .where((intent) =>
            intent != BibleRetrievalIntent.multiplePassages &&
            intent != BibleRetrievalIntent.mixed)
        .toList();
    if (specificIntents.length > 1) intents.add(BibleRetrievalIntent.mixed);

    final contextRequirement =
        intents.contains(BibleRetrievalIntent.bookRetrieval)
            ? BibleContextRequirement.boundedBookSample
            : chapterRanges.isNotEmpty
                ? BibleContextRequirement.boundedPassageRange
                : intents.contains(BibleRetrievalIntent.chapterRetrieval)
            ? BibleContextRequirement.completeChapter
            : intents.contains(BibleRetrievalIntent.contextualPassage)
                ? BibleContextRequirement.surroundingVerses
                : BibleContextRequirement.requestedPassage;
    final tasks = _createTasks(
      question: question,
      passageReferences: passageReferences,
      bookReferences: bookReferences,
      chapterRanges: chapterRanges,
      topicTerms: topicTerms,
      wordTargets: wordTargets,
      strongIdentifiers: strongIdentifiers,
      intents: intents,
      resultLimit: boundedResultLimit,
      queryBudget: boundedQueryBudget,
    );
    final requiredSources = tasks.map((task) => task.source).toSet().toList();

    return BibleRetrievalPlan(
      userRequest: userRequest,
      intents: intents,
      passageReferences: passageReferences,
      bookReferences: bookReferences,
      chapterRanges: chapterRanges,
      topicTerms: topicTerms,
      wordTargets: wordTargets,
      strongIdentifiers: strongIdentifiers,
      contextRequirement: contextRequirement,
      requiredSources: requiredSources,
      tasks: tasks,
      queryBudget: boundedQueryBudget,
      resultLimit: boundedResultLimit,
      rankingSignals: const [
        'Exact passage match',
        'Intent-to-evidence fit',
        'Contextual relevance',
        'Stored relationship directness',
        'Dataset provenance and completeness',
      ],
      deduplicationStrategy:
          'Canonical book/chapter/verse key while retaining distinct retrieval paths and relationship sources.',
    );
  }

  List<BibleRetrievalTask> _createTasks({
    required String question,
    required List<String> passageReferences,
    required List<String> bookReferences,
    required List<BibleChapterRange> chapterRanges,
    required List<String> topicTerms,
    required List<String> wordTargets,
    required List<String> strongIdentifiers,
    required List<BibleRetrievalIntent> intents,
    required int resultLimit,
    required int queryBudget,
  }) {
    final tasks = <BibleRetrievalTask>[];
    final seen = <String>{};

    void add(
      BibleRetrievalIntent intent,
      String query,
      BibleEvidenceSource source, {
      required int priority,
      bool requiresContext = false,
    }) {
      if (query.isEmpty ||
          tasks.length >= queryBudget ||
          !seen.add('${source.name}:${query.toLowerCase()}')) {
        return;
      }
      tasks.add(BibleRetrievalTask(
        intent: intent,
        query: query,
        source: source,
        priority: priority,
        resultLimit: resultLimit,
        requiresContext: requiresContext,
      ));
    }

    for (final reference in passageReferences) {
      add(
        reference.contains('-') ||
                reference.contains('–') ||
                reference.contains('—')
            ? BibleRetrievalIntent.passageRange
            : passageReferences.length > 1
                ? BibleRetrievalIntent.multiplePassages
                : BibleRetrievalIntent.exactPassage,
        reference,
        BibleEvidenceSource.scripture,
        priority: 100,
        requiresContext:
            intents.contains(BibleRetrievalIntent.contextualPassage),
      );
    }
    for (final book in bookReferences) {
      add(
        BibleRetrievalIntent.bookRetrieval,
        book,
        BibleEvidenceSource.scripture,
        priority: 95,
        requiresContext: true,
      );
    }
    for (final range in chapterRanges) {
      add(
        BibleRetrievalIntent.passageRange,
        range.normalizedReference,
        BibleEvidenceSource.scripture,
        priority: 95,
        requiresContext: true,
      );
    }
    for (final strongNumber in strongIdentifiers) {
      add(
        BibleRetrievalIntent.strongLookup,
        strongNumber,
        BibleEvidenceSource.originalLanguageOccurrences,
        priority: 95,
      );
      add(
        BibleRetrievalIntent.strongLookup,
        strongNumber,
        BibleEvidenceSource.lexicon,
        priority: 90,
      );
    }
    for (final word in wordTargets) {
      if (_containsGreek(word) || _containsHebrew(word)) {
        add(
          intents.contains(BibleRetrievalIntent.greekLexicalLookup)
              ? BibleRetrievalIntent.greekLexicalLookup
              : BibleRetrievalIntent.hebrewLexicalLookup,
          word,
          BibleEvidenceSource.lexicon,
          priority: 90,
        );
      } else {
        add(
          intents.contains(BibleRetrievalIntent.phraseOccurrence)
              ? BibleRetrievalIntent.phraseOccurrence
              : BibleRetrievalIntent.wordOccurrence,
          word,
          BibleEvidenceSource.englishOccurrences,
          priority: 85,
        );
      }
    }
    if (intents.contains(BibleRetrievalIntent.crossReferenceDiscovery)) {
      for (final reference in passageReferences) {
        add(
          BibleRetrievalIntent.crossReferenceDiscovery,
          reference,
          BibleEvidenceSource.crossReferences,
          priority: 80,
        );
      }
    }
    final hasTopicIntent = intents.any((intent) =>
        intent == BibleRetrievalIntent.topicRetrieval ||
        intent == BibleRetrievalIntent.themeRetrieval ||
        intent == BibleRetrievalIntent.doctrineRetrieval);
    if (hasTopicIntent) {
      for (final term in topicTerms) {
        final topicIntent =
            intents.contains(BibleRetrievalIntent.doctrineRetrieval)
                ? BibleRetrievalIntent.doctrineRetrieval
                : intents.contains(BibleRetrievalIntent.themeRetrieval)
                    ? BibleRetrievalIntent.themeRetrieval
                    : BibleRetrievalIntent.topicRetrieval;
        add(
          topicIntent,
          term,
          BibleEvidenceSource.topicAssociations,
          priority: 70,
        );
        add(
          topicIntent,
          term,
          BibleEvidenceSource.fullText,
          priority: 65,
        );
      }
    }
    if (intents.contains(BibleRetrievalIntent.greekLexicalLookup) ||
        intents.contains(BibleRetrievalIntent.hebrewLexicalLookup)) {
      final scriptTargets = _scriptWords(question);
      for (final target in scriptTargets) {
        add(
          intents.contains(BibleRetrievalIntent.greekLexicalLookup)
              ? BibleRetrievalIntent.greekLexicalLookup
              : BibleRetrievalIntent.hebrewLexicalLookup,
          target,
          BibleEvidenceSource.lexicon,
          priority: 90,
        );
      }
    }
    if (tasks.isEmpty && question.isNotEmpty) {
      add(
        BibleRetrievalIntent.generalBiblicalQuestion,
        question,
        BibleEvidenceSource.fullText,
        priority: 40,
      );
    }
    return tasks;
  }

  List<String> _findBookRequests(
    String question,
    List<String> passageReferences,
    List<BibleChapterRange> chapterRanges,
  ) {
    if (chapterRanges.isNotEmpty) return const [];
    final forms = BibleBookNames.referenceForms.toList()
      ..sort((left, right) => right.length.compareTo(left.length));
    final pattern = RegExp(
      '\\b(?:${forms.map(RegExp.escape).join('|')})\\b',
      caseSensitive: false,
    );
    final books = <String>{};
    for (final match in pattern.allMatches(question)) {
      final canonical = BibleBookNames.canonicalName(match.group(0)!);
      if (canonical != null) books.add(canonical);
    }
    if (books.isEmpty) return const [];

    final explicitBookScope = RegExp(
      r'\b(?:whole|entire|full|book|overview|summary|structure|themes?|'
      r'major events|chronolog\w*|character development|across|throughout)\b',
      caseSensitive: false,
    ).hasMatch(question);
    final asksForStudy = RegExp(r'\bstudy\b', caseSensitive: false)
        .hasMatch(question);
    final comparesBooks = RegExp(
          r'\b(compare|contrast|comparison)\b',
          caseSensitive: false,
        ).hasMatch(question) &&
        books.length > 1;
    if (passageReferences.isNotEmpty && !explicitBookScope) {
      return const [];
    }
    if (!explicitBookScope &&
        !(passageReferences.isEmpty && (asksForStudy || comparesBooks))) {
      return const [];
    }
    return books.toList();
  }

  List<String> _findWordTargets(
    String question,
    List<String> strongIdentifiers,
  ) {
    final targets = <String>[];
    final quoted = _quotedExpression(question);
    if (quoted != null && quoted.trim().isNotEmpty) targets.add(quoted.trim());
    targets.addAll(_scriptWords(question));
    final withoutReferences = question.replaceAll(
      RegExp(r'\b[HG]\d{1,5}\b', caseSensitive: false),
      ' ',
    );
    if (strongIdentifiers.isEmpty &&
        quoted == null &&
        _scriptWords(question).isEmpty &&
        RegExp(
          r'\b(occurrences?|how many times|every time|all instances|frequency|find the word|word study)\b',
          caseSensitive: false,
        ).hasMatch(question)) {
      final targetMatch = RegExp(
        r'\b(?:occurrences?\s+of|frequency\s+of|word\s+study\s+(?:of|on|for)|'
        r'study\s+the\s+word|find\s+(?:every\s+)?the\s+word|'
        r'how\s+many\s+times\s+(?:does|do|is)\s+)'
        r'\s*(?:the\s+)?(?:word\s+)?([\p{L}\p{N}][\p{L}\p{M}\p{N}-]*)',
        caseSensitive: false,
        unicode: true,
      ).firstMatch(withoutReferences);
      if (targetMatch != null) {
        targets.add(targetMatch.group(1)!);
      }
    }
    return targets.toSet().toList();
  }

  List<String> _findTopicTerms(
    String question,
    List<String> passageReferences,
  ) {
    var value = question;
    for (final reference in passageReferences) {
      value = value.replaceFirst(reference, ' ');
    }
    value = value
        .replaceAll(RegExp(r'\b[HG]\d{1,5}\b', caseSensitive: false), ' ')
        .replaceAll(
          RegExp(r'\b(greek|hebrew|strongs?|strong\x27s)\b',
              caseSensitive: false),
          ' ',
        );
    final normalizedQuestion = question.toLowerCase();
    final recognizedConcepts = _topicAliases
        .where((concept) => _hasPhrase(normalizedQuestion, concept))
        .toList();
    final terms = {...recognizedConcepts, ..._terms(value)};
    return terms.take(5).toList();
  }

  List<String> _terms(String value) => RegExp(
        r'[\p{L}\p{N}]+',
        unicode: true,
      )
          .allMatches(value.toLowerCase())
          .map((match) => match.group(0)!)
          .where((term) => term.length > 2 && !_stopWords.contains(term))
          .toSet()
          .toList();

  String? _quotedExpression(String value) {
    final match =
        RegExp("\"([^\"]+)\"|“([^”]+)”|‘([^’]+)’|'([^']+)'").firstMatch(value);
    return match?.group(1) ??
        match?.group(2) ??
        match?.group(3) ??
        match?.group(4);
  }

  bool _hasPhrase(String text, String phrase) => RegExp(
        '(^|[^\\p{L}\\p{N}])${RegExp.escape(phrase)}(?![\\p{L}\\p{N}])',
        caseSensitive: false,
        unicode: true,
      ).hasMatch(text);

  bool _containsGreek(String value) =>
      RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(value);

  bool _containsHebrew(String value) =>
      RegExp(r'[\u0590-\u05FF]').hasMatch(value);

  List<String> _scriptWords(String value) {
    final words = <String>[];
    for (final match in RegExp(
      r'[\u0370-\u03FF\u1F00-\u1FFF]+|[\u0590-\u05FF]+',
    ).allMatches(value)) {
      final word = match.group(0)!;
      if (word.length > 1 && !words.contains(word)) words.add(word);
    }
    return words;
  }
}
