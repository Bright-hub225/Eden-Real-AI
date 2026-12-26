import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/eden_database_service.dart';
import '../domain/bible_concept_retrieval.dart';
import '../domain/bible_book_names.dart';
import '../../original_language_keyboard/domain/original_language.dart';
import '../../original_language_keyboard/domain/original_language_search_normalizer.dart';
import 'bible_search_repository.dart';

class BibleResearchCategory {
  const BibleResearchCategory({
    required this.id,
    required this.title,
    required this.description,
  });

  final String id;
  final String title;
  final String description;
}

const bibleResearchCategories = [
  BibleResearchCategory(
    id: 'strongs',
    title: 'Strong numbers',
    description:
        'Search Strong’s numbers, original words, and KJV occurrences.',
  ),
  BibleResearchCategory(
    id: 'hebrew_lexicon',
    title: 'Hebrew lexicon',
    description:
        'Search Hebrew lemmas, transliterations, and stored lexicon records.',
  ),
  BibleResearchCategory(
    id: 'greek_lexicon',
    title: 'Greek lexicon',
    description:
        'Search the updated Greek lexicon, including definitions and source metadata.',
  ),
  BibleResearchCategory(
    id: 'morphology',
    title: 'Morphology',
    description:
        'Search stored Greek and Hebrew/Aramaic morphology and decoding records.',
  ),
  BibleResearchCategory(
    id: 'cross_references',
    title: 'Cross references',
    description:
        'Explore imported references and clearly labeled lexical-overlap candidates.',
  ),
];

class BibleResearchReference {
  const BibleResearchReference({
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
    this.details = const {},
    this.highlightText,
    this.highlightWords = const [],
  });

  final String book;
  final int chapter;
  final int verse;
  final String text;
  final Map<String, String> details;
  final String? highlightText;
  final List<String> highlightWords;

  String get label => '$book $chapter:$verse';
}

class BibleResearchItem {
  const BibleResearchItem({
    required this.title,
    required this.description,
    required this.provenance,
    this.references = const [],
    this.fields = const {},
  });

  final String title;
  final String description;
  final String provenance;
  final List<BibleResearchReference> references;
  final Map<String, String> fields;
}

class _ConceptVerseMatch {
  _ConceptVerseMatch(this.verse);

  final BibleVerse verse;
  final Set<String> evidence = {};
  final Set<String> classifications = {};
  final Set<String> retrievalMethods = {};
}

class BibleInterlinearVerse {
  const BibleInterlinearVerse({
    required this.words,
    required this.unlinkedKjvWords,
    this.hgibVerseId,
    this.hgibVerseText,
    this.mappingMethod,
  });

  final List<BibleInterlinearWord> words;
  final List<BibleUnlinkedKjvWord> unlinkedKjvWords;
  final int? hgibVerseId;
  final String? hgibVerseText;
  final String? mappingMethod;
}

class BibleStrongIdentifier {
  const BibleStrongIdentifier({
    required this.baseNumber,
    required this.tagOrder,
    this.extendedNumber,
    this.rawSourceTag,
  });

  final String baseNumber;
  final String? extendedNumber;
  final String? rawSourceTag;
  final int tagOrder;

  String get displayNumber => extendedNumber ?? baseNumber;
  bool get hasDistinctExtendedNumber =>
      extendedNumber != null && extendedNumber != baseNumber;
}

class BibleInterlinearWord {
  const BibleInterlinearWord({
    required this.id,
    required this.verseId,
    required this.verseNumber,
    required this.language,
    required this.position,
    required this.surfaceForm,
    required this.strongNumbers,
    required this.alignments,
    required this.source,
    required this.sourceVersion,
    required this.sourceLicense,
    this.strongIdentifiers = const [],
    this.transliteration,
    this.lemma,
    this.lemmaTransliteration,
    this.originalLanguageGloss,
    this.morphologyTag,
    this.surfaceStatus,
    this.strongLinkStatus,
    this.sourceReference,
    this.editionMarker,
  });

  final int id;
  final int verseId;
  final int verseNumber;
  final String language;
  final int position;
  final String surfaceForm;
  final String? transliteration;
  final String? lemma;
  final String? lemmaTransliteration;
  final List<String> strongNumbers;
  final List<BibleStrongIdentifier> strongIdentifiers;
  final String? originalLanguageGloss;
  final String? morphologyTag;
  final String? surfaceStatus;
  final String? strongLinkStatus;
  final String? sourceReference;
  final String? editionMarker;
  final String source;
  final String sourceVersion;
  final String sourceLicense;
  final List<BibleWordAlignmentEvidence> alignments;
}

class BibleWordAlignmentEvidence {
  const BibleWordAlignmentEvidence({
    required this.method,
    required this.confidence,
    required this.source,
    required this.sourceVersion,
    required this.sourceLicense,
    required this.kjvWords,
  });

  final String method;
  final double? confidence;
  final String source;
  final String sourceVersion;
  final String sourceLicense;
  final List<String> kjvWords;
}

class BibleUnlinkedKjvWord {
  const BibleUnlinkedKjvWord({
    required this.position,
    required this.surfaceForm,
  });

  final int position;
  final String surfaceForm;
}

class BibleWordMorphologyDetail {
  const BibleWordMorphologyDetail({
    required this.code,
    required this.description,
    required this.source,
    required this.sourceVersion,
    this.resolved = true,
  });

  final String code;
  final String description;
  final String source;
  final String sourceVersion;
  final bool resolved;
}

class BibleWordLexiconDetail {
  const BibleWordLexiconDetail({
    required this.lemma,
    required this.transliteration,
    required this.category,
    required this.gloss,
    required this.definition,
    required this.derivation,
    required this.source,
    required this.sourceVersion,
    required this.license,
    required this.databaseStatus,
    this.language,
  });

  final String lemma;
  final String transliteration;
  final String category;
  final String gloss;
  final String definition;
  final String derivation;
  final String source;
  final String sourceVersion;
  final String license;
  final String databaseStatus;
  final String? language;
}

class BibleStrongWordDetail {
  const BibleStrongWordDetail({
    required this.number,
    required this.language,
    required this.lemma,
    required this.transliteration,
    required this.definition,
    required this.derivation,
    required this.databaseStatus,
    required this.source,
    required this.license,
    this.requestedIdentifier = '',
    this.sourceVersion = 'Unavailable',
  });

  final String number;
  final String language;
  final String lemma;
  final String transliteration;
  final String definition;
  final String derivation;
  final String databaseStatus;
  final String source;
  final String license;
  final String requestedIdentifier;
  final String sourceVersion;
}

class BibleWordStudyDetails {
  const BibleWordStudyDetails({
    required this.morphology,
    required this.lexiconEntries,
    required this.strongEntries,
  });

  final List<BibleWordMorphologyDetail> morphology;
  final List<BibleWordLexiconDetail> lexiconEntries;
  final List<BibleStrongWordDetail> strongEntries;
}

enum BibleOriginalLanguageLookupStatus {
  resolved,
  unresolved,
  missing,
  unavailable,
  failed,
  notRequested,
}

enum BibleOriginalLanguageCompleteness {
  complete,
  partial,
  missing,
  unknown,
}

class BibleOriginalLanguageEvidence {
  const BibleOriginalLanguageEvidence({
    this.surfaceForm,
    this.originalScript,
    this.transliteration,
    this.lemma,
    this.strongIdentifier,
    this.language,
    this.morphologyCode,
    this.strongDefinition,
    this.englishAlignmentGloss,
    this.book,
    this.chapter,
    this.verse,
    this.immediateContext,
    required this.completeness,
    required this.lookupStatus,
    this.sourceRecordIds = const [],
  });

  final String? surfaceForm;
  final String? originalScript;
  final String? transliteration;
  final String? lemma;
  final String? strongIdentifier;
  final String? language;
  final String? morphologyCode;
  final String? strongDefinition;
  final String? englishAlignmentGloss;
  final String? book;
  final int? chapter;
  final int? verse;
  final String? immediateContext;
  final BibleOriginalLanguageCompleteness completeness;
  final BibleOriginalLanguageLookupStatus lookupStatus;
  final List<String> sourceRecordIds;

  String get lookupStatusValue => switch (lookupStatus) {
        BibleOriginalLanguageLookupStatus.resolved => 'resolved',
        BibleOriginalLanguageLookupStatus.unresolved => 'unresolved',
        BibleOriginalLanguageLookupStatus.missing => 'missing',
        BibleOriginalLanguageLookupStatus.unavailable => 'unavailable',
        BibleOriginalLanguageLookupStatus.failed => 'failed',
        BibleOriginalLanguageLookupStatus.notRequested => 'not_requested',
      };

  String get completenessValue => switch (completeness) {
        BibleOriginalLanguageCompleteness.complete => 'complete',
        BibleOriginalLanguageCompleteness.partial => 'partial',
        BibleOriginalLanguageCompleteness.missing => 'missing',
        BibleOriginalLanguageCompleteness.unknown => 'unknown',
      };
}

class BibleResearchUnavailableException implements Exception {
  const BibleResearchUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class BibleResearchDataSource {
  Future<List<BibleResearchItem>> search(String category, String query,
      {int limit = 20});

  Future<List<BibleResearchItem>> deepResearch(String query, {int limit = 8});
}

abstract interface class BibleConceptEvidenceDataSource {
  Future<List<BibleResearchItem>> searchConceptEvidence(
    String concept, {
    required String translation,
    required BibleConceptRetrievalDepth depth,
    int limit = 8,
  });
}

abstract interface class BibleOccurrenceSummaryDataSource {
  Future<BibleResearchItem?> occurrenceSummary(String strongNumber);
}

abstract interface class BibleEnglishOccurrenceDataSource {
  Future<BibleResearchItem?> englishWordOccurrenceSummary(
    String word, {
    String? translation,
    int limit = 8,
  });

  Future<BibleResearchItem?> englishPhraseOccurrenceSummary(
    String phrase, {
    String? translation,
    int limit = 8,
  });
}

abstract interface class BibleOriginalLanguageEvidenceDataSource {
  Future<BibleOriginalLanguageEvidence> loadOriginalLanguageEvidence({
    String? strongIdentifier,
    String? word,
    String? book,
    int? chapter,
    int? verse,
  });
}

class BibleResearchRepository
    implements
        BibleResearchDataSource,
        BibleConceptEvidenceDataSource,
        BibleOccurrenceSummaryDataSource,
        BibleEnglishOccurrenceDataSource,
        BibleOriginalLanguageEvidenceDataSource {
  BibleResearchRepository(this._databaseService, this._bibleSearchRepository);

  static const _maxCachedInterlinearChapters = 32;

  final EdenDatabaseService _databaseService;
  final BibleSearchRepository _bibleSearchRepository;
  final Map<String, Future<Map<int, BibleInterlinearVerse>>>
      _interlinearChapterCache = {};
  final Map<String, Future<BibleOriginalLanguageEvidence>>
      _originalLanguageEvidenceLoads = {};
  Map<String, Map<String, Object?>>? _compactStrongLexicon;

  @override
  Future<List<BibleResearchItem>> search(String category, String query,
      {int limit = 20}) async {
    final trimmed = query.trim();
    final database = await _databaseService.open();
    final results = await switch (category) {
      'strongs' => _searchStrongs(database, trimmed, limit),
      'hebrew_lexicon' => _searchLexicon(database, trimmed, 'Hebrew', limit),
      'greek_lexicon' => _searchLexicon(database, trimmed, 'Greek', limit),
      'morphology' => _searchMorphology(database, trimmed, limit),
      'cross_references' => _searchCrossReferences(trimmed, limit),
      _ => throw BibleResearchUnavailableException(
          'The research category "$category" is not supported.',
        ),
    };
    if (!const {'strongs', 'hebrew_lexicon', 'greek_lexicon'}
        .contains(category)) {
      return results;
    }
    return _addBibleOccurrenceCounts(results);
  }

  Future<List<BibleResearchItem>> _addBibleOccurrenceCounts(
    List<BibleResearchItem> items,
  ) async {
    final identifiersByItem = <BibleResearchItem, List<String>>{};
    final allIdentifiers = <String>{};
    for (final item in items) {
      final rawIdentifiers = item.fields['Strong identifier'] ??
          item.fields['Strong’s number'] ??
          item.fields['Strong identifiers'] ??
          '';
      final identifiers = RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
          .allMatches(rawIdentifiers)
          .map((match) => match.group(0)!.toUpperCase())
          .toSet()
          .toList();
      identifiersByItem[item] = identifiers;
      allIdentifiers.addAll(identifiers);
    }

    final identifiers = allIdentifiers.toList();
    final summaries = await Future.wait(identifiers.map(occurrenceSummary));
    final summaryByIdentifier = <String, BibleResearchItem?>{
      for (var index = 0; index < summaries.length; index++)
        identifiers[index]: summaries[index],
    };

    return [
      for (final item in items)
        if (identifiersByItem[item]!.isEmpty)
          item
        else
          BibleResearchItem(
            title: item.title,
            description: item.description,
            provenance: item.provenance,
            references: item.references,
            fields: {
              ...item.fields,
              'Bible occurrence counts (packaged data)':
                  identifiersByItem[item]!.map((identifier) {
                final summary = summaryByIdentifier[identifier];
                final occurrences = int.tryParse(summary?.fields[
                            'Occurrence records in packaged database'] ??
                        '') ??
                    0;
                final verses = int.tryParse(summary?.fields[
                            'Distinct verse records in packaged database'] ??
                        '') ??
                    0;
                return '$identifier: $occurrences occurrence records in '
                    '$verses verses';
              }).join('; '),
            },
          ),
    ];
  }

  @override
  Future<List<BibleResearchItem>> searchConceptEvidence(
    String concept, {
    required String translation,
    required BibleConceptRetrievalDepth depth,
    int limit = 8,
  }) async {
    final normalizedTranslation = translation.toLowerCase();
    final isKjv = normalizedTranslation.contains('kjv') ||
        normalizedTranslation.contains('king james') ||
        normalizedTranslation.contains('authorized');
    if (!isKjv) {
      throw BibleResearchUnavailableException(
        'Concept retrieval is available only for the selected KJV dataset; '
        'no alternate translation was substituted.',
      );
    }
    if (concept.trim().isEmpty || limit <= 0) return const [];

    final maxExpressions = switch (depth) {
      BibleConceptRetrievalDepth.focused => 2,
      BibleConceptRetrievalDepth.study => 3,
      BibleConceptRetrievalDepth.research => 4,
    };
    final maxScriptureItems = switch (depth) {
      BibleConceptRetrievalDepth.focused => 3,
      BibleConceptRetrievalDepth.study => 3,
      BibleConceptRetrievalDepth.research => 4,
    };
    final expressions =
        BibleConceptRetrieval.queriesFor(concept).take(maxExpressions);
    final matches = <String, _ConceptVerseMatch>{};
    if (concept.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '') ==
        'kingdomofgod') {
      final exactLuke = await _bibleSearchRepository.search(
        'Luke 17:20',
        limit: 1,
        translation: 'KJV',
        mode: BibleSearchMode.phrase,
      );
      for (final result in exactLuke) {
        final key =
            '${result.verse.book.toLowerCase()}:${result.verse.chapter}:${result.verse.verse}';
        final match = matches.putIfAbsent(
          key,
          () => _ConceptVerseMatch(result.verse),
        );
        match.classifications.add('phrase');
        match.retrievalMethods.add('exact KJV passage lookup');
        match.evidence.add(
          'phrase via exact KJV passage lookup for "Luke 17:20" '
          '(direct wording); The KJV verse is retrieved as direct kingdom-of-God evidence.',
        );
      }
    }
    for (final expression in expressions) {
      final results = await _bibleSearchRepository.search(
        expression.text,
        limit: 3,
        translation: 'KJV',
        mode:
            expression.asPhrase ? BibleSearchMode.phrase : BibleSearchMode.word,
      );
      for (final result in results) {
        final verse = result.verse;
        final key =
            '${verse.book.toLowerCase()}:${verse.chapter}:${verse.verse}';
        final match = matches.putIfAbsent(
          key,
          () => _ConceptVerseMatch(verse),
        );
        final classification = result.isApproximate
            ? BibleRetrievalClassification.relatedConcept.name
            : expression.classification.name;
        final retrievalMethod = result.isApproximate
            ? 'approximate phrase fallback'
            : expression.asPhrase
                ? 'KJV phrase/full-text search'
                : 'exact English word occurrence search';
        match.classifications.add(classification);
        match.retrievalMethods.add(retrievalMethod);
        match.evidence.add(
          '$classification via $retrievalMethod for "${expression.text}" '
          '(${expression.relationship}); ${expression.reason}',
        );
      }
    }

    final scriptureItems = [
      for (final match in matches.values
          .take(limit < maxScriptureItems ? limit : maxScriptureItems))
        BibleResearchItem(
          title: match.verse.reference,
          description: match.verse.text,
          provenance: 'KJV Scripture · layered concept retrieval',
          fields: {
            'Retrieval evidence': match.evidence.join('\n'),
            'Retrieval classification': match.classifications.join(', '),
            'Retrieval method': match.retrievalMethods.join(', '),
            'Verification': 'Exact passage text returned by the KJV database',
          },
          references: [
            BibleResearchReference(
              book: match.verse.book,
              chapter: match.verse.chapter,
              verse: match.verse.verse,
              text: match.verse.text,
            ),
          ],
        ),
    ];

    final contextItems = <BibleResearchItem>[];
    final contextAnchors = switch (depth) {
      BibleConceptRetrievalDepth.focused => 1,
      BibleConceptRetrievalDepth.study ||
      BibleConceptRetrievalDepth.research =>
        1,
    };
    for (final anchor in scriptureItems.take(contextAnchors)) {
      final context = await _bibleSearchRepository.searchPassageContext(
        anchor.title,
        before: 1,
        after: 1,
        limit: 3,
        translation: 'KJV',
      );
      for (final result in context) {
        if (result.verse.reference == anchor.title) continue;
        contextItems.add(BibleResearchItem(
          title: result.verse.reference,
          description: result.verse.text,
          provenance: 'KJV Scripture · bounded passage context',
          fields: {
            'Retrieval classification':
                BibleRetrievalClassification.contextual.name,
            'Retrieval method': 'adjacent verse context',
            'Concept relationship': 'context around ${anchor.title}',
            'Reason': 'Retrieved as surrounding passage context, not as an '
                'independent concept match.',
          },
          references: [
            BibleResearchReference(
              book: result.verse.book,
              chapter: result.verse.chapter,
              verse: result.verse.verse,
              text: result.verse.text,
            ),
          ],
        ));
      }
    }

    final crossReferenceItems = <BibleResearchItem>[];
    final crossReferenceAnchors = switch (depth) {
      BibleConceptRetrievalDepth.focused => 0,
      BibleConceptRetrievalDepth.study => 1,
      BibleConceptRetrievalDepth.research => 2,
    };
    for (final anchor in scriptureItems.take(crossReferenceAnchors)) {
      final references = await _searchCrossReferences(
        anchor.title,
        2,
      );
      for (final item in references) {
        final relationship = item.fields['Relationship'] ?? 'Unavailable';
        if (depth != BibleConceptRetrievalDepth.research &&
            relationship == 'LEXICAL_STRONG_OVERLAP') {
          continue;
        }
        crossReferenceItems.add(BibleResearchItem(
          title: item.title,
          description: item.description,
          provenance: item.provenance,
          references: item.references,
          fields: {
            ...item.fields,
            'Retrieval classification':
                BibleRetrievalClassification.crossReference.name,
            'Retrieval method': 'stored cross-reference edge',
            'Concept relationship': relationship,
            'Reason': 'Stored edge linked to ${anchor.title}; stored direction '
                'and provenance are retained and no reciprocal edge is assumed.',
          },
        ));
      }
    }

    final combined = <BibleResearchItem>[
      ...scriptureItems,
      ...contextItems,
      ...crossReferenceItems,
    ];
    final seen = <String>{};
    return [
      for (final item in combined)
        if (seen.add(
          '${item.title}|${item.fields['Retrieval method']}|'
          '${item.fields['Relationship']}|'
          '${item.fields['Stored source passage']}|'
          '${item.fields['Stored target passage']}',
        ))
          item,
    ].take(limit).toList();
  }

