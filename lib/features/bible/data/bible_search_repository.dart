import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/eden_database_service.dart';
import '../domain/bible_reference_parser.dart';

class BibleSearchResult {
  const BibleSearchResult({required this.verse, required this.total});

  final BibleVerse verse;
  final int total;
}

class BibleSearchRepository {
  BibleSearchRepository(this._databaseService);

  final EdenDatabaseService _databaseService;

  Future<List<String>> availableTranslations() async {
    final database = await _databaseService.open();
    try {
      final rows = await database.query('translation', columns: ['name'], where: 'name IS NOT NULL', orderBy: 'name ASC');
      return rows.map((row) => '${row['name']}').where((name) => name.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<BibleSearchResult>> search(String query, {int limit = 30, int offset = 0, String? translation}) async {
    final diagnostics = await _databaseService.diagnostics();
    final table = _findVerseTable(diagnostics.tables);
    if (table == null) return const [];
    final database = await _databaseService.open();
    final book = _findColumn(table.columns, const ['book', 'book_name', 'bookname']);
    final chapter = _findColumn(table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
    final verse = _findColumn(table.columns, const ['verse', 'verse_number', 'versenumber']);
    final text = _findColumn(table.columns, const ['text', 'verse_text', 'versetext', 'content']);
    if (book == null || chapter == null || verse == null || text == null) return const [];

    final parser = BibleReferenceParser(await _locations(database, table, book, chapter));
    final reference = parser.parse(query);
    if (reference != null && translation != null) {
      final translated = await _searchReference(database, reference, translation, limit, offset);
      if (translated != null) return translated;
    }
    final where = <String>[];
    final args = <Object?>[];
    if (reference != null) {
      where.add('${_quote(book)} = ? AND ${_quote(chapter)} = ?');
      args.addAll([reference.book, reference.chapter]);
      if (reference.startVerse != null) {
        where.add('${_quote(verse)} BETWEEN ? AND ?');
        args.addAll([reference.startVerse, reference.endVerse ?? reference.startVerse]);
      }
    } else {
      final ftsRows = await _searchFts(database, query, limit, offset, translation);
      if (ftsRows != null) return ftsRows;
      where.add('${_quote(text)} LIKE ?');
      args.add('%$query%');
    }
    final whereSql = where.join(' AND ');
    final count = Sqflite.firstIntValue(await database.rawQuery('SELECT COUNT(*) FROM ${_quote(table.name)} WHERE $whereSql', args)) ?? 0;
    final rows = await database.query(table.name, columns: [book, chapter, verse, text], where: whereSql, whereArgs: args, orderBy: '${_quote(book)}, ${_quote(chapter)}, ${_quote(verse)}', limit: limit, offset: offset);
    return rows.map((row) => BibleSearchResult(verse: BibleVerse(book: '${row[book]}', chapter: int.tryParse('${row[chapter]}') ?? 0, verse: int.tryParse('${row[verse]}') ?? 0, text: '${row[text]}'), total: count)).toList();
  }

  Future<List<BibleSearchResult>?> _searchFts(Database database, String query, int limit, int offset, String? translation) async {
    try {
      final join = translation == null ? '' : ' JOIN bible_text bt ON bt.text_id = CAST(bible_fts.text_id AS INTEGER) JOIN translation t ON t.translation_id = bt.translation_id';
      final translationWhere = translation == null ? '' : ' AND t.name = ?';
      final args = translation == null ? <Object?>[query.replaceAll('"', '')] : <Object?>[query.replaceAll('"', ''), translation];
      args.addAll([limit, offset]);
      final rows = await database.rawQuery('SELECT bible_fts.book_name, bible_fts.chapter_number, bible_fts.verse_number, bible_fts.text FROM bible_fts$join WHERE bible_fts MATCH ?$translationWhere ORDER BY bm25(bible_fts) LIMIT ? OFFSET ?', args);
      if (rows.isEmpty) return const [];
      return rows.map((row) => BibleSearchResult(verse: BibleVerse(book: '${row['book_name']}', chapter: int.tryParse('${row['chapter_number']}') ?? 0, verse: int.tryParse('${row['verse_number']}') ?? 0, text: '${row['text']}'), total: rows.length)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<List<BibleSearchResult>?> _searchReference(Database database, BibleReference reference, String translation, int limit, int offset) async {
    try {
      final where = reference.startVerse == null ? 'book_name = ? AND chapter_number = ? AND translation = ?' : 'book_name = ? AND chapter_number = ? AND verse_number BETWEEN ? AND ? AND translation = ?';
      final args = reference.startVerse == null ? <Object?>[reference.book, reference.chapter, translation] : <Object?>[reference.book, reference.chapter, reference.startVerse, reference.endVerse ?? reference.startVerse, translation];
      final rows = await database.query('v_verse_reference', columns: const ['book_name', 'chapter_number', 'verse_number', 'text'], where: where, whereArgs: args, orderBy: 'verse_number ASC', limit: limit, offset: offset);
      return rows.map((row) => BibleSearchResult(verse: BibleVerse(book: '${row['book_name']}', chapter: int.tryParse('${row['chapter_number']}') ?? reference.chapter, verse: int.tryParse('${row['verse_number']}') ?? 0, text: '${row['text']}'), total: rows.length)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<List<BibleLocation>> _locations(Database database, DatabaseTableInfo table, String book, String chapter) async {
    final rows = await database.rawQuery('SELECT DISTINCT ${_quote(book)}, ${_quote(chapter)} FROM ${_quote(table.name)}');
    return rows.map((row) => BibleLocation(book: '${row[book]}', chapter: int.tryParse('${row[chapter]}') ?? 0)).toList();
  }

  DatabaseTableInfo? _findVerseTable(List<DatabaseTableInfo> tables) => tables.where((table) {
    final columns = table.columns.map((column) => column.toLowerCase()).toSet();
    return _hasAny(columns, const ['book', 'book_name', 'bookname']) && _hasAny(columns, const ['chapter', 'chapter_number', 'chapternumber']) && _hasAny(columns, const ['verse', 'verse_number', 'versenumber']) && _hasAny(columns, const ['text', 'verse_text', 'versetext', 'content']);
  }).firstOrNull;

  String? _findColumn(List<String> columns, List<String> candidates) => columns.where((column) => candidates.contains(column.toLowerCase())).firstOrNull;
  bool _hasAny(Set<String> columns, List<String> candidates) => candidates.any(columns.contains);
  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
