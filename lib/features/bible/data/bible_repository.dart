import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/eden_database_service.dart';

class BibleTranslationUnavailableException implements Exception {
  const BibleTranslationUnavailableException(this.translation);

  final String translation;

  @override
  String toString() =>
      'Bible translation "$translation" is not available in this database.';
}

class BibleRepository {
  BibleRepository(this._databaseService);

  static const _paulineEpistleNames = [
    'romans',
    '1 corinthians',
    '2 corinthians',
    'galatians',
    'ephesians',
    'philippians',
    'colossians',
    '1 thessalonians',
    '2 thessalonians',
    '1 timothy',
    '2 timothy',
    'titus',
    'philemon',
  ];

  final EdenDatabaseService _databaseService;
  Future<int>? _defaultTranslationIdFuture;
  Future<List<BibleLocation>>? _availableLocationsFuture;

  Future<DatabaseDiagnostics> inspectDatabase() =>
      _databaseService.diagnostics();

  Future<BibleVerse?> loadDailyVerse({DateTime? date}) async {
    final database = await _databaseService.open();
    final compact = await _hasCompactKjvSchema(database);
    if (compact) {
      final selectedDate = date ?? DateTime.now();
      final daySeed = DateTime.utc(
            selectedDate.year,
            selectedDate.month,
            selectedDate.day,
          ).millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;
      final count = Sqflite.firstIntValue(
              await database.rawQuery('SELECT COUNT(*) FROM kjv_verse')) ??
          0;
      if (count == 0) return null;
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse ORDER BY book_number, chapter_number, verse_number '
        'LIMIT 1 OFFSET ?',
        [Random(daySeed).nextInt(count)],
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      return BibleVerse(
        book: '${row['book_name']}',
        chapter: int.tryParse('${row['chapter_number']}') ?? 0,
        verse: int.tryParse('${row['verse_number']}') ?? 0,
        text: '${row['verse_text']}',
      );
    }

    final defaultTranslationId = await _defaultTranslationId(database);
    final paulinePredicate =
        'LOWER(b.name) IN (${List<String>.filled(_paulineEpistleNames.length, '?').join(', ')})';
    final counts = await database.rawQuery(
      'SELECT CASE '
      'WHEN $paulinePredicate THEN ? '
      'WHEN b.canonical_order <= 39 THEN ? '
      'ELSE ? END AS category, COUNT(*) AS verse_count '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE bt.translation_id = ? '
      'GROUP BY category',
      [
        ..._paulineEpistleNames,
        'pauline',
        'old_testament',
        'other_new_testament',
        defaultTranslationId,
      ],
    );
    if (counts.isEmpty) return null;

    final verseCounts = {
      for (final row in counts)
        '${row['category']}': int.tryParse('${row['verse_count']}') ?? 0,
    };
    const categoryWeights = {
      'pauline': 70,
      'old_testament': 15,
      'other_new_testament': 15,
    };
    final availableCategories = categoryWeights.entries
        .where((entry) => (verseCounts[entry.key] ?? 0) > 0)
        .toList();
    if (availableCategories.isEmpty) return null;

    final selectedDate = date ?? DateTime.now();
    final daySeed = DateTime.utc(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day,
        ).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final random = Random(daySeed);
    var categorySelection = random.nextInt(availableCategories.fold<int>(
      0,
      (total, entry) => total + entry.value,
    ));
    var selectedCategory = availableCategories.first.key;
    for (final entry in availableCategories) {
      if (categorySelection < entry.value) {
        selectedCategory = entry.key;
        break;
      }
      categorySelection -= entry.value;
    }

    final categoryCondition = switch (selectedCategory) {
      'pauline' => paulinePredicate,
      'old_testament' => 'b.canonical_order <= 39 AND NOT ($paulinePredicate)',
      _ => 'b.canonical_order > 39 AND NOT ($paulinePredicate)',
    };
    final selectedVerseCount = verseCounts[selectedCategory]!;
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE bt.translation_id = ? AND $categoryCondition '
      'ORDER BY bt.verse_id '
      'LIMIT 1 OFFSET ?',
      [
        defaultTranslationId,
        ..._paulineEpistleNames,
        random.nextInt(selectedVerseCount),
      ],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return BibleVerse(
      book: '${row['book_name']}',
      chapter: int.tryParse('${row['chapter_number']}') ?? 0,
      verse: int.tryParse('${row['verse_number']}') ?? 0,
      text: '${row['text']}',
    );
  }