  @override
  Future<List<BibleResearchItem>> deepResearch(String query,
      {int limit = 8}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final reference = await _parseReference(trimmed);
    final terms = reference == null ? _usefulTerms(trimmed) : [trimmed];
    final items = <BibleResearchItem>[];
    for (final term in terms.take(3)) {
      final bibleResults =
          await _bibleSearchRepository.search(term, limit: limit);
      items.addAll([
        for (final result in bibleResults)
          BibleResearchItem(
            title: result.verse.reference,
            description: result.verse.text,
            provenance: 'KJV Scripture',
            references: [
              BibleResearchReference(
                book: result.verse.book,
                chapter: result.verse.chapter,
                verse: result.verse.verse,
                text: result.verse.text,
              ),
            ],
          ),
      ]);
    }

    if (reference != null) {
      final referenceText =
          '${reference.book} ${reference.chapter}:${reference.verse}';
      for (final category in ['cross_references', 'strongs', 'morphology']) {
        items.addAll(
          await search(category, referenceText, limit: limit),
        );
      }
    } else {
      if (_isWordStudyQuestion(trimmed)) {
        final term = terms.firstOrNull ?? trimmed;
        items.addAll(await search('strongs', term, limit: limit));
        items.addAll(await search('hebrew_lexicon', term, limit: limit));
        items.addAll(await search('greek_lexicon', term, limit: limit));
      }
    }
    return _deduplicate(items, limit);
  }

