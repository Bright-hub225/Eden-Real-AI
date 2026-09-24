import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_config.dart';
import 'database_models.dart';

class EdenDatabaseService {
  static const assetPath = AppConfig.databaseAsset;
  static const fileName = 'eden_bible_research_1.0.db';
  static Future<void>? _copyInFlight;

  Database? _database;
  String? _databasePath;

  Future<Database> open() async {
    if (_database != null && _database!.isOpen) return _database!;

    final databasePath = await _resolveDatabasePath();
    await _ensureDatabaseAssetCopied(databasePath);

    _database = await openDatabase(databasePath, readOnly: true);
    return _database!;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
    _databasePath = null;
  }

  Future<String> databasePath() => _resolveDatabasePath();

  Future<DatabaseDiagnostics> diagnostics() async {
    final database = await open();
    final databasePath = await _resolveDatabasePath();
    final file = File(databasePath);
    final fileExists = await file.exists();
    if (!fileExists) {
      return DatabaseDiagnostics(
        fileExists: false,
        path: databasePath,
        sizeBytes: 0,
        opened: false,
        integrity: 'not checked',
        foreignKeyViolations: const [],
        userVersion: 0,
        objects: const [],
        tables: const [],
        categories: _emptyCategories,
        error: 'Database file does not exist.',
      );
    }

    try {
      final sizeBytes = await file.length();
      final objects = (await database.rawQuery(
      'SELECT type, name, tbl_name, sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type, name',
      )).map((row) => DatabaseObject(
        type: row['type'] as String,
        name: row['name'] as String,
        tableName: row['tbl_name'] as String,
        sql: row['sql'] as String?,
      )).toList();

      final tables = <DatabaseTableInfo>[];
      for (final object in objects.where((item) => (item.type == 'table' || item.type == 'view') && !item.name.startsWith('sqlite_'))) {
        final isFtsTable = shouldSkipTableInspection(object);
        final columns = isFtsTable
            ? <String>[]
            : (await database.rawQuery('PRAGMA table_info(${_quote(object.name)})'))
                .map((row) => row['name'] as String)
                .toList();
        final count = isFtsTable
            ? 0
            : (Sqflite.firstIntValue(await database.rawQuery('SELECT COUNT(*) FROM ${_quote(object.name)}')) ?? 0);
        tables.add(DatabaseTableInfo(name: object.name, columns: columns, rowCount: count));
      }

      final foreignKeys = (await database.rawQuery('PRAGMA foreign_key_check')).map((row) => row.values.join(' | ')).toList();
      final integrityRows = await database.rawQuery('PRAGMA integrity_check');
      final integrity = integrityRows.isEmpty ? 'unknown' : '${integrityRows.first.values.first}';
      final version = Sqflite.firstIntValue(await database.rawQuery('PRAGMA user_version')) ?? 0;
      final categories = _classify(tables, objects);
      final verseResult = await _readSampleVerse(database, tables);
      return DatabaseDiagnostics(
        fileExists: true,
        path: databasePath,
        sizeBytes: sizeBytes,
        opened: true,
        integrity: integrity,
        foreignKeyViolations: foreignKeys,
        userVersion: version,
        objects: objects,
        tables: tables,
        categories: categories,
        sampleVerse: verseResult.$1,
        sampleVerseError: verseResult.$2,
      );
    } catch (error) {
      return DatabaseDiagnostics(
        fileExists: true,
        path: databasePath,
        sizeBytes: await file.length(),
        opened: false,
        integrity: 'not checked',
        foreignKeyViolations: const [],
        userVersion: 0,
        objects: const [],
        tables: const [],
        categories: _emptyCategories,
        error: '$error',
      );
    }
  }

  Future<String> _resolveDatabasePath() async {
    if (_databasePath != null) return _databasePath!;
    final directory = await getApplicationDocumentsDirectory();
    _databasePath = path.join(directory.path, fileName);
    return _databasePath!;
  }

  Future<void> _ensureDatabaseAssetCopied(String databasePath) async {
    final databaseFile = File(databasePath);
    if (await databaseFile.exists()) return;

    _copyInFlight ??= () async {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await databaseFile.parent.create(recursive: true);
      await databaseFile.writeAsBytes(bytes, flush: true);
    }();

    try {
      await _copyInFlight;
    } finally {
      _copyInFlight = null;
    }
  }

