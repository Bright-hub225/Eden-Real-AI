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

  Database? _database;
  String? _databasePath;

  Future<Database> open() async {
    if (_database != null && _database!.isOpen) return _database!;

    final databasePath = await _resolveDatabasePath();
    final databaseFile = File(databasePath);
    if (!await databaseFile.exists()) {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await databaseFile.writeAsBytes(bytes, flush: true);
    }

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
        final columns = (await database.rawQuery('PRAGMA table_info(${_quote(object.name)})'))
            .map((row) => row['name'] as String)
            .toList();
        final count = Sqflite.firstIntValue(await database.rawQuery('SELECT COUNT(*) FROM ${_quote(object.name)}')) ?? 0;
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

  Map<String, List<String>> _classify(List<DatabaseTableInfo> tables, List<DatabaseObject> objects) {
    final result = <String, List<String>>{for (final category in _categories) category: []};
    for (final table in tables) {
      final values = '${table.name} ${table.columns.join(' ')}'.toLowerCase();
      for (final entry in _categoryTerms.entries) {
        if (entry.value.any(values.contains)) result[entry.key]!.add(table.name);
      }
      if (table.name.toLowerCase().contains('fts') || objects.any((object) => object.name == table.name && (object.sql ?? '').toLowerCase().contains('fts5'))) result['FTS5 tables']!.add(table.name);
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

  static const _categories = ['Bible text tables', 'book tables', 'chapter tables', 'verse tables', "Strong's tables", 'lexicon tables', 'morphology tables', 'cross-reference tables', 'geography tables', 'topic tables', 'FTS5 tables'];
  static const _categoryTerms = <String, List<String>>{
    'Bible text tables': ['bible', 'scripture', 'translation', 'verse_text'],
    'book tables': ['book'],
    'chapter tables': ['chapter'],
    'verse tables': ['verse'],
    "Strong's tables": ['strong'],
    'lexicon tables': ['lexicon', 'lemma'],
    'morphology tables': ['morph'],
    'cross-reference tables': ['cross', 'xref', 'reference'],
    'geography tables': ['geograph', 'place', 'location'],
    'topic tables': ['topic'],
  };
  static Map<String, List<String>> get _emptyCategories => {
    for (final category in _categories) category: <String>[],
  };

  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