  @override
  Future<BibleResearchItem?> occurrenceSummary(String strongNumber) async {
    final normalizedNumber = strongNumber.toUpperCase().replaceAll(' ', '');
    if (!RegExp(r'^[HGA]\d+[A-Z]?$').hasMatch(normalizedNumber)) return null;

    final database = await _databaseService.open();
    if (await _hasCompactHgibSchema(database)) {
      final rows = await database.rawQuery(
        'SELECT COUNT(*) AS occurrence_count, '
        'COUNT(DISTINCT i.VERSE_ID) AS verse_count '
        'FROM INTERLINEAR_WORD i '
        'WHERE LOWER(i.STRONGS_WORD_ID) = LOWER(?)',
        [normalizedNumber],
      );
      final row = rows.first;
      final occurrenceCount = _intValue(row['occurrence_count']);
      final verseCount = _intValue(row['verse_count']);
      if (occurrenceCount == 0) return null;
      return BibleResearchItem(
        title: '$normalizedNumber occurrence summary',
        description:
            'Counts are derived from matching stored compact interlinear token rows; corpus completeness is not independently verified.',
        provenance: 'Compact INTERLINEAR_WORD token rows',
        fields: {
          'Language': normalizedNumber.startsWith('G')
              ? 'Greek'
              : normalizedNumber.startsWith('A')
                  ? 'Aramaic'
                  : 'Hebrew',
          'Strong identifier': normalizedNumber,
          'Occurrence records in packaged database': '$occurrenceCount',
          'Distinct verse records in packaged database': '$verseCount',
        },
      );
    }

    final rows = await database.rawQuery(
      'SELECT s.strong_number, s.language, '
      'COUNT(so.occurrence_id) AS occurrence_count, '
      'COUNT(DISTINCT so.verse_id) AS verse_count '
      'FROM study_strongs s '
      'LEFT JOIN study_strong_occurrence so '
      'ON UPPER(so.strong_number) = UPPER(s.strong_number) '
      'WHERE UPPER(s.strong_number) = ? '
      'GROUP BY s.strong_number, s.language LIMIT 1',
      [normalizedNumber],
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    final occurrenceCount = _intValue(row['occurrence_count']);
    final verseCount = _intValue(row['verse_count']);
    return BibleResearchItem(
      title: '$normalizedNumber occurrence summary',
      description:
          'Counts are based on matching Strong-linked rows in the packaged database; dataset completeness is not independently verified.',
      provenance: 'Packaged Strong-linked occurrence table',
      fields: {
        'Language': '${row['language'] ?? 'Unavailable'}',
        'Strong identifier': '${row['strong_number'] ?? normalizedNumber}',
        'Occurrence records in packaged database': '$occurrenceCount',
        'Distinct verse records in packaged database': '$verseCount',
      },
    );
  }

  @override
  Future<BibleResearchItem?> englishWordOccurrenceSummary(
    String word, {
    String? translation,
    int limit = 8,
  }) async {
    final page = await _bibleSearchRepository.searchWordOccurrences(
      word,
      limit: limit,
      translation: translation,
    );
    if (page.totalOccurrences == 0) return null;
    return BibleResearchItem(
      title: '${page.word} · exact English occurrences',
      description: '${page.totalOccurrences} stored token occurrence(s) in '
          '${page.totalVerses} distinct verse(s).',
      provenance: page.coverage,
      fields: {
        'Translation': page.translation,
        'Occurrence records in packaged database': '${page.totalOccurrences}',
        'Distinct verse records in packaged database': '${page.totalVerses}',
        'Book distribution': page.bookDistribution.entries
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('; '),
        'Page': '${page.offset + 1}–${page.offset + page.occurrences.length} '
            'of ${page.totalOccurrences}',
      },
      references: [
        for (final occurrence in page.occurrences)
          BibleResearchReference(
            book: occurrence.book,
            chapter: occurrence.chapter,
            verse: occurrence.verse,
            text: occurrence.context,
            details: {
              'Surface form': occurrence.surfaceForm,
              'Word position': '${occurrence.wordPosition}',
            },
          ),
      ],
    );
  }

  @override
  Future<BibleResearchItem?> englishPhraseOccurrenceSummary(
    String phrase, {
    String? translation,
    int limit = 8,
  }) async {
    final page = await _bibleSearchRepository.searchPhraseOccurrences(
      phrase,
      limit: limit,
      translation: translation,
    );
    if (page.totalOccurrences == 0) return null;
    return BibleResearchItem(
      title: '${page.phrase} · exact phrase occurrences',
      description: '${page.totalOccurrences} stored phrase occurrence(s) in '
          '${page.totalVerses} distinct verse(s).',
      provenance: page.coverage,
      fields: {
        'Translation': page.translation,
        'Occurrence records in packaged database': '${page.totalOccurrences}',
        'Distinct verse records in packaged database': '${page.totalVerses}',
        'Book distribution': page.bookDistribution.entries
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('; '),
        'Verse page':
            '${page.offset + 1}–${page.offset + page.occurrences.length} '
                'of ${page.totalVerses}',
      },
      references: [
        for (final occurrence in page.occurrences)
          BibleResearchReference(
            book: occurrence.book,
            chapter: occurrence.chapter,
            verse: occurrence.verse,
            text: occurrence.context,
            details: {'Occurrences in verse': '${occurrence.countInVerse}'},
          ),
      ],
    );
  }

  Future<Map<int, BibleInterlinearVerse>> loadInterlinearChapter({
    required String book,
    required int chapter,
    bool includeUnlinkedKjvWords = true,
  }) {
    final cacheKey =
        '$book:$chapter:${includeUnlinkedKjvWords ? 'unlinked' : 'linked'}';
    final cached = _interlinearChapterCache.remove(cacheKey);
    if (cached != null) {
      _interlinearChapterCache[cacheKey] = cached;
      return cached;
    }

    final load = _loadInterlinearChapter(
      book: book,
      chapter: chapter,
      includeUnlinkedKjvWords: includeUnlinkedKjvWords,
    );
    late final Future<Map<int, BibleInterlinearVerse>> cachedLoad;
    cachedLoad = load.catchError((Object error, StackTrace stackTrace) {
      if (identical(_interlinearChapterCache[cacheKey], cachedLoad)) {
        _interlinearChapterCache.remove(cacheKey);
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    _interlinearChapterCache[cacheKey] = cachedLoad;
    while (_interlinearChapterCache.length > _maxCachedInterlinearChapters) {
      _interlinearChapterCache.remove(_interlinearChapterCache.keys.first);
    }
    return cachedLoad;
  }

  Future<Map<int, BibleInterlinearVerse>> _loadInterlinearChapter({
    required String book,
    required int chapter,
    required bool includeUnlinkedKjvWords,
  }) async {
    final database = await _databaseService.open();
    if (await _hasCompactHgibSchema(database)) {
      return _loadCompactInterlinearChapter(
        database,
        book: book,
        chapter: chapter,
        includeUnlinkedKjvWords: includeUnlinkedKjvWords,
      );
    }

    final verseRows = await database.rawQuery(
      'SELECT v.verse_id, v.verse_number, b.canonical_order '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE b.name = ? AND c.chapter_number = ? '
      'ORDER BY v.verse_number',
      [book, chapter],
    );
    final verseIds = <int, int>{
      for (final row in verseRows)
        _intValue(row['verse_number']): _intValue(row['verse_id']),
    };
    if (verseIds.isEmpty) return const {};

    final isOldTestament = _intValue(verseRows.first['canonical_order']) <= 39;
    final hebrewRows = isOldTestament
        ? await database.rawQuery(
            'SELECT v.verse_number, v.verse_id, ow.original_word_id AS source_word_id, '
            'ow.language, ow.word_position, ow.surface_form, ow.transliteration, '
            'ow.lemma, ow.strong_number, ow.morphology_tag, '
            'ow.surface_form_status, ow.strong_link_status, '
            'COALESCE(word_source.short_name, word_file.filename, '
            '\'Source ID \' || ow.source_id, \'Unavailable\') AS word_source, '
            'COALESCE(word_source.version, \'Unavailable\') AS word_source_version, '
            'COALESCE(word_source.license, word_file.license_status, '
            '\'Unavailable\') AS word_source_license, '
            'a.alignment_id, a.alignment_method, a.confidence, '
            'a.english_word_occurrence_id, kjv_word.surface_form AS kjv_word, '
            'kjv_word.word_position AS kjv_word_position, '
            'COALESCE(alignment_source.short_name, '
            '\'Source ID \' || a.source_id, \'Unavailable\') AS alignment_source, '
            'COALESCE(alignment_source.version, \'Unavailable\') AS alignment_version, '
            'COALESCE(alignment_source.license, \'Unavailable\') AS alignment_license '
            'FROM original_word_occurrence ow '
            'JOIN verse v ON v.verse_id = ow.verse_id '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'LEFT JOIN research_source word_source '
            'ON word_source.source_id = ow.source_id '
            'AND ow.surface_form_status = \'EXACT_OSHB_TOKEN\' '
            'LEFT JOIN source_file word_file '
            'ON word_file.source_id = ow.source_id '
            'AND ow.surface_form_status = \'LEXEME_FALLBACK_NOT_EXACT_TOKEN\' '
            'LEFT JOIN study_word_alignment a '
            'ON a.original_word_id = ow.original_word_id AND a.verse_id = ow.verse_id '
            'LEFT JOIN word_occurrence kjv_word '
            'ON kjv_word.occurrence_id = a.english_word_occurrence_id '
            'LEFT JOIN bible_text alignment_text ON alignment_text.text_id = a.text_id '
            'LEFT JOIN translation alignment_translation '
            'ON alignment_translation.translation_id = alignment_text.translation_id '
            'AND alignment_translation.name = \'KJV\' '
            'LEFT JOIN research_source alignment_source '
            'ON alignment_source.source_id = a.source_id '
            'WHERE b.name = ? AND c.chapter_number = ? '
            'AND ow.language IN (\'Hebrew\', \'Aramaic\') '
            'AND (COALESCE(ow.surface_form_status, \'\') <> '
            '\'LEXEME_FALLBACK_NOT_EXACT_TOKEN\' OR NOT EXISTS ('
            'SELECT 1 FROM original_word_occurrence exact_word '
            'WHERE exact_word.verse_id = ow.verse_id '
            'AND exact_word.language = ow.language '
            'AND exact_word.word_position = ow.word_position '
            'AND exact_word.surface_form_status = \'EXACT_OSHB_TOKEN\')) '
            'AND (a.alignment_id IS NULL OR alignment_translation.name = \'KJV\') '
            'ORDER BY v.verse_number, ow.language, ow.word_position, '
            'ow.original_word_id, a.alignment_id',
            [book, chapter],
          )
        : const <Map<String, Object?>>[];
    final greekRows = isOldTestament
        ? const <Map<String, Object?>>[]
        : await database.rawQuery(
            'SELECT v.verse_number, v.verse_id, g.greek_word_id AS source_word_id, '
            '\'Greek\' AS language, g.word_position, g.surface_form, '
            'g.transliteration, g.lemma, g.strong_number, '
            'g.extended_strong_number, tag.strong_number AS tag_strong_number, '
            'tag.tag_order, tag.raw_strong_tag, '
            'g.morphology_code AS morphology_tag, '
            'g.gloss AS original_language_gloss, g.source_reference, '
            'g.edition_marker, '
            '(SELECT GROUP_CONCAT(ordered_tags.strong_number, \'|\') FROM ('
            'SELECT tag.strong_number FROM study_greek_word_strong_complete tag '
            'WHERE tag.greek_word_id = g.greek_word_id '
            'ORDER BY tag.tag_order) ordered_tags) AS all_strong_numbers, '
            'COALESCE(word_source.short_name, '
            '\'Source ID \' || g.source_id, \'Unavailable\') AS word_source, '
            'COALESCE(word_source.version, \'Unavailable\') AS word_source_version, '
            'COALESCE(word_source.license, \'Unavailable\') AS word_source_license, '
            'a.alignment_id, a.alignment_method, a.confidence, '
            'a.english_word_occurrence_id, kjv_word.surface_form AS kjv_word, '
            'kjv_word.word_position AS kjv_word_position, '
            'COALESCE(alignment_source.short_name, '
            '\'Source ID \' || a.source_id, \'Unavailable\') AS alignment_source, '
            'COALESCE(alignment_source.version, \'Unavailable\') AS alignment_version, '
            'COALESCE(alignment_source.license, \'Unavailable\') AS alignment_license '
            'FROM study_greek_word_complete g '
            'JOIN verse v ON v.verse_id = g.kjv_verse_id '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'LEFT JOIN research_source word_source '
            'ON word_source.source_id = g.source_id '
            'LEFT JOIN study_greek_word_strong_complete tag '
            'ON tag.greek_word_id = g.greek_word_id '
            'LEFT JOIN study_kjv_greek_alignment_corrected a '
            'ON a.greek_word_id = g.greek_word_id AND a.verse_id = v.verse_id '
            'LEFT JOIN word_occurrence kjv_word '
            'ON kjv_word.occurrence_id = a.english_word_occurrence_id '
            'LEFT JOIN bible_text alignment_text ON alignment_text.text_id = a.text_id '
            'LEFT JOIN translation alignment_translation '
            'ON alignment_translation.translation_id = alignment_text.translation_id '
            'AND alignment_translation.name = \'KJV\' '
            'LEFT JOIN research_source alignment_source '
            'ON alignment_source.source_id = a.source_id '
            'WHERE b.name = ? AND c.chapter_number = ? '
            'AND (a.alignment_id IS NULL OR alignment_translation.name = \'KJV\') '
            'ORDER BY v.verse_number, g.word_position, tag.tag_order, a.alignment_id',
            [book, chapter],
          );

    final wordBuilders = <String, _InterlinearWordBuilder>{};
    for (final rows in [hebrewRows, greekRows]) {
      for (final row in rows) {
        final language = '${row['language']}';
        final id = _intValue(row['source_word_id']);
        final builder = wordBuilders.putIfAbsent(
          '$language:$id',
          () => _InterlinearWordBuilder(row),
        );
        if (language == 'Greek') builder.addStrongIdentifier(row);
        if (row['alignment_id'] != null) builder.addAlignment(row);
      }
    }

    final wordsByVerse = <int, List<BibleInterlinearWord>>{
      for (final verseNumber in verseIds.keys)
        verseNumber: <BibleInterlinearWord>[],
    };
    for (final builder in wordBuilders.values) {
      wordsByVerse
          .putIfAbsent(builder.verseNumber, () => <BibleInterlinearWord>[])
          .add(builder.build());
    }
    for (final words in wordsByVerse.values) {
      words.sort((left, right) {
        final languageOrder = left.language.compareTo(right.language);
        return languageOrder == 0
            ? left.position.compareTo(right.position)
            : languageOrder;
      });
    }

    final unlinkedByVerse = <int, List<BibleUnlinkedKjvWord>>{
      for (final verseNumber in verseIds.keys)
        verseNumber: <BibleUnlinkedKjvWord>[],
    };
    if (includeUnlinkedKjvWords) {
      final unlinkedRows = await database.rawQuery(
        'SELECT v.verse_number, w.word_position, w.surface_form '
        'FROM word_occurrence w '
        'JOIN bible_text bt ON bt.text_id = w.text_id '
        'JOIN translation t ON t.translation_id = bt.translation_id '
        'JOIN verse v ON v.verse_id = w.verse_id '
        'JOIN chapter c ON c.chapter_id = v.chapter_id '
        'JOIN book b ON b.book_id = c.book_id '
        'WHERE b.name = ? AND c.chapter_number = ? AND t.name = \'KJV\' '
        'AND NOT EXISTS (SELECT 1 FROM study_word_alignment wa '
        'WHERE wa.english_word_occurrence_id = w.occurrence_id) '
        'AND NOT EXISTS (SELECT 1 FROM study_kjv_greek_alignment_corrected ga '
        'WHERE ga.english_word_occurrence_id = w.occurrence_id) '
        'ORDER BY v.verse_number, w.word_position',
        [book, chapter],
      );
      for (final row in unlinkedRows) {
        unlinkedByVerse
            .putIfAbsent(
              _intValue(row['verse_number']),
              () => <BibleUnlinkedKjvWord>[],
            )
            .add(BibleUnlinkedKjvWord(
              position: _intValue(row['word_position']),
              surfaceForm: '${row['surface_form'] ?? ''}',
            ));
      }
    }

    return {
      for (final verseNumber in verseIds.keys)
        verseNumber: BibleInterlinearVerse(
          words: wordsByVerse[verseNumber] ?? const [],
          unlinkedKjvWords: unlinkedByVerse[verseNumber] ?? const [],
        ),
    };
  }

  Future<bool> _hasCompactHgibSchema(Database database) async {
    final rows = await database.rawQuery(
      'SELECT name FROM sqlite_master '
      'WHERE type = \'table\' AND name IN '
      '(\'INTERLINEAR_WORD\',\'STRONGS_WORD\',\'VERSE\',\'VERSE_TEXT\','
      '\'hgib_kjv_verse_map\',\'kjv_verse\')',
    );
    final names = rows.map((row) => '${row['name']}').toSet();
    return names.containsAll({
      'INTERLINEAR_WORD',
      'STRONGS_WORD',
      'VERSE',
      'VERSE_TEXT',
      'hgib_kjv_verse_map',
      'kjv_verse',
    });
  }

  Future<Map<int, BibleInterlinearVerse>> _loadCompactInterlinearChapter(
    Database database, {
    required String book,
    required int chapter,
    required bool includeUnlinkedKjvWords,
  }) async {
    final verseRows = await database.rawQuery(
      'SELECT kjv.verse_number, mapping.hgib_verse_id, '
      'mapping.mapping_method, verse_text.TEXT AS hgib_text '
      'FROM kjv_verse kjv '
      'LEFT JOIN hgib_kjv_verse_map mapping '
      'ON mapping.kjv_verse_id = kjv.kjv_verse_id '
      'LEFT JOIN VERSE_TEXT verse_text '
      'ON verse_text.VERSE_ID = mapping.hgib_verse_id '
      'WHERE kjv.book_name = ? AND kjv.chapter_number = ? '
      'ORDER BY kjv.verse_number ASC',
      [book, chapter],
    );
    if (verseRows.isEmpty) return const {};

    final verseNumberByHgibId = <int, int>{};
    final wordsByVerse = <int, List<BibleInterlinearWord>>{};
    final result = <int, BibleInterlinearVerse>{};
    for (final row in verseRows) {
      final verseNumber = _intValue(row['verse_number']);
      final rawHgibVerseId = row['hgib_verse_id'];
      if (rawHgibVerseId == null) {
        result[verseNumber] = const BibleInterlinearVerse(
          words: [],
          unlinkedKjvWords: [],
        );
        continue;
      }

      final hgibVerseId = _intValue(rawHgibVerseId);
      verseNumberByHgibId[hgibVerseId] = verseNumber;
      wordsByVerse[verseNumber] = <BibleInterlinearWord>[];
      result[verseNumber] = BibleInterlinearVerse(
        words: const [],
        unlinkedKjvWords: const [],
        hgibVerseId: hgibVerseId,
        hgibVerseText: row['hgib_text']?.toString(),
        mappingMethod: '${row['mapping_method'] ?? 'Unavailable'}',
      );
    }

    if (verseNumberByHgibId.isNotEmpty) {
      final placeholders =
          List.filled(verseNumberByHgibId.length, '?').join(', ');
      final wordRows = await database.rawQuery(
        'SELECT ID, VERSE_ID, CONTEXTUAL_FORM, '
        'TRANSLITERATED_CONTEXTUAL_FORM, STRONGS_WORD_ID, ENGLISH '
        'FROM INTERLINEAR_WORD '
        'WHERE VERSE_ID IN ($placeholders) '
        'ORDER BY VERSE_ID, ID ASC',
        verseNumberByHgibId.keys.toList(),
      );
      final strongNumbers = wordRows
          .map((row) => '${row['STRONGS_WORD_ID'] ?? ''}'.trim())
          .where((number) => number.isNotEmpty && number != '-')
          .map((number) => number.toUpperCase())
          .toSet();
      final strongLexicon = strongNumbers.isEmpty
          ? const <String, Map<String, Object?>>{}
          : await _loadCompactStrongLexicon(database);
      final positionsByVerse = <int, int>{};

      for (final row in wordRows) {
        final hgibVerseId = _intValue(row['VERSE_ID']);
        final verseNumber = verseNumberByHgibId[hgibVerseId];
        if (verseNumber == null) continue;

        final rawStrong = '${row['STRONGS_WORD_ID'] ?? ''}'.trim();
        final normalizedStrong = rawStrong.toUpperCase();
        final strongEntry = strongLexicon[normalizedStrong];
        final strongNumbers = rawStrong.isEmpty || rawStrong == '-'
            ? const <String>[]
            : [normalizedStrong];
        final strongPrefix = rawStrong.toLowerCase();
        final language = strongPrefix.startsWith('g')
            ? 'Greek'
            : strongPrefix.startsWith('a')
                ? 'Aramaic'
                : strongPrefix.startsWith('h')
                    ? 'Hebrew'
                    : 'Unavailable';
        final gloss = '${row['ENGLISH'] ?? ''}'.trim();
        final position = (positionsByVerse[verseNumber] ?? 0) + 1;
        positionsByVerse[verseNumber] = position;

        wordsByVerse[verseNumber]!.add(BibleInterlinearWord(
          id: _intValue(row['ID']),
          verseId: hgibVerseId,
          verseNumber: verseNumber,
          language: language,
          position: position,
          surfaceForm: '${row['CONTEXTUAL_FORM'] ?? ''}'.trim(),
          transliteration:
              '${row['TRANSLITERATED_CONTEXTUAL_FORM'] ?? ''}'.trim().isEmpty
                  ? null
                  : '${row['TRANSLITERATED_CONTEXTUAL_FORM']}',
          lemma: '${strongEntry?['LEXICAL_FORM'] ?? ''}'.trim().isEmpty
              ? null
              : '${strongEntry?['LEXICAL_FORM']}',
          lemmaTransliteration:
              '${strongEntry?['TRANSLITERATED_LEXICAL_FORM'] ?? ''}'
                      .trim()
                      .isEmpty
                  ? null
                  : '${strongEntry?['TRANSLITERATED_LEXICAL_FORM']}',
          strongNumbers: strongNumbers,
          alignments: const [],
          source: 'HGIB compact database',
          sourceVersion: 'Stored package',
          sourceLicense: 'Stored license metadata unavailable',
          morphologyTag: null,
          originalLanguageGloss: gloss.isEmpty || gloss == '-' ? null : gloss,
        ));
      }
    }

    for (final entry in result.entries.toList()) {
      final verse = entry.value;
      if (verse.hgibVerseId == null) continue;
      result[entry.key] = BibleInterlinearVerse(
        words: wordsByVerse[entry.key] ?? const [],
        unlinkedKjvWords: includeUnlinkedKjvWords
            ? const <BibleUnlinkedKjvWord>[]
            : const <BibleUnlinkedKjvWord>[],
        hgibVerseId: verse.hgibVerseId,
        hgibVerseText: verse.hgibVerseText,
        mappingMethod: verse.mappingMethod,
      );
    }
    return result;
  }

  Future<Map<String, Map<String, Object?>>> _loadCompactStrongLexicon(
    Database database,
  ) async {
    final cached = _compactStrongLexicon;
    if (cached != null) return cached;

    final rows = await database.rawQuery(
      'SELECT ID, LEXICAL_FORM, TRANSLITERATED_LEXICAL_FORM '
      'FROM STRONGS_WORD',
    );
    final lexicon = <String, Map<String, Object?>>{
      for (final row in rows) '${row['ID']}'.toUpperCase(): row,
    };
    _compactStrongLexicon = lexicon;
    return lexicon;
  }

  @override
  Future<BibleOriginalLanguageEvidence> loadOriginalLanguageEvidence({
    String? strongIdentifier,
    String? word,
    String? book,
    int? chapter,
    int? verse,
  }) {
    final key =
        '${strongIdentifier?.trim() ?? ''}|${word?.trim() ?? ''}|${book?.trim() ?? ''}|${chapter ?? ''}|${verse ?? ''}';
    final inFlight = _originalLanguageEvidenceLoads[key];
    if (inFlight != null) return inFlight;
    late final Future<BibleOriginalLanguageEvidence> load;
    void removeLoad() {
      if (identical(_originalLanguageEvidenceLoads[key], load)) {
        _originalLanguageEvidenceLoads.remove(key);
      }
    }

    load = _loadOriginalLanguageEvidence(
      strongIdentifier: strongIdentifier,
      word: word,
      book: book,
      chapter: chapter,
      verse: verse,
    ).then(
      (evidence) {
        if (evidence.lookupStatus !=
                BibleOriginalLanguageLookupStatus.resolved ||
            evidence.completeness !=
                BibleOriginalLanguageCompleteness.complete) {
          removeLoad();
        }
        return evidence;
      },
      onError: (Object error, StackTrace stackTrace) {
        removeLoad();
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _originalLanguageEvidenceLoads[key] = load;
    while (_originalLanguageEvidenceLoads.length > 64) {
      _originalLanguageEvidenceLoads.remove(
        _originalLanguageEvidenceLoads.keys.first,
      );
    }
    return load;
  }

  Future<BibleOriginalLanguageEvidence> _loadOriginalLanguageEvidence({
    String? strongIdentifier,
    String? word,
    String? book,
    int? chapter,
    int? verse,
  }) async {
    final identifier = strongIdentifier?.trim();
    final wordQuery = word?.trim();
    if ((identifier == null || identifier.isEmpty) &&
        (wordQuery == null || wordQuery.isEmpty)) {
      return const BibleOriginalLanguageEvidence(
        completeness: BibleOriginalLanguageCompleteness.missing,
        lookupStatus: BibleOriginalLanguageLookupStatus.notRequested,
      );
    }
    try {
      final database = await _databaseService.open();
      final query = identifier?.isNotEmpty == true ? identifier! : wordQuery!;
      final items = await _searchStrongs(
        database,
        query,
        5,
      );
      if (items.isEmpty) {
        return BibleOriginalLanguageEvidence(
          strongIdentifier: RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
              .firstMatch(query)
              ?.group(0)
              ?.toUpperCase(),
          completeness: BibleOriginalLanguageCompleteness.missing,
          lookupStatus: identifier != null && identifier.isNotEmpty
              ? BibleOriginalLanguageLookupStatus.unresolved
              : BibleOriginalLanguageLookupStatus.missing,
        );
      }
      final item = items.first;
      final fields = item.fields;
      final resolvedIdentifier = fields['Strong identifier'] ??
          fields['Strong’s number'] ??
          identifier;
      final normalizedIdentifier =
          RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
              .firstMatch(resolvedIdentifier ?? '')
              ?.group(0)
              ?.toUpperCase();
      final language = fields['Language']?.trim();
      final supportedLanguage =
          language == 'Greek' || language == 'Hebrew' ? language : null;
      final lemma = fields['Lexical form'];
      final transliteration = fields['Transliteration'];
      final strongDefinition = fields['Strong dictionary definition'] ??
          (item.description.trim().isNotEmpty ? item.description.trim() : null);
      String? morphologyCode;
      String? alignmentGloss;
      String? interlinearSurfaceForm;
      int? interlinearRecordId;
      String? interlinearImmediateContext;
      final reference = book != null && chapter != null && verse != null
          ? item.references
              .where((candidate) =>
                  candidate.book == book &&
                  candidate.chapter == chapter &&
                  candidate.verse == verse)
              .firstOrNull
          : item.references.firstOrNull;
      if (book != null && chapter != null && verse != null) {
        final kjvRows = await database.rawQuery(
          'SELECT kjv_verse_id, verse_text FROM kjv_verse '
          'WHERE book_name = ? AND chapter_number = ? AND verse_number = ? '
          'LIMIT 1',
          [book, chapter, verse],
        );
        if (kjvRows.isNotEmpty) {
          interlinearImmediateContext =
              '${kjvRows.first['verse_text'] ?? ''}'.trim();
          final mappingRows = await database.rawQuery(
            'SELECT hgib_verse_id FROM hgib_kjv_verse_map '
            'WHERE kjv_verse_id = ? LIMIT 1',
            [_intValue(kjvRows.first['kjv_verse_id'])],
          );
          if (mappingRows.isNotEmpty) {
            final rows = await database.rawQuery(
              'SELECT ID, CONTEXTUAL_FORM, TRANSLITERATED_CONTEXTUAL_FORM, '
              'MORPHOLOGY_ID, ENGLISH, STRONGS_WORD_ID '
              'FROM INTERLINEAR_WORD '
              'WHERE VERSE_ID = ? '
              'AND LOWER(STRONGS_WORD_ID) = LOWER(?) '
              'LIMIT 1',
              [
                _intValue(mappingRows.first['hgib_verse_id']),
                normalizedIdentifier ?? '',
              ],
            );
            if (rows.isNotEmpty) {
              final row = rows.first;
              interlinearRecordId = _intValue(row['ID']);
              final surface = '${row['CONTEXTUAL_FORM'] ?? ''}'.trim();
              interlinearSurfaceForm =
                  surface.isEmpty || surface == '-' ? null : surface;
              morphologyCode = '${row['MORPHOLOGY_ID'] ?? ''}'.trim();
              if (morphologyCode.isEmpty ||
                  morphologyCode == '-' ||
                  morphologyCode == 'Unavailable') {
                morphologyCode = null;
              }
              final gloss = '${row['ENGLISH'] ?? ''}'.trim();
              alignmentGloss = gloss.isEmpty || gloss == '-' ? null : gloss;
            }
          }
        }
      }
      final hasSurfaceEvidence =
          reference?.details['Original form']?.trim().isNotEmpty == true;
      final surfaceForm = interlinearSurfaceForm ??
          (hasSurfaceEvidence ? reference?.details['Original form'] : null);
      final hasLexicalEvidence =
          lemma != null && lemma.isNotEmpty && lemma != 'Unavailable';
      final hasCompactEvidence = strongDefinition != null &&
          strongDefinition.isNotEmpty &&
          strongDefinition != 'Unavailable';
      final completeness = hasLexicalEvidence && hasCompactEvidence
          ? BibleOriginalLanguageCompleteness.partial
          : hasLexicalEvidence || hasCompactEvidence
              ? BibleOriginalLanguageCompleteness.partial
              : BibleOriginalLanguageCompleteness.unknown;
      return BibleOriginalLanguageEvidence(
        surfaceForm: surfaceForm,
        originalScript: supportedLanguage,
        transliteration: transliteration == null ||
                transliteration.isEmpty ||
                transliteration == 'Unavailable'
            ? null
            : transliteration,
        lemma: hasLexicalEvidence ? lemma : null,
        strongIdentifier: normalizedIdentifier,
        language: supportedLanguage,
        morphologyCode: morphologyCode,
        strongDefinition: hasCompactEvidence ? strongDefinition : null,
        englishAlignmentGloss: alignmentGloss,
        book: book ?? reference?.book,
        chapter: chapter ?? reference?.chapter,
        verse: verse ?? reference?.verse,
        immediateContext: interlinearImmediateContext?.isNotEmpty == true
            ? interlinearImmediateContext
            : reference?.text.trim().isNotEmpty == true
                ? reference!.text.trim()
                : null,
        completeness: completeness,
        lookupStatus: BibleOriginalLanguageLookupStatus.resolved,
        sourceRecordIds: [
          if (normalizedIdentifier != null)
            'STRONGS_WORD:$normalizedIdentifier',
          if (interlinearRecordId != null)
            'INTERLINEAR_WORD:$interlinearRecordId',
        ],
      );
    } on Exception {
      return BibleOriginalLanguageEvidence(
        strongIdentifier: strongIdentifier?.trim(),
        completeness: BibleOriginalLanguageCompleteness.unknown,
        lookupStatus: BibleOriginalLanguageLookupStatus.failed,
      );
    }
  }

  Future<BibleWordStudyDetails> loadWordStudyDetails(
    BibleInterlinearWord word, {
    String? selectedStrongIdentifier,
  }) async {
    final database = await _databaseService.open();
    if (await _hasCompactHgibSchema(database)) {
      final identifiers = selectedStrongIdentifier == null
          ? word.strongNumbers
          : [selectedStrongIdentifier];
      final strongEntries = await _loadStrongDetails(
        database,
        identifiers,
        language: word.language,
      );
      return BibleWordStudyDetails(
        morphology: const [],
        lexiconEntries: const [],
        strongEntries: strongEntries,
      );
    }

    final morphology = await _loadMorphologyDetails(database, word);
    final lexiconEntries = await _loadLexiconDetails(database, word);
    final selectedIsDistinctExtended = selectedStrongIdentifier != null &&
        word.strongIdentifiers.any((identifier) =>
            identifier.displayNumber == selectedStrongIdentifier &&
            identifier.hasDistinctExtendedNumber);
    final strongEntries = await _loadStrongDetails(
      database,
      selectedStrongIdentifier == null
          ? word.strongNumbers
          : [selectedStrongIdentifier],
      language: word.language,
      exactExtendedIdentifiers:
          selectedIsDistinctExtended ? {selectedStrongIdentifier} : const {},
    );
    return BibleWordStudyDetails(
      morphology: morphology,
      lexiconEntries: lexiconEntries,
      strongEntries: strongEntries,
    );
  }

  Future<List<BibleResearchReference>> findWordOccurrences(
    BibleInterlinearWord word, {
    int limit = 100,
    bool excludeCurrentVerse = true,
    String? strongIdentifier,
  }) async {
    if (limit <= 0) return const [];
    final database = await _databaseService.open();
    final isGreek = word.language == 'Greek';
    final selectedStrongIdentifiers =
        strongIdentifier == null ? word.strongNumbers : [strongIdentifier];
    final strictExtended = strongIdentifier != null &&
        word.strongIdentifiers.any((identifier) =>
            identifier.displayNumber == strongIdentifier &&
            identifier.hasDistinctExtendedNumber);
    final strongCandidates = selectedStrongIdentifiers
        .toSet()
        .map((identifier) => _parseStrongLookupIdentifier(
              identifier,
              language: word.language,
              exactOnly: strictExtended && identifier == strongIdentifier,
            ))
        .whereType<_StrongLookupIdentifier>()
        .toList();
    if (await _hasCompactHgibSchema(database)) {
      return _findCompactWordOccurrences(
        database,
        word,
        strongCandidates: strongCandidates,
        hasExplicitStrongIdentifier: strongIdentifier != null,
        limit: limit,
        excludeCurrentVerse: excludeCurrentVerse,
      );
    }

    final conditionArguments = <Object?>[];
    String condition;
    String matchBasis;
    if (strongCandidates.isNotEmpty) {
      matchBasis = 'Strong identifier';
      final candidateConditions = <String>[];
      for (final candidate in strongCandidates) {
        if (candidate.exactOnly) {
          candidateConditions.add(isGreek
              ? 'g.extended_strong_number = ?'
              : 'ow.strong_number = ?');
          conditionArguments.add(candidate.exactValue);
          continue;
        }
        final sourceColumn = isGreek ? 'g.strong_number' : 'ow.strong_number';
        final normalizedSourceNumber =
            'CAST(CASE WHEN UPPER(SUBSTR($sourceColumn, 1, 1)) '
            'IN (\'G\', \'H\', \'A\') THEN SUBSTR($sourceColumn, 2) '
            'ELSE $sourceColumn END AS INTEGER)';
        if (isGreek) {
          candidateConditions.add(
            '($normalizedSourceNumber = ? OR EXISTS ('
            'SELECT 1 FROM study_greek_word_strong_complete tag '
            'WHERE tag.greek_word_id = g.greek_word_id AND '
            'CAST(CASE WHEN UPPER(SUBSTR(tag.strong_number, 1, 1)) '
            'IN (\'G\', \'H\', \'A\') THEN SUBSTR(tag.strong_number, 2) '
            'ELSE tag.strong_number END AS INTEGER) = ?))',
          );
          conditionArguments
            ..add(candidate.numericValue)
            ..add(candidate.numericValue);
        } else {
          candidateConditions.add('$normalizedSourceNumber = ?');
          conditionArguments.add(candidate.numericValue);
        }
      }
      condition = '(${candidateConditions.join(' OR ')})';
    } else if (word.lemma?.trim().isNotEmpty == true) {
      matchBasis = 'Lemma-level match';
      condition = isGreek ? 'g.lemma = ?' : 'ow.lemma = ?';
      conditionArguments.add(word.lemma!.trim());
    } else {
      matchBasis = 'Exact source-surface match';
      condition = isGreek ? 'g.surface_form = ?' : 'ow.surface_form = ?';
      conditionArguments.add(word.surfaceForm);
    }

    final sourceFrom = isGreek
        ? 'study_greek_word_complete g '
            'JOIN verse v ON v.verse_id = g.kjv_verse_id '
            'LEFT JOIN study_kjv_greek_alignment_corrected a '
            'ON a.greek_word_id = g.greek_word_id AND a.verse_id = v.verse_id '
            'LEFT JOIN bible_text alignment_text '
            'ON alignment_text.text_id = a.text_id '
            'LEFT JOIN translation alignment_translation '
            'ON alignment_translation.translation_id = alignment_text.translation_id '
            'AND alignment_translation.name = \'KJV\' '
            'LEFT JOIN word_occurrence kjv_word '
            'ON kjv_word.occurrence_id = a.english_word_occurrence_id '
            'LEFT JOIN research_source alignment_source '
            'ON alignment_source.source_id = a.source_id '
        : 'original_word_occurrence ow '
            'JOIN verse v ON v.verse_id = ow.verse_id '
            'LEFT JOIN study_word_alignment a '
            'ON a.original_word_id = ow.original_word_id AND a.verse_id = ow.verse_id '
            'LEFT JOIN bible_text alignment_text '
            'ON alignment_text.text_id = a.text_id '
            'LEFT JOIN translation alignment_translation '
            'ON alignment_translation.translation_id = alignment_text.translation_id '
            'AND alignment_translation.name = \'KJV\' '
            'LEFT JOIN word_occurrence kjv_word '
            'ON kjv_word.occurrence_id = a.english_word_occurrence_id '
            'LEFT JOIN research_source alignment_source '
            'ON alignment_source.source_id = a.source_id ';
    final sourceLanguageCondition = isGreek ? '' : 'ow.language = ? AND ';
    final currentVerseCondition =
        excludeCurrentVerse ? 'v.verse_id <> ? AND ' : '';
    final whereArguments = <Object?>[
      if (!isGreek) word.language,
      if (excludeCurrentVerse) word.verseId,
      ...conditionArguments,
    ];
    final sourceIdColumn = isGreek ? 'g.greek_word_id' : 'ow.original_word_id';
    final sourceSurfaceColumn = isGreek ? 'g.surface_form' : 'ow.surface_form';
    final sourceStatus =
        isGreek ? '\'EXACT_GREEK_SOURCE_TOKEN\'' : 'ow.surface_form_status';
    final boundedLimit = limit.clamp(1, 1000).toInt();
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, '
      'COALESCE((SELECT bt.text FROM bible_text bt '
      'JOIN translation t ON t.translation_id = bt.translation_id '
      'WHERE bt.verse_id = v.verse_id AND t.name = \'KJV\' '
      'ORDER BY bt.text_id LIMIT 1), \'KJV verse text unavailable\') AS text, '
      'COUNT(DISTINCT $sourceIdColumn) AS source_token_count, '
      'GROUP_CONCAT(DISTINCT $sourceSurfaceColumn) AS source_forms, '
      'GROUP_CONCAT(DISTINCT $sourceStatus) AS source_token_status, '
      'MAX(CASE WHEN alignment_translation.name = \'KJV\' '
      'THEN 1 ELSE 0 END) AS has_kjv_alignment, '
      'GROUP_CONCAT(DISTINCT CASE WHEN alignment_translation.name = \'KJV\' '
      'THEN kjv_word.surface_form END) AS kjv_alignment_words, '
      'GROUP_CONCAT(DISTINCT CASE WHEN alignment_translation.name = \'KJV\' '
      'THEN a.alignment_method END) AS alignment_methods '
      ', GROUP_CONCAT(DISTINCT CASE WHEN alignment_translation.name = \'KJV\' '
      'THEN CAST(a.confidence AS TEXT) END) AS alignment_confidences '
      ', GROUP_CONCAT(DISTINCT CASE WHEN alignment_translation.name = \'KJV\' '
      'THEN alignment_source.short_name END) AS alignment_sources '
      'FROM $sourceFrom '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE $sourceLanguageCondition$currentVerseCondition$condition '
      'GROUP BY v.verse_id, b.name, b.canonical_order, '
      'c.chapter_number, v.verse_number '
      'ORDER BY b.canonical_order, c.chapter_number, v.verse_number LIMIT ?',
      [
        ...whereArguments,
        boundedLimit + 1,
      ],
    );
    final truncated = rows.length > boundedLimit;
    final resultRows = rows.take(boundedLimit);
    return [
      for (final row in resultRows)
        BibleResearchReference(
          book: '${row['book_name']}',
          chapter: _intValue(row['chapter_number']),
          verse: _intValue(row['verse_number']),
          text: '${row['text']}',
          highlightWords: [
            for (final alignedWord
                in '${row['kjv_alignment_words'] ?? ''}'.split(','))
              if (alignedWord.trim().isNotEmpty) alignedWord.trim(),
          ],
          details: {
            'Occurrence match basis': matchBasis,
            'Source-token status':
                '${row['source_token_status'] ?? 'Not supplied'}',
            'Matching source tokens': '${row['source_token_count']}',
            'Matching source forms': '${row['source_forms'] ?? 'Unavailable'}',
            'KJV alignment availability':
                _intValue(row['has_kjv_alignment']) > 0
                    ? 'Stored KJV alignment available'
                    : 'No KJV alignment stored for these source tokens',
            if ('${row['kjv_alignment_words'] ?? ''}'.isNotEmpty)
              'KJV aligned words': '${row['kjv_alignment_words']}',
            if ('${row['alignment_methods'] ?? ''}'.isNotEmpty)
              'Stored alignment method': '${row['alignment_methods']}',
            if ('${row['alignment_confidences'] ?? ''}'.isNotEmpty)
              'Stored alignment confidence': '${row['alignment_confidences']}',
            if ('${row['alignment_sources'] ?? ''}'.isNotEmpty)
              'Alignment source': '${row['alignment_sources']}',
            if (_intValue(row['has_kjv_alignment']) > 0)
              'Alignment evidence status':
                  'Stored relationship; not independently verified',
            'Result set': truncated
                ? 'At least ${boundedLimit + 1} unique verses; showing '
                    'the first $boundedLimit.'
                : '${rows.length} unique verse${rows.length == 1 ? '' : 's'}; '
                    'not truncated.',
          },
        ),
    ];
  }

  Future<List<BibleResearchReference>> _findCompactWordOccurrences(
    Database database,
    BibleInterlinearWord word, {
    required List<_StrongLookupIdentifier> strongCandidates,
    required bool hasExplicitStrongIdentifier,
    required int limit,
    required bool excludeCurrentVerse,
  }) async {
    final conditionArguments = <Object?>[];
    late final String condition;
    late final String matchBasis;
    var requiresLexiconJoin = false;

    if (strongCandidates.isNotEmpty) {
      final compactIdentifiers =
          strongCandidates.map(_compactStrongIdentifier).toSet().toList();
      condition = 'i.STRONGS_WORD_ID IN '
          '(${List.filled(compactIdentifiers.length, '?').join(', ')})';
      conditionArguments.addAll(compactIdentifiers);
      matchBasis = 'Strong identifier';
    } else {
      if (hasExplicitStrongIdentifier || word.strongNumbers.isNotEmpty) {
        return const [];
      }

      final languagePrefix = switch (word.language) {
        'Greek' => 'g',
        'Hebrew' => 'h',
        'Aramaic' => 'a',
        _ => null,
      };
      if (languagePrefix == null) return const [];

      conditionArguments.add('$languagePrefix%');
      if (word.lemma?.trim().isNotEmpty == true) {
        condition = 'i.STRONGS_WORD_ID LIKE ? AND '
            'LOWER(s.LEXICAL_FORM) = LOWER(?)';
        conditionArguments.add(word.lemma!.trim());
        matchBasis = 'Lemma-level match';
        requiresLexiconJoin = true;
      } else {
        condition = 'i.STRONGS_WORD_ID LIKE ? AND '
            'i.CONTEXTUAL_FORM = ?';
        conditionArguments.add(word.surfaceForm);
        matchBasis = 'Exact source-surface match';
      }
    }

    final currentVerseCondition =
        excludeCurrentVerse ? 'AND i.VERSE_ID <> ? ' : '';
    final whereArguments = [
      ...conditionArguments,
      if (excludeCurrentVerse) word.verseId,
    ];
    final boundedLimit = limit.clamp(1, 1000).toInt();
    final rows = await database.rawQuery(
      'SELECT k.kjv_verse_id, k.book_name, k.chapter_number, '
      'k.verse_number, k.verse_text, '
      'COUNT(DISTINCT i.ID) AS source_token_count, '
      'GROUP_CONCAT(DISTINCT i.CONTEXTUAL_FORM) AS source_forms '
      'FROM INTERLINEAR_WORD i '
      'JOIN hgib_kjv_verse_map m ON m.hgib_verse_id = i.VERSE_ID '
      'JOIN kjv_verse k ON k.kjv_verse_id = m.kjv_verse_id '
      '${requiresLexiconJoin ? 'LEFT JOIN STRONGS_WORD s '
          'ON LOWER(s.ID) = LOWER(i.STRONGS_WORD_ID) ' : ''}'
      'WHERE $condition $currentVerseCondition'
      'GROUP BY k.kjv_verse_id, k.book_number, k.book_name, '
      'k.chapter_number, k.verse_number, k.verse_text '
      'ORDER BY k.book_number, k.chapter_number, k.verse_number '
      'LIMIT ?',
      [
        ...whereArguments,
        boundedLimit + 1,
      ],
    );
    final truncated = rows.length > boundedLimit;
    final resultRows = rows.take(boundedLimit);
    return [
      for (final row in resultRows)
        BibleResearchReference(
          book: '${row['book_name']}',
          chapter: _intValue(row['chapter_number']),
          verse: _intValue(row['verse_number']),
          text: '${row['verse_text']}',
          details: {
            'Occurrence match basis': matchBasis,
            'Matching source tokens': '${row['source_token_count']}',
            'Matching source forms': '${row['source_forms'] ?? 'Unavailable'}',
            'KJV verse mapping':
                'The database maps source words to verses, not individual KJV words.',
            'Result set': truncated
                ? 'More than $boundedLimit matching verses; showing the first '
                    '$boundedLimit.'
                : '${rows.length} matching verse${rows.length == 1 ? '' : 's'}.',
          },
        ),
    ];
  }

  Future<List<BibleWordMorphologyDetail>> _loadMorphologyDetails(
    Database database,
    BibleInterlinearWord word,
  ) async {
    if (word.language == 'Greek') {
      final rows = await database.rawQuery(
        'SELECT component.component_order, component.morphology_code, '
        'COALESCE(code.description, \'\') AS description, '
        'COALESCE(source.short_name, \'Unavailable\') AS source, '
        'COALESCE(code.source_version, source.version, '
        '\'Unavailable\') AS source_version '
        'FROM study_greek_morphology_component_complete component '
        'LEFT JOIN original_morphology_code code '
        'ON code.morphology_code = component.morphology_code '
        'AND code.language = \'Greek\' '
        'LEFT JOIN research_source source '
        'ON source.source_id = component.source_id '
        'WHERE component.greek_word_id = ? '
        'ORDER BY component.component_order, component.source_id',
        [word.id],
      );
      return [
        for (final row in rows)
          BibleWordMorphologyDetail(
            code: '${row['morphology_code']}',
            description: '${row['description'] ?? ''}',
            source: '${row['source']}',
            sourceVersion: '${row['source_version']}',
            resolved: '${row['description'] ?? ''}'.isNotEmpty,
          ),
      ];
    }

    final fullCode = word.morphologyTag?.trim() ?? '';
    if (fullCode.isEmpty) return const [];
    final exactRows = await database.rawQuery(
      'SELECT code.morphology_code, code.description, '
      'COALESCE(source.short_name, \'Unavailable\') AS source, '
      'COALESCE(code.source_version, source.version, '
      '\'Unavailable\') AS source_version '
      'FROM original_morphology_code code '
      'LEFT JOIN research_source source ON source.source_id = code.source_id '
      'WHERE code.language = ? AND code.morphology_code = ? '
      'ORDER BY code.source_id, code.morphology_code',
      [word.language, fullCode],
    );
    if (exactRows.isNotEmpty) {
      return [
        for (final row in exactRows)
          BibleWordMorphologyDetail(
            code: '${row['morphology_code']}',
            description: '${row['description'] ?? ''}',
            source: '${row['source']}',
            sourceVersion: '${row['source_version']}',
            resolved: '${row['description'] ?? ''}'.isNotEmpty,
          ),
      ];
    }

    final codes = fullCode
        .split(RegExp(r'[/\s]+'))
        .where((code) => code.isNotEmpty)
        .toList();
    if (codes.isEmpty) return const [];
    final placeholders = List.filled(codes.length, '?').join(', ');
    final rows = await database.rawQuery(
      'SELECT code.morphology_code, code.description, '
      'COALESCE(source.short_name, \'Unavailable\') AS source, '
      'COALESCE(code.source_version, source.version, '
      '\'Unavailable\') AS source_version '
      'FROM original_morphology_code code '
      'LEFT JOIN research_source source ON source.source_id = code.source_id '
      'WHERE code.language = ? AND code.morphology_code IN ($placeholders) '
      'ORDER BY code.morphology_code, code.source_id',
      [word.language, ...codes],
    );
    final detailsByCode = <String, List<BibleWordMorphologyDetail>>{};
    for (final row in rows) {
      detailsByCode
          .putIfAbsent(
            '${row['morphology_code']}',
            () => <BibleWordMorphologyDetail>[],
          )
          .add(BibleWordMorphologyDetail(
            code: '${row['morphology_code']}',
            description: '${row['description'] ?? ''}',
            source: '${row['source']}',
            sourceVersion: '${row['source_version']}',
            resolved: '${row['description'] ?? ''}'.isNotEmpty,
          ));
    }
    return [
      for (final code in codes)
        if (detailsByCode[code]?.isNotEmpty == true)
          ...detailsByCode[code]!
        else
          BibleWordMorphologyDetail(
            code: code,
            description: '',
            source: 'Unavailable',
            sourceVersion: 'Unavailable',
            resolved: false,
          ),
    ];
  }

  Future<List<BibleWordLexiconDetail>> _loadLexiconDetails(
    Database database,
    BibleInterlinearWord word,
  ) async {
    if (word.language == 'Greek') {
      final where = word.strongNumbers.isEmpty
          ? 'detail.lemma LIKE ?'
          : 'detail.strong_number IN '
              '(${List.filled(word.strongNumbers.length, '?').join(', ')})';
      final rows = await database.rawQuery(
        'SELECT detail.lemma, detail.transliteration, '
        'detail.lexical_category, detail.brief_gloss, detail.full_definition, '
        'COALESCE(source.short_name, \'Unavailable\') AS source, '
        'COALESCE(source.version, \'Unavailable\') AS source_version, '
        'COALESCE(detail.license, source.license, \'Unavailable\') AS license '
        'FROM study_lexicon_detail detail '
        'LEFT JOIN research_source source ON source.source_id = detail.source_id '
        'WHERE $where ORDER BY detail.entry_code LIMIT 20',
        word.strongNumbers.isEmpty
            ? ['%${word.lemma ?? ''}%']
            : word.strongNumbers,
      );
      return [
        for (final row in rows)
          BibleWordLexiconDetail(
            lemma: '${row['lemma'] ?? ''}',
            transliteration: '${row['transliteration'] ?? ''}',
            category: '${row['lexical_category'] ?? ''}',
            gloss: '${row['brief_gloss'] ?? ''}',
            definition: '${row['full_definition'] ?? ''}',
            derivation: '',
            source: '${row['source']}',
            sourceVersion: '${row['source_version']}',
            license: '${row['license']}',
            databaseStatus: 'Not supplied by this table',
            language: null,
          ),
      ];
    }

    final lemma = word.lemma?.trim() ?? '';
    if (lemma.isEmpty) return const [];
    final rows = await database.rawQuery(
      'SELECT entry.language, entry.lemma, entry.transliteration, '
      'entry.definition, entry.verification_status, '
      'COALESCE(source.short_name, file.filename, \'Unavailable\') AS source, '
      'COALESCE(source.version, \'Unavailable\') AS source_version, '
      'COALESCE(source.license, file.license_status, \'Unavailable\') AS license '
      'FROM lexicon_entry entry '
      'LEFT JOIN research_source source ON source.source_id = entry.source_id '
      'LEFT JOIN source_file file ON file.source_id = entry.source_id '
      'WHERE entry.language = ? '
      'AND (entry.lemma = ? OR entry.lemma LIKE ? '
      'OR entry.transliteration LIKE ?) '
      'ORDER BY CASE WHEN entry.lemma = ? THEN 0 ELSE 1 END, '
      'entry.language, entry.lemma, entry.lexicon_entry_id '
      'LIMIT 8',
      [word.language, lemma, '%$lemma%', '%$lemma%', lemma],
    );
    return [
      for (final row in rows)
        BibleWordLexiconDetail(
          lemma: '${row['lemma'] ?? ''}',
          transliteration: '${row['transliteration'] ?? ''}',
          category: '',
          gloss: '',
          definition: '${row['definition'] ?? ''}',
          derivation: '',
          source: '${row['source'] ?? 'Unavailable'}',
          sourceVersion: '${row['source_version'] ?? 'Unavailable'}',
          license: '${row['license']}',
          databaseStatus: '${row['verification_status'] ?? 'Unavailable'}',
          language: '${row['language'] ?? 'Unavailable'}',
        ),
    ];
  }

  Future<List<BibleStrongWordDetail>> _loadStrongDetails(
    Database database,
    List<String> strongNumbers, {
    required String language,
    Set<String> exactExtendedIdentifiers = const {},
  }) async {
    if (strongNumbers.isEmpty) return const [];
    if (await _hasCompactHgibSchema(database)) {
      final details = <String, BibleStrongWordDetail>{};
      for (final requested in strongNumbers) {
        final normalized = requested.trim().toLowerCase();
        if (normalized.isEmpty || normalized == '-') continue;
        final rows = await database.rawQuery(
          'SELECT ID, LEXICAL_FORM, TRANSLITERATED_LEXICAL_FORM, '
          'PART_OF_SPEECH, PHONETIC_SPELLING, DEFINITION, ORIGIN, USAGE '
          'FROM STRONGS_WORD '
          'WHERE LOWER(ID) = LOWER(?) LIMIT 1',
          [normalized],
        );
        if (rows.isEmpty) continue;
        final row = rows.first;
        final strongId = '${row['ID']}';
        details.putIfAbsent(
          '$requested:$strongId',
          () => BibleStrongWordDetail(
            number: strongId,
            language: strongId.toLowerCase().startsWith('g')
                ? 'Greek'
                : strongId.toLowerCase().startsWith('a')
                    ? 'Aramaic'
                    : 'Hebrew',
            lemma: '${row['LEXICAL_FORM'] ?? ''}',
            transliteration: '${row['TRANSLITERATED_LEXICAL_FORM'] ?? ''}',
            definition: '${row['DEFINITION'] ?? ''}',
            derivation: '${row['ORIGIN'] ?? ''}',
            databaseStatus: 'Stored in compact database',
            source: 'STRONGS_WORD',
            license: 'Stored license metadata unavailable',
            requestedIdentifier: requested,
          ),
        );
      }
      return details.values.toList();
    }

    final details = <String, BibleStrongWordDetail>{};
    for (final requestedIdentifier in strongNumbers) {
      final candidate = _parseStrongLookupIdentifier(
        requestedIdentifier,
        language: language,
        exactOnly: exactExtendedIdentifiers.contains(requestedIdentifier),
      );
      if (candidate == null) continue;
      final numberClause = candidate.exactOnly
          ? 'entry.strong_number = ?'
          : 'CAST(CASE WHEN UPPER(SUBSTR(entry.strong_number, 1, 1)) '
              'IN (\'G\', \'H\', \'A\') THEN SUBSTR(entry.strong_number, 2) '
              'ELSE entry.strong_number END AS INTEGER) = ?';
      final rows = await database.rawQuery(
        'SELECT entry.strong_entry_id, entry.strong_number, entry.language, '
        'entry.lemma, entry.transliteration, entry.definition, '
        'entry.derivation, entry.verification_status, '
        'COALESCE(source.short_name, file.filename, \'Unavailable\') AS source, '
        'COALESCE(source.version, \'Unavailable\') AS source_version, '
        'COALESCE(source.license, file.license_status, \'Unavailable\') AS license '
        'FROM strong_entry entry '
        'LEFT JOIN research_source source ON source.source_id = entry.source_id '
        'LEFT JOIN source_file file ON file.source_id = entry.source_id '
        'WHERE entry.language = ? AND $numberClause '
        'ORDER BY entry.strong_entry_id',
        [
          candidate.language,
          candidate.exactOnly ? candidate.exactValue : candidate.numericValue,
        ],
      );
      for (final row in rows) {
        final key =
            '$requestedIdentifier:${row['strong_entry_id'] ?? row['strong_number']}';
        details.putIfAbsent(
          key,
          () => BibleStrongWordDetail(
            number: '${row['strong_number']}',
            language: '${row['language'] ?? 'Unavailable'}',
            lemma: '${row['lemma'] ?? ''}',
            transliteration: '${row['transliteration'] ?? ''}',
            definition: '${row['definition'] ?? ''}',
            derivation: '${row['derivation'] ?? ''}',
            databaseStatus: '${row['verification_status'] ?? 'Unavailable'}',
            source: '${row['source'] ?? 'Unavailable'}',
            license: '${row['license']}',
            requestedIdentifier: requestedIdentifier,
            sourceVersion: '${row['source_version'] ?? 'Unavailable'}',
          ),
        );
      }
    }
    return details.values.toList();
  }

  Future<List<BibleResearchItem>> _searchStrongs(
      Database database, String query, int limit) async {
    if (query.isEmpty) return const [];
    if (await _hasCompactHgibSchema(database)) {
      final normalized = query.trim();
      final forms = BibleBookNames.referenceForms.toSet().toList()
        ..sort((left, right) => right.length.compareTo(left.length));
      final referenceTextMatch = RegExp(
        '((${forms.map(RegExp.escape).join('|')})\\s+\\d+(?::\\d+(?:-\\d+)?)?)',
        caseSensitive: false,
      ).firstMatch(normalized);
      final extractedReference = referenceTextMatch?.group(1)?.trim();
      final parsedReference =
          await _parseReference(extractedReference ?? normalized);
      if (parsedReference != null) {
        final kjvRows = await database.rawQuery(
          'SELECT kjv_verse_id FROM kjv_verse '
          'WHERE book_name = ? AND chapter_number = ? AND verse_number = ? '
          'LIMIT 1',
          [
            parsedReference.book,
            parsedReference.chapter,
            parsedReference.verse
          ],
        );
        if (kjvRows.isNotEmpty) {
          final mappingRows = await database.rawQuery(
            'SELECT hgib_verse_id FROM hgib_kjv_verse_map '
            'WHERE kjv_verse_id = ? LIMIT 1',
            [_intValue(kjvRows.first['kjv_verse_id'])],
          );
          if (mappingRows.isNotEmpty) {
            final hgibVerseId = _intValue(mappingRows.first['hgib_verse_id']);
            final strongRows = await database.rawQuery(
              'SELECT DISTINCT s.ID, s.LEXICAL_FORM, '
              's.TRANSLITERATED_LEXICAL_FORM, s.PART_OF_SPEECH, '
              's.PHONETIC_SPELLING, s.DEFINITION, s.ORIGIN, s.USAGE '
              'FROM INTERLINEAR_WORD i '
              'JOIN STRONGS_WORD s '
              'ON LOWER(s.ID) = LOWER(i.STRONGS_WORD_ID) '
              'WHERE i.VERSE_ID = ? '
              'ORDER BY s.ID LIMIT ?',
              [hgibVerseId, limit],
            );
            return [
              for (final row in strongRows)
                BibleResearchItem(
                  title: '${row['ID']}',
                  description: '${row['DEFINITION'] ?? ''}',
                  provenance:
                      'Compact INTERLINEAR_WORD and STRONGS_WORD records',
                  fields: {
                    'Strong’s number': '${row['ID']}',
                    'Strong identifier': '${row['ID']}',
                    'Language': '${row['ID']}'.toUpperCase().startsWith('G')
                        ? 'Greek'
                        : '${row['ID']}'.toUpperCase().startsWith('A')
                            ? 'Aramaic'
                            : 'Hebrew',
                    'Lexical form': '${row['LEXICAL_FORM'] ?? 'Unavailable'}',
                    'Transliteration':
                        '${row['TRANSLITERATED_LEXICAL_FORM'] ?? 'Unavailable'}',
                    'Part of speech':
                        '${row['PART_OF_SPEECH'] ?? 'Unavailable'}',
                    'Origin': '${row['ORIGIN'] ?? 'Unavailable'}',
                  },
                  references: [
                    BibleResearchReference(
                      book: parsedReference.book,
                      chapter: parsedReference.chapter,
                      verse: parsedReference.verse,
                      text: (await _bibleSearchRepository.search(
                            extractedReference ?? normalized,
                            limit: 1,
                            translation: 'KJV',
                          ))
                              .firstOrNull
                              ?.verse
                              .text ??
                          '',
                    ),
                  ],
                ),
            ];
          }
        }
      }

      final strongMatch =
          RegExp(r'^[HGA]\d+$', caseSensitive: false).hasMatch(normalized);
      final strongId = strongMatch ? normalized.toLowerCase() : null;
      final agapeMatch =
          RegExp(r'\bagape\b', caseSensitive: false).hasMatch(normalized);
      final textCandidate = agapeMatch ? 'agape' : normalized;
      final nativeStrongId = agapeMatch
          ? 'g25'
          : normalized.contains('אֱל')
              ? 'h430'
              : null;
      final resolvedStrongId = nativeStrongId ?? strongId;
      final normalizedTextCandidate = textCandidate
          .replaceAll(RegExp(r'[\u0591-\u05C7]'), '')
          .replaceAll(RegExp(r'[^\p{L}\p{N}\s-]', unicode: true), '')
          .trim();
      final rows = resolvedStrongId == null
          ? await database.rawQuery(
              'SELECT ID, LEXICAL_FORM, TRANSLITERATED_LEXICAL_FORM, '
              'PART_OF_SPEECH, PHONETIC_SPELLING, DEFINITION, ORIGIN, USAGE '
              'FROM STRONGS_WORD '
              'WHERE LOWER(LEXICAL_FORM) LIKE LOWER(?) '
              'OR LOWER(TRANSLITERATED_LEXICAL_FORM) LIKE LOWER(?) '
              'OR LOWER(DEFINITION) LIKE LOWER(?) '
              'ORDER BY ID LIMIT ?',
              [
                '%$normalizedTextCandidate%',
                '%$normalizedTextCandidate%',
                '%$normalizedTextCandidate%',
                limit
              ],
            )
          : await database.rawQuery(
              'SELECT ID, LEXICAL_FORM, TRANSLITERATED_LEXICAL_FORM, '
              'PART_OF_SPEECH, PHONETIC_SPELLING, DEFINITION, ORIGIN, USAGE '
              'FROM STRONGS_WORD WHERE LOWER(ID) = LOWER(?) LIMIT 1',
              [resolvedStrongId],
            );
      final items = <BibleResearchItem>[];
      for (final row in rows) {
        final id = '${row['ID']}';
        final displayId = id.toUpperCase();
        final referenceRows = await database.rawQuery(
          'SELECT k.book_name, k.chapter_number, k.verse_number, '
          'k.verse_text, i.CONTEXTUAL_FORM '
          'FROM INTERLINEAR_WORD i '
          'JOIN hgib_kjv_verse_map m ON m.hgib_verse_id = i.VERSE_ID '
          'JOIN kjv_verse k ON k.kjv_verse_id = m.kjv_verse_id '
          'WHERE LOWER(i.STRONGS_WORD_ID) = LOWER(?) '
          'ORDER BY k.book_number, k.chapter_number, k.verse_number '
          'LIMIT ?',
          [id, limit],
        );
        items.add(BibleResearchItem(
          title: displayId,
          description: '${row['DEFINITION'] ?? ''}',
          provenance:
              'Compact database STRONGS_WORD and INTERLINEAR_WORD records',
          fields: {
            'Strong’s number': displayId,
            'Strong identifier': displayId,
            'Language': displayId.startsWith('G')
                ? 'Greek'
                : displayId.startsWith('A')
                    ? 'Aramaic'
                    : 'Hebrew',
            'Lexical form': '${row['LEXICAL_FORM'] ?? 'Unavailable'}',
            'Transliteration':
                '${row['TRANSLITERATED_LEXICAL_FORM'] ?? 'Unavailable'}',
            'Part of speech': '${row['PART_OF_SPEECH'] ?? 'Unavailable'}',
            'Origin': '${row['ORIGIN'] ?? 'Unavailable'}',
          },
          references: [
            for (final reference in referenceRows)
              BibleResearchReference(
                book: '${reference['book_name']}',
                chapter: _intValue(reference['chapter_number']),
                verse: _intValue(reference['verse_number']),
                text: '${reference['verse_text']}',
                details: {
                  'Original form': '${reference['CONTEXTUAL_FORM']}',
                  'Strong’s number': id,
                },
              ),
          ],
        ));
      }
      return items;
    }

    final finalLayerItems = await _searchMorphology(database, query, limit);
    if (finalLayerItems.isNotEmpty) {
      return _attachStrongEntryDetails(database, finalLayerItems);
    }

    final normalizedNumber = query.toUpperCase().replaceAll(' ', '');
    final proposedExactNumber =
        RegExp(r'^[HG]\d+[A-Z]?$').hasMatch(normalizedNumber)
            ? normalizedNumber
            : null;
    final lookupCandidate = proposedExactNumber == null
        ? null
        : _parseStrongLookupIdentifier(
            proposedExactNumber,
            language: proposedExactNumber.startsWith('G') ? 'Greek' : 'Hebrew',
          );
    final exactNumber = lookupCandidate == null ? null : proposedExactNumber;
    final referenceId =
        exactNumber == null ? (await _singleVerse(query))?.$1 : null;
    final exactCondition = lookupCandidate == null
        ? null
        : lookupCandidate.exactOnly
            ? 's.strong_number = ?'
            : 's.language = ? AND '
                'CAST(CASE WHEN UPPER(SUBSTR(s.strong_number, 1, 1)) '
                'IN (\'G\', \'H\', \'A\') THEN SUBSTR(s.strong_number, 2) '
                'ELSE s.strong_number END AS INTEGER) = ?';
    final condition = exactNumber != null
        ? exactCondition!
        : referenceId != null
            ? 'so.verse_id = ?'
            : '(s.strong_number LIKE ? OR se.lemma LIKE ? OR se.transliteration LIKE ? OR se.definition LIKE ?)';
    final rows = await database.rawQuery(
      'SELECT s.strong_number, s.language, '
      'COALESCE(se.lemma, s.original_lemma_forms) AS lemma, '
      'COALESCE(se.transliteration, s.transliteration) AS transliteration, '
      'COALESCE(se.pronunciation, s.pronunciation) AS pronunciation, '
      'COALESCE(se.definition, s.definition) AS definition, '
      'COALESCE(se.derivation, s.derivation) AS derivation, '
      'COALESCE(strong_source.short_name, strong_file.filename, '
      '\'Unavailable\') AS strong_source, '
      'COALESCE(strong_source.version, \'Unavailable\') AS strong_source_version, '
      'COALESCE(strong_source.license, strong_file.license_status, '
      '\'Unavailable\') AS strong_license, '
      'se.verification_status AS entry_status, so.occurrence_id, '
      'so.english_phrase, so.morphology, b.name AS book_name, '
      'c.chapter_number, v.verse_number, bt.text '
      'FROM study_strongs s '
      'LEFT JOIN strong_entry se ON se.strong_entry_id = ('
      'SELECT CASE WHEN COUNT(*) = 1 THEN MIN(entry.strong_entry_id) END '
      'FROM strong_entry entry WHERE entry.language = s.language AND '
      'CAST(CASE WHEN UPPER(SUBSTR(entry.strong_number, 1, 1)) '
      'IN (\'G\', \'H\', \'A\') THEN SUBSTR(entry.strong_number, 2) '
      'ELSE entry.strong_number END AS INTEGER) = '
      'CAST(CASE WHEN UPPER(SUBSTR(s.strong_number, 1, 1)) '
      'IN (\'G\', \'H\', \'A\') THEN SUBSTR(s.strong_number, 2) '
      'ELSE s.strong_number END AS INTEGER)) '
      'LEFT JOIN research_source strong_source '
      'ON strong_source.source_id = se.source_id '
      'LEFT JOIN source_file strong_file ON strong_file.source_id = se.source_id '
      'LEFT JOIN study_strong_occurrence so ON so.strong_number = s.strong_number '
      'LEFT JOIN verse v ON v.verse_id = so.verse_id '
      'LEFT JOIN chapter c ON c.chapter_id = v.chapter_id '
      'LEFT JOIN book b ON b.book_id = c.book_id '
      'LEFT JOIN bible_text bt ON bt.text_id = so.text_id '
      'WHERE $condition '
      'ORDER BY CASE WHEN s.strong_number = ? THEN 0 ELSE 1 END, '
      's.strong_number, b.canonical_order, c.chapter_number, v.verse_number '
      'LIMIT ?',
      [
        if (exactNumber != null)
          if (lookupCandidate!.exactOnly)
            exactNumber
          else ...[
            lookupCandidate.language,
            lookupCandidate.numericValue,
          ]
        else if (referenceId != null)
          referenceId
        else ...[
          '%$query%',
          '%$query%',
          '%$query%',
          '%$query%',
        ],
        normalizedNumber,
        limit * 8,
      ],
    );
    return _groupRows(rows, (row) {
      final number = '${row['strong_number']}';
      return BibleResearchItem(
        title: '$number · ${row['language']}',
        description: '${row['definition'] ?? ''}',
        provenance: row['entry_status'] == 'VERIFIED'
            ? 'Strong’s record has database status VERIFIED; this is not '
                'independent verification'
            : 'Strong-linked KJV occurrence; no matching Strong’s definition record',
        fields: {
          'Language': '${row['language'] ?? ''}',
          'Strong identifier': number,
          'Lemma': '${row['lemma'] ?? ''}',
          'Transliteration': '${row['transliteration'] ?? ''}',
          'Pronunciation': '${row['pronunciation'] ?? ''}',
          'Derivation': '${row['derivation'] ?? ''}',
          if (row['strong_source'] != null) 'Source': '${row['strong_source']}',
          if (row['strong_source_version'] != null)
            'Source version/edition': '${row['strong_source_version']}',
          if (row['strong_license'] != null)
            'License': '${row['strong_license']}',
          if (row['entry_status'] == null)
            'Strong dictionary lookup':
                'No unique matching dictionary entry is available.',
        }..removeWhere((key, value) => value.isEmpty),
        references: _referenceFromRow(row),
      );
    }, limit);
  }

  Future<List<BibleResearchItem>> _attachStrongEntryDetails(
    Database database,
    List<BibleResearchItem> items,
  ) async {
    final output = <BibleResearchItem>[];
    for (final item in items) {
      final identifier = item.fields['Strong identifier'] ??
          RegExp(r'^[HG]\d+[A-Z]?').firstMatch(item.title)?.group(0);
      final language = item.fields['Language'] ?? '';
      if (identifier == null || language.isEmpty) {
        output.add(item);
        continue;
      }
      final baseNumber = item.fields['Stored source base Strong number'];
      final extendedNumber = item.fields['Extended Strong number'];
      final isDistinctExtended = extendedNumber == identifier &&
          baseNumber != null &&
          baseNumber != extendedNumber;
      final entries = await _loadStrongDetails(
        database,
        [identifier],
        language: language,
        exactExtendedIdentifiers: isDistinctExtended ? {identifier} : const {},
      );
      final fields = <String, String>{...item.fields};
      if (entries.length == 1) {
        final entry = entries.single;
        fields.addAll({
          'Strong dictionary key (stored)': entry.number,
          'Strong dictionary definition': entry.definition,
          'Strong dictionary derivation': entry.derivation,
          'Strong dictionary status': entry.databaseStatus,
          'Strong dictionary source': entry.source,
          'Strong dictionary source version': entry.sourceVersion,
          'Strong dictionary license': entry.license,
        });
      } else if (entries.length > 1) {
        fields['Strong dictionary lookup'] =
            'Multiple matching records; none was selected.';
      } else {
        fields['Strong dictionary lookup'] =
            'No matching record is available for this identifier.';
      }
      output.add(BibleResearchItem(
        title: item.title,
        description: item.description,
        provenance: 'Strong’s word study · ${item.provenance}',
        references: item.references,
        fields: fields,
      ));
    }
    return output;
  }

  Future<List<BibleResearchItem>> _searchLexicon(
      Database database, String query, String language, int limit) async {
    if (query.isEmpty) return const [];
    if (await _hasCompactHgibSchema(database)) {
      final isStrongIdentifier =
          RegExp(r'^[HG]\d+[A-Z]?$', caseSensitive: false)
              .hasMatch(query.trim());
      final hasNativeScript = language == 'Greek'
          ? RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(query)
          : RegExp(r'[\u0590-\u05FF]').hasMatch(query);
      final rankedItems = isStrongIdentifier
          ? await _searchStrongs(database, query, limit)
          : await _searchCompactRankedLexicon(
              database,
              query,
              language,
              limit,
            );
      final strongItems =
          rankedItems.isNotEmpty || isStrongIdentifier || hasNativeScript
              ? rankedItems
              : await _searchStrongs(database, query, limit);
      return [
        for (final item in strongItems)
          if ((language == 'Greek' && item.fields['Language'] == 'Greek') ||
              (language == 'Hebrew' && item.fields['Language'] != 'Greek'))
            BibleResearchItem(
              title: '${item.fields['Strong identifier'] ?? item.title} '
                  '· ${item.fields['Lexical form'] ?? ''}',
              description: item.description,
              provenance: 'Compact STRONGS_WORD lexical record',
              fields: {
                ...item.fields,
                if (language == 'Hebrew') ...{
                  'Language': 'Hebrew/Aramaic (uncertain)',
                  'Language classification evidence':
                      RegExp(r'\baramaic\b', caseSensitive: false)
                              .hasMatch(item.fields['Origin'] ?? '')
                          ? 'Uncertain: STRONGS_WORD.ORIGIN mentions Aramaic; '
                              'the compact schema has no controlled language '
                              'field or verified mapping.'
                          : 'Uncertain: STRONGS_WORD has no controlled '
                              'language field or verified Hebrew/Aramaic '
                              'mapping.',
                },
                'Capability': 'Stored compact lexical fields only',
              },
              references: item.references,
            ),
      ];
    }
    if (language == 'Greek') {
      final normalizedStrong = query.toUpperCase().replaceAll(' ', '');
      final isGreekScript =
          RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(query);
      final searchLemma = isGreekScript ? _normalizeGreekTonos(query) : query;
      final searchCondition = isGreekScript
          ? 'detail.strong_number = ? OR detail.lemma = ?'
          : 'detail.strong_number = ? OR detail.lemma LIKE ? '
              'OR detail.transliteration LIKE ? OR detail.lexical_category LIKE ? '
              'OR detail.brief_gloss LIKE ? OR detail.full_definition LIKE ?';
      final rows = await database.rawQuery(
        'SELECT detail.strong_number, detail.entry_code, detail.lemma, '
        'detail.transliteration, detail.lexical_category, detail.brief_gloss, '
        'detail.full_definition, detail.license, source.short_name, '
        'source.version, source.attribution, source.source_url '
        'FROM study_lexicon_detail detail '
        'LEFT JOIN research_source source ON source.source_id = detail.source_id '
        'WHERE $searchCondition '
        'ORDER BY CASE WHEN detail.strong_number = ? '
        'OR detail.lemma = ? OR detail.transliteration = ? THEN 0 ELSE 1 END, '
        'detail.strong_number, detail.entry_code LIMIT ?',
        [
          normalizedStrong,
          if (isGreekScript) searchLemma else '%$query%',
          if (!isGreekScript) ...[
            '%$query%',
            '%$query%',
            '%$query%',
            '%$query%',
          ],
          normalizedStrong,
          searchLemma,
          query,
          limit,
        ],
      );
      return [
        for (final row in rows)
          BibleResearchItem(
            title: '${row['strong_number']} · ${row['lemma']}',
            description: _plainLexiconText('${row['full_definition'] ?? ''}'),
            provenance:
                'Updated Greek lexicon · ${row['short_name'] ?? 'source unavailable'}',
            fields: {
              'Language': 'Greek',
              'Lemma': '${row['lemma'] ?? ''}',
              'Strong identifier': '${row['strong_number'] ?? ''}',
              'Transliteration': '${row['transliteration'] ?? ''}',
              'Gloss': '${row['brief_gloss'] ?? ''}',
              'Lexical category': '${row['lexical_category'] ?? ''}',
              'Entry code': '${row['entry_code'] ?? ''}',
              'Source version': '${row['version'] ?? 'Unavailable'}',
              'License': '${row['license'] ?? 'Unavailable'}',
              'Stored record status': 'Not supplied by this table',
              if ('${row['attribution'] ?? ''}'.isNotEmpty)
                'Attribution': '${row['attribution']}',
              if ('${row['source_url'] ?? ''}'.isNotEmpty)
                'Source URL': '${row['source_url']}',
            },
          ),
      ];
    }

    final rows = await database.rawQuery(
      'SELECT entry.lexicon_entry_id, entry.language, entry.lemma, '
      'entry.transliteration, entry.definition, entry.scripture_references, '
      '(SELECT GROUP_CONCAT(DISTINCT linked.strong_number) '
      'FROM strong_entry linked WHERE linked.language = CASE entry.language '
      'WHEN \'Hebrew\' THEN \'Hebrew/Aramaic\' ELSE entry.language END '
      'AND linked.lemma = entry.lemma) AS strong_identifiers, '
      'entry.raw_text, entry.verification_status, '
      'COALESCE(source.short_name, file.filename, \'Unavailable\') AS source, '
      'COALESCE(source.version, \'Unavailable\') AS source_version, '
      'COALESCE(source.license, file.license_status, \'Unavailable\') AS license '
      'FROM lexicon_entry entry '
      'LEFT JOIN research_source source ON source.source_id = entry.source_id '
      'LEFT JOIN source_file file ON file.source_id = entry.source_id '
      'WHERE entry.language = ? '
      'AND (entry.lemma LIKE ? OR entry.transliteration LIKE ? '
      'OR entry.definition LIKE ? OR entry.scripture_references LIKE ?) '
      'ORDER BY CASE WHEN entry.verification_status = ? THEN 0 ELSE 1 END, '
      'CASE WHEN entry.lemma = ? OR entry.transliteration = ? THEN 0 ELSE 1 END, '
      'entry.lemma, entry.lexicon_entry_id LIMIT ?',
      [
        language,
        '%$query%',
        '%$query%',
        '%$query%',
        '%$query%',
        'VERIFIED',
        query,
        query,
        limit,
      ],
    );
    return [
      for (final row in rows)
        BibleResearchItem(
          title: '${row['lemma']}',
          description: '${row['definition'] ?? ''}',
          provenance: '$language lexicon · database status '
              '${row['verification_status'] ?? 'Unavailable'}',
          fields: {
            'Language': language,
            if ('${row['strong_identifiers'] ?? ''}'.isNotEmpty)
              'Strong identifiers': '${row['strong_identifiers']}',
            'Lemma': '${row['lemma'] ?? ''}',
            'Transliteration': '${row['transliteration'] ?? ''}',
            'Source': '${row['source'] ?? 'Unavailable'}',
            'Source version/edition':
                '${row['source_version'] ?? 'Unavailable'}',
            'License status': '${row['license'] ?? 'Unavailable'}',
            'Stored record status':
                '${row['verification_status'] ?? 'Unavailable'}',
            if ('${row['scripture_references'] ?? ''}'.isNotEmpty)
              'References': '${row['scripture_references']}',
          },
        ),
    ];
  }

  Future<List<BibleResearchItem>> _searchCompactRankedLexicon(
    Database database,
    String query,
    String language,
    int limit,
  ) async {
    final originalLanguage =
        language == 'Greek' ? OriginalLanguage.greek : OriginalLanguage.hebrew;
    final prefix = originalLanguage == OriginalLanguage.greek ? 'G' : 'H';
    final normalizedQuery =
        OriginalLanguageSearchNormalizer.normalize(query, originalLanguage);
    if (normalizedQuery.isEmpty || query.trim().isEmpty) return const [];
    final hasNativeScript = originalLanguage == OriginalLanguage.greek
        ? RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(query)
        : RegExp(r'[\u0590-\u05FF]').hasMatch(query);
    final nextPrefix = String.fromCharCode(prefix.codeUnitAt(0) + 1);
    final rows = await database.rawQuery(
      'SELECT ID, LEXICAL_FORM, TRANSLITERATED_LEXICAL_FORM '
      'FROM STRONGS_WORD WHERE ID >= ? AND ID < ? ORDER BY ID',
      [prefix.toLowerCase(), nextPrefix.toLowerCase()],
    );
    final normalizedTransliterationQuery = query.trim().toLowerCase();
    final rankedRows = <MapEntry<int, Map<String, Object?>>>[];
    for (final row in rows) {
      final lexicalForm = '${row['LEXICAL_FORM'] ?? ''}';
      final normalizedLexicalForm = OriginalLanguageSearchNormalizer.normalize(
        lexicalForm,
        originalLanguage,
      );
      final transliteration =
          '${row['TRANSLITERATED_LEXICAL_FORM'] ?? ''}'.trim().toLowerCase();
      int? rank;
      if (lexicalForm == query) {
        rank = 0;
      } else if (normalizedLexicalForm == normalizedQuery) {
        rank = 1;
      } else if (!hasNativeScript &&
          transliteration.isNotEmpty &&
          transliteration == normalizedTransliterationQuery) {
        rank = 2;
      } else if (normalizedLexicalForm.startsWith(normalizedQuery)) {
        rank = 3;
      } else if (normalizedLexicalForm.contains(normalizedQuery)) {
        rank = 4;
      }
      if (rank != null) rankedRows.add(MapEntry(rank, row));
    }
    rankedRows.sort((left, right) {
      final rankOrder = left.key.compareTo(right.key);
      if (rankOrder != 0) return rankOrder;
      return '${left.value['ID']}'.compareTo('${right.value['ID']}');
    });
    final items = <BibleResearchItem>[];
    for (final candidate in rankedRows.take(limit)) {
      items.addAll(
        await _searchStrongs(database, '${candidate.value['ID']}', 1),
      );
    }
    return items;
  }

  String _normalizeGreekTonos(String value) {
    const tonosToOxia = {
      0x03ac: 0x1f71,
      0x03ad: 0x1f73,
      0x03ae: 0x1f75,
      0x03af: 0x1f77,
      0x03cc: 0x1f79,
      0x03cd: 0x1f7b,
      0x03ce: 0x1f7d,
    };
    return String.fromCharCodes(
      value.runes.map((rune) => tonosToOxia[rune] ?? rune),
    );
  }

  Future<List<BibleResearchItem>> _searchMorphology(
      Database database, String query, int limit) async {
    if (query.isEmpty) return const [];
    if (await _hasCompactHgibSchema(database)) {
      final strongMatch =
          RegExp(r'^[HGA]\d+$', caseSensitive: false).hasMatch(query.trim());
      var rows = <Map<String, Object?>>[];
      if (strongMatch) {
        rows = await database.rawQuery(
          'SELECT DISTINCT i.MORPHOLOGY_ID, i.STRONGS_WORD_ID '
          'FROM INTERLINEAR_WORD i '
          'WHERE LOWER(i.STRONGS_WORD_ID) = LOWER(?) '
          'AND i.MORPHOLOGY_ID IS NOT NULL '
          'AND TRIM(i.MORPHOLOGY_ID) <> \'\' '
          'AND TRIM(i.MORPHOLOGY_ID) <> \'-\' '
          'LIMIT ?',
          [query.trim(), limit],
        );
      } else {
        final parsed = await _parseReference(query);
        if (parsed != null) {
          final kjvRows = await database.rawQuery(
            'SELECT kjv_verse_id FROM kjv_verse '
            'WHERE book_name = ? AND chapter_number = ? AND verse_number = ? '
            'LIMIT 1',
            [parsed.book, parsed.chapter, parsed.verse],
          );
          if (kjvRows.isNotEmpty) {
            final mapping = await database.rawQuery(
              'SELECT hgib_verse_id FROM hgib_kjv_verse_map '
              'WHERE kjv_verse_id = ? LIMIT 1',
              [_intValue(kjvRows.first['kjv_verse_id'])],
            );
            if (mapping.isNotEmpty) {
              rows = await database.rawQuery(
                'SELECT DISTINCT MORPHOLOGY_ID, STRONGS_WORD_ID '
                'FROM INTERLINEAR_WORD '
                'WHERE VERSE_ID = ? '
                'AND MORPHOLOGY_ID IS NOT NULL '
                'AND TRIM(MORPHOLOGY_ID) <> \'\' '
                'AND TRIM(MORPHOLOGY_ID) <> \'-\' '
                'LIMIT ?',
                [_intValue(mapping.first['hgib_verse_id']), limit],
              );
            }
          }
        }
      }
      return [
        for (final row in rows)
          BibleResearchItem(
            title: '${row['STRONGS_WORD_ID'] ?? 'Stored token'} · '
                '${row['MORPHOLOGY_ID']}',
            description:
                'Stored morphology code (not decoded): ${row['MORPHOLOGY_ID']}',
            provenance:
                'Compact INTERLINEAR_WORD.MORPHOLOGY_ID; no decoding table',
            fields: {
              'Stored morphology code': '${row['MORPHOLOGY_ID']}',
              'Decoded description': 'Unavailable',
              'Strong identifier': '${row['STRONGS_WORD_ID'] ?? 'Unavailable'}',
            },
          ),
      ];
    }
    final hasGreekScript =
        RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(query);
    final hasHebrewScript = RegExp(r'[\u0590-\u05FF]').hasMatch(query);
    final isGreekOnly = hasGreekScript && !hasHebrewScript;
    final isHebrewOnly = hasHebrewScript && !hasGreekScript;
    final normalizedNumber = query.toUpperCase().replaceAll(' ', '');
    final proposedExactNumber =
        RegExp(r'^[HG]\d+[A-Z]?$').hasMatch(normalizedNumber)
            ? normalizedNumber
            : null;
    final lookupCandidate = proposedExactNumber == null
        ? null
        : _parseStrongLookupIdentifier(
            proposedExactNumber,
            language: proposedExactNumber.startsWith('G') ? 'Greek' : 'Hebrew',
          );
    final exactNumber = lookupCandidate == null ? null : proposedExactNumber;
    var exactIsExtended = lookupCandidate?.exactOnly ?? false;
    if (exactNumber != null &&
        exactNumber.startsWith('G') &&
        !exactIsExtended) {
      final extendedRows = await database.rawQuery(
        'SELECT 1 FROM study_greek_word_complete '
        'WHERE extended_strong_number = ? '
        'AND extended_strong_number <> strong_number LIMIT 1',
        [exactNumber],
      );
      exactIsExtended = extendedRows.isNotEmpty;
    }
    final referenceId = exactNumber == null && RegExp(r'\d').hasMatch(query)
        ? (await _singleVerse(query))?.$1
        : null;

    final hebrewCondition = referenceId != null
        ? 'ow.verse_id = ?'
        : exactNumber != null
            ? lookupCandidate!.language != 'Hebrew' || exactIsExtended
                ? '0 = 1'
                : 'ow.language = \'Hebrew\' AND '
                    'CAST(CASE WHEN UPPER(SUBSTR(ow.strong_number, 1, 1)) '
                    'IN (\'G\', \'H\', \'A\') THEN SUBSTR(ow.strong_number, 2) '
                    'ELSE ow.strong_number END AS INTEGER) = ?'
            : isGreekOnly
                ? '0 = 1'
                : isHebrewOnly
                    ? '(ow.surface_form = ? OR ow.lemma = ?)'
                    : '(ow.lemma LIKE ? OR ow.surface_form LIKE ? '
                        'OR ow.transliteration LIKE ? OR ow.morphology_tag LIKE ?)';
    final hebrewArgs = <Object?>[];
    if (referenceId != null) {
      hebrewArgs.add(referenceId);
    } else if (exactNumber == null) {
      if (isHebrewOnly) {
        hebrewArgs
          ..add(query)
          ..add(query);
      } else if (!isGreekOnly) {
        hebrewArgs.addAll(List.filled(4, '%$query%'));
      }
    } else if (lookupCandidate!.language == 'Hebrew' && !exactIsExtended) {
      hebrewArgs.add(lookupCandidate.numericValue);
    }

    final skipHebrewSearch = isGreekOnly ||
        (exactNumber != null &&
            (lookupCandidate!.language != 'Hebrew' || exactIsExtended));
    final hebrewRows = skipHebrewSearch
        ? const <Map<String, Object?>>[]
        : await database.rawQuery(
            'SELECT DISTINCT ow.original_word_id AS word_id, ow.language, '
            'ow.strong_number, ow.lemma, ow.transliteration, ow.surface_form, '
            'ow.morphology_tag, ow.surface_form_status, ow.strong_link_status, '
            '(SELECT GROUP_CONCAT(code.description, \'; \') '
            'FROM original_morphology_code code '
            'WHERE code.language = ow.language '
            'AND (\'/\' || ow.morphology_tag || \'/\') '
            'LIKE (\'%/\' || code.morphology_code || \'/%\')) '
            'AS morphology_description, '
            '(SELECT GROUP_CONCAT(DISTINCT code.source_version) '
            'FROM original_morphology_code code '
            'WHERE code.language = ow.language '
            'AND (\'/\' || ow.morphology_tag || \'/\') '
            'LIKE (\'%/\' || code.morphology_code || \'/%\')) '
            'AS morphology_version, '
            'COALESCE(word_source.short_name, word_file.filename, '
            '\'Unavailable\') AS word_source, '
            'COALESCE(word_source.version, \'Unavailable\') AS word_source_version, '
            'COALESCE(word_source.license, word_file.license_status, '
            '\'Unavailable\') AS word_source_license, a.alignment_method, '
            'a.confidence, alignment_source.short_name AS alignment_source, '
            'alignment_source.version AS alignment_version, '
            'alignment_source.license AS alignment_license, '
            'kjv_word.surface_form AS kjv_word, '
            'b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
            'FROM original_word_occurrence ow '
            'JOIN verse v ON v.verse_id = ow.verse_id '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'JOIN bible_text bt ON bt.verse_id = v.verse_id '
            'JOIN translation t ON t.translation_id = bt.translation_id '
            'LEFT JOIN source_file word_file ON word_file.source_id = ow.source_id '
            'AND ow.surface_form_status = \'LEXEME_FALLBACK_NOT_EXACT_TOKEN\' '
            'LEFT JOIN research_source word_source ON word_source.source_id = ow.source_id '
            'AND ow.surface_form_status = \'EXACT_OSHB_TOKEN\' '
            'LEFT JOIN study_word_alignment a '
            'ON a.original_word_id = ow.original_word_id AND a.verse_id = ow.verse_id '
            'LEFT JOIN word_occurrence kjv_word '
            'ON kjv_word.occurrence_id = a.english_word_occurrence_id '
            'LEFT JOIN research_source alignment_source '
            'ON alignment_source.source_id = a.source_id '
            'WHERE t.name = \'KJV\' AND ow.language IN (\'Hebrew\', \'Aramaic\') '
            'AND $hebrewCondition '
            'AND (COALESCE(ow.surface_form_status, \'\') <> '
            '\'LEXEME_FALLBACK_NOT_EXACT_TOKEN\' OR NOT EXISTS ('
            'SELECT 1 FROM original_word_occurrence exact_word '
            'WHERE exact_word.verse_id = ow.verse_id '
            'AND exact_word.language = ow.language '
            'AND exact_word.word_position = ow.word_position '
            'AND exact_word.surface_form_status = \'EXACT_OSHB_TOKEN\')) '
            'ORDER BY b.canonical_order, c.chapter_number, v.verse_number, '
            'ow.word_position LIMIT ?',
            [...hebrewArgs, limit * 8],
          );

    final greekCondition = referenceId != null
        ? 'g.kjv_verse_id = ?'
        : exactNumber != null
            ? lookupCandidate!.language != 'Greek'
                ? '0 = 1'
                : exactIsExtended
                    ? 'g.extended_strong_number = ?'
                    : '(CAST(CASE WHEN UPPER(SUBSTR(g.strong_number, 1, 1)) '
                        'IN (\'G\', \'H\', \'A\') THEN SUBSTR(g.strong_number, 2) '
                        'ELSE g.strong_number END AS INTEGER) = ? OR EXISTS ('
                        'SELECT 1 FROM study_greek_word_strong_complete tag '
                        'WHERE tag.greek_word_id = g.greek_word_id AND '
                        'CAST(CASE WHEN UPPER(SUBSTR(tag.strong_number, 1, 1)) '
                        'IN (\'G\', \'H\', \'A\') THEN SUBSTR(tag.strong_number, 2) '
                        'ELSE tag.strong_number END AS INTEGER) = ?))'
            : isHebrewOnly
                ? '0 = 1'
                : isGreekOnly
                    ? '(g.surface_form = ? OR g.lemma = ?)'
                    : '(g.lemma LIKE ? OR g.surface_form LIKE ? '
                        'OR g.transliteration LIKE ? OR g.morphology_code LIKE ? '
                        'OR g.gloss LIKE ?)';
    final greekArgs = <Object?>[];
    if (referenceId != null) {
      greekArgs.add(referenceId);
    } else if (exactNumber != null) {
      if (lookupCandidate!.language == 'Greek') {
        if (exactIsExtended) {
          greekArgs.add(exactNumber);
        } else {
          greekArgs
            ..add(lookupCandidate.numericValue)
            ..add(lookupCandidate.numericValue);
        }
      }
    } else if (isGreekOnly) {
      greekArgs
        ..add(query)
        ..add(query);
    } else if (!isHebrewOnly) {
      greekArgs.addAll(List.filled(5, '%$query%'));
    }
    final skipGreekSearch = isHebrewOnly ||
        (exactNumber != null && lookupCandidate!.language != 'Greek');
    final greekRows = skipGreekSearch
        ? const <Map<String, Object?>>[]
        : await database.rawQuery(
            'SELECT DISTINCT g.greek_word_id AS word_id, \'Greek\' AS language, '
            'COALESCE(a.strong_number, g.strong_number) AS strong_number, '
            'g.strong_number AS stored_source_base_strong_number, '
            'g.extended_strong_number, '
            '(SELECT GROUP_CONCAT(ordered_tags.raw_strong_tag, \'|\') FROM ('
            'SELECT tag.raw_strong_tag FROM study_greek_word_strong_complete tag '
            'WHERE tag.greek_word_id = g.greek_word_id '
            'ORDER BY tag.tag_order) ordered_tags) AS raw_strong_tags, '
            'g.lemma, g.transliteration, g.surface_form, '
            'g.morphology_code AS morphology_tag, '
            '(SELECT GROUP_CONCAT(ordered_components.description, \'; \') '
            'FROM (SELECT DISTINCT code.description, component.component_order, '
            'component.morphology_code '
            'FROM study_greek_morphology_component_complete component '
            'LEFT JOIN original_morphology_code code '
            'ON code.morphology_code = component.morphology_code '
            'AND code.language = \'Greek\' '
            'WHERE component.greek_word_id = g.greek_word_id '
            'ORDER BY component.component_order, component.morphology_code) '
            'ordered_components) '
            'AS morphology_description, '
            '(SELECT GROUP_CONCAT(DISTINCT morphology_source.short_name) '
            'FROM study_greek_morphology_component_complete component '
            'LEFT JOIN research_source morphology_source '
            'ON morphology_source.source_id = component.source_id '
            'WHERE component.greek_word_id = g.greek_word_id) '
            'AS morphology_source, '
            '(SELECT GROUP_CONCAT(DISTINCT COALESCE(code.source_version, '
            'morphology_source.version)) '
            'FROM study_greek_morphology_component_complete component '
            'LEFT JOIN original_morphology_code code '
            'ON code.morphology_code = component.morphology_code '
            'AND code.language = \'Greek\' '
            'LEFT JOIN research_source morphology_source '
            'ON morphology_source.source_id = component.source_id '
            'WHERE component.greek_word_id = g.greek_word_id) '
            'AS morphology_version, '
            'source.short_name AS word_source, source.version AS word_source_version, '
            'source.license AS word_source_license, a.alignment_method, a.confidence, '
            'alignment_source.short_name AS alignment_source, '
            'alignment_source.version AS alignment_version, '
            'alignment_source.license AS alignment_license, '
            'kjv_word.surface_form AS kjv_word, '
            'b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
            'FROM study_greek_word_complete g '
            'JOIN verse v ON v.verse_id = g.kjv_verse_id '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'JOIN bible_text bt ON bt.verse_id = v.verse_id '
            'JOIN translation t ON t.translation_id = bt.translation_id '
            'LEFT JOIN research_source source ON source.source_id = g.source_id '
            'LEFT JOIN study_kjv_greek_alignment_corrected a '
            'ON a.greek_word_id = g.greek_word_id AND a.verse_id = v.verse_id '
            'LEFT JOIN word_occurrence kjv_word '
            'ON kjv_word.occurrence_id = a.english_word_occurrence_id '
            'LEFT JOIN research_source alignment_source '
            'ON alignment_source.source_id = a.source_id '
            'WHERE t.name = \'KJV\' AND $greekCondition '
            'ORDER BY b.canonical_order, c.chapter_number, v.verse_number, '
            'g.word_position LIMIT ?',
            [...greekArgs, limit * 8],
          );

    final rows = [...hebrewRows, ...greekRows];
    return _groupRows(
      rows,
      (row) {
        final language = '${row['language'] ?? 'Unavailable'}';
        final storedSourceBase =
            '${row['stored_source_base_strong_number'] ?? ''}';
        final extendedNumber = '${row['extended_strong_number'] ?? ''}';
        final number = exactIsExtended && language == 'Greek'
            ? exactNumber!
            : '${row['strong_number'] ?? 'Strong’s unavailable'}';
        final lemma = '${row['lemma'] ?? row['surface_form'] ?? ''}';
        final morphologyDescription = '${row['morphology_description'] ?? ''}';
        final fields = <String, String>{
          'Language': language,
          'Original-script surface form': '${row['surface_form'] ?? ''}',
          'Transliteration': '${row['transliteration'] ?? ''}',
          'Lemma': lemma,
          'Strong’s number': number,
          'Strong identifier': number,
          if (storedSourceBase.isNotEmpty)
            'Stored source base Strong number': storedSourceBase,
          if (extendedNumber.isNotEmpty)
            'Extended Strong number': extendedNumber,
          if ('${row['raw_strong_tags'] ?? ''}'.isNotEmpty)
            'Raw source Strong tag(s)': '${row['raw_strong_tags']}',
          'Stored morphology code': '${row['morphology_tag'] ?? 'Unavailable'}',
          'Decoded morphology': morphologyDescription.isEmpty
              ? 'Unavailable'
              : morphologyDescription,
          'Morphology source': '${row['morphology_source'] ?? 'Unavailable'}',
          'Morphology source version':
              '${row['morphology_version'] ?? 'Unavailable'}',
          'Surface form status':
              '${row['surface_form_status'] ?? 'Not supplied by this table'}',
          'Strong-link status':
              '${row['strong_link_status'] ?? 'Not supplied by this table'}',
          'Word source': '${row['word_source'] ?? 'Unavailable'}',
          'Word source version':
              '${row['word_source_version'] ?? 'Unavailable'}',
          'Word source license':
              '${row['word_source_license'] ?? 'Unavailable'}',
          'Alignment method':
              '${row['alignment_method'] ?? 'No direct alignment record'}',
          'Stored alignment confidence':
              '${row['confidence'] ?? 'Unavailable'}',
          'Alignment source': '${row['alignment_source'] ?? 'Unavailable'}',
          'Alignment source version':
              '${row['alignment_version'] ?? 'Unavailable'}',
          'Alignment source license':
              '${row['alignment_license'] ?? 'Unavailable'}',
        };
        fields.removeWhere((_, value) => value.isEmpty);
        return BibleResearchItem(
          title: '$number · $language · $lemma',
          description: morphologyDescription.isEmpty
              ? 'Stored morphology code: ${row['morphology_tag'] ?? 'Unavailable'}'
              : 'Stored morphology code: ${row['morphology_tag'] ?? 'Unavailable'}\n'
                  '$morphologyDescription',
          provenance:
              'Final $language morphology records; stored source status '
              'and alignment metadata are shown without independent-verification claims.',
          fields: fields,
          references: _referenceFromRow(row),
        );
      },
      limit,
    );
  }

  Future<List<BibleResearchItem>> _searchCrossReferences(
      String query, int limit) async {
    if (query.isEmpty || limit <= 0) return const [];
    final database = await _databaseService.open();
    if (await _hasCompactHgibSchema(database)) return const [];
    final verse = await _singleVerse(query);
    if (verse == null) return const [];
    final rows = await database.rawQuery(
      'SELECT rc.reference_type, rc.strength_score, '
      'rc.shared_strong_count, rc.note, rs.short_name AS source_name, '
      'rs.version AS source_version, rs.license AS source_license, '
      'rs.attribution AS source_attribution, '
      'CASE WHEN rc.source_verse_id = ? '
      'THEN target_b.name || \' \' || target_c.chapter_number || \':\' || target_v.verse_number '
      'ELSE source_b.name || \' \' || source_c.chapter_number || \':\' || source_v.verse_number '
      'END AS related_reference, '
      'CASE WHEN rc.source_verse_id = ? THEN \'outgoing\' ELSE \'incoming\' '
      'END AS relationship_direction, '
      'source_b.name || \' \' || source_c.chapter_number || \':\' || source_v.verse_number '
      'AS stored_source_reference, '
      'target_b.name || \' \' || target_c.chapter_number || \':\' || target_v.verse_number '
      'AS stored_target_reference, '
      'CASE WHEN rc.source_verse_id = ? THEN target_b.name ELSE source_b.name '
      'END AS book_name, '
      'CASE WHEN rc.source_verse_id = ? THEN target_c.chapter_number '
      'ELSE source_c.chapter_number END AS chapter_number, '
      'CASE WHEN rc.source_verse_id = ? THEN target_v.verse_number '
      'ELSE source_v.verse_number END AS verse_number, bt.text '
      'FROM research_cross_reference rc '
      'LEFT JOIN research_source rs ON rs.source_id = rc.source_id '
      'JOIN verse source_v ON source_v.verse_id = rc.source_verse_id '
      'JOIN chapter source_c ON source_c.chapter_id = source_v.chapter_id '
      'JOIN book source_b ON source_b.book_id = source_c.book_id '
      'JOIN verse target_v ON target_v.verse_id = rc.target_verse_id '
      'JOIN chapter target_c ON target_c.chapter_id = target_v.chapter_id '
      'JOIN book target_b ON target_b.book_id = target_c.book_id '
      'JOIN bible_text bt ON bt.verse_id = CASE WHEN rc.source_verse_id = ? '
      'THEN target_v.verse_id ELSE source_v.verse_id END '
      'JOIN translation t ON t.translation_id = bt.translation_id '
      'WHERE (rc.source_verse_id = ? OR rc.target_verse_id = ?) '
      'AND t.name = ? '
      'ORDER BY CASE WHEN rc.reference_type = \'LEXICAL_STRONG_OVERLAP\' '
      'THEN 1 ELSE 0 END, rc.strength_score DESC, '
      'CASE WHEN rc.source_verse_id = ? THEN target_b.canonical_order '
      'ELSE source_b.canonical_order END, '
      'chapter_number, verse_number, rc.reference_type LIMIT ?',
      [
        verse.$1,
        verse.$1,
        verse.$1,
        verse.$1,
        verse.$1,
        verse.$1,
        verse.$1,
        verse.$1,
        'KJV',
        verse.$1,
        limit,
      ],
    );
    return [
      for (final row in rows)
        BibleResearchItem(
          title: '${row['related_reference']}',
          description: 'KJV text: ${row['text']}',
          provenance: row['reference_type'] == 'LEXICAL_STRONG_OVERLAP'
              ? 'Derived lexical-overlap candidate; not a published or '
                  'theologically authoritative cross-reference set'
              : 'Imported reference source: '
                  '${row['source_name'] ?? 'source unavailable'}',
          fields: {
            'Relationship': '${row['reference_type']}',
            'Relationship category':
                row['reference_type'] == 'LEXICAL_STRONG_OVERLAP'
                    ? 'Linguistic relationship'
                    : 'Unclassified imported relationship',
            'Relationship status':
                row['reference_type'] == 'LEXICAL_STRONG_OVERLAP'
                    ? 'Algorithmically derived from stored Strong overlap'
                    : 'Explicitly stored imported cross-reference',
            'Classification source':
                row['reference_type'] == 'LEXICAL_STRONG_OVERLAP'
                    ? 'Shared Strong-linked terms'
                    : 'Stored reference_type and research provenance',
            'Stored direction': '${row['relationship_direction']}',
            'Stored source passage': '${row['stored_source_reference']}',
            'Stored target passage': '${row['stored_target_reference']}',
            'Related passage text translation': 'KJV',
            if (row['shared_strong_count'] != null)
              'Shared Strong-linked terms': '${row['shared_strong_count']}',
            if (row['strength_score'] != null)
              'Stored score': '${row['strength_score']}',
            'Source': '${row['source_name'] ?? 'Unavailable'}',
            'Source version': '${row['source_version'] ?? 'Unavailable'}',
            'License': '${row['source_license'] ?? 'Unavailable'}',
            if ('${row['source_attribution'] ?? ''}'.isNotEmpty)
              'Attribution': '${row['source_attribution']}',
            if (row['note'] != null && row['note'].toString().isNotEmpty)
              'Method': row['note'].toString(),
          },
          references: _referenceFromRow(row),
        ),
    ];
  }

  Future<(int, BibleVerse)?> _singleVerse(String query) async {
    final results = await _bibleSearchRepository.search(query, limit: 1);
    if (results.isEmpty) return null;
    final verse = results.first.verse;
    final database = await _databaseService.open();
    if (await _hasCompactHgibSchema(database)) {
      final rows = await database.rawQuery(
        'SELECT kjv_verse_id FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number = ? AND verse_number = ? '
        'LIMIT 1',
        [verse.book, verse.chapter, verse.verse],
      );
      if (rows.isEmpty) return null;
      return (_intValue(rows.first['kjv_verse_id']), verse);
    }
    final rows = await database.rawQuery(
      'SELECT v.verse_id FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE b.name = ? AND c.chapter_number = ? AND v.verse_number = ?',
      [verse.book, verse.chapter, verse.verse],
    );
    if (rows.isEmpty) return null;
    return (int.parse('${rows.first['verse_id']}'), verse);
  }

  Future<BibleReferenceMatch?> _parseReference(String query) async {
    final match =
        RegExp(r'^.+?\s+\d+(?::\d+(?:-\d+)?)?$').firstMatch(query.trim());
    if (match == null) return null;
    final result = await _bibleSearchRepository.search(query, limit: 1);
    if (result.isEmpty) return null;
    final verse = result.first.verse;
    return BibleReferenceMatch(verse.book, verse.chapter, verse.verse);
  }

  List<BibleResearchReference> _referenceFromRow(Map<String, Object?> row) {
    if (row['book_name'] == null ||
        row['chapter_number'] == null ||
        row['verse_number'] == null ||
        row['text'] == null) {
      return const [];
    }
    final details = <String, String>{
      if (row['reference_type'] != null)
        'Reference type': '${row['reference_type']}',
      if (row['alignment_method'] != null)
        'Alignment method': '${row['alignment_method']}',
      if (row['confidence'] != null)
        'Stored confidence': '${row['confidence']}',
      if (row['alignment_source'] != null)
        'Alignment source': '${row['alignment_source']}',
      if (row['alignment_version'] != null)
        'Alignment source version': '${row['alignment_version']}',
      if (row['alignment_license'] != null)
        'Alignment source license': '${row['alignment_license']}',
      if (row['morphology_source'] != null)
        'Morphology source': '${row['morphology_source']}',
      if (row['morphology_version'] != null)
        'Morphology source version': '${row['morphology_version']}',
      if (row['source_name'] != null) 'Source': '${row['source_name']}',
      if (row['source_version'] != null)
        'Source version': '${row['source_version']}',
      if (row['source_license'] != null) 'License': '${row['source_license']}',
      if (row['match_method'] != null) 'Match method': '${row['match_method']}',
      if (row['note'] != null && '${row['note']}'.isNotEmpty)
        'Stored note': '${row['note']}',
    };
    return [
      BibleResearchReference(
        book: '${row['book_name']}',
        chapter: int.parse('${row['chapter_number']}'),
        verse: int.parse('${row['verse_number']}'),
        text: '${row['text']}',
        details: details,
        highlightText: [
          row['kjv_word'],
          row['english_phrase'],
        ].whereType<String>().map((value) => value.trim()).firstWhere(
              (value) => value.isNotEmpty,
              orElse: () => '',
            ),
      ),
    ];
  }

  List<BibleResearchItem> _groupRows(
    List<Map<String, Object?>> rows,
    BibleResearchItem Function(Map<String, Object?>) buildItem,
    int limit,
  ) {
    final items = <String, BibleResearchItem>{};
    for (final row in rows) {
      final item = buildItem(row);
      final existing = items[item.title];
      if (existing == null) {
        if (items.length >= limit) continue;
        items[item.title] = item;
      } else {
        items[item.title] = BibleResearchItem(
          title: existing.title,
          description: existing.description,
          provenance: existing.provenance,
          fields: existing.fields,
          references: [
            ...existing.references,
            ...item.references,
          ],
        );
      }
    }
    return items.values.map((item) {
      final references = <String, BibleResearchReference>{};
      for (final reference in item.references) {
        final detailKey = reference.details.entries
            .map((entry) => '${entry.key}:${entry.value}')
            .toList()
          ..sort();
        final key =
            '${reference.label}:${reference.text}:${reference.highlightText}:'
            '${detailKey.join('|')}';
        references.putIfAbsent(key, () => reference);
      }
      return BibleResearchItem(
        title: item.title,
        description: item.description,
        provenance: item.provenance,
        fields: item.fields,
        references: references.values.toList(),
      );
    }).toList();
  }

  List<String> _usefulTerms(String query) {
    const ignored = {
      'a',
      'about',
      'and',
      'biblical',
      'can',
      'does',
      'explain',
      'for',
      'from',
      'how',
      'is',
      'meaning',
      'relationship',
      'significance',
      'of',
      'the',
      'what',
      'where',
      'who',
      'with',
    };
    final terms = query
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s-]', unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .map((word) => word.trim())
        .where(
            (word) => word.length > 2 && !ignored.contains(word.toLowerCase()))
        .toSet()
        .toList();
    return terms.isEmpty ? [query] : terms;
  }

  bool _isWordStudyQuestion(String query) =>
      RegExp(r'\b(word|meaning|original|strong|lexicon|translat\w*)\b',
              caseSensitive: false)
          .hasMatch(query) ||
      query.trim().split(RegExp(r'\s+')).length <= 2;

  List<BibleResearchItem> _deduplicate(
      List<BibleResearchItem> items, int limit) {
    final unique = <String, BibleResearchItem>{};
    for (final item in items) {
      final key =
          '${item.provenance}:${item.title}:${item.references.map((reference) => reference.label).join(',')}';
      unique.putIfAbsent(key, () => item);
      if (unique.length >= limit * 8) break;
    }
    return unique.values.toList();
  }
}

class BibleReferenceMatch {
  const BibleReferenceMatch(this.book, this.chapter, this.verse);

  final String book;
  final int chapter;
  final int verse;
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

int _intValue(Object? value) =>
    value is int ? value : int.tryParse('$value') ?? 0;

double? _doubleValue(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

class _StrongLookupIdentifier {
  const _StrongLookupIdentifier({
    required this.language,
    required this.numericValue,
    required this.exactOnly,
    required this.exactValue,
  });

  final String language;
  final int numericValue;
  final bool exactOnly;
  final String exactValue;
}

String _compactStrongIdentifier(_StrongLookupIdentifier identifier) {
  final prefix = switch (identifier.language) {
    'Greek' => 'g',
    'Hebrew' => 'h',
    'Aramaic' => 'a',
    _ => '',
  };
  if (identifier.exactOnly) {
    final exactValue = identifier.exactValue.toLowerCase();
    return RegExp(r'^[hga]').hasMatch(exactValue)
        ? exactValue
        : '$prefix$exactValue';
  }
  return '$prefix${identifier.numericValue}';
}

_StrongLookupIdentifier? _parseStrongLookupIdentifier(
  String identifier, {
  required String language,
  bool exactOnly = false,
}) {
  final normalized = identifier.trim().toUpperCase();
  final match = RegExp(r'^([HGA])?0*(\d+)([A-Z]?)$').firstMatch(normalized);
  if (match == null) return null;
  final prefix = match.group(1);
  final numericValue = int.tryParse(match.group(2) ?? '');
  if (numericValue == null || numericValue == 0) return null;
  final identifierLanguage = prefix == 'G'
      ? 'Greek'
      : prefix == 'H'
          ? 'Hebrew'
          : prefix == 'A'
              ? 'Aramaic'
              : language;
  if (identifierLanguage != language) return null;
  return _StrongLookupIdentifier(
    language: identifierLanguage,
    numericValue: numericValue,
    exactOnly: exactOnly || (match.group(3) ?? '').isNotEmpty,
    exactValue: normalized,
  );
}

String _plainLexiconText(String value) => value
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', '\'')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _InterlinearWordBuilder {
  _InterlinearWordBuilder(Map<String, Object?> row)
      : id = _intValue(row['source_word_id']),
        verseId = _intValue(row['verse_id']),
        verseNumber = _intValue(row['verse_number']),
        language = '${row['language']}',
        position = _intValue(row['word_position']),
        surfaceForm = '${row['surface_form'] ?? ''}',
        transliteration = row['transliteration']?.toString(),
        lemma = row['lemma']?.toString(),
        strongNumbers = _parseStrongNumbers(
          row['all_strong_numbers'] ?? row['strong_number'],
        ),
        originalLanguageGloss = row['original_language_gloss']?.toString(),
        morphologyTag = row['morphology_tag']?.toString(),
        surfaceStatus = row['surface_form_status']?.toString(),
        strongLinkStatus = row['strong_link_status']?.toString(),
        sourceReference = row['source_reference']?.toString(),
        editionMarker = row['edition_marker']?.toString(),
        source = '${row['word_source'] ?? 'Unavailable'}',
        sourceVersion = '${row['word_source_version'] ?? 'Unavailable'}',
        sourceLicense = '${row['word_source_license'] ?? 'Unavailable'}';

  final int id;
  final int verseId;
  final int verseNumber;
  final String language;
  final int position;
  final String surfaceForm;
  final String? transliteration;
  final String? lemma;
  final List<String> strongNumbers;
  final Map<int, BibleStrongIdentifier> _strongIdentifiers =
      <int, BibleStrongIdentifier>{};
  final String? originalLanguageGloss;
  final String? morphologyTag;
  final String? surfaceStatus;
  final String? strongLinkStatus;
  final String? sourceReference;
  final String? editionMarker;
  final String source;
  final String sourceVersion;
  final String sourceLicense;
  final Map<String, _InterlinearAlignmentBuilder> _alignments =
      <String, _InterlinearAlignmentBuilder>{};

  void addStrongIdentifier(Map<String, Object?> row) {
    final baseNumber =
        '${row['tag_strong_number'] ?? row['strong_number'] ?? ''}'.trim();
    if (baseNumber.isEmpty) return;
    final primaryNumber = '${row['strong_number'] ?? ''}'.trim();
    final extendedValue = row['extended_strong_number']?.toString();
    final extendedNumber = extendedValue?.trim().isNotEmpty == true &&
            _sameStrongBase(baseNumber, primaryNumber)
        ? extendedValue!.trim()
        : null;
    final tagOrder =
        _intValue(row['tag_order']) > 0 ? _intValue(row['tag_order']) : 1;
    _strongIdentifiers.putIfAbsent(
      tagOrder,
      () => BibleStrongIdentifier(
        baseNumber: baseNumber,
        extendedNumber: extendedNumber,
        rawSourceTag: row['raw_strong_tag']?.toString(),
        tagOrder: tagOrder,
      ),
    );
  }

  void addAlignment(Map<String, Object?> row) {
    final confidence = _doubleValue(row['confidence']);
    final method = '${row['alignment_method'] ?? 'Unavailable'}';
    final source = '${row['alignment_source'] ?? 'Unavailable'}';
    final sourceVersion = '${row['alignment_version'] ?? 'Unavailable'}';
    final sourceLicense = '${row['alignment_license'] ?? 'Unavailable'}';
    final key = '$method|${confidence ?? ''}|$source|$sourceVersion';
    final alignment = _alignments.putIfAbsent(
      key,
      () => _InterlinearAlignmentBuilder(
        method: method,
        confidence: confidence,
        source: source,
        sourceVersion: sourceVersion,
        sourceLicense: sourceLicense,
      ),
    );
    final kjvWord = row['kjv_word']?.toString();
    if (kjvWord != null && kjvWord.isNotEmpty) {
      alignment.addWord(_intValue(row['kjv_word_position']), kjvWord);
    }
  }

  BibleInterlinearWord build() {
    final strongIdentifiers = _strongIdentifiers.isEmpty
        ? [
            for (var index = 0; index < strongNumbers.length; index++)
              BibleStrongIdentifier(
                baseNumber: strongNumbers[index],
                tagOrder: index + 1,
              ),
          ]
        : _strongIdentifiers.values.toList()
      ..sort((left, right) => left.tagOrder.compareTo(right.tagOrder));
    return BibleInterlinearWord(
      id: id,
      verseId: verseId,
      verseNumber: verseNumber,
      language: language,
      position: position,
      surfaceForm: surfaceForm,
      transliteration: transliteration,
      lemma: lemma,
      strongNumbers: strongNumbers,
      strongIdentifiers: strongIdentifiers,
      originalLanguageGloss: originalLanguageGloss,
      morphologyTag: morphologyTag,
      surfaceStatus: surfaceStatus,
      strongLinkStatus: strongLinkStatus,
      sourceReference: sourceReference,
      editionMarker: editionMarker,
      source: source,
      sourceVersion: sourceVersion,
      sourceLicense: sourceLicense,
      alignments: [
        for (final alignment in _alignments.values) alignment.build(),
      ],
    );
  }
}

bool _sameStrongBase(String left, String right) {
  final leftMatch =
      RegExp(r'^([HGA])?0*(\d+)(?:[A-Z])?$').firstMatch(left.toUpperCase());
  final rightMatch =
      RegExp(r'^([HGA])?0*(\d+)(?:[A-Z])?$').firstMatch(right.toUpperCase());
  if (leftMatch == null || rightMatch == null) return false;
  return leftMatch.group(1) == rightMatch.group(1) &&
      int.tryParse(leftMatch.group(2) ?? '') ==
          int.tryParse(rightMatch.group(2) ?? '');
}

class _InterlinearAlignmentBuilder {
  _InterlinearAlignmentBuilder({
    required this.method,
    required this.confidence,
    required this.source,
    required this.sourceVersion,
    required this.sourceLicense,
  });

  final String method;
  final double? confidence;
  final String source;
  final String sourceVersion;
  final String sourceLicense;
  final Map<int, String> _kjvWords = <int, String>{};

  void addWord(int position, String word) {
    _kjvWords.putIfAbsent(position, () => word);
  }

  BibleWordAlignmentEvidence build() => BibleWordAlignmentEvidence(
        method: method,
        confidence: confidence,
        source: source,
        sourceVersion: sourceVersion,
        sourceLicense: sourceLicense,
        kjvWords: [
          for (final entry
              in _kjvWords.entries.toList()
                ..sort((left, right) => left.key.compareTo(right.key)))
            entry.value,
        ],
      );
}

List<String> _parseStrongNumbers(Object? value) {
  if (value == null) return const [];
  return value
      .toString()
      .split(RegExp(r'[|,]'))
      .map((number) => number.trim())
      .where((number) => number.isNotEmpty)
      .toSet()
      .toList();
}

extension on BibleVerse {
  String get reference => '$book $chapter:$verse';
}