  Future<(BibleVerse?, String?)> _readSampleVerse(Database database, List<DatabaseTableInfo> tables) async {
    final table = tables.where(_looksLikeVerseTable).firstOrNull;
    if (table == null) return (null, 'No table with book, chapter, verse, and text columns was discovered.');
    final book = _findColumn(table.columns, const ['book', 'book_name', 'bookname', 'book_id']);
    final chapter = _findColumn(table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
    final verse = _findColumn(table.columns, const ['verse', 'verse_number', 'versenumber']);
    final text = _findColumn(table.columns, const ['text', 'verse_text', 'versetext', 'content', 'scripture']);
    if (book == null || chapter == null || verse == null || text == null) return (null, 'A candidate table did not expose all verse columns.');
    final rows = await database.rawQuery('SELECT ${_quote(book)}, ${_quote(chapter)}, ${_quote(verse)}, ${_quote(text)} FROM ${_quote(table.name)} LIMIT 1');
    if (rows.isEmpty) return (null, 'The discovered Bible text table is empty.');
    final row = rows.first;
    return (BibleVerse(book: '${row[book]}', chapter: int.tryParse('${row[chapter]}') ?? 0, verse: int.tryParse('${row[verse]}') ?? 0, text: '${row[text]}'), null);
  }

  static bool shouldSkipTableInspection(DatabaseObject object) {
    final name = object.name.toLowerCase();
    final sql = (object.sql ?? '').toLowerCase();
    return name.contains('fts') || sql.contains('fts5') || name.endsWith('_fts');
  }

  Map<String, List<String>> _classify(List<DatabaseTableInfo> tables, List<DatabaseObject> objects) {
    final result = <String, List<String>>{for (final category in _categories) category: []};
    for (final table in tables) {
      final normalizedName = table.name.toLowerCase();
      for (final entry in _categoryTables.entries) {
        if (entry.value.contains(normalizedName)) {
          result[entry.key]!.add(table.name);
        }
      }
      if (objects.any((object) => object.name == table.name && shouldSkipTableInspection(object))) {
        result['FTS5 tables']!.add(table.name);
      }
    }
    return result;
  }

  bool _looksLikeVerseTable(DatabaseTableInfo table) {
    final columns = table.columns.map((column) => column.toLowerCase()).toSet();
    return _hasAny(columns, const ['book', 'book_name', 'bookname', 'book_id']) &&
        _hasAny(columns, const ['chapter', 'chapter_number', 'chapternumber']) &&
        _hasAny(columns, const ['verse', 'verse_number', 'versenumber']) &&
        _hasAny(columns, const ['text', 'verse_text', 'versetext', 'content', 'scripture']);
  }

  String? _findColumn(List<String> columns, List<String> candidates) => columns.where((column) => candidates.contains(column.toLowerCase())).firstOrNull;
  bool _hasAny(Set<String> columns, List<String> candidates) => candidates.any(columns.contains);

  static const _categories = [
    'Bible text tables', 'book tables', 'chapter tables', 'verse tables',
    "Strong's tables", 'lexicon tables', 'morphology tables',
    'cross-reference tables', 'geography tables', 'topic tables',
    'original-language tables', 'FTS5 tables',
  ];
  static const _categoryTables = <String, Set<String>>{
    'Bible text tables': {'bible_text', 'translation'},
    'book tables': {'canon', 'book'},
    'chapter tables': {'chapter'},
    'verse tables': {'verse'},
    "Strong's tables": {'strong_entry', 'bible_strong_link', 'study_strongs', 'study_strong_occurrence'},
    'lexicon tables': {'lexicon_entry'},
    'morphology tables': {'morphology_record', 'original_word_occurrence'},
    'cross-reference tables': {'study_cross_references', 'research_cross_reference'},
    'geography tables': {'bible_place', 'verse_place'},
    'topic tables': {'research_topic', 'research_topic_verse'},
    'original-language tables': {'original_language_verse', 'original_word_occurrence'},
    'FTS5 tables': {'bible_fts', 'sentence_fts', 'study_strong_search'},
  };
  static Map<String, List<String>> get _emptyCategories => {
    for (final category in _categories) category: <String>[],
  };

  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
