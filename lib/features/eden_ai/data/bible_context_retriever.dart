import '../../bible/data/bible_search_repository.dart';
import '../domain/eden_ai_models.dart';

class BibleRetrievalResult {
  const BibleRetrievalResult(
      {required this.items,
      required this.query,
      required this.referenceDetected,
      this.totalAvailable,
      this.isComplete,
      this.coverageDescription});

  final List<EdenAiContextItem> items;
  final String query;
  final bool referenceDetected;
  final int? totalAvailable;
  final bool? isComplete;
  final String? coverageDescription;
}

class BibleBookContextResult {
  const BibleBookContextResult({
    required this.book,
    required this.totalVerses,
    required this.totalChapters,
    required this.items,
    required this.isComplete,
    required this.coverageDescription,
  });

  final String book;
  final int totalVerses;
  final int totalChapters;
  final List<EdenAiContextItem> items;
  final bool isComplete;
  final String coverageDescription;
}

class BibleBookStructureContextResult {
  const BibleBookStructureContextResult({
    required this.book,
    required this.totalChapters,
    required this.totalVerses,
    required this.chapterVerseCounts,
    required this.items,
    required this.coverageDescription,
  });

  final String book;
  final int totalChapters;
  final int totalVerses;
  final Map<int, int> chapterVerseCounts;
  final List<EdenAiContextItem> items;
  final String coverageDescription;
}

class BibleChapterSectionsContextResult {
  const BibleChapterSectionsContextResult({
    required this.book,
    required this.startChapter,
    required this.endChapter,
    required this.chaptersProcessed,
    required this.chaptersOmitted,
    required this.items,
    required this.coverageDescription,
  });

  final String book;
  final int startChapter;
  final int endChapter;
  final List<int> chaptersProcessed;
  final List<int> chaptersOmitted;
  final List<EdenAiContextItem> items;
  final String coverageDescription;
}

abstract interface class BibleCitationResolver {
  Future<EdenAiCitation?> resolve(String reference, {String? translation});

  Future<bool> verifyEvidence(
    EdenAiCitation citation, {
    required List<EdenAiContextItem> context,
    String? translation,
  });
}

abstract interface class BibleContextRetriever {
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8});
}

abstract interface class TranslationAwareBibleContextRetriever {
  Future<BibleRetrievalResult> retrieveForTranslation(String query,
      {required String translation, int limit = 8});
}

abstract interface class BiblePassageContextRetriever {
  Future<BibleRetrievalResult> retrievePassageContextForTranslation(
    String reference, {
    required String translation,
    required int before,
    required int after,
    required int limit,
  });
}

abstract interface class BibleBookContextRetriever {
  Future<BibleBookContextResult> retrieveBookSampleForTranslation(
    String book, {
    required String translation,
    required int sampleSize,
  });
}

abstract interface class BibleChapterRangeContextRetriever {
  Future<BibleBookContextResult> retrieveChapterRangeSampleForTranslation(
    String book, {
    required int startChapter,
    required int endChapter,
    required String translation,
    required int sampleSize,
  });
}

abstract interface class BibleBookStructureContextRetriever {
  Future<BibleBookStructureContextResult> retrieveBookStructureForTranslation(
    String book, {
    required String translation,
  });

  Future<BibleChapterSectionsContextResult>
      retrieveChapterSectionsForTranslation(
    String book, {
    required int startChapter,
    required int endChapter,
    required String translation,
    required int versesPerChapter,
    required int maxSections,
  });
}

abstract interface class BibleTranslationCatalog {
  Future<List<String>> availableTranslations();
}