  Future<List<BibleLocation>> availableLocations() async {
    final existing = _availableLocationsFuture;
    if (existing != null) return (await existing).toList();

    final database = await _databaseService.open();
    final future = _readAvailableLocations(database);
    _availableLocationsFuture = future;
    try {
      return (await future).toList();
    } catch (_) {
      if (identical(_availableLocationsFuture, future)) {
        _availableLocationsFuture = null;
      }
      rethrow;
    }
  }

  Future<List<BibleLocation>> _readAvailableLocations(Database database) async {
    if (await _hasCompactKjvSchema(database)) {
      final rows = await database.rawQuery(
        'SELECT DISTINCT book_name, chapter_number '
        'FROM kjv_verse '
        'ORDER BY book_number, chapter_number',
      );
      return rows
          .map((row) => BibleLocation(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? 0,
              ))
          .where((location) => location.book.isNotEmpty && location.chapter > 0)
          .toList();
    }
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number '
      'FROM chapter c '
      'JOIN book b ON b.book_id = c.book_id '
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

  Future<List<BibleVerse>> loadChapter(
      {required String book, required int chapter, String? translation}) async {
    final database = await _databaseService.open();
    if (await _hasCompactKjvSchema(database)) {
      if (translation != null &&
          translation.trim().isNotEmpty &&
          !translation.toLowerCase().contains('kjv') &&
          !translation.toLowerCase().contains('king james') &&
          !translation.toLowerCase().contains('authorized')) {
        throw BibleTranslationUnavailableException(translation);
      }
      if (chapter < 1) throw ArgumentError.value(chapter, 'chapter');
      final canonical = await _resolveCompactBook(database, book);
      if (canonical == null) throw ArgumentError.value(book, 'book');
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, verse_text '
        'FROM kjv_verse '
        'WHERE book_name = ? AND chapter_number = ? '
        'ORDER BY verse_number ASC',
        [canonical, chapter],
      );
      if (rows.isEmpty) return const [];
      return rows
          .map((row) => BibleVerse(
                book: '${row['book_name']}',
                chapter: int.tryParse('${row['chapter_number']}') ?? chapter,
                verse: int.tryParse('${row['verse_number']}') ?? 0,
                text: '${row['verse_text']}',
              ))
          .toList();
    }

    final translationId = translation == null
        ? await _defaultTranslationId(database)
        : await _translationIdForName(database, translation);
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE b.name = ? AND c.chapter_number = ? AND bt.translation_id = ? '
      'ORDER BY v.verse_number ASC',
      [book, chapter, translationId],
    );
    return rows
        .map((row) => BibleVerse(
              book: '${row['book_name']}',
              chapter: int.tryParse('${row['chapter_number']}') ?? chapter,
              verse: int.tryParse('${row['verse_number']}') ?? 0,
              text: '${row['text']}',
            ))
        .toList();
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

  Future<String?> _resolveCompactBook(Database database, String book) async {
    final normalized = book.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final rows = await database.rawQuery(
      'SELECT ID, BOOK_NAME FROM BOOK_NAME ORDER BY ID',
    );
    for (final row in rows) {
      final name = '${row['BOOK_NAME']}';
      final canonical = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (canonical == normalized) return name;
    }
    return null;
  }

  Future<int> _translationIdForName(
      Database database, String translation) async {
    final rows = await database.rawQuery(
      'SELECT translation_id FROM translation '
      'WHERE LOWER(name) = LOWER(?) LIMIT 1',
      [translation],
    );
    if (rows.isEmpty) {
      throw BibleTranslationUnavailableException(translation);
    }
    final value = rows.first['translation_id'];
    final translationId = value is int ? value : int.tryParse('$value');
    if (translationId == null) {
      throw BibleTranslationUnavailableException(translation);
    }
    return translationId;
  }

  Future<int> _defaultTranslationId(Database database) async {
    final existing = _defaultTranslationIdFuture;
    if (existing != null) return existing;

    final future = _readDefaultTranslationId(database);
    _defaultTranslationIdFuture = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_defaultTranslationIdFuture, future)) {
        _defaultTranslationIdFuture = null;
      }

      rethrow;
    }
  }

  Future<int> _readDefaultTranslationId(Database database) async {
    final kJvRows = await database.rawQuery(
        'SELECT translation_id FROM translation WHERE LOWER(name) = ? LIMIT 1',
        ['kjv']);
    if (kJvRows.isNotEmpty) {
      final value = kJvRows.first['translation_id'];
      return value is int ? value : int.tryParse('$value') ?? 1;
    }

    final rows = await database.rawQuery(
        'SELECT translation_id FROM translation ORDER BY translation_id ASC LIMIT 1');
    if (rows.isEmpty) return 1;
    final value = rows.first['translation_id'];
    return value is int ? value : int.tryParse('$value') ?? 1;
  }
}
