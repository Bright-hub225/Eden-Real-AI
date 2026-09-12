import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/eden_database_service.dart';

class BibleRepository {
  BibleRepository(this._databaseService);

  final EdenDatabaseService _databaseService;

  Future<DatabaseDiagnostics> inspectDatabase() => _databaseService.diagnostics();

  Future<BibleVerse?> loadDailyVerse({DateTime? date}) async {
    final database = await _databaseService.open();
    try {
      final count = Sqflite.firstIntValue(await database.rawQuery('SELECT COUNT(*) FROM verse')) ?? 0;
      if (count == 0) return null;
      final day = (date ?? DateTime.now()).difference(DateTime(1970)).inDays;
      final verseIds = await database.rawQuery(
        'SELECT verse_id FROM verse ORDER BY verse_id LIMIT 1 OFFSET ?',
        [day.remainder(count)],
      );
      if (verseIds.isEmpty) return null;
      final rows = await database.rawQuery(
        'SELECT book_name, chapter_number, verse_number, text '
        'FROM v_verse_reference WHERE verse_id = ? AND translation_id = 1 LIMIT 1',
        [verseIds.first['verse_id']],
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      return BibleVerse(
        book: '${row['book_name']}',
        chapter: int.tryParse('${row['chapter_number']}') ?? 0,
        verse: int.tryParse('${row['verse_number']}') ?? 0,
        text: '${row['text']}',
      );
    } catch (_) {
      final diagnostics = await _databaseService.diagnostics();
      final table = _findVerseTable(diagnostics.tables);
      if (table == null) return null;
      final bookColumn = _findColumn(table.columns, const ['book', 'book_name', 'bookname']);
      final chapterColumn = _findColumn(table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
      final verseColumn = _findColumn(table.columns, const ['verse', 'verse_number', 'versenumber']);
      final textColumn = _findColumn(table.columns, const ['text', 'verse_text', 'versetext', 'content']);
      if (bookColumn == null || chapterColumn == null || verseColumn == null || textColumn == null) return null;
      final count = Sqflite.firstIntValue(await database.rawQuery('SELECT COUNT(*) FROM ${_quote(table.name)}')) ?? 0;
      if (count == 0) return null;
      final day = (date ?? DateTime.now()).difference(DateTime(1970)).inDays;
      final rows = await database.rawQuery(
        'SELECT ${_quote(bookColumn)}, ${_quote(chapterColumn)}, ${_quote(verseColumn)}, ${_quote(textColumn)} '
        'FROM ${_quote(table.name)} ORDER BY ${_quote(bookColumn)}, ${_quote(chapterColumn)}, ${_quote(verseColumn)} LIMIT 1 OFFSET ${day.remainder(count)}',
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      return BibleVerse(
        book: '${row[bookColumn]}',
        chapter: int.tryParse('${row[chapterColumn]}') ?? 0,
        verse: int.tryParse('${row[verseColumn]}') ?? 0,
        text: '${row[textColumn]}',
      );
    }
  }

  Future<List<BibleLocation>> availableLocations() async {
    final diagnostics = await _databaseService.diagnostics();
    final table = _findVerseTable(diagnostics.tables);
    if (table == null) return const [];
    final database = await _databaseService.open();
    final bookColumn = _findColumn(table.columns, const ['book', 'book_name', 'bookname']);
    final chapterColumn = _findColumn(table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
    if (bookColumn == null || chapterColumn == null) return const [];

    final rows = await database.rawQuery(
      'SELECT DISTINCT ${_quote(bookColumn)}, ${_quote(chapterColumn)} '
      'FROM ${_quote(table.name)} ORDER BY ${_quote(bookColumn)}, ${_quote(chapterColumn)}',
    );
    return rows.map((row) => BibleLocation(
      book: '${row[bookColumn]}',
      chapter: int.tryParse('${row[chapterColumn]}') ?? 0,
    )).where((location) => location.chapter > 0).toList();
  }

  Future<List<BibleVerse>> loadChapter({required String book, required int chapter}) async {
    final diagnostics = await _databaseService.diagnostics();
    final table = _findVerseTable(diagnostics.tables);
    if (table == null) return const [];

    final database = await _databaseService.open();
    final columns = table.columns.map((column) => column.toLowerCase()).toSet();
    final bookColumn = _findColumn(table.columns, const ['book', 'book_name', 'bookname']);
    final chapterColumn = _findColumn(table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
    final verseColumn = _findColumn(table.columns, const ['verse', 'verse_number', 'versenumber']);
    final textColumn = _findColumn(table.columns, const ['text', 'verse_text', 'versetext', 'content']);
    if (bookColumn == null || chapterColumn == null || verseColumn == null || textColumn == null || columns.isEmpty) return const [];

    final rows = await database.query(
      table.name,
      columns: [bookColumn, chapterColumn, verseColumn, textColumn],
      where: '"$bookColumn" = ? AND "$chapterColumn" = ?',
      whereArgs: [book, chapter],
      orderBy: '"$verseColumn" ASC',
    );
    return rows.map((row) => BibleVerse(
      book: '${row[bookColumn]}',
      chapter: int.tryParse('${row[chapterColumn]}') ?? chapter,
      verse: int.tryParse('${row[verseColumn]}') ?? 0,
      text: '${row[textColumn]}',
    )).toList();
  }

  DatabaseTableInfo? _findVerseTable(List<DatabaseTableInfo> tables) {
    final referenceView = tables.where((table) => table.name == 'v_verse_reference').firstOrNull;
    if (referenceView != null && _hasVerseColumns(referenceView.columns)) return referenceView;
    for (final table in tables) {
      if (_hasVerseColumns(table.columns)) {
        return table;
      }
    }
    return null;
  }

  bool _hasVerseColumns(List<String> columns) {
    final normalized = columns.map((column) => column.toLowerCase()).toSet();
    return _hasAny(normalized, const ['book', 'book_name', 'bookname']) &&
        _hasAny(normalized, const ['chapter', 'chapter_number', 'chapternumber']) &&
        _hasAny(normalized, const ['verse', 'verse_number', 'versenumber']) &&
        _hasAny(normalized, const ['text', 'verse_text', 'versetext', 'content']);
  }

  String? _findColumn(List<String> columns, List<String> candidates) {
    for (final candidate in candidates) {
      final match = columns.where((column) => column.toLowerCase() == candidate).firstOrNull;
      if (match != null) return match;
    }
    return null;
  }

  bool _hasAny(Set<String> columns, List<String> candidates) => candidates.any(columns.contains);

  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

extension on Iterable<String> {
  String? get firstOrNull => isEmpty ? null : first;
}