class LocalBibleContextRetriever
    implements
        BibleContextRetriever,
        TranslationAwareBibleContextRetriever,
        BiblePassageContextRetriever,
        BibleBookContextRetriever,
        BibleChapterRangeContextRetriever,
        BibleBookStructureContextRetriever,
        BibleTranslationCatalog,
        BibleCitationResolver {
  LocalBibleContextRetriever(this._searchRepository);

  final BibleSearchRepository _searchRepository;

  @override
  Future<List<String>> availableTranslations() =>
      _searchRepository.availableTranslations();

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    final results = await _searchRepository.search(query, limit: limit);
    final seen = <String>{};
    final items = <EdenAiContextItem>[];
    for (final result in results) {
      final verse = result.verse;
      final key = '${verse.book}:${verse.chapter}:${verse.verse}';
      if (!seen.add(key)) continue;
      items.add(EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: '${verse.book} ${verse.chapter}:${verse.verse}',
        content: verse.text,
        translation: 'KJV',
        verified: true,
        source: 'local Bible database',
        retrievalMethod: 'KJV Bible search',
        retrievalClassification: 'phrase',
      ));
    }
    return BibleRetrievalResult(
      items: items,
      query: query,
      referenceDetected: _looksLikeReference(query),
    );
  }

  @override
  Future<BibleRetrievalResult> retrieveForTranslation(String query,
      {required String translation, int limit = 8}) async {
    final results = await _searchRepository.search(query,
        limit: limit, translation: translation);
    return _toRetrievalResult(results, query, translation);
  }

  @override
  Future<BibleRetrievalResult> retrievePassageContextForTranslation(
    String reference, {
    required String translation,
    required int before,
    required int after,
    required int limit,
  }) async {
    final results = await _searchRepository.searchPassageContext(
      reference,
      before: before,
      after: after,
      limit: limit,
      translation: translation,
    );
    return _toRetrievalResult(results, reference, translation);
  }

  @override
  Future<BibleBookContextResult> retrieveBookSampleForTranslation(
    String book, {
    required String translation,
    required int sampleSize,
  }) async {
    final sample = await _searchRepository.searchBookSample(
      book,
      sampleSize: sampleSize,
      translation: translation,
    );
    final items = [
      for (final result in sample.verses)
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label:
              '${result.verse.book} ${result.verse.chapter}:${result.verse.verse}',
          content: result.verse.text,
          translation: translation,
          verified: true,
          source: 'local Bible database · canonical book sample',
          retrievalMethod: 'bounded canonical book sample',
          retrievalClassification: 'contextual',
        ),
    ];
    final coverageDescription = sample.isComplete
        ? 'Complete book retrieval: all ${sample.totalVerses} $translation '
            'verses in ${sample.totalChapters} chapters of ${sample.book} were '
            'returned in canonical order.'
        : 'Partial book retrieval: ${sample.verses.length} of '
            '${sample.totalVerses} $translation verses across '
            '${sample.totalChapters} chapters of ${sample.book} were sampled '
            'evenly in canonical order. This is not exhaustive book coverage; '
            'do not claim that the complete book was examined.';
    return BibleBookContextResult(
      book: sample.book,
      totalVerses: sample.totalVerses,
      totalChapters: sample.totalChapters,
      items: items,
      isComplete: sample.isComplete,
      coverageDescription: coverageDescription,
    );
  }

  @override
  Future<BibleBookContextResult> retrieveChapterRangeSampleForTranslation(
    String book, {
    required int startChapter,
    required int endChapter,
    required String translation,
    required int sampleSize,
  }) async {
    final sample = await _searchRepository.searchChapterRangeSample(
      book,
      startChapter: startChapter,
      endChapter: endChapter,
      sampleSize: sampleSize,
      translation: translation,
    );
    final items = [
      for (final result in sample.verses)
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label:
              '${result.verse.book} ${result.verse.chapter}:${result.verse.verse}',
          content: result.verse.text,
          translation: translation,
          verified: true,
          source: 'local Bible database · chapter-range sample',
          retrievalMethod: 'bounded chapter-range sample',
          retrievalClassification: 'contextual',
        ),
    ];
    final reference =
        '${sample.book} ${sample.startChapter}-${sample.endChapter}';
    final coverageDescription = sample.isComplete
        ? 'Complete passage-range retrieval: all ${sample.totalVerses} '
            '$translation verses from $reference were returned in canonical '
            'chapter and verse order.'
        : 'Partial passage-range retrieval: ${sample.verses.length} of '
            '${sample.totalVerses} $translation verses from $reference were '
            'sampled across ${sample.sampledChapters.length} of '
            '${sample.totalChapters} chapters. This is not exhaustive range '
            'coverage; omitted verses were not provided to the model.';
    return BibleBookContextResult(
      book: reference,
      totalVerses: sample.totalVerses,
      totalChapters: sample.totalChapters,
      items: items,
      isComplete: sample.isComplete,
      coverageDescription: coverageDescription,
    );
  }

  @override
  Future<BibleBookStructureContextResult> retrieveBookStructureForTranslation(
    String book, {
    required String translation,
  }) async {
    final structure = await _searchRepository.searchBookStructure(
      book,
      translation: translation,
    );
    final chapterCounts = <int, int>{
      for (final chapter in structure.chapters)
        chapter.chapter: chapter.verseCount,
    };
    final structureText = structure.chapters
        .map((chapter) =>
            'Chapter ${chapter.chapter}: ${chapter.verseCount} verse(s)')
        .join('; ');
    return BibleBookStructureContextResult(
      book: structure.book,
      totalChapters: structure.totalChapters,
      totalVerses: structure.totalVerses,
      chapterVerseCounts: chapterCounts,
      items: [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.database,
          label: '${structure.book} structure',
          content: 'Complete structural coverage: ${structure.totalChapters} '
              'chapters and ${structure.totalVerses} $translation verses. '
              '$structureText.',
          translation: translation,
          verified: true,
          source: 'local Bible database · book structure',
          retrievalMethod: 'chapter and verse-count structure query',
          retrievalClassification: 'contextual',
        ),
      ],
      coverageDescription:
          'Complete structural coverage: ${structure.totalChapters} chapters '
          'of ${structure.book} and their verse counts were retrieved.',
    );
  }

  @override
  Future<BibleChapterSectionsContextResult>
      retrieveChapterSectionsForTranslation(
    String book, {
    required int startChapter,
    required int endChapter,
    required String translation,
    required int versesPerChapter,
    required int maxSections,
  }) async {
    final sections = await _searchRepository.searchChapterSections(
      book,
      startChapter: startChapter,
      endChapter: endChapter,
      versesPerChapter: versesPerChapter,
      maxSections: maxSections,
      translation: translation,
    );
    final processed =
        sections.map((section) => section.chapter).toSet().toList()..sort();
    final omitted = <int>[
      for (var chapter = startChapter; chapter <= endChapter; chapter++)
        if (!processed.contains(chapter)) chapter,
    ];
    final items = <EdenAiContextItem>[
      for (final section in sections)
        for (final result in section.verses)
          EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label:
                '${result.verse.book} ${result.verse.chapter}:${result.verse.verse}',
            content: result.verse.text,
            translation: translation,
            verified: true,
            source: 'local Bible database · chapter section',
            retrievalMethod: 'bounded chapter-section sample',
            retrievalClassification: 'contextual',
          ),
    ];
    final requestedCount = endChapter - startChapter + 1;
    final complete = omitted.isEmpty &&
        sections.length == requestedCount &&
        sections.every((section) => section.verses.isNotEmpty);
    final coverageDescription = complete
        ? 'All $requestedCount requested chapters of $book were represented '
            'by bounded verse extracts in canonical order. This is complete '
            'chapter-section coverage, not complete verse-by-verse retrieval.'
        : 'Partial chapter-section retrieval: ${processed.length} of '
            '$requestedCount chapters were processed'
            '${omitted.isEmpty ? '' : '; omitted chapters: ${omitted.join(', ')}'}. '
            'The supplied verses are representative section extracts, not '
            'complete chapter text.';
    return BibleChapterSectionsContextResult(
      book: book,
      startChapter: startChapter,
      endChapter: endChapter,
      chaptersProcessed: processed,
      chaptersOmitted: omitted,
      items: items,
      coverageDescription: coverageDescription,
    );
  }

  @override
  Future<EdenAiCitation?> resolve(String reference,
      {String? translation}) async {
    final match = RegExp(r'^(.+?)\s+(\d+)(?::(\d+)(?:[-–—](\d+))?)?$')
        .firstMatch(reference.trim());
    if (match == null) return null;
    final chapter = int.tryParse(match.group(2) ?? '');
    final startVerse = int.tryParse(match.group(3) ?? '');
    final endVerse = int.tryParse(match.group(4) ?? '') ?? startVerse;
    if (chapter == null ||
        (match.group(3) != null && startVerse == null) ||
        (endVerse != null && startVerse != null && endVerse < startVerse)) {
      return null;
    }
    final verseCount =
        startVerse == null ? 200 : (endVerse ?? startVerse) - startVerse + 1;
    if (verseCount > 200) return null;
    late final List<BibleSearchResult> results;
    try {
      results = await _searchRepository.search(reference,
          limit: verseCount, translation: translation);
    } on BibleReferenceNotFoundException {
      return null;
    }
    if (results.isEmpty) return null;
    final verse = results.first.verse;
    final isCompleteReference = startVerse == null
        ? results.length == results.first.total &&
            results.asMap().entries.every((entry) =>
                entry.value.verse.book == verse.book &&
                entry.value.verse.chapter == chapter &&
                entry.value.verse.verse == entry.key + 1)
        : results.length == (endVerse ?? startVerse) - startVerse + 1 &&
            results.first.total == results.length &&
            results.asMap().entries.every((entry) =>
                entry.value.verse.book == verse.book &&
                entry.value.verse.chapter == chapter &&
                entry.value.verse.verse == startVerse + entry.key);
    if (verse.chapter != chapter || !isCompleteReference) {
      return null;
    }
    final normalized =
        '${verse.book} $chapter${startVerse == null ? '' : ':$startVerse${endVerse == null || endVerse == startVerse ? '' : '-$endVerse'}'}';
    return EdenAiCitation(
        reference: normalized,
        book: verse.book,
        chapter: chapter,
        startVerse: startVerse,
        endVerse: endVerse,
        translation: translation,
        source: 'local Bible database',
        verified: true);
  }

  @override
  Future<bool> verifyEvidence(
    EdenAiCitation citation, {
    required List<EdenAiContextItem> context,
    String? translation,
  }) async {
    final resolved =
        await resolve(citation.reference, translation: translation);
    if (resolved == null || !resolved.verified) return false;
    final results = await _searchRepository.search(resolved.reference,
        limit: 200, translation: translation);
    if (results.isEmpty || results.length != results.first.total) return false;

    for (final result in results) {
      final verse = result.verse;
      final expectedLabel = '${verse.book} ${verse.chapter}:${verse.verse}';
      final hasExactEvidence = context.any((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.verified &&
          _sameTranslation(item.translation, translation) &&
          _normalizeReference(item.label) ==
              _normalizeReference(expectedLabel) &&
          item.content == verse.text);
      if (!hasExactEvidence) return false;
    }
    return true;
  }

  BibleRetrievalResult _toRetrievalResult(
      List<BibleSearchResult> results, String query, String? translation) {
    final seen = <String>{};
    final items = <EdenAiContextItem>[];
    for (final result in results) {
      final verse = result.verse;
      final key = '${verse.book}:${verse.chapter}:${verse.verse}';
      if (!seen.add(key)) continue;
      items.add(EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: '${verse.book} ${verse.chapter}:${verse.verse}',
          content: verse.text,
          translation: translation,
          verified: true,
          source: 'local Bible database',
          retrievalMethod: _retrievalMethod(result, query),
          retrievalClassification: _retrievalClassification(result, query)));
    }
    final totalAvailable = results.isEmpty || results.first.total <= 0
        ? null
        : results.first.total;
    final isReferenceQuery = _looksLikeReference(query);
    final isComplete = isReferenceQuery && totalAvailable != null
        ? results.length >= totalAvailable
        : null;
    final coverageDescription =
        isReferenceQuery && totalAvailable != null && isComplete == false
            ? 'Partial passage retrieval for "$query": ${results.length} of '
                '$totalAvailable verses were returned; omitted verses were not '
                'provided to the model.'
            : null;
    return BibleRetrievalResult(
        items: items,
        query: query,
        referenceDetected: isReferenceQuery,
        totalAvailable: totalAvailable,
        isComplete: isComplete,
        coverageDescription: coverageDescription);
  }

  bool _looksLikeReference(String value) => RegExp(
          r'^\s*(?:\d\s+)?[A-Za-z]+(?:\s+[A-Za-z]+)*\s+\d+(?::\d+)?(?:[-–—]\d+)?\s*$',
          caseSensitive: false)
      .hasMatch(value);

  String _retrievalMethod(BibleSearchResult result, String query) {
    if (result.retrievalPaths.any((path) => path.startsWith('context:'))) {
      return 'bounded surrounding passage context';
    }
    if (result.retrievalPaths.any((path) => path.startsWith('passage:'))) {
      return 'exact passage reference lookup';
    }
    if (result.isApproximate) return 'approximate phrase fallback';
    return query.trim().contains(' ')
        ? 'KJV phrase/full-text search'
        : 'exact English word occurrence search';
  }

  String _retrievalClassification(BibleSearchResult result, String query) {
    if (result.retrievalPaths.any((path) => path.startsWith('context:'))) {
      return 'contextual';
    }
    if (result.retrievalPaths.any((path) => path.startsWith('passage:'))) {
      return 'exact';
    }
    if (result.isApproximate) return 'relatedConcept';
    return query.trim().contains(' ') ? 'phrase' : 'lexical';
  }

  bool _sameTranslation(String? itemTranslation, String? translation) =>
      translation == null
          ? itemTranslation == null
          : itemTranslation?.toLowerCase() == translation.toLowerCase();

  String _normalizeReference(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
