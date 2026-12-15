import 'dart:developer' as developer;

import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/eden_database_service.dart';
import '../domain/bible_reference_parser.dart';

enum BibleSearchMode { word, phrase }

class BibleSearchResult {
  const BibleSearchResult({
    required this.verse,
    required this.total,
    this.isApproximate = false,
    this.matchedTerms = const [],
    this.retrievalPaths = const [],
    this.occurrenceCount,
  });

  final BibleVerse verse;
  final int total;
  final bool isApproximate;
  final List<String> matchedTerms;
  final List<String> retrievalPaths;
  final int? occurrenceCount;
}

class BibleBookSearchSample {
  const BibleBookSearchSample({
    required this.book,
    required this.totalVerses,
    required this.totalChapters,
    required this.verses,
  });

  final String book;
  final int totalVerses;
  final int totalChapters;
  final List<BibleSearchResult> verses;

  bool get isComplete => verses.length == totalVerses;
}

class BibleChapterRangeSearchSample {
  const BibleChapterRangeSearchSample({
    required this.book,
    required this.startChapter,
    required this.endChapter,
    required this.totalVerses,
    required this.totalChapters,
    required this.sampledChapters,
    required this.verses,
  });

  final String book;
  final int startChapter;
  final int endChapter;
  final int totalVerses;
  final int totalChapters;
  final List<int> sampledChapters;
  final List<BibleSearchResult> verses;

  bool get isComplete => verses.length == totalVerses;
}

class BibleChapterStructure {
  const BibleChapterStructure({
    required this.chapter,
    required this.verseCount,
  });

  final int chapter;
  final int verseCount;
}

class BibleBookStructure {
  const BibleBookStructure({
    required this.book,
    required this.totalChapters,
    required this.totalVerses,
    required this.chapters,
  });

  final String book;
  final int totalChapters;
  final int totalVerses;
  final List<BibleChapterStructure> chapters;
}

class BibleChapterCatalogEntry {
  const BibleChapterCatalogEntry({
    required this.bookId,
    required this.canonicalOrder,
    required this.bookName,
    required this.chapterNumber,
    required this.verseCount,
  });

  final String bookId;
  final int canonicalOrder;
  final String bookName;
  final int chapterNumber;
  final int verseCount;
}

class BibleChapterSection {
  const BibleChapterSection({
    required this.chapter,
    required this.verses,
  });

  final int chapter;
  final List<BibleSearchResult> verses;
}

class BibleWordOccurrence {
  const BibleWordOccurrence({
    required this.surfaceForm,
    required this.wordPosition,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.context,
  });

  final String surfaceForm;
  final int wordPosition;
  final String book;
  final int chapter;
  final int verse;
  final String context;
}

class BibleWordOccurrencePage {
  const BibleWordOccurrencePage({
    required this.word,
    required this.translation,
    required this.totalOccurrences,
    required this.totalVerses,
    required this.offset,
    required this.limit,
    required this.bookDistribution,
    required this.occurrences,
    required this.coverage,
  });

  final String word;
  final String translation;
  final int totalOccurrences;
  final int totalVerses;
  final int offset;
  final int limit;
  final Map<String, int> bookDistribution;
  final List<BibleWordOccurrence> occurrences;
  final String coverage;
}

class BiblePhraseOccurrence {
  const BiblePhraseOccurrence({
    required this.book,
    required this.chapter,
    required this.verse,
    required this.context,
    required this.countInVerse,
  });

  final String book;
  final int chapter;
  final int verse;
  final String context;
  final int countInVerse;
}

class BiblePhraseOccurrencePage {
  const BiblePhraseOccurrencePage({
    required this.phrase,
    required this.translation,
    required this.totalOccurrences,
    required this.totalVerses,
    required this.offset,
    required this.limit,
    required this.bookDistribution,
    required this.occurrences,
    required this.coverage,
  });

  final String phrase;
  final String translation;
  final int totalOccurrences;
  final int totalVerses;
  final int offset;
  final int limit;
  final Map<String, int> bookDistribution;
  final List<BiblePhraseOccurrence> occurrences;
  final String coverage;
}

class BibleReferenceNotFoundException implements Exception {
  const BibleReferenceNotFoundException(this.reference);

  final String reference;

  @override
  String toString() => 'Bible passage "$reference" is invalid or unavailable.';
}

class BibleSearchUnavailableException implements Exception {
  const BibleSearchUnavailableException(this.message);

  final String message;
}

class BibleSearchQueryException implements Exception {
  const BibleSearchQueryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class BibleSearchRepository {
  BibleSearchRepository(this._databaseService);

  final EdenDatabaseService _databaseService;
  Future<List<DatabaseTableInfo>>? _tableInfoFuture;
  Future<List<BibleLocation>>? _normalizedLocationsFuture;
  final Map<String?, Future<int>> _translationIdFutures =
      <String?, Future<int>>{};
  final Map<String?, Future<List<BibleVerse>>> _normalizedVerseFutures =
      <String?, Future<List<BibleVerse>>>{};

  Future<List<String>> availableTranslations() async {
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final rows = await database.rawQuery(
        'SELECT name FROM kjv_translation ORDER BY name ASC',
      );
      return rows
          .map((row) => '${row['name']}')
          .where((name) => name.isNotEmpty)
          .toList();
    }
    final rows = await database.query('translation',
        columns: ['name'], where: 'name IS NOT NULL', orderBy: 'name ASC');
    return rows
        .map((row) => '${row['name']}')
        .where((name) => name.isNotEmpty)
        .toList();
  }

  Future<List<BibleSearchResult>> search(String query,
      {int limit = 30,
      int offset = 0,
      String? translation,
      BibleSearchMode mode = BibleSearchMode.phrase}) async {
    if (query.trim().isEmpty || limit <= 0 || offset < 0) return const [];
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      if (translation != null &&
          translation.trim().isNotEmpty &&
          !_isCompactKjvTranslation(translation)) {
        throw const BibleSearchUnavailableException(
            'The selected translation cannot be verified in this database.');
      }
      return _searchCompact(
        database,
        query,
        limit,
        offset,
        mode,
      );
    }

    final tables = await _discoverTables(database);
    if (_hasNormalizedBibleSchema(tables)) {
      final parser = BibleReferenceParser(await _normalizedLocations(database));
      final reference = parser.parse(query);
      if (reference != null) {
        return _searchNormalizedReference(
            database, reference, limit, offset, translation);
      }
      if (parser.looksLikeReference(query)) {
        throw BibleReferenceNotFoundException(query.trim());
      }
      final extractedReferences =
          BibleReferenceParser.extractReferenceTexts(query);
      final multipleReferences = parser.parseAll(query);
      final invalidReference = extractedReferences
          .where((reference) => parser.parse(reference) == null)
          .firstOrNull;
      if (invalidReference != null) {
        throw BibleReferenceNotFoundException(invalidReference);
      }
      if (multipleReferences.length > 1) {
        return searchReferences(
          multipleReferences.map((reference) => reference.originalText!),
          limitPerReference: limit,
          translation: translation,
        );
      }
      if (mode == BibleSearchMode.word &&
          _hasTableColumns(tables, 'word_occurrence', const [
            'occurrence_id',
            'text_id',
            'normalized_word',
          ])) {
        final exactMatches = await _searchNormalizedWordOccurrences(
          database,
          query,
          limit,
          offset,
          translation,
        );
        if (exactMatches.isNotEmpty) return exactMatches;
      }
      final ftsRows =
          await _searchFts(database, query, limit, offset, translation, mode);
      if (ftsRows != null && ftsRows.isNotEmpty) return ftsRows;
      // A present FTS index can still be stale or have a different tokenizer
      // from the verse text. An empty FTS result must not be authoritative.
      if ((ftsRows == null || ftsRows.isEmpty) &&
          mode != BibleSearchMode.word) {
        final textRows = await _searchNormalizedText(
            database, query, limit, offset, translation, mode);
        if (textRows.isNotEmpty) return textRows;
      }
      return _searchApproximate(
        await _normalizedVerses(database, translation),
        query,
        mode,
        limit,
        offset,
      );
    }

    final table = _findVerseTable(tables);
    if (table == null) {
      throw const BibleSearchUnavailableException(
          'No compatible Bible verse table was found.');
    }
    final book =
        _findColumn(table.columns, const ['book', 'book_name', 'bookname']);
    final chapter = _findColumn(
        table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
    final verse = _findColumn(
        table.columns, const ['verse', 'verse_number', 'versenumber']);
    final text = _findColumn(
        table.columns, const ['text', 'verse_text', 'versetext', 'content']);
    final translationColumn = _findColumn(
        table.columns, const ['translation', 'translation_name', 'version']);
    if (book == null || chapter == null || verse == null || text == null) {
      throw const BibleSearchUnavailableException(
          'The Bible verse table is missing required columns.');
    }

    final parser =
        BibleReferenceParser(await _locations(database, table, book, chapter));
    final reference = parser.parse(query);
    if (reference == null && parser.looksLikeReference(query)) {
      throw BibleReferenceNotFoundException(query.trim());
    }
    final extractedReferences =
        BibleReferenceParser.extractReferenceTexts(query);
    final multipleReferences =
        reference == null ? parser.parseAll(query) : const <BibleReference>[];
    final invalidReference = reference == null
        ? extractedReferences
            .where((reference) => parser.parse(reference) == null)
            .firstOrNull
        : null;
    if (invalidReference != null) {
      throw BibleReferenceNotFoundException(invalidReference);
    }
    if (multipleReferences.length > 1) {
      return searchReferences(
        multipleReferences.map((reference) => reference.originalText!),
        limitPerReference: limit,
        translation: translation,
      );
    }
    if (reference != null && translation != null) {
      final translated = await _searchReference(
          database, reference, translation, limit, offset);
      if (translated != null) return translated;
    }
    final where = <String>[];
    final args = <Object?>[];
    if (reference != null) {
      where.add('${_quote(book)} = ? AND ${_quote(chapter)} = ?');
      args.addAll([reference.book, reference.chapter]);
      if (reference.startVerse != null) {
        where.add('${_quote(verse)} BETWEEN ? AND ?');
        args.addAll(
            [reference.startVerse, reference.endVerse ?? reference.startVerse]);
      }
      if (translation != null) {
        if (translationColumn == null) {
          throw const BibleSearchUnavailableException(
              'The selected translation cannot be verified in this database.');
        }
        where.add('LOWER(${_quote(translationColumn)}) = LOWER(?)');
        args.add(translation);
      }
    } else {
      final ftsRows =
          await _searchFts(database, query, limit, offset, translation, mode);
      if (ftsRows != null && ftsRows.isNotEmpty) return ftsRows;
      final terms = _searchTerms(query, mode: mode);
      if (terms.isEmpty) return const [];
      final textConditions =
          List.filled(terms.length, '${_quote(text)} LIKE ?').join(' OR ');
      where.add('($textConditions)');
      args.addAll(terms.map((term) => '%$term%'));
      if (translation != null) {
        if (translationColumn == null) {
          throw const BibleSearchUnavailableException(
              'The selected translation cannot be verified in this database.');
        }
        where.add('LOWER(${_quote(translationColumn)}) = LOWER(?)');
        args.add(translation);
      }
    }
    final whereSql = where.join(' AND ');
    if (reference == null && mode == BibleSearchMode.word) {
      final candidates = await database.query(
        table.name,
        columns: [book, chapter, verse, text],
        where: whereSql,
        whereArgs: args,
        orderBy: '${_quote(book)}, ${_quote(chapter)}, ${_quote(verse)}',
      );
      final terms = _searchTerms(query, mode: mode);
      final exactMatches = candidates.where((row) {
        final verseTerms = _tokenize('${row[text]}').toSet();
        return terms.any(verseTerms.contains);
      }).toList();
      if (exactMatches.isNotEmpty) {
        final page = exactMatches.skip(offset).take(limit);
        return page.map((row) {
          final verseText = '${row[text]}';
          final verseTerms = _tokenize(verseText).toSet();
          return BibleSearchResult(
            verse: BibleVerse(
              book: '${row[book]}',
              chapter: int.tryParse('${row[chapter]}') ?? 0,
              verse: int.tryParse('${row[verse]}') ?? 0,
              text: verseText,
            ),
            total: exactMatches.length,
            matchedTerms: terms.where(verseTerms.contains).toList(),
          );
        }).toList();
      }
    }
    final count = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM ${_quote(table.name)} WHERE $whereSql',
            args)) ??
        0;
    final rows = await database.query(table.name,
        columns: [book, chapter, verse, text],
        where: whereSql,
        whereArgs: args,
        orderBy: '${_quote(book)}, ${_quote(chapter)}, ${_quote(verse)}',
        limit: limit,
        offset: offset);
    final results = rows
        .map((row) => BibleSearchResult(
            verse: BibleVerse(
                book: '${row[book]}',
                chapter: int.tryParse('${row[chapter]}') ?? 0,
                verse: int.tryParse('${row[verse]}') ?? 0,
                text: '${row[text]}'),
            total: count))
        .toList();
    if (results.isNotEmpty || reference != null) return results;

    final fuzzyWhere = translation == null || translationColumn == null
        ? null
        : 'LOWER(${_quote(translationColumn)}) = LOWER(?)';
    final fuzzyRows = await database.query(
      table.name,
      columns: [book, chapter, verse, text],
      where: fuzzyWhere,
      whereArgs: fuzzyWhere == null ? null : [translation],
      orderBy: '${_quote(book)}, ${_quote(chapter)}, ${_quote(verse)}',
    );
    return _searchApproximate(
      fuzzyRows
          .map((row) => BibleVerse(
                book: '${row[book]}',
                chapter: int.tryParse('${row[chapter]}') ?? 0,
                verse: int.tryParse('${row[verse]}') ?? 0,
                text: '${row[text]}',
              ))
          .toList(),
      query,
      mode,
      limit,
      offset,
    );
  }

  Future<List<BibleSearchResult>> searchReferences(
    Iterable<String> references, {
    int limitPerReference = 12,
    String? translation,
  }) async {
    final requested = references.toList();
    if (requested.isEmpty) return const [];
    if (requested.length > 8) {
      throw const BibleSearchQueryException(
          'A single retrieval can contain at most eight Bible references.');
    }
    if (limitPerReference <= 0) {
      throw const BibleSearchQueryException(
          'The passage result limit must be greater than zero.');
    }

    final merged = <String, BibleSearchResult>{};
    for (final reference in requested) {
      final results = await search(
        reference,
        limit: limitPerReference,
        translation: translation,
      );
      if (results.isEmpty) {
        throw BibleReferenceNotFoundException(reference);
      }
      for (final result in results) {
        final key =
            '${result.verse.book}:${result.verse.chapter}:${result.verse.verse}';
        final path = 'passage:${reference.trim()}';
        final existing = merged[key];
        if (existing == null) {
          merged[key] = BibleSearchResult(
            verse: result.verse,
            total: result.total,
            isApproximate: result.isApproximate,
            matchedTerms: result.matchedTerms,
            retrievalPaths: [...result.retrievalPaths, path],
            occurrenceCount: result.occurrenceCount,
          );
        } else {
          merged[key] = BibleSearchResult(
            verse: existing.verse,
            total:
                existing.total > result.total ? existing.total : result.total,
            isApproximate: existing.isApproximate && result.isApproximate,
            matchedTerms: {
              ...existing.matchedTerms,
              ...result.matchedTerms,
            }.toList(),
            retrievalPaths: {
              ...existing.retrievalPaths,
              path,
              ...result.retrievalPaths,
            }.toList(),
            occurrenceCount: [
              existing.occurrenceCount ?? 0,
              result.occurrenceCount ?? 0,
            ].reduce((left, right) => left > right ? left : right),
          );
        }
      }
    }
    return merged.values.toList();
  }

  Future<List<BibleSearchResult>> searchBook(
    String requestedBook, {
    int limit = 100,
    int offset = 0,
    String? translation,
  }) async {
    if (limit <= 0 || limit > 500 || offset < 0) {
      throw const BibleSearchQueryException(
          'Book retrieval requires a page size from 1 to 500 and a non-negative offset.');
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final parser = BibleReferenceParser(await _compactLocations(database));
      String? resolvedBook;
      for (final location in await _compactLocations(database)) {
        if (location.book.toLowerCase() == requestedBook.toLowerCase() ||
            parser.parse('${location.book} 1')?.book ==
                parser.parse('$requestedBook 1')?.book) {
          resolvedBook = location.book;
          break;
        }
      }
      resolvedBook ??= parser.parse('$requestedBook 1')?.book;
      if (resolvedBook == null) {
        throw BibleReferenceNotFoundException(requestedBook);
      }
      final total = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM kjv_verse WHERE book_name = ?',
            [resolvedBook],
          )) ??
          0;
      if (total == 0) throw BibleReferenceNotFoundException(requestedBook);
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse WHERE book_name = ? '
        'ORDER BY chapter_number, verse_number LIMIT ? OFFSET ?',
        [resolvedBook, limit, offset],
      );
      return rows
          .map((row) => BibleSearchResult(
                verse: BibleVerse(
                  book: '${row['book_name']}',
                  chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                  verse: int.tryParse('${row['verse_number']}') ?? 0,
                  text: '${row['verse_text']}',
                ),
                total: total,
                retrievalPaths: ['book:$resolvedBook'],
              ))
          .toList();
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables)) {
      throw const BibleSearchUnavailableException(
          'Paged whole-book retrieval is not supported by this database schema.');
    }
    final locations = await _normalizedLocations(database);
    final parser = BibleReferenceParser(locations);
    final firstChapter = locations
        .where((location) => location.book == requestedBook)
        .firstOrNull;
    final reference = parser.parse(
      firstChapter == null
          ? '$requestedBook 1'
          : '$requestedBook ${firstChapter.chapter}',
    );
    if (reference == null) {
      throw BibleReferenceNotFoundException(requestedBook);
    }
    final translationId = await _translationId(database, translation);
    final verseCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'JOIN bible_text bt ON bt.verse_id = v.verse_id '
          'WHERE b.name = ? AND bt.translation_id = ?',
          [reference.book, translationId],
        )) ??
        0;
    final databaseVerseCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'WHERE b.name = ?',
          [reference.book],
        )) ??
        0;
    if (verseCount == 0 || verseCount != databaseVerseCount) {
      throw BibleReferenceNotFoundException(requestedBook);
    }
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE b.name = ? AND bt.translation_id = ? '
      'ORDER BY c.chapter_number, v.verse_number LIMIT ? OFFSET ?',
      [reference.book, translationId, limit, offset],
    );
    return rows
        .map((row) => BibleSearchResult(
              verse: BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: verseCount,
              retrievalPaths: ['book:${reference.book}'],
            ))
        .toList();
  }

  Future<BibleBookSearchSample> searchBookSample(
    String requestedBook, {
    int sampleSize = 16,
    String? translation,
  }) async {
    if (sampleSize <= 0 || sampleSize > 40) {
      throw const BibleSearchQueryException(
          'Book sampling requires a sample size from 1 to 40 verses.');
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final parser = BibleReferenceParser(await _compactLocations(database));
      final parsed = parser.parse('$requestedBook 1');
      if (parsed == null) throw BibleReferenceNotFoundException(requestedBook);
      final totalRows = await database.rawQuery(
        'SELECT COUNT(*) AS total FROM kjv_verse WHERE book_name = ?',
        [parsed.book],
      );
      final totalVerses = int.tryParse('${totalRows.first['total']}') ?? 0;
      if (totalVerses == 0) {
        throw BibleReferenceNotFoundException(requestedBook);
      }
      final totalChaptersRow = await database.rawQuery(
        'SELECT COUNT(DISTINCT chapter_number) AS total '
        'FROM kjv_verse WHERE book_name = ?',
        [parsed.book],
      );
      final totalChapters =
          int.tryParse('${totalChaptersRow.first['total']}') ?? 0;
      final count = totalVerses < sampleSize ? totalVerses : sampleSize;
      final offsets = count == 1
          ? [(totalVerses - 1) ~/ 2]
          : List.generate(
              count,
              (index) => ((index * (totalVerses - 1)) / (count - 1)).round(),
            );
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE book_name = ? '
        'ORDER BY chapter_number, verse_number',
        [parsed.book],
      );
      final verses = offsets
          .map((offset) => rows[offset])
          .map((row) => BibleSearchResult(
                verse: BibleVerse(
                  book: '${row['book_name']}',
                  chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                  verse: int.tryParse('${row['verse_number']}') ?? 0,
                  text: '${row['verse_text']}',
                ),
                total: totalVerses,
                retrievalPaths: ['book-sample:${parsed.book}'],
              ))
          .toList();
      return BibleBookSearchSample(
        book: parsed.book,
        totalVerses: totalVerses,
        totalChapters: totalChapters,
        verses: verses,
      );
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables)) {
      throw const BibleSearchUnavailableException(
          'Book sampling is not supported by this database schema.');
    }
    final locations = await _normalizedLocations(database);
    final parser = BibleReferenceParser(locations);
    final firstChapter = locations
        .where((location) => location.book == requestedBook)
        .firstOrNull;
    final reference = parser.parse(
      firstChapter == null
          ? '$requestedBook 1'
          : '${firstChapter.book} ${firstChapter.chapter}',
    );
    if (reference == null) {
      throw BibleReferenceNotFoundException(requestedBook);
    }

    final translationId = await _translationId(database, translation);
    final totalVerses = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'JOIN bible_text bt ON bt.verse_id = v.verse_id '
          'WHERE b.name = ? AND bt.translation_id = ?',
          [reference.book, translationId],
        )) ??
        0;
    final databaseVerseCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'WHERE b.name = ?',
          [reference.book],
        )) ??
        0;
    if (totalVerses == 0 || totalVerses != databaseVerseCount) {
      throw BibleReferenceNotFoundException(requestedBook);
    }
    final totalChapters = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT c.chapter_id) '
          'FROM chapter c JOIN book b ON b.book_id = c.book_id '
          'WHERE b.name = ?',
          [reference.book],
        )) ??
        0;
    final count = totalVerses < sampleSize ? totalVerses : sampleSize;
    final offsets = count == 1
        ? [(totalVerses - 1) ~/ 2]
        : List.generate(
            count,
            (index) => ((index * (totalVerses - 1)) / (count - 1)).round(),
          );
    final offsetRows = List.filled(offsets.length, '(?)').join(', ');
    final rows = await database.rawQuery(
      'WITH sample_offsets(offset_value) AS (VALUES $offsetRows), '
      'ordered_verses AS ('
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text, '
      'ROW_NUMBER() OVER (ORDER BY c.chapter_number, v.verse_number) - 1 '
      'AS verse_offset '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE b.name = ? AND bt.translation_id = ?'
      ') '
      'SELECT book_name, chapter_number, verse_number, text, verse_offset '
      'FROM ordered_verses '
      'WHERE verse_offset IN (SELECT offset_value FROM sample_offsets) '
      'ORDER BY verse_offset',
      [...offsets, reference.book, translationId],
    );
    final verses = rows
        .map((row) => BibleSearchResult(
              verse: BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: totalVerses,
              retrievalPaths: ['book-sample:${reference.book}'],
            ))
        .toList();
    return BibleBookSearchSample(
      book: reference.book,
      totalVerses: totalVerses,
      totalChapters: totalChapters,
      verses: verses,
    );
  }

  Future<BibleChapterRangeSearchSample> searchChapterRangeSample(
    String requestedBook, {
    required int startChapter,
    required int endChapter,
    int sampleSize = 16,
    String? translation,
  }) async {
    if (startChapter <= 0 ||
        endChapter < startChapter ||
        sampleSize <= 0 ||
        sampleSize > 40) {
      throw const BibleSearchQueryException(
        'Chapter-range sampling requires a valid chapter range and a sample '
        'size from 1 to 40 verses.',
      );
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final parser = BibleReferenceParser(await _compactLocations(database));
      final parsed = parser.parse('$requestedBook $startChapter');
      if (parsed == null) {
        throw BibleReferenceNotFoundException(
          '$requestedBook $startChapter-$endChapter',
        );
      }
      final chapterRows = await database.rawQuery(
        'SELECT chapter_number, COUNT(*) AS verse_count '
        'FROM kjv_verse WHERE book_name = ? '
        'AND chapter_number BETWEEN ? AND ? '
        'GROUP BY chapter_number ORDER BY chapter_number',
        [parsed.book, startChapter, endChapter],
      );
      final chapters = chapterRows
          .map((row) => int.tryParse('${row['chapter_number']}') ?? 0)
          .toList();
      if (chapters.length != endChapter - startChapter + 1) {
        throw BibleReferenceNotFoundException(
          '${parsed.book} $startChapter-$endChapter',
        );
      }
      final totalRow = await database.rawQuery(
        'SELECT COUNT(*) AS total FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number BETWEEN ? AND ?',
        [parsed.book, startChapter, endChapter],
      );
      final totalVerses = int.tryParse('${totalRow.first['total']}') ?? 0;
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number BETWEEN ? AND ? '
        'ORDER BY chapter_number, verse_number',
        [parsed.book, startChapter, endChapter],
      );
      final targetCount = totalVerses < sampleSize ? totalVerses : sampleSize;
      final offsets = targetCount <= 0
          ? const <int>[]
          : targetCount == 1
              ? [(rows.length - 1) ~/ 2]
              : List.generate(
                  targetCount,
                  (index) =>
                      ((index * (rows.length - 1)) / (targetCount - 1)).round(),
                );
      final verses = offsets
          .map((offset) => rows[offset])
          .map((row) => BibleSearchResult(
                verse: BibleVerse(
                  book: '${row['book_name']}',
                  chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                  verse: int.tryParse('${row['verse_number']}') ?? 0,
                  text: '${row['verse_text']}',
                ),
                total: totalVerses,
                retrievalPaths: [
                  'chapter-range:${parsed.book} $startChapter-$endChapter',
                ],
              ))
          .toList();
      return BibleChapterRangeSearchSample(
        book: parsed.book,
        startChapter: startChapter,
        endChapter: endChapter,
        totalVerses: totalVerses,
        totalChapters: chapters.length,
        sampledChapters:
            verses.map((result) => result.verse.chapter).toSet().toList(),
        verses: verses,
      );
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables)) {
      throw const BibleSearchUnavailableException(
        'Chapter-range sampling is not supported by this database schema.',
      );
    }
    final locations = await _normalizedLocations(database);
    final parser = BibleReferenceParser(locations);
    final reference = parser.parse('$requestedBook $startChapter');
    if (reference == null) {
      throw BibleReferenceNotFoundException(
        '$requestedBook $startChapter-$endChapter',
      );
    }
    final bookChapters = locations
        .where((location) =>
            location.book == reference.book &&
            location.chapter >= startChapter &&
            location.chapter <= endChapter)
        .map((location) => location.chapter)
        .toList();
    if (bookChapters.length != endChapter - startChapter + 1) {
      throw BibleReferenceNotFoundException(
        '${reference.book} $startChapter-$endChapter',
      );
    }

    final translationId = await _translationId(database, translation);
    final chapterRows = await database.rawQuery(
      'SELECT c.chapter_number, COUNT(DISTINCT v.verse_id) AS verse_count '
      'FROM chapter c '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN verse v ON v.chapter_id = c.chapter_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE b.name = ? AND c.chapter_number BETWEEN ? AND ? '
      'AND bt.translation_id = ? '
      'GROUP BY c.chapter_number ORDER BY c.chapter_number',
      [reference.book, startChapter, endChapter, translationId],
    );
    final chapterVerseCounts = <int, int>{
      for (final row in chapterRows)
        int.tryParse('${row['chapter_number']}') ?? 0:
            int.tryParse('${row['verse_count']}') ?? 0,
    };
    if (chapterVerseCounts.length != bookChapters.length ||
        chapterVerseCounts.values.any((count) => count <= 0)) {
      throw BibleReferenceNotFoundException(
        '${reference.book} $startChapter-$endChapter',
      );
    }
    final totalVerses =
        chapterVerseCounts.values.fold<int>(0, (total, count) => total + count);
    final databaseVerseCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'WHERE b.name = ? AND c.chapter_number BETWEEN ? AND ?',
          [reference.book, startChapter, endChapter],
        )) ??
        0;
    if (totalVerses != databaseVerseCount) {
      throw BibleReferenceNotFoundException(
        '${reference.book} $startChapter-$endChapter',
      );
    }
    final targetCount = totalVerses < sampleSize ? totalVerses : sampleSize;
    final chapters = chapterVerseCounts.keys.toList()..sort();
    final selectedChapters = chapters.length <= targetCount
        ? chapters
        : targetCount == 1
            ? [chapters[chapters.length ~/ 2]]
            : List.generate(
                targetCount,
                (index) => chapters[
                    ((index * (chapters.length - 1)) / (targetCount - 1))
                        .round()],
              );
    final allocation = <int, int>{
      for (final chapter in selectedChapters) chapter: 1,
    };
    var remaining = targetCount - selectedChapters.length;
    while (remaining > 0) {
      for (final chapter in selectedChapters) {
        if (remaining == 0) break;
        if (allocation[chapter]! >= chapterVerseCounts[chapter]!) continue;
        allocation[chapter] = allocation[chapter]! + 1;
        remaining--;
      }
    }
    final requestedPositions = <(int, int)>[];
    for (final chapter in selectedChapters) {
      final verseCount = chapterVerseCounts[chapter]!;
      final count = allocation[chapter]!;
      for (var index = 0; index < count; index++) {
        final verseNumber = count == 1
            ? (verseCount + 1) ~/ 2
            : (index * (verseCount - 1) / (count - 1)).round() + 1;
        requestedPositions.add((chapter, verseNumber));
      }
    }
    final valueRows =
        List.filled(requestedPositions.length, '(?, ?)').join(', ');
    final rows = await database.rawQuery(
      'WITH requested(chapter_number, verse_number) AS (VALUES $valueRows) '
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM requested r '
      'JOIN book b ON b.name = ? '
      'JOIN chapter c ON c.book_id = b.book_id '
      'AND c.chapter_number = r.chapter_number '
      'JOIN verse v ON v.chapter_id = c.chapter_id '
      'AND v.verse_number = r.verse_number '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'AND bt.translation_id = ? '
      'ORDER BY c.chapter_number, v.verse_number',
      [
        for (final position in requestedPositions) ...[
          position.$1,
          position.$2
        ],
        reference.book,
        translationId,
      ],
    );
    final verses = rows
        .map((row) => BibleSearchResult(
              verse: BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: totalVerses,
              retrievalPaths: [
                'chapter-range:${reference.book} $startChapter-$endChapter',
              ],
            ))
        .toList();
    return BibleChapterRangeSearchSample(
      book: reference.book,
      startChapter: startChapter,
      endChapter: endChapter,
      totalVerses: totalVerses,
      totalChapters: chapters.length,
      sampledChapters:
          verses.map((result) => result.verse.chapter).toSet().toList(),
      verses: verses,
    );
  }

  Future<BibleBookStructure> searchBookStructure(
    String requestedBook, {
    String? translation,
  }) async {
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final parser = BibleReferenceParser(await _compactLocations(database));
      final parsed = parser.parse('$requestedBook 1');
      if (parsed == null) {
        throw BibleReferenceNotFoundException(requestedBook);
      }
      final rows = await database.rawQuery(
        'SELECT chapter_number, COUNT(*) AS verse_count '
        'FROM kjv_verse WHERE book_name = ? '
        'GROUP BY chapter_number ORDER BY chapter_number',
        [parsed.book],
      );
      if (rows.isEmpty) {
        throw BibleReferenceNotFoundException(requestedBook);
      }
      final chapters = rows
          .map((row) => BibleChapterStructure(
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verseCount: int.tryParse('${row['verse_count']}') ?? 0,
              ))
          .toList();
      final totalVerses =
          chapters.fold<int>(0, (total, item) => total + item.verseCount);
      return BibleBookStructure(
        book: parsed.book,
        totalChapters: chapters.length,
        totalVerses: totalVerses,
        chapters: chapters,
      );
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables)) {
      throw const BibleSearchUnavailableException(
        'Book structure retrieval is not supported by this database schema.',
      );
    }
    final locations = await _normalizedLocations(database);
    final parser = BibleReferenceParser(locations);
    final reference = parser.parse('$requestedBook 1');
    if (reference == null) {
      throw BibleReferenceNotFoundException(requestedBook);
    }
    final translationId = await _translationId(database, translation);
    final rows = await database.rawQuery(
      'SELECT c.chapter_number, COUNT(DISTINCT v.verse_id) AS verse_count '
      'FROM chapter c '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN verse v ON v.chapter_id = c.chapter_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE b.name = ? AND bt.translation_id = ? '
      'GROUP BY c.chapter_number '
      'ORDER BY c.chapter_number',
      [reference.book, translationId],
    );
    if (rows.isEmpty) {
      throw BibleReferenceNotFoundException(requestedBook);
    }
    final chapters = [
      for (final row in rows)
        BibleChapterStructure(
          chapter: int.tryParse('${row['chapter_number']}') ?? 0,
          verseCount: int.tryParse('${row['verse_count']}') ?? 0,
        ),
    ];
    if (chapters
        .any((chapter) => chapter.chapter < 1 || chapter.verseCount < 1)) {
      throw BibleReferenceNotFoundException(requestedBook);
    }
    final totalVerses =
        chapters.fold<int>(0, (total, chapter) => total + chapter.verseCount);
    return BibleBookStructure(
      book: reference.book,
      totalChapters: chapters.length,
      totalVerses: totalVerses,
      chapters: chapters,
    );
  }

  Future<List<BibleChapterCatalogEntry>> loadCompleteChapterCatalog({
    String? translation,
  }) async {
    final database = await _databaseService.open();
    late final List<Map<String, Object?>> rows;
    if (await _hasCompactKjvSchema(database)) {
      rows = await database.rawQuery(
        'SELECT CAST(book_number AS TEXT) AS book_id, '
        'book_number AS canonical_order, book_name, chapter_number, '
        'COUNT(*) AS verse_count '
        'FROM kjv_verse '
        'GROUP BY book_number, book_name, chapter_number '
        'ORDER BY book_number, chapter_number',
      );
    } else {
      final tables = await _discoverTables(database);
      if (!_hasNormalizedBibleSchema(tables)) {
        throw const BibleSearchUnavailableException(
          'Complete Bible chapter structure is not supported by this database.',
        );
      }
      final translationId = await _translationId(database, translation);
      rows = await database.rawQuery(
        'SELECT CAST(b.book_id AS TEXT) AS book_id, '
        'b.canonical_order, b.name AS book_name, c.chapter_number, '
        'COUNT(DISTINCT v.verse_id) AS verse_count '
        'FROM chapter c '
        'JOIN book b ON b.book_id = c.book_id '
        'JOIN verse v ON v.chapter_id = c.chapter_id '
        'JOIN bible_text bt ON bt.verse_id = v.verse_id '
        'WHERE bt.translation_id = ? '
        'GROUP BY b.book_id, b.canonical_order, b.name, c.chapter_id, '
        'c.chapter_number '
        'ORDER BY b.canonical_order, c.chapter_number',
        [translationId],
      );
    }

    final catalog = rows.map((row) {
      final entry = BibleChapterCatalogEntry(
        bookId: '${row['book_id'] ?? ''}',
        canonicalOrder:
            int.tryParse('${row['canonical_order'] ?? ''}') ?? 0,
        bookName: '${row['book_name'] ?? ''}',
        chapterNumber:
            int.tryParse('${row['chapter_number'] ?? ''}') ?? 0,
        verseCount: int.tryParse('${row['verse_count'] ?? ''}') ?? 0,
      );
      if (entry.bookId.isEmpty ||
          entry.canonicalOrder < 0 ||
          entry.bookName.isEmpty ||
          entry.chapterNumber < 1 ||
          entry.verseCount < 1) {
        throw const BibleSearchUnavailableException(
          'The Bible chapter catalog contains an invalid book or chapter.',
        );
      }
      return entry;
    }).toList(growable: false);
    if (catalog.isEmpty) {
      throw const BibleSearchUnavailableException(
        'The Bible chapter catalog is empty.',
      );
    }
    return catalog;
  }

  Future<List<BibleChapterSection>> searchChapterSections(
    String requestedBook, {
    required int startChapter,
    required int endChapter,
    int versesPerChapter = 8,
    int? maxSections,
    String? translation,
  }) async {
    if (startChapter < 1 ||
        endChapter < startChapter ||
        versesPerChapter < 1 ||
        versesPerChapter > 40 ||
        (maxSections != null && maxSections < 1)) {
      throw const BibleSearchQueryException(
        'Chapter sections require a valid range and 1–40 verses per chapter.',
      );
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final structure =
          await searchBookStructure(requestedBook, translation: translation);
      final available = structure.chapters
          .where((chapter) =>
              chapter.chapter >= startChapter && chapter.chapter <= endChapter)
          .toList();
      final sectionCount =
          maxSections == null || maxSections >= available.length
              ? available.length
              : maxSections;
      final selectedIndexes = sectionCount == available.length
          ? List.generate(available.length, (index) => index)
          : sectionCount == 1
              ? [(available.length - 1) ~/ 2]
              : List.generate(
                  sectionCount,
                  (index) =>
                      ((index * (available.length - 1)) / (sectionCount - 1))
                          .round(),
                );
      final chapters = [
        for (final index in selectedIndexes) available[index],
      ];
      final sections = <BibleChapterSection>[];
      for (final chapter in chapters) {
        final rows = await database.rawQuery(
          'SELECT book_name, chapter_number, verse_number, verse_text '
          'FROM kjv_verse '
          'WHERE book_name = ? AND chapter_number = ? '
          'ORDER BY verse_number ASC LIMIT ?',
          [structure.book, chapter.chapter, versesPerChapter],
        );
        sections.add(BibleChapterSection(
          chapter: chapter.chapter,
          verses: rows
              .map((row) => BibleSearchResult(
                    verse: BibleVerse(
                      book: '${row['book_name']}',
                      chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                      verse: int.tryParse('${row['verse_number']}') ?? 0,
                      text: '${row['verse_text']}',
                    ),
                    total: chapter.verseCount,
                    retrievalPaths: [
                      'chapter-section:${structure.book} ${chapter.chapter}',
                    ],
                  ))
              .toList(),
        ));
      }
      return sections;
    }
    final structure = await searchBookStructure(
      requestedBook,
      translation: translation,
    );
    final available = structure.chapters
        .where((chapter) =>
            chapter.chapter >= startChapter && chapter.chapter <= endChapter)
        .toList();
    if (available.isEmpty) {
      throw BibleReferenceNotFoundException(
        '${structure.book} $startChapter-$endChapter',
      );
    }
    final sectionCount = maxSections == null || maxSections >= available.length
        ? available.length
        : maxSections;
    final selectedIndexes = sectionCount == available.length
        ? List.generate(available.length, (index) => index)
        : sectionCount == 1
            ? [(available.length - 1) ~/ 2]
            : List.generate(
                sectionCount,
                (index) =>
                    ((index * (available.length - 1)) / (sectionCount - 1))
                        .round(),
              );
    final selected = [
      for (final index in selectedIndexes) available[index],
    ];
    final translationId = await _translationId(database, translation);
    final sections = <BibleChapterSection>[];
    for (final chapter in selected) {
      final count = chapter.verseCount < versesPerChapter
          ? chapter.verseCount
          : versesPerChapter;
      final offsets = count == 1
          ? [(chapter.verseCount - 1) ~/ 2]
          : List.generate(
              count,
              (index) =>
                  ((index * (chapter.verseCount - 1)) / (count - 1)).round(),
            );
      final offsetRows = List.filled(offsets.length, '(?)').join(', ');
      final rows = await database.rawQuery(
        'WITH sample_offsets(offset_value) AS (VALUES $offsetRows), '
        'ordered_verses AS ('
        'SELECT c.chapter_number, v.verse_number, bt.text, '
        'ROW_NUMBER() OVER (ORDER BY v.verse_number) - 1 AS verse_offset '
        'FROM chapter c '
        'JOIN book b ON b.book_id = c.book_id '
        'JOIN verse v ON v.chapter_id = c.chapter_id '
        'JOIN bible_text bt ON bt.verse_id = v.verse_id '
        'WHERE b.name = ? AND c.chapter_number = ? '
        'AND bt.translation_id = ?'
        ') '
        'SELECT chapter_number, verse_number, text '
        'FROM ordered_verses '
        'WHERE verse_offset IN (SELECT offset_value FROM sample_offsets) '
        'ORDER BY verse_offset',
        [...offsets, structure.book, chapter.chapter, translationId],
      );
      sections.add(BibleChapterSection(
        chapter: chapter.chapter,
        verses: [
          for (final row in rows)
            BibleSearchResult(
              verse: BibleVerse(
                book: structure.book,
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: chapter.verseCount,
              retrievalPaths: [
                'chapter-section:${structure.book} ${chapter.chapter}',
              ],
            ),
        ],
      ));
    }
    return sections;
  }

  Future<List<BibleSearchResult>> searchPassageContext(
    String reference, {
    int before = 2,
    int after = 2,
    int limit = 20,
    String? translation,
  }) async {
    if (before < 0 ||
        after < 0 ||
        before > 20 ||
        after > 20 ||
        limit <= 0 ||
        limit > 100) {
      throw const BibleSearchQueryException(
          'Passage context must use a 0–20 verse window and a result limit from 1 to 100.');
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final parser = BibleReferenceParser(await _compactLocations(database));
      final parsed = parser.parse(reference);
      if (parsed == null) {
        throw BibleReferenceNotFoundException(reference);
      }
      if (parsed.startVerse == null) {
        return search(reference, limit: limit, translation: translation);
      }
      final start = parsed.startVerse!;
      final end = parsed.endVerse ?? start;
      final contextStart = start - before < 1 ? 1 : start - before;
      final contextEnd = end + after;
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number = ? '
        'AND verse_number BETWEEN ? AND ? '
        'ORDER BY verse_number ASC LIMIT ?',
        [parsed.book, parsed.chapter, contextStart, contextEnd, limit],
      );
      return rows.map((row) {
        final verse = int.tryParse('${row['verse_number']}') ?? 0;
        return BibleSearchResult(
          verse: BibleVerse(
            book: '${row['book_name']}',
            chapter: int.tryParse('${row['chapter_number']}') ?? parsed.chapter,
            verse: verse,
            text: '${row['verse_text']}',
          ),
          total: rows.length,
          retrievalPaths: [
            verse >= start && verse <= end
                ? 'passage:$reference'
                : 'context:$reference',
          ],
        );
      }).toList();
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables)) {
      throw const BibleSearchUnavailableException(
          'Context-window retrieval is not supported by this database schema.');
    }
    final parser = BibleReferenceParser(await _normalizedLocations(database));
    final parsed = parser.parse(reference);
    if (parsed == null) {
      throw BibleReferenceNotFoundException(reference);
    }
    if (parsed.startVerse == null) {
      return search(reference, limit: limit, translation: translation);
    }

    final translationId = await _translationId(database, translation);
    final basePassage = await _searchNormalizedReference(
      database,
      parsed,
      100,
      0,
      translation,
    );
    if (basePassage.length > limit) {
      throw const BibleSearchQueryException(
          'The requested passage is larger than the context result limit.');
    }
    final startVerse = parsed.startVerse!;
    final endVerse = parsed.endVerse ?? startVerse;
    final beforeRows = before == 0
        ? const <Map<String, Object?>>[]
        : await database.rawQuery(
            'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
            'FROM verse v '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'JOIN bible_text bt ON bt.verse_id = v.verse_id '
            'WHERE b.book_id = (SELECT book_id FROM book WHERE name = ?) '
            'AND bt.translation_id = ? '
            'AND (c.chapter_number < ? OR '
            '(c.chapter_number = ? AND v.verse_number < ?)) '
            'ORDER BY c.chapter_number DESC, v.verse_number DESC LIMIT ?',
            [
              parsed.book,
              translationId,
              parsed.chapter,
              parsed.chapter,
              startVerse,
              before,
            ],
          );
    final afterRows = after == 0
        ? const <Map<String, Object?>>[]
        : await database.rawQuery(
            'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
            'FROM verse v '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'JOIN bible_text bt ON bt.verse_id = v.verse_id '
            'WHERE b.book_id = (SELECT book_id FROM book WHERE name = ?) '
            'AND bt.translation_id = ? '
            'AND (c.chapter_number > ? OR '
            '(c.chapter_number = ? AND v.verse_number > ?)) '
            'ORDER BY c.chapter_number, v.verse_number LIMIT ?',
            [
              parsed.book,
              translationId,
              parsed.chapter,
              parsed.chapter,
              endVerse,
              after,
            ],
          );

    final beforeResults = beforeRows.reversed.map(
      (row) => _contextSearchResult(row, reference),
    );
    final afterResults = afterRows.map(
      (row) => _contextSearchResult(row, reference),
    );
    final results = <BibleSearchResult>[
      ...beforeResults,
      ...basePassage,
      ...afterResults,
    ];
    if (results.length > limit) {
      final excess = results.length - limit;
      final removeBefore =
          excess < beforeResults.length ? excess : beforeResults.length;
      results.removeRange(0, removeBefore);
      if (results.length > limit) {
        results.removeRange(limit, results.length);
      }
    }
    return results;
  }

  Future<BibleWordOccurrencePage> searchWordOccurrences(
    String word, {
    int limit = 100,
    int offset = 0,
    String? translation,
  }) async {
    if (limit <= 0 || limit > 500 || offset < 0) {
      throw const BibleSearchQueryException(
          'Occurrence retrieval requires a page size from 1 to 500 and a non-negative offset.');
    }
    final terms = _tokenize(word);
    if (terms.length != 1) {
      throw const BibleSearchQueryException(
          'Exact English occurrence lookup requires one word.');
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final normalizedWord = terms.single.toLowerCase();
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'ORDER BY book_number, chapter_number, verse_number',
      );
      final occurrences = <BibleWordOccurrence>[];
      final distribution = <String, int>{};
      var distinctVerses = 0;
      var totalOccurrences = 0;
      for (final row in rows) {
        final text = '${row['verse_text']}';
        final words = _tokenize(text);
        final matchingPositions = <int>[];
        for (var index = 0; index < words.length; index++) {
          if (words[index] == normalizedWord) matchingPositions.add(index + 1);
        }
        if (matchingPositions.isEmpty) continue;
        distinctVerses++;
        totalOccurrences += matchingPositions.length;
        final book = '${row['book_name']}';
        distribution.update(
          book,
          (count) => count + matchingPositions.length,
          ifAbsent: () => matchingPositions.length,
        );
        for (var index = 0; index < matchingPositions.length; index++) {
          occurrences.add(BibleWordOccurrence(
            surfaceForm: normalizedWord,
            wordPosition: matchingPositions[index],
            book: book,
            chapter: int.tryParse('${row['chapter_number']}') ?? 0,
            verse: int.tryParse('${row['verse_number']}') ?? 0,
            context: text,
          ));
        }
      }
      final pageOccurrences = occurrences.skip(offset).take(limit).toList();
      return BibleWordOccurrencePage(
        word: normalizedWord,
        translation: 'KJV',
        totalOccurrences: totalOccurrences,
        totalVerses: distinctVerses,
        offset: offset,
        limit: limit,
        bookDistribution: distribution,
        occurrences: pageOccurrences,
        coverage:
            'Exact case-insensitive words derived from stored KJV verse text; this is not independently certified word-occurrence data.',
      );
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables) ||
        !_hasTableColumns(tables, 'word_occurrence', const [
          'occurrence_id',
          'text_id',
          'normalized_word',
          'surface_form',
          'word_position',
        ])) {
      throw const BibleSearchUnavailableException(
          'This database does not provide indexed English word occurrences.');
    }
    final translationId = await _translationId(database, translation);
    final translationRows = await database.query(
      'translation',
      columns: ['name'],
      where: 'translation_id = ?',
      whereArgs: [translationId],
      limit: 1,
    );
    if (translationRows.isEmpty) {
      throw const BibleSearchUnavailableException(
          'The selected translation name could not be resolved.');
    }
    final selectedTranslation = '${translationRows.first['name']}';
    final normalizedWord = terms.single.toLowerCase();
    const occurrenceFilter =
        'LOWER(w.normalized_word) = ? AND bt.translation_id = ?';
    final queryArgs = [normalizedWord, translationId];
    final totalOccurrences = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(*) FROM word_occurrence w '
          'JOIN bible_text bt ON bt.text_id = w.text_id '
          'JOIN verse v ON v.verse_id = bt.verse_id '
          'WHERE $occurrenceFilter',
          queryArgs,
        )) ??
        0;
    final totalVerses = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM word_occurrence w '
          'JOIN bible_text bt ON bt.text_id = w.text_id '
          'JOIN verse v ON v.verse_id = bt.verse_id '
          'WHERE $occurrenceFilter',
          queryArgs,
        )) ??
        0;
    final distributionRows = await database.rawQuery(
      'SELECT b.name AS book_name, COUNT(*) AS occurrence_count '
      'FROM word_occurrence w '
      'JOIN bible_text bt ON bt.text_id = w.text_id '
      'JOIN verse v ON v.verse_id = bt.verse_id '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE $occurrenceFilter '
      'GROUP BY b.book_id, b.name '
      'ORDER BY b.canonical_order',
      queryArgs,
    );
    final rows = await database.rawQuery(
      'SELECT w.surface_form, w.word_position, b.name AS book_name, '
      'c.chapter_number, v.verse_number, bt.text '
      'FROM word_occurrence w '
      'JOIN bible_text bt ON bt.text_id = w.text_id '
      'JOIN verse v ON v.verse_id = bt.verse_id '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE $occurrenceFilter '
      'ORDER BY b.canonical_order, c.chapter_number, v.verse_number, '
      'w.word_position LIMIT ? OFFSET ?',
      [...queryArgs, limit, offset],
    );

    return BibleWordOccurrencePage(
      word: normalizedWord,
      translation: selectedTranslation,
      totalOccurrences: totalOccurrences,
      totalVerses: totalVerses,
      offset: offset,
      limit: limit,
      bookDistribution: {
        for (final row in distributionRows)
          '${row['book_name']}':
              int.tryParse('${row['occurrence_count']}') ?? 0,
      },
      occurrences: [
        for (final row in rows)
          BibleWordOccurrence(
            surfaceForm: '${row['surface_form']}',
            wordPosition: int.tryParse('${row['word_position']}') ?? 0,
            book: '${row['book_name']}',
            chapter: int.tryParse('${row['chapter_number']}') ?? 0,
            verse: int.tryParse('${row['verse_number']}') ?? 0,
            context: '${row['text']}',
          ),
      ],
      coverage:
          'Exact stored English word-token rows linked to $selectedTranslation; corpus completeness is not independently certified.',
    );
  }

  Future<BiblePhraseOccurrencePage> searchPhraseOccurrences(
    String phrase, {
    int limit = 100,
    int offset = 0,
    String? translation,
  }) async {
    if (limit <= 0 || limit > 500 || offset < 0) {
      throw const BibleSearchQueryException(
          'Phrase occurrence retrieval requires a page size from 1 to 500 and a non-negative offset.');
    }
    final normalizedPhrase = _unquotePhrase(phrase).trim();
    if (_tokenize(normalizedPhrase).length < 2 ||
        normalizedPhrase.length > 100) {
      throw const BibleSearchQueryException(
          'Exact phrase occurrence lookup requires a phrase of two or more words and at most 100 characters.');
    }
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'ORDER BY book_number, chapter_number, verse_number',
      );
      final occurrences = <BiblePhraseOccurrence>[];
      final distribution = <String, int>{};
      var totalOccurrences = 0;
      for (final row in rows) {
        final text = '${row['verse_text']}';
        final count = _countPhraseOccurrences(text, normalizedPhrase);
        if (count == 0) continue;
        totalOccurrences += count;
        final book = '${row['book_name']}';
        distribution.update(
          book,
          (value) => value + count,
          ifAbsent: () => count,
        );
        occurrences.add(BiblePhraseOccurrence(
          book: book,
          chapter: int.tryParse('${row['chapter_number']}') ?? 0,
          verse: int.tryParse('${row['verse_number']}') ?? 0,
          context: text,
          countInVerse: count,
        ));
      }
      return BiblePhraseOccurrencePage(
        phrase: normalizedPhrase,
        translation: 'KJV',
        totalOccurrences: totalOccurrences,
        totalVerses: occurrences.length,
        offset: offset,
        limit: limit,
        bookDistribution: distribution,
        occurrences: occurrences.skip(offset).take(limit).toList(),
        coverage:
            'Exact case-insensitive phrase matches in stored KJV verse text; corpus completeness is not independently certified.',
      );
    }

    final tables = await _discoverTables(database);
    if (!_hasNormalizedBibleSchema(tables)) {
      throw const BibleSearchUnavailableException(
          'Exact phrase occurrences are not supported by this database schema.');
    }
    final translationId = await _translationId(database, translation);
    final translationRows = await database.query(
      'translation',
      columns: ['name'],
      where: 'translation_id = ?',
      whereArgs: [translationId],
      limit: 1,
    );
    if (translationRows.isEmpty) {
      throw const BibleSearchUnavailableException(
          'The selected translation name could not be resolved.');
    }
    final selectedTranslation = '${translationRows.first['name']}';
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM bible_text bt '
      'JOIN verse v ON v.verse_id = bt.verse_id '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE bt.translation_id = ? '
      'AND INSTR(LOWER(bt.text), LOWER(?)) > 0 '
      'ORDER BY b.canonical_order, c.chapter_number, v.verse_number',
      [translationId, normalizedPhrase],
    );
    final matchingVerses = <BiblePhraseOccurrence>[];
    final bookDistribution = <String, int>{};
    var totalOccurrences = 0;
    for (final row in rows) {
      final context = '${row['text']}';
      final countInVerse = _countPhraseOccurrences(context, normalizedPhrase);
      if (countInVerse == 0) continue;
      totalOccurrences += countInVerse;
      final book = '${row['book_name']}';
      bookDistribution.update(
        book,
        (count) => count + countInVerse,
        ifAbsent: () => countInVerse,
      );
      matchingVerses.add(BiblePhraseOccurrence(
        book: book,
        chapter: int.tryParse('${row['chapter_number']}') ?? 0,
        verse: int.tryParse('${row['verse_number']}') ?? 0,
        context: context,
        countInVerse: countInVerse,
      ));
    }
    return BiblePhraseOccurrencePage(
      phrase: normalizedPhrase,
      translation: selectedTranslation,
      totalOccurrences: totalOccurrences,
      totalVerses: matchingVerses.length,
      offset: offset,
      limit: limit,
      bookDistribution: bookDistribution,
      occurrences: matchingVerses.skip(offset).take(limit).toList(),
      coverage:
          'Exact case-insensitive phrase matches in stored $selectedTranslation verse text; corpus completeness is not independently certified.',
    );
  }

  bool _isCompactKjvTranslation(String translation) {
    final normalized = translation.toLowerCase();
    return normalized.contains('kjv') ||
        normalized.contains('king james') ||
        normalized.contains('authorized');
  }

  Future<bool> _hasCompactKjvSchema(Database database) async {
    final result = await database.rawQuery(
      'SELECT name FROM sqlite_master '
      "WHERE type = 'table' AND name IN ('kjv_verse', 'kjv_translation', 'BOOK_NAME')",
    );
    final names = result.map((row) => '${row['name']}').toSet();
    return names.contains('kjv_verse') &&
        names.contains('kjv_translation') &&
        names.contains('BOOK_NAME');
  }

  Future<List<BibleLocation>> _compactLocations(Database database) async {
    final rows = await database.rawQuery(
      'SELECT DISTINCT book_name, chapter_number '
      'FROM kjv_verse ORDER BY book_number, chapter_number',
    );
    return rows
        .map((row) => BibleLocation(
              book: '${row['book_name']}',
              chapter: int.tryParse('${row['chapter_number']}') ?? 0,
            ))
        .where((location) => location.book.isNotEmpty && location.chapter > 0)
        .toList();
  }

  Future<List<BibleSearchResult>> _searchCompact(
    Database database,
    String query,
    int limit,
    int offset,
    BibleSearchMode mode,
  ) async {
    final parser = BibleReferenceParser(await _compactLocations(database));
    final reference = parser.parse(query);
    if (reference != null) {
      final verseRows = await database.rawQuery(
        'SELECT COUNT(*) AS total FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number = ?',
        [reference.book, reference.chapter],
      );
      final chapterCount = int.tryParse('${verseRows.first['total']}') ?? 0;
      if (chapterCount == 0) {
        throw BibleReferenceNotFoundException(
            reference.originalText ?? reference.normalizedReference);
      }
      if (reference.startVerse != null) {
        final start = reference.startVerse!;
        final end = reference.endVerse ?? start;
        if (start > chapterCount || end > chapterCount || end < start) {
          throw BibleReferenceNotFoundException(
              reference.originalText ?? reference.normalizedReference);
        }
        final rangeRows = await database.rawQuery(
          'SELECT COUNT(*) AS total FROM kjv_verse '
          'WHERE book_name = ? AND chapter_number = ? '
          'AND verse_number BETWEEN ? AND ?',
          [reference.book, reference.chapter, start, end],
        );
        final rangeCount = int.tryParse('${rangeRows.first['total']}') ?? 0;
        if (rangeCount != end - start + 1) {
          throw BibleReferenceNotFoundException(
              reference.originalText ?? reference.normalizedReference);
        }
        final rows = await database.rawQuery(
          'SELECT book_name, chapter_number, verse_number, verse_text '
          'FROM kjv_verse '
          'WHERE book_name = ? AND chapter_number = ? '
          'AND verse_number BETWEEN ? AND ? '
          'ORDER BY verse_number ASC LIMIT ? OFFSET ?',
          [reference.book, reference.chapter, start, end, limit, offset],
        );
        return rows
            .map((row) => BibleSearchResult(
                  verse: BibleVerse(
                    book: '${row['book_name']}',
                    chapter: int.tryParse('${row['chapter_number']}') ??
                        reference.chapter,
                    verse: int.tryParse('${row['verse_number']}') ?? 0,
                    text: '${row['verse_text']}',
                  ),
                  total: rangeCount,
                  retrievalPaths: [
                    'passage:${reference.originalText ?? reference.normalizedReference}',
                  ],
                ))
            .toList();
      }
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number = ? '
        'ORDER BY verse_number ASC LIMIT ? OFFSET ?',
        [reference.book, reference.chapter, limit, offset],
      );
      return rows
          .map((row) => BibleSearchResult(
                verse: BibleVerse(
                  book: '${row['book_name']}',
                  chapter: int.tryParse('${row['chapter_number']}') ??
                      reference.chapter,
                  verse: int.tryParse('${row['verse_number']}') ?? 0,
                  text: '${row['verse_text']}',
                ),
                total: chapterCount,
                retrievalPaths: [
                  'passage:${reference.originalText ?? reference.normalizedReference}',
                ],
              ))
          .toList();
    }
    if (parser.looksLikeReference(query)) {
      throw BibleReferenceNotFoundException(query.trim());
    }

    final extractedReferences =
        BibleReferenceParser.extractReferenceTexts(query);
    final invalidReference = extractedReferences
        .where((reference) => parser.parse(reference) == null)
        .firstOrNull;
    if (invalidReference != null) {
      throw BibleReferenceNotFoundException(invalidReference);
    }
    final multipleReferences = parser.parseAll(query);
    if (multipleReferences.length > 1) {
      final results = <BibleSearchResult>[];
      for (final item in multipleReferences) {
        results.addAll(await _searchCompact(
          database,
          item.originalText!,
          limit,
          offset,
          mode,
        ));
      }
      return results.take(limit).toList();
    }

    final normalizedQuery = _unquotePhrase(query).trim();
    final terms = _searchTerms(normalizedQuery, mode: mode);
    if (terms.isEmpty) return const [];

    final rows = <List<Object?>>[];
    if (mode == BibleSearchMode.phrase) {
      rows.addAll((await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE LOWER(verse_text) LIKE ? '
        'ORDER BY book_number, chapter_number, verse_number '
        'LIMIT ? OFFSET ?',
        ['%${normalizedQuery.toLowerCase()}%', limit, offset],
      ))
          .map((row) => [
                row['book_name'],
                row['chapter_number'],
                row['verse_number'],
                row['verse_text']
              ]));
    } else {
      final placeholders =
          List.filled(terms.length, 'LOWER(verse_text) LIKE ?').join(' OR ');
      rows.addAll((await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE $placeholders '
        'ORDER BY book_number, chapter_number, verse_number '
        'LIMIT ? OFFSET ?',
        [...terms.map((term) => '%${term.toLowerCase()}%'), limit, offset],
      ))
          .map((row) => [
                row['book_name'],
                row['chapter_number'],
                row['verse_number'],
                row['verse_text']
              ]));
    }
    if (rows.isNotEmpty) {
      if (mode == BibleSearchMode.word) {
        rows.removeWhere((row) {
          final verseTerms = _tokenize('${row[3]}').toSet();
          return !terms.any(verseTerms.contains);
        });
      }
      if (rows.isEmpty) return const [];
      final total = mode == BibleSearchMode.phrase
          ? Sqflite.firstIntValue(await database.rawQuery(
              'SELECT COUNT(*) FROM kjv_verse '
              'WHERE LOWER(verse_text) LIKE ?',
              ['%${normalizedQuery.toLowerCase()}%'],
            ))
          : Sqflite.firstIntValue(await database.rawQuery(
              'SELECT COUNT(*) FROM kjv_verse '
              'WHERE ${List.filled(terms.length, 'LOWER(verse_text) LIKE ?').join(' OR ')}',
              terms.map((term) => '%${term.toLowerCase()}%').toList(),
            ));
      return rows.map((row) {
        final verseTerms = _tokenize('${row[3]}').toSet();
        final matched =
            terms.where((term) => verseTerms.contains(term)).toList();
        return BibleSearchResult(
          verse: BibleVerse(
            book: '${row[0]}',
            chapter: int.tryParse('${row[1]}') ?? 0,
            verse: int.tryParse('${row[2]}') ?? 0,
            text: '${row[3]}',
          ),
          total: total ?? rows.length,
          matchedTerms: mode == BibleSearchMode.word ? matched : terms,
          occurrenceCount: mode == BibleSearchMode.word
              ? _tokenize('${row[3]}')
                  .where((term) => matched.contains(term))
                  .length
              : null,
        );
      }).toList();
    }

    if (mode == BibleSearchMode.word &&
        (normalizedQuery.length < 3 ||
            normalizedQuery.contains(RegExp(r'[0-9]')))) {
      return const [];
    }

    final verses = <BibleVerse>[];
    final verseRows = await database.rawQuery(
      'SELECT book_name, chapter_number, verse_number, verse_text '
      'FROM kjv_verse '
      'ORDER BY book_number, chapter_number, verse_number',
    );
    for (final row in verseRows) {
      verses.add(BibleVerse(
        book: '${row['book_name']}',
        chapter: int.tryParse('${row['chapter_number']}') ?? 0,
        verse: int.tryParse('${row['verse_number']}') ?? 0,
        text: '${row['verse_text']}',
      ));
    }
    return _searchApproximate(verses, normalizedQuery, mode, limit, offset);
  }

  Future<List<DatabaseTableInfo>> _discoverTables(Database database) async {
    final existing = _tableInfoFuture;
    if (existing != null) return existing;

    final future = _readTableInfo(database);
    _tableInfoFuture = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_tableInfoFuture, future)) _tableInfoFuture = null;
      rethrow;
    }
  }

  Future<List<DatabaseTableInfo>> _readTableInfo(Database database) async {
    final objects = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite_%' ORDER BY name",
    );
    final tables = <DatabaseTableInfo>[];
    for (final object in objects) {
      final name = '${object['name']}';
      if (name.toLowerCase().contains('fts')) continue;
      final columns =
          await database.rawQuery('PRAGMA table_info(${_quote(name)})');
      tables.add(DatabaseTableInfo(
        name: name,
        columns: columns.map((row) => '${row['name']}').toList(),
        rowCount: 0,
      ));
    }
    return tables;
  }

  bool _hasNormalizedBibleSchema(List<DatabaseTableInfo> tables) {
    return _hasTableColumns(tables, 'book', const ['book_id', 'name']) &&
        _hasTableColumns(tables, 'chapter',
            const ['chapter_id', 'book_id', 'chapter_number']) &&
        _hasTableColumns(tables, 'verse',
            const ['verse_id', 'chapter_id', 'verse_number']) &&
        _hasTableColumns(tables, 'bible_text',
            const ['verse_id', 'translation_id', 'text']) &&
        _hasTableColumns(
            tables, 'translation', const ['translation_id', 'name']);
  }

  bool _hasTableColumns(
      List<DatabaseTableInfo> tables, String tableName, List<String> columns) {
    final table = tables.where((item) => item.name == tableName).firstOrNull;
    if (table == null) return false;
    final availableColumns =
        table.columns.map((column) => column.toLowerCase()).toSet();
    return columns.every(availableColumns.contains);
  }

  Future<List<BibleLocation>> _normalizedLocations(Database database) async {
    final existing = _normalizedLocationsFuture;
    if (existing != null) return (await existing).toList();

    final future = _readNormalizedLocations(database);
    _normalizedLocationsFuture = future;
    try {
      return (await future).toList();
    } catch (_) {
      if (identical(_normalizedLocationsFuture, future)) {
        _normalizedLocationsFuture = null;
      }
      rethrow;
    }
  }

  Future<List<BibleLocation>> _readNormalizedLocations(
      Database database) async {
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number '
      'FROM chapter c JOIN book b ON b.book_id = c.book_id '
      'ORDER BY b.canonical_order, c.chapter_number',
    );
    return rows
        .map((row) => BibleLocation(
              book: '${row['book_name']}',
              chapter: int.tryParse('${row['chapter_number']}') ?? 0,
            ))
        .where((location) => location.chapter > 0)
        .toList();
  }

  Future<List<BibleSearchResult>> _searchNormalizedReference(
    Database database,
    BibleReference reference,
    int limit,
    int offset,
    String? translation,
  ) async {
    final translationId = await _translationId(database, translation);
    final where = <String>[
      'b.name = ?',
      'c.chapter_number = ?',
      'bt.translation_id = ?',
    ];
    final args = <Object?>[reference.book, reference.chapter, translationId];
    if (reference.startVerse != null) {
      where.add('v.verse_number BETWEEN ? AND ?');
      args.addAll(
          [reference.startVerse, reference.endVerse ?? reference.startVerse]);
    }
    final whereSql = where.join(' AND ');
    final count = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'JOIN bible_text bt ON bt.verse_id = v.verse_id '
          'WHERE $whereSql',
          args,
        )) ??
        0;
    if (count == 0) {
      throw BibleReferenceNotFoundException(
          reference.originalText ?? reference.normalizedReference);
    }
    if (reference.startVerse != null) {
      final expected = reference.endVerse! - reference.startVerse! + 1;
      if (count != expected) {
        throw BibleReferenceNotFoundException(
            reference.originalText ?? reference.normalizedReference);
      }
    } else {
      final chapterVerseCount = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM verse v '
            'JOIN chapter c ON c.chapter_id = v.chapter_id '
            'JOIN book b ON b.book_id = c.book_id '
            'WHERE b.name = ? AND c.chapter_number = ?',
            [reference.book, reference.chapter],
          )) ??
          0;
      if (count != chapterVerseCount) {
        throw BibleReferenceNotFoundException(
            reference.originalText ?? reference.normalizedReference);
      }
    }
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE $whereSql '
      'ORDER BY v.verse_number ASC LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
    return rows
        .map((row) => BibleSearchResult(
              verse: BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ??
                    reference.chapter,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: count,
              retrievalPaths: [
                'passage:${reference.originalText ?? reference.normalizedReference}',
              ],
            ))
        .toList();
  }

  Future<List<BibleSearchResult>> _searchNormalizedWordOccurrences(
    Database database,
    String query,
    int limit,
    int offset,
    String? translation,
  ) async {
    final terms = _tokenize(query).toSet().toList();
    if (terms.isEmpty) return const [];
    final translationId = await _translationId(database, translation);
    final placeholders = List.filled(terms.length, '?').join(', ');
    final where =
        'bt.translation_id = ? AND LOWER(w.normalized_word) IN ($placeholders)';
    final arguments = <Object?>[translationId, ...terms];
    final count = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(DISTINCT v.verse_id) '
          'FROM word_occurrence w '
          'JOIN bible_text bt ON bt.text_id = w.text_id '
          'JOIN verse v ON v.verse_id = bt.verse_id '
          'WHERE $where',
          arguments,
        )) ??
        0;
    if (count == 0) return const [];
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text, '
      'COUNT(w.occurrence_id) AS occurrence_count, '
      'GROUP_CONCAT(DISTINCT LOWER(w.normalized_word)) AS matched_terms '
      'FROM word_occurrence w '
      'JOIN bible_text bt ON bt.text_id = w.text_id '
      'JOIN verse v ON v.verse_id = bt.verse_id '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'WHERE $where '
      'GROUP BY v.verse_id, b.name, c.chapter_number, v.verse_number, bt.text '
      'ORDER BY b.canonical_order, c.chapter_number, v.verse_number '
      'LIMIT ? OFFSET ?',
      [...arguments, limit, offset],
    );
    return rows
        .map((row) => BibleSearchResult(
              verse: BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: count,
              matchedTerms: '${row['matched_terms'] ?? ''}'
                  .split(',')
                  .where((term) => term.isNotEmpty)
                  .toList(),
              occurrenceCount: int.tryParse('${row['occurrence_count']}') ?? 0,
            ))
        .toList();
  }

  BibleSearchResult _contextSearchResult(
      Map<String, Object?> row, String reference) {
    final verse = BibleVerse(
      book: '${row['book_name']}',
      chapter: int.tryParse('${row['chapter_number']}') ?? 0,
      verse: int.tryParse('${row['verse_number']}') ?? 0,
      text: '${row['text']}',
    );
    return BibleSearchResult(
      verse: verse,
      total: 0,
      retrievalPaths: ['context:${reference.trim()}'],
    );
  }

  Future<int> _translationId(Database database, String? translation) async {
    final existing = _translationIdFutures[translation];
    if (existing != null) return existing;

    final future = _readTranslationId(database, translation);
    _translationIdFutures[translation] = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_translationIdFutures[translation], future)) {
        _translationIdFutures.remove(translation);
      }
      rethrow;
    }
  }

  Future<int> _readTranslationId(Database database, String? translation) async {
    final rows = translation == null
        ? await database.rawQuery(
            'SELECT translation_id FROM translation '
            'ORDER BY CASE WHEN LOWER(name) = ? THEN 0 ELSE 1 END, translation_id '
            'LIMIT 1',
            ['kjv'],
          )
        : await database.rawQuery(
            'SELECT translation_id FROM translation '
            'WHERE LOWER(name) = LOWER(?) LIMIT 1',
            [translation],
          );
    if (rows.isEmpty) {
      throw const BibleSearchUnavailableException(
          'No matching Bible translation is available in this database.');
    }
    final value = rows.first['translation_id'];
    final translationId = value is int ? value : int.tryParse('$value');
    if (translationId == null) {
      throw const BibleSearchUnavailableException(
          'The database returned an invalid Bible translation identifier.');
    }
    return translationId;
  }

  Future<List<BibleSearchResult>> _searchNormalizedText(
    Database database,
    String query,
    int limit,
    int offset,
    String? translation,
    BibleSearchMode mode,
  ) async {
    final translationId = await _translationId(database, translation);
    final terms = _searchTerms(query, mode: mode);
    if (terms.isEmpty) return const [];
    final textConditions =
        List.filled(terms.length, 'bt.text LIKE ?').join(' OR ');
    final where = 'bt.translation_id = ? AND ($textConditions)';
    final args = <Object?>[
      translationId,
      ...terms.map((term) => '%$term%'),
    ];
    final count = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(*) FROM verse v '
          'JOIN chapter c ON c.chapter_id = v.chapter_id '
          'JOIN book b ON b.book_id = c.book_id '
          'JOIN bible_text bt ON bt.verse_id = v.verse_id '
          'WHERE $where',
          args,
        )) ??
        0;
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE $where '
      'ORDER BY b.canonical_order, c.chapter_number, v.verse_number '
      'LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
    return rows
        .map((row) => BibleSearchResult(
              verse: BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['text']}',
              ),
              total: count,
            ))
        .toList();
  }

  Future<List<BibleVerse>> _normalizedVerses(
    Database database,
    String? translation,
  ) async {
    final existing = _normalizedVerseFutures[translation];
    if (existing != null) return existing;

    final future = _readNormalizedVerses(database, translation);
    _normalizedVerseFutures[translation] = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_normalizedVerseFutures[translation], future)) {
        _normalizedVerseFutures.remove(translation);
      }
      rethrow;
    }
  }

  Future<List<BibleVerse>> _readNormalizedVerses(
    Database database,
    String? translation,
  ) async {
    final translationId = await _translationId(database, translation);
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE bt.translation_id = ? '
      'ORDER BY b.canonical_order, c.chapter_number, v.verse_number',
      [translationId],
    );
    return rows
        .map((row) => BibleVerse(
              book: '${row['book_name']}',
              chapter: int.tryParse('${row['chapter_number']}') ?? 0,
              verse: int.tryParse('${row['verse_number']}') ?? 0,
              text: '${row['text']}',
            ))
        .toList();
  }

  List<BibleSearchResult> _searchApproximate(
    List<BibleVerse> verses,
    String query,
    BibleSearchMode mode,
    int limit,
    int offset,
  ) {
    final queryTerms = _tokenize(query);
    if (queryTerms.isEmpty || limit <= 0) return const [];
    final matches = <_ApproximateVerseMatch>[];
    for (var index = 0; index < verses.length; index++) {
      final verse = verses[index];
      final verseTerms = _tokenize(verse.text);
      final match = mode == BibleSearchMode.phrase
          ? _matchApproximatePhrase(queryTerms, verseTerms)
          : _matchApproximateWords(queryTerms, verseTerms);
      if (match != null) {
        matches.add(_ApproximateVerseMatch(
          verse: verse,
          distance: match.distance,
          matchedTerms: match.matchedTerms,
          order: index,
        ));
      }
    }

    matches.sort((left, right) {
      final distanceOrder = left.distance.compareTo(right.distance);
      return distanceOrder != 0
          ? distanceOrder
          : left.order.compareTo(right.order);
    });
    final total = matches.length;
    return matches.skip(offset).take(limit).map((match) {
      return BibleSearchResult(
        verse: match.verse,
        total: total,
        isApproximate: true,
        matchedTerms: match.matchedTerms,
      );
    }).toList();
  }

  _ApproximateMatch? _matchApproximateWords(
    List<String> queryTerms,
    List<String> verseTerms,
  ) {
    var totalDistance = 0;
    final matchedTerms = <String>[];
    for (final queryTerm in queryTerms) {
      final maxDistance = _maximumTypoDistance(queryTerm);
      if (maxDistance == 0) continue;

      String? bestTerm;
      var bestDistance = maxDistance + 1;
      for (final verseTerm in verseTerms) {
        if ((verseTerm.length - queryTerm.length).abs() > maxDistance) {
          continue;
        }
        final distance = _editDistance(queryTerm, verseTerm, maxDistance);
        if (distance < bestDistance) {
          bestTerm = verseTerm;
          bestDistance = distance;
          if (distance == 1) break;
        }
      }
      if (bestTerm != null && bestDistance <= maxDistance) {
        matchedTerms.add(bestTerm);
        totalDistance += bestDistance;
      }
    }
    if (matchedTerms.length != queryTerms.length) return null;
    return _ApproximateMatch(
      distance: totalDistance / matchedTerms.length,
      matchedTerms: matchedTerms.toSet().toList(),
    );
  }

  _ApproximateMatch? _matchApproximatePhrase(
    List<String> queryTerms,
    List<String> verseTerms,
  ) {
    if (queryTerms.length > verseTerms.length) return null;
    final maximumDistance = queryTerms.fold<int>(
      0,
      (total, term) => total + _maximumTypoDistance(term),
    );
    if (maximumDistance == 0) return null;
    final allowedDistance = maximumDistance < 2 ? maximumDistance : 2;
    _ApproximateMatch? bestMatch;

    for (var start = 0;
        start <= verseTerms.length - queryTerms.length;
        start++) {
      var distance = 0;
      final matchedTerms = <String>[];
      for (var index = 0; index < queryTerms.length; index++) {
        final queryTerm = queryTerms[index];
        final verseTerm = verseTerms[start + index];
        final maxDistance = _maximumTypoDistance(queryTerm);
        if ((verseTerm.length - queryTerm.length).abs() > maxDistance) {
          distance = allowedDistance + 1;
          break;
        }
        final termDistance = _editDistance(queryTerm, verseTerm, maxDistance);
        if (termDistance > maxDistance) {
          distance = allowedDistance + 1;
          break;
        }
        distance += termDistance;
        if (distance > allowedDistance) break;
        matchedTerms.add(verseTerm);
      }
      if (distance <= allowedDistance &&
          (bestMatch == null || distance < bestMatch.distance)) {
        bestMatch = _ApproximateMatch(
          distance: distance.toDouble(),
          matchedTerms: matchedTerms.toSet().toList(),
        );
      }
    }
    return bestMatch;
  }

  int _maximumTypoDistance(String term) {
    if (term.length < 3) return 0;
    return term.length < 6 ? 1 : 2;
  }

  int _editDistance(String left, String right, int maximum) {
    if ((left.length - right.length).abs() > maximum) return maximum + 1;
    var previousPrevious = List<int>.generate(right.length + 1, (i) => i);
    var previous = List<int>.generate(right.length + 1, (i) => i);
    for (var i = 1; i <= left.length; i++) {
      final current = List<int>.filled(right.length + 1, 0);
      current[0] = i;
      for (var j = 1; j <= right.length; j++) {
        final substitutionCost =
            left.codeUnitAt(i - 1) == right.codeUnitAt(j - 1) ? 0 : 1;
        var distance = previous[j] + 1;
        final insertion = current[j - 1] + 1;
        if (insertion < distance) distance = insertion;
        final substitution = previous[j - 1] + substitutionCost;
        if (substitution < distance) distance = substitution;
        if (i > 1 &&
            j > 1 &&
            left.codeUnitAt(i - 1) == right.codeUnitAt(j - 2) &&
            left.codeUnitAt(i - 2) == right.codeUnitAt(j - 1)) {
          final transposition = previousPrevious[j - 2] + 1;
          if (transposition < distance) distance = transposition;
        }
        current[j] = distance;
      }
      previousPrevious = previous;
      previous = current;
    }
    return previous[right.length];
  }

  List<String> _tokenize(String value) => RegExp(
        r'[\p{L}\p{N}]+',
        unicode: true,
      )
          .allMatches(value.toLowerCase())
          .map((match) => match.group(0)!)
          .toList();

  Future<List<BibleSearchResult>?> _searchFts(Database database, String query,
      int limit, int offset, String? translation, BibleSearchMode mode) async {
    final normalizedQuery = _ftsMatchQuery(query, mode: mode);
    if (normalizedQuery.isEmpty) return const [];
    try {
      final join = translation == null
          ? ''
          : ' JOIN bible_text bt ON bt.text_id = CAST(bible_fts.text_id AS INTEGER) JOIN translation t ON t.translation_id = bt.translation_id';
      final countQuery =
          'SELECT COUNT(*) FROM bible_fts$join WHERE bible_fts MATCH ?${translation == null ? '' : ' AND t.name = ?'}';
      final countArgs = <Object?>[
        normalizedQuery,
        if (translation != null) translation,
      ];
      final total = Sqflite.firstIntValue(await database.rawQuery(
            countQuery,
            countArgs,
          )) ??
          0;
      final rowsArgs = <Object?>[
        normalizedQuery,
        if (translation != null) translation,
        limit,
        offset,
      ];
      final rows = await database.rawQuery(
          'SELECT bible_fts.book_name, bible_fts.chapter_number, bible_fts.verse_number, bible_fts.text FROM bible_fts$join WHERE bible_fts MATCH ?${translation == null ? '' : ' AND t.name = ?'} ORDER BY bm25(bible_fts) LIMIT ? OFFSET ?',
          rowsArgs);
      if (rows.isEmpty) return const [];
      return rows
          .map((row) => BibleSearchResult(
              verse: BibleVerse(
                  book: '${row['book_name']}',
                  chapter: int.tryParse('${row['chapter_number']}') ?? 0,
                  verse: int.tryParse('${row['verse_number']}') ?? 0,
                  text: '${row['text']}'),
              total: total))
          .toList();
    } on Object catch (error, stackTrace) {
      final message = error.toString().toLowerCase();
      if (_isFtsSyntaxError(message)) {
        throw const BibleSearchQueryException(
          'That search expression is invalid. Use words, a quoted phrase, '
          'or a valid AND, OR, or NOT expression.',
        );
      }
      developer.log(
        'FTS search failed; using the normalized text-search fallback.',
        name: 'eden.bible.search',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  bool _isFtsSyntaxError(String message) =>
      message.contains('fts5: syntax error') ||
      message.contains('unterminated string');

  String _ftsMatchQuery(
    String query, {
    required BibleSearchMode mode,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return '';

    if (mode == BibleSearchMode.word) {
      final terms = _tokenize(trimmed);
      return terms.map((term) => '"${_escapeFtsPhrase(term)}"').join(' OR ');
    }

    final startsQuoted = trimmed.startsWith('"');
    final endsQuoted = trimmed.endsWith('"');
    if (startsQuoted || endsQuoted) {
      if (!startsQuoted || !endsQuoted || trimmed.length < 2) {
        throw const BibleSearchQueryException(
          'Close the quotation marks to search for a phrase.',
        );
      }
      final phrase = trimmed.substring(1, trimmed.length - 1);
      if (phrase.trim().isEmpty) {
        throw const BibleSearchQueryException(
          'Enter a phrase between the quotation marks.',
        );
      }
      return '"${_escapeFtsPhrase(phrase)}"';
    }
    if (trimmed.contains('"')) {
      throw const BibleSearchQueryException(
        'Use matching quotation marks around an exact phrase.',
      );
    }

    final tokens = trimmed.split(RegExp(r'\s+'));
    final operators = const {'AND', 'OR', 'NOT'};
    final hasBooleanOperator =
        tokens.any((token) => operators.contains(token.toUpperCase()));
    if (hasBooleanOperator &&
        tokens.length >= 3 &&
        tokens.length.isOdd &&
        tokens.asMap().entries.every((entry) {
          final index = entry.key;
          final token = entry.value;
          if (index.isOdd) return operators.contains(token.toUpperCase());
          return token.isNotEmpty &&
              !operators.contains(token.toUpperCase()) &&
              !token.contains('*') &&
              !token.contains(':');
        })) {
      return [
        for (var index = 0; index < tokens.length; index++)
          if (index.isOdd)
            tokens[index].toUpperCase()
          else
            '"${_escapeFtsPhrase(tokens[index])}"',
      ].join(' ');
    }
    if (hasBooleanOperator &&
        (operators.contains(tokens.first.toUpperCase()) ||
            operators.contains(tokens.last.toUpperCase()) ||
            tokens.asMap().entries.any((entry) =>
                entry.key.isOdd &&
                operators.contains(entry.value.toUpperCase()) &&
                entry.key + 1 < tokens.length &&
                operators.contains(tokens[entry.key + 1].toUpperCase())))) {
      throw const BibleSearchQueryException(
        'The AND, OR, and NOT operators need a search term on each side.',
      );
    }
    if (RegExp(r'^[\p{L}\p{N}_]+\*$', unicode: true).hasMatch(trimmed)) {
      final prefix = trimmed.substring(0, trimmed.length - 1);
      return '"${_escapeFtsPhrase(prefix)}"*';
    }
    return '"${_escapeFtsPhrase(trimmed)}"';
  }

  String _escapeFtsPhrase(String phrase) {
    final escaped = StringBuffer();
    for (var index = 0; index < phrase.length; index++) {
      final character = phrase[index];
      if (character == '"' &&
          index + 1 < phrase.length &&
          phrase[index + 1] == '"') {
        escaped.write('""');
        index++;
      } else if (character == '"') {
        escaped.write('""');
      } else {
        escaped.write(character);
      }
    }
    return escaped.toString();
  }

  String _unquotePhrase(String value) {
    final trimmed = value.trim();
    if (trimmed.length >= 2 &&
        ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
            (trimmed.startsWith('“') && trimmed.endsWith('”')) ||
            (trimmed.startsWith('‘') && trimmed.endsWith('’')))) {
      return trimmed.substring(1, trimmed.length - 1);
    }
    return trimmed;
  }

  int _countPhraseOccurrences(String text, String phrase) {
    final normalizedText = text.toLowerCase();
    final normalizedPhrase = phrase.toLowerCase();
    var count = 0;
    var start = 0;
    while (true) {
      final match = normalizedText.indexOf(normalizedPhrase, start);
      if (match < 0) return count;
      final end = match + normalizedPhrase.length;
      final wholePhrase =
          (match == 0 || !_isWordCharacterAt(normalizedText, match - 1)) &&
              (end == normalizedText.length ||
                  !_isWordCharacterAt(normalizedText, end));
      if (wholePhrase) count++;
      start = match + 1;
    }
  }

  bool _isWordCharacterAt(String value, int index) =>
      RegExp(r'[\p{L}\p{N}]', unicode: true)
          .hasMatch(String.fromCharCode(value.codeUnitAt(index)));

  List<String> _searchTerms(
    String query, {
    required BibleSearchMode mode,
  }) {
    final trimmed = query.trim();
    if (mode == BibleSearchMode.word) return _tokenize(trimmed);
    if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
      return [
        trimmed.substring(1, trimmed.length - 1).replaceAll('""', '"').trim(),
      ];
    }
    final alternatives = trimmed
        .split(RegExp(r'\s+OR\s+', caseSensitive: false))
        .map((term) => term.trim())
        .where((term) => term.isNotEmpty)
        .toList();
    return alternatives.isEmpty ? [query] : alternatives;
  }

  Future<List<BibleSearchResult>?> _searchReference(
      Database database,
      BibleReference reference,
      String translation,
      int limit,
      int offset) async {
    try {
      final where = reference.startVerse == null
          ? 'book_name = ? AND chapter_number = ? AND translation = ?'
          : 'book_name = ? AND chapter_number = ? AND verse_number BETWEEN ? AND ? AND translation = ?';
      final args = reference.startVerse == null
          ? <Object?>[reference.book, reference.chapter, translation]
          : <Object?>[
              reference.book,
              reference.chapter,
              reference.startVerse,
              reference.endVerse ?? reference.startVerse,
              translation
            ];
      final count = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM v_verse_reference WHERE $where',
            args,
          )) ??
          0;
      final rows = await database.query('v_verse_reference',
          columns: const [
            'book_name',
            'chapter_number',
            'verse_number',
            'text'
          ],
          where: where,
          whereArgs: args,
          orderBy: 'verse_number ASC',
          limit: limit,
          offset: offset);
      return rows
          .map((row) => BibleSearchResult(
              verse: BibleVerse(
                  book: '${row['book_name']}',
                  chapter: int.tryParse('${row['chapter_number']}') ??
                      reference.chapter,
                  verse: int.tryParse('${row['verse_number']}') ?? 0,
                  text: '${row['text']}'),
              total: count))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<List<BibleLocation>> _locations(Database database,
      DatabaseTableInfo table, String book, String chapter) async {
    final rows = await database.rawQuery(
        'SELECT DISTINCT ${_quote(book)}, ${_quote(chapter)} FROM ${_quote(table.name)}');
    return rows
        .map((row) => BibleLocation(
            book: '${row[book]}',
            chapter: int.tryParse('${row[chapter]}') ?? 0))
        .toList();
  }

  DatabaseTableInfo? _findVerseTable(List<DatabaseTableInfo> tables) =>
      tables.where((table) {
        final columns =
            table.columns.map((column) => column.toLowerCase()).toSet();
        return _hasAny(columns, const ['book', 'book_name', 'bookname']) &&
            _hasAny(columns,
                const ['chapter', 'chapter_number', 'chapternumber']) &&
            _hasAny(columns, const ['verse', 'verse_number', 'versenumber']) &&
            _hasAny(
                columns, const ['text', 'verse_text', 'versetext', 'content']);
      }).firstOrNull;

  String? _findColumn(List<String> columns, List<String> candidates) => columns
      .where((column) => candidates.contains(column.toLowerCase()))
      .firstOrNull;
  bool _hasAny(Set<String> columns, List<String> candidates) =>
      candidates.any(columns.contains);
  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

class _ApproximateMatch {
  const _ApproximateMatch({
    required this.distance,
    required this.matchedTerms,
  });

  final double distance;
  final List<String> matchedTerms;
}

class _ApproximateVerseMatch extends _ApproximateMatch {
  const _ApproximateVerseMatch({
    required this.verse,
    required super.distance,
    required super.matchedTerms,
    required this.order,
  });

  final BibleVerse verse;
  final int order;
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
