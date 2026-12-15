import 'dart:io';
import 'dart:developer' as developer;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_config.dart';
import 'database_models.dart';

class EdenDatabaseService {
  static const assetPath = AppConfig.databaseAsset;
  static const fileName =
      'eden_bible_complete_${AppConfig.databaseAssetSha256}.db';
  static const _databaseCopyChannel =
      MethodChannel('com.example.eden_bible/database_copy');
  static final ValueNotifier<int?> databaseCopyProgress = ValueNotifier(null);
  static final Map<String, Future<void>> _installInFlight = {};
  static Future<DatabaseDiagnostics>? _diagnosticsCache;
  static bool _copyProgressHandlerInstalled = false;
  static const _expectedMetadata = <String, String>{
    'schema_version': '1.0.0',
    'kjv_translation_id': 'eng-kjv2006',
    'kjv_verse_count': '31102',
    'hgib_verse_count': '31103',
    'exact_verse_mapping_count': '31102',
    'unmatched_hgib_verse_count': '1',
    'unmatched_kjv_verse_count': '0',
  };
  static const _expectedRowCounts = <String, int>{
    'BOOK_NAME': 66,
    'VERSE': 31103,
    'VERSE_TEXT': 31103,
    'INTERLINEAR_WORD': 448105,
    'STRONGS_WORD': 14197,
    'kjv_translation': 1,
    'kjv_verse': 31102,
    'hgib_kjv_verse_map': 31102,
    'eden_database_metadata': 14,
  };
  static const _requiredColumns = <String, Set<String>>{
    'BOOK_NAME': {'ID', 'BOOK_NAME'},
    'VERSE': {'ID', 'BOOK_NUMBER', 'CHAPTER_NUMBER', 'VERSE_NUMBER'},
    'VERSE_TEXT': {'VERSE_ID', 'TEXT'},
    'INTERLINEAR_WORD': {
      'ID',
      'VERSE_ID',
      'CONTEXTUAL_FORM',
      'TRANSLITERATED_CONTEXTUAL_FORM',
      'MORPHOLOGY_ID',
      'STRONGS_WORD_ID',
      'ENGLISH',
    },
    'STRONGS_WORD': {
      'ID',
      'LEXICAL_FORM',
      'TRANSLITERATED_LEXICAL_FORM',
      'PART_OF_SPEECH',
      'PHONETIC_SPELLING',
      'DEFINITION',
      'ORIGIN',
      'USAGE',
    },
    'kjv_translation': {
      'translation_id',
      'name',
      'language',
      'edition',
      'source_url',
      'source_format',
      'source_note',
      'license_note',
    },
    'kjv_verse': {
      'kjv_verse_id',
      'book_number',
      'book_code',
      'book_name',
      'chapter_number',
      'verse_number',
      'verse_text',
    },
    'hgib_kjv_verse_map': {
      'hgib_verse_id',
      'kjv_verse_id',
      'mapping_method',
    },
    'eden_database_metadata': {'metadata_key', 'metadata_value'},
  };
  static const _requiredIndexes = <String, (String, List<String>)>{
    'INDEX_INTERLINEAR_WORD_STRONGS_WORD_ID': (
      'INTERLINEAR_WORD',
      ['STRONGS_WORD_ID'],
    ),
    'INDEX_INTERLINEAR_WORD_VERSE_ID': ('INTERLINEAR_WORD', ['VERSE_ID']),
    'INDEX_VERSE_BOOK_CHAPTER_VERSE': (
      'VERSE',
      ['BOOK_NUMBER', 'CHAPTER_NUMBER', 'VERSE_NUMBER'],
    ),
    'idx_hgib_map_kjv_verse': ('hgib_kjv_verse_map', ['kjv_verse_id']),
    'idx_kjv_verse_book_chapter': (
      'kjv_verse',
      ['book_number', 'chapter_number', 'verse_number'],
    ),
    'idx_kjv_verse_book_code': (
      'kjv_verse',
      ['book_code', 'chapter_number', 'verse_number'],
    ),
  };

  static DatabaseRuntimeStatus runtimeStatusForHashes(
    String? runtimeSha256,
    String packagedSha256,
  ) {
    if (runtimeSha256 == null) {
      return DatabaseRuntimeStatus.identityUnverifiable;
    }
    if (runtimeSha256 == packagedSha256) {
      return DatabaseRuntimeStatus.validCurrent;
    }
    return DatabaseRuntimeStatus.validOutdated;
  }

  Database? _database;
  String? _databasePath;
  Future<Database>? _openInFlight;
  final AssetBundle _assetBundle;
  final Future<Directory> Function() _documentsDirectoryProvider;

  EdenDatabaseService({
    AssetBundle? assetBundle,
    Future<Directory> Function()? documentsDirectoryProvider,
  })  : _assetBundle = assetBundle ?? rootBundle,
        _documentsDirectoryProvider =
            documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  Future<Database> open() async {
    if (_database != null && _database!.isOpen) return _database!;
    final pendingOpen = _openInFlight;
    if (pendingOpen != null) return pendingOpen;

    final opening = _openAndValidate();
    _openInFlight = opening;
    try {
      return await opening;
    } finally {
      if (identical(_openInFlight, opening)) _openInFlight = null;
    }
  }

  Future<Database> _openAndValidate() async {
    final stopwatch = Stopwatch()..start();
    final databasePath = await _resolveDatabasePath();
    await _ensurePackagedDatabaseInstalled(databasePath);
    final database = await openDatabase(
      databasePath,
      readOnly: true,
      singleInstance: false,
    );
    _database = database;
    developer.log(
      'Bible database ready in ${stopwatch.elapsedMilliseconds}ms.',
      name: 'eden_database.performance',
    );
    return _database!;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
    _databasePath = null;
    _diagnosticsCache = null;
  }

  Future<String> databasePath() => _resolveDatabasePath();

  Future<DatabaseDiagnostics> diagnostics() async {
    _diagnosticsCache ??= _buildDiagnostics();
    return _diagnosticsCache!;
  }

  Future<DatabaseDiagnostics> _buildDiagnostics() async {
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
      final runtimeSha256 = await _sha256File(file);
      final runtimeStatus = runtimeStatusForHashes(
        runtimeSha256,
        AppConfig.databaseAssetSha256,
      );
      final integrityResult = await database.rawQuery('PRAGMA quick_check(1)');
      final integrity = integrityResult.isEmpty
          ? 'check unavailable'
          : '${integrityResult.first.values.first}';
      final objects = (await database.rawQuery(
        'SELECT type, name, tbl_name, sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type, name',
      ))
          .map((row) => DatabaseObject(
                type: row['type'] as String,
                name: row['name'] as String,
                tableName: row['tbl_name'] as String,
                sql: row['sql'] as String?,
              ))
          .toList();

      final tables = <DatabaseTableInfo>[];
      final quickCountTables = _expectedRowCounts.keys
          .map((tableName) => tableName.toLowerCase())
          .toSet();
      for (final object in objects.where((item) =>
          (item.type == 'table' || item.type == 'view') &&
          !item.name.startsWith('sqlite_'))) {
        final isFtsTable = shouldSkipTableInspection(object);
        final columns = isFtsTable
            ? <String>[]
            : (await database
                    .rawQuery('PRAGMA table_info(${_quote(object.name)})'))
                .map((row) => row['name'] as String)
                .toList();
        final count = isFtsTable ||
                !quickCountTables.contains(object.name.toLowerCase())
            ? 0
            : (Sqflite.firstIntValue(await database
                    .rawQuery('SELECT COUNT(*) FROM ${_quote(object.name)}')) ??
                0);
        tables.add(DatabaseTableInfo(
            name: object.name, columns: columns, rowCount: count));
      }

      final version = Sqflite.firstIntValue(
              await database.rawQuery('PRAGMA user_version')) ??
          0;
      final categories = _classify(tables, objects);
      final verseResult = await _readSampleVerse(database, tables);
      return DatabaseDiagnostics(
        fileExists: true,
        path: databasePath,
        sizeBytes: sizeBytes,
        opened: true,
        integrity: integrity,
        foreignKeyViolations: const [],
        userVersion: version,
        objects: objects,
        tables: tables,
        categories: categories,
        sampleVerse: verseResult.$1,
        sampleVerseError: verseResult.$2,
        runtimeStatus: runtimeStatus,
        runtimeSha256: runtimeSha256,
        packagedSha256: AppConfig.databaseAssetSha256,
        identityExplanation: runtimeStatus == DatabaseRuntimeStatus.validCurrent
            ? 'Runtime database hash matches the packaged asset manifest.'
            : 'Runtime database identity does not match the packaged asset.',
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
    final directory = await _documentsDirectoryProvider();
    _databasePath = path.join(directory.path, fileName);
    return _databasePath!;
  }

  Future<String?> _sha256File(File file) async {
    if (!await file.exists()) return null;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<void> _ensurePackagedDatabaseInstalled(String databasePath) async {
    final pendingInstall = _installInFlight[databasePath];
    if (pendingInstall != null) return pendingInstall;

    final install = _installAndValidateDatabase(File(databasePath));
    _installInFlight[databasePath] = install;
    try {
      await install;
    } finally {
      if (identical(_installInFlight[databasePath], install)) {
        _installInFlight.remove(databasePath);
      }
    }
  }

  Future<void> _installAndValidateDatabase(File databaseFile) async {
    await databaseFile.parent.create(recursive: true);

    if (await databaseFile.exists()) {
      final runtimeHash = await _sha256File(databaseFile);
      if (runtimeHash == AppConfig.databaseAssetSha256) {
        final runtimeDatabase = await openDatabase(
          databaseFile.path,
          readOnly: true,
          singleInstance: false,
        );
        try {
          await _validateUpdatedDatabase(
            runtimeDatabase,
            fullContentChecks: false,
          );
        } finally {
          await runtimeDatabase.close();
        }
        return;
      }
    }

    final stagingFile = File('${databaseFile.path}.partial');
    final writeFile = File('${stagingFile.path}.copying');
    if (await stagingFile.exists()) await stagingFile.delete();
    if (await writeFile.exists()) await writeFile.delete();

    try {
      await _copyPackagedAsset(stagingFile, writeFile);
      final stagedHash = await _sha256File(stagingFile);
      if (stagedHash != AppConfig.databaseAssetSha256) {
        throw StateError(
          'The staged Bible database SHA-256 does not match the packaged asset identity.',
        );
      }

      final stagedDatabase = await openDatabase(
        stagingFile.path,
        readOnly: true,
        singleInstance: false,
      );
      try {
        await _validateUpdatedDatabase(stagedDatabase);
      } finally {
        await stagedDatabase.close();
      }

      await _replaceRuntimeDatabase(stagingFile, databaseFile);
      final installedHash = await _sha256File(databaseFile);
      if (installedHash != AppConfig.databaseAssetSha256) {
        throw StateError(
          'The installed Bible database failed identity validation.',
        );
      }
    } finally {
      if (stagingFile.existsSync()) await stagingFile.delete();
      if (writeFile.existsSync()) await writeFile.delete();
      databaseCopyProgress.value = null;
    }
  }

  Future<void> _copyPackagedAsset(
    File stagingFile,
    File writeFile,
  ) async {
    if (Platform.isAndroid) {
      _installCopyProgressHandler();
      databaseCopyProgress.value = 0;
      final copied = await _databaseCopyChannel.invokeMethod<bool>(
        'copyDatabaseAsset',
        {
          'assetPath': assetPath,
          'destinationPath': stagingFile.path,
          'expectedSha256': AppConfig.databaseAssetSha256,
        },
      );
      if (copied != true ||
          !await stagingFile.exists() ||
          await stagingFile.length() == 0) {
        throw StateError(
          'The packaged Bible database could not be copied to staging storage.',
        );
      }
      return;
    }

    late final ByteData data;
    try {
      data = await _assetBundle.load(assetPath);
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StateError(
            'Could not load packaged Bible database "$assetPath": $error'),
        stackTrace,
      );
    }
    final bytes =
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (bytes.isEmpty) {
      throw StateError('The packaged Bible database asset is empty.');
    }
    final assetHash = sha256.convert(bytes).toString();
    if (assetHash != AppConfig.databaseAssetSha256) {
      throw StateError(
        'The packaged Bible database asset identity does not match AppConfig.',
      );
    }
    await writeFile.writeAsBytes(bytes, flush: true);
    await writeFile.rename(stagingFile.path);
  }

  Future<void> _replaceRuntimeDatabase(
    File stagingFile,
    File databaseFile,
  ) async {
    File? preservedRuntime;
    if (await databaseFile.exists()) {
      preservedRuntime = File(
        '${databaseFile.path}.replaced-${DateTime.now().microsecondsSinceEpoch}',
      );
      await databaseFile.rename(preservedRuntime.path);
    }

    try {
      await stagingFile.rename(databaseFile.path);
      await _prunePreservedRuntimeCopies(databaseFile);
    } catch (_) {
      if (preservedRuntime != null &&
          !await databaseFile.exists() &&
          await preservedRuntime.exists()) {
        await preservedRuntime.rename(databaseFile.path);
      }
      rethrow;
    }
  }

  Future<void> _prunePreservedRuntimeCopies(File databaseFile) async {
    final parent = databaseFile.parent;
    if (!await parent.exists()) return;
    final prefix = '${databaseFile.path}.replaced-';
    final preserved = <File>[];
    await for (final entity in parent.list()) {
      if (entity is File && entity.path.startsWith(prefix)) {
        preserved.add(entity);
      }
    }
    preserved.sort(
      (left, right) => right.path.compareTo(left.path),
    );
    for (final file in preserved.skip(1)) {
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> _validateUpdatedDatabase(
    Database database, {
    bool fullContentChecks = true,
  }) async {
    if (fullContentChecks) {
      final integrityRows = await database.rawQuery('PRAGMA integrity_check');
      if (integrityRows.length != 1 ||
          '${integrityRows.first.values.first}'.toLowerCase() != 'ok') {
        throw StateError(
          'The packaged Bible database failed PRAGMA integrity_check.',
        );
      }

      final foreignKeyViolations =
          await database.rawQuery('PRAGMA foreign_key_check');
      if (foreignKeyViolations.isNotEmpty) {
        throw StateError(
          'The packaged Bible database contains '
          '${foreignKeyViolations.length} foreign-key violation(s).',
        );
      }
    }

    final tables = (await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
        .map((row) => '${row['name']}')
        .toSet();
    for (final table in _requiredColumns.keys) {
      if (!tables.contains(table)) {
        throw StateError(
          'The packaged Bible database is missing required table "$table".',
        );
      }
      final columns = (await database.rawQuery(
        'PRAGMA table_info(${_quote(table)})',
      ))
          .map((row) => '${row['name']}')
          .toSet();
      final missingColumns = _requiredColumns[table]!.difference(columns);
      if (missingColumns.isNotEmpty) {
        throw StateError(
          'The packaged Bible database table "$table" is missing columns: '
          '${missingColumns.join(', ')}.',
        );
      }
    }

    final metadataRows = await database.rawQuery(
      'SELECT metadata_key, metadata_value FROM eden_database_metadata',
    );
    final metadata = {
      for (final row in metadataRows)
        '${row['metadata_key']}': '${row['metadata_value']}',
    };
    for (final entry in _expectedMetadata.entries) {
      if (metadata[entry.key] != entry.value) {
        throw StateError(
          'Bible database metadata "${entry.key}" must be "${entry.value}".',
        );
      }
    }

    final userVersion = Sqflite.firstIntValue(
          await database.rawQuery('PRAGMA user_version'),
        ) ??
        0;
    if (userVersion != 0) {
      throw StateError(
        'The packaged Bible database user_version must be 0; found $userVersion.',
      );
    }

    if (fullContentChecks) {
      for (final entry in _expectedRowCounts.entries) {
        final actual = Sqflite.firstIntValue(
              await database.rawQuery(
                'SELECT COUNT(*) FROM ${_quote(entry.key)}',
              ),
            ) ??
            0;
        if (actual != entry.value) {
          throw StateError(
            'Bible database table "${entry.key}" contains $actual rows; '
            '${entry.value} are required.',
          );
        }
      }
    }

    if (fullContentChecks) {
      final kjvCounts = await database.rawQuery(
        'SELECT COUNT(DISTINCT book_number) AS books, '
        'COUNT(DISTINCT book_number || \':\' || chapter_number) AS chapters, '
        'SUM(CASE WHEN trim(verse_text) = \'\' THEN 1 ELSE 0 END) AS empty_verses '
        'FROM kjv_verse',
      );
      final kjvCount = kjvCounts.single;
      if (kjvCount['books'] != 66 ||
          kjvCount['chapters'] != 1189 ||
          kjvCount['empty_verses'] != 0) {
        throw StateError(
          'The KJV database must contain 66 books, 1,189 chapters, and no empty verses.',
        );
      }

      final translationRows = await database.rawQuery(
        'SELECT 1 FROM kjv_translation WHERE translation_id = ? LIMIT 1',
        ['eng-kjv2006'],
      );
      if (translationRows.isEmpty) {
        throw StateError(
          'The packaged Bible database is missing its expected KJV translation record.',
        );
      }
    }

    for (final entry in _requiredIndexes.entries) {
      final index = await database.rawQuery(
        'SELECT tbl_name FROM sqlite_master '
        'WHERE type = \'index\' AND name = ?',
        [entry.key],
      );
      if (index.isEmpty || index.first['tbl_name'] != entry.value.$1) {
        throw StateError(
          'The packaged Bible database is missing required index "${entry.key}".',
        );
      }
      final columns = await database.rawQuery(
        'PRAGMA index_info(${_quote(entry.key)})',
      );
      final indexedColumns = columns.map((row) => '${row['name']}').toList();
      if (!_sameColumns(indexedColumns, entry.value.$2)) {
        throw StateError(
          'The packaged Bible database index "${entry.key}" has unexpected columns.',
        );
      }
    }

    if (!await _hasUniqueIndex(
          database,
          'kjv_verse',
          const ['book_number', 'chapter_number', 'verse_number'],
        ) ||
        !await _hasUniqueIndex(
          database,
          'hgib_kjv_verse_map',
          const ['kjv_verse_id'],
        )) {
      throw StateError(
        'The packaged Bible database is missing required unique constraints.',
      );
    }

    const requiredForeignKeys = [
      ('INTERLINEAR_WORD', 'VERSE_ID', 'VERSE', 'ID'),
      ('kjv_verse', 'book_number', 'BOOK_NAME', 'ID'),
      ('hgib_kjv_verse_map', 'hgib_verse_id', 'VERSE', 'ID'),
      ('hgib_kjv_verse_map', 'kjv_verse_id', 'kjv_verse', 'kjv_verse_id'),
    ];
    for (final (table, column, referencedTable, referencedColumn)
        in requiredForeignKeys) {
      if (!await _hasForeignKey(
        database,
        table,
        column,
        referencedTable,
        referencedColumn,
      )) {
        throw StateError(
          'The packaged Bible database is missing the required '
          'foreign key $table.$column -> $referencedTable.$referencedColumn.',
        );
      }
    }

    if (fullContentChecks) {
      final invalidStrongReferences = Sqflite.firstIntValue(
            await database.rawQuery(
              'SELECT COUNT(*) FROM INTERLINEAR_WORD i '
              'WHERE i.STRONGS_WORD_ID <> \'-\' '
              'AND NOT EXISTS (SELECT 1 FROM STRONGS_WORD s '
              'WHERE s.ID = i.STRONGS_WORD_ID)',
            ),
          ) ??
          0;
      if (invalidStrongReferences != 0) {
        throw StateError(
          'The packaged Bible database contains $invalidStrongReferences '
          'interlinear Strong reference(s) without a lexicon entry.',
        );
      }

      final invalidMappings = Sqflite.firstIntValue(
            await database.rawQuery(
              'SELECT COUNT(*) FROM hgib_kjv_verse_map m '
              'JOIN VERSE h ON h.ID = m.hgib_verse_id '
              'JOIN kjv_verse k ON k.kjv_verse_id = m.kjv_verse_id '
              'WHERE h.BOOK_NUMBER <> k.book_number '
              'OR h.CHAPTER_NUMBER <> k.chapter_number '
              'OR h.VERSE_NUMBER <> k.verse_number',
            ),
          ) ??
          0;
      if (invalidMappings != 0) {
        throw StateError(
          'The packaged Bible database contains $invalidMappings '
          'HGIB-to-KJV mapping(s) with mismatched verse coordinates.',
        );
      }

      final unmappedThirdJohn = Sqflite.firstIntValue(
            await database.rawQuery(
              'SELECT COUNT(*) FROM VERSE v '
              'JOIN BOOK_NAME b ON b.ID = v.BOOK_NUMBER '
              'LEFT JOIN hgib_kjv_verse_map m ON m.hgib_verse_id = v.ID '
              'WHERE b.BOOK_NAME = \'3 John\' AND v.CHAPTER_NUMBER = 1 '
              'AND v.VERSE_NUMBER = 15 AND m.hgib_verse_id IS NULL',
            ),
          ) ??
          0;
      if (unmappedThirdJohn != 1) {
        throw StateError(
          'HGIB 3 John 1:15 must remain present and unmapped.',
        );
      }
    }
  }

  Future<bool> _hasUniqueIndex(
    Database database,
    String table,
    List<String> expectedColumns,
  ) async {
    final indexes = await database.rawQuery(
      'PRAGMA index_list(${_quote(table)})',
    );
    for (final index in indexes.where((row) => row['unique'] == 1)) {
      final columns = await database.rawQuery(
        'PRAGMA index_info(${_quote('${index['name']}')})',
      );
      if (_sameColumns(
        columns.map((row) => '${row['name']}').toList(),
        expectedColumns,
      )) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _hasForeignKey(
    Database database,
    String table,
    String column,
    String referencedTable,
    String referencedColumn,
  ) async {
    final rows = await database.rawQuery(
      'PRAGMA foreign_key_list(${_quote(table)})',
    );
    for (final row in rows) {
      if (row['table'] != referencedTable || row['from'] != column) continue;
      if (row['to'] == referencedColumn) return true;
      if (row['to'] == null) {
        final referencedColumns = await database.rawQuery(
          'PRAGMA table_info(${_quote(referencedTable)})',
        );
        return referencedColumns.any(
          (referencedRow) =>
              referencedRow['name'] == referencedColumn &&
              referencedRow['pk'] == 1,
        );
      }
    }
    return false;
  }

  bool _sameColumns(List<String> actual, List<String> expected) =>
      actual.length == expected.length &&
      List.generate(actual.length, (index) => actual[index] == expected[index])
          .every((matches) => matches);

  static void _installCopyProgressHandler() {
    if (_copyProgressHandlerInstalled) return;
    _databaseCopyChannel.setMethodCallHandler((call) async {
      if (call.method != 'copyProgress') {
        throw MissingPluginException(
            'Unsupported database copy callback: ${call.method}');
      }
      final bytesCopied = call.arguments;
      if (bytesCopied is! int || bytesCopied < 0) {
        throw PlatformException(
          code: 'invalid_database_copy_progress',
          message: 'The database copy reported invalid progress.',
        );
      }
      databaseCopyProgress.value = bytesCopied;
    });
    _copyProgressHandlerInstalled = true;
  }

  Future<(BibleVerse?, String?)> _readSampleVerse(
      Database database, List<DatabaseTableInfo> tables) async {
    final table = tables.where(_looksLikeVerseTable).firstOrNull;
    if (table == null) {
      return (
        null,
        'No table with book, chapter, verse, and text columns was discovered.'
      );
    }
    final book = _findColumn(
        table.columns, const ['book', 'book_name', 'bookname', 'book_id']);
    final chapter = _findColumn(
        table.columns, const ['chapter', 'chapter_number', 'chapternumber']);
    final verse = _findColumn(
        table.columns, const ['verse', 'verse_number', 'versenumber']);
    final text = _findColumn(table.columns,
        const ['text', 'verse_text', 'versetext', 'content', 'scripture']);
    if (book == null || chapter == null || verse == null || text == null) {
      return (null, 'A candidate table did not expose all verse columns.');
    }
    final rows = await database.rawQuery(
        'SELECT ${_quote(book)}, ${_quote(chapter)}, ${_quote(verse)}, ${_quote(text)} FROM ${_quote(table.name)} LIMIT 1');
    if (rows.isEmpty) {
      return (null, 'The discovered Bible text table is empty.');
    }
    final row = rows.first;
    return (
      BibleVerse(
          book: '${row[book]}',
          chapter: int.tryParse('${row[chapter]}') ?? 0,
          verse: int.tryParse('${row[verse]}') ?? 0,
          text: '${row[text]}'),
      null
    );
  }

  static bool shouldSkipTableInspection(DatabaseObject object) {
    final name = object.name.toLowerCase();
    final sql = (object.sql ?? '').toLowerCase();
    return name.contains('fts') ||
        sql.contains('fts5') ||
        name.endsWith('_fts');
  }

  Map<String, List<String>> _classify(
      List<DatabaseTableInfo> tables, List<DatabaseObject> objects) {
    final result = <String, List<String>>{
      for (final category in _categories) category: []
    };
    for (final table in tables) {
      final normalizedName = table.name.toLowerCase();
      for (final entry in _categoryTables.entries) {
        if (entry.value.any((name) => name.toLowerCase() == normalizedName)) {
          result[entry.key]!.add(table.name);
        }
      }
      if (objects.any((object) =>
          object.name == table.name && shouldSkipTableInspection(object))) {
        result['FTS5 tables']!.add(table.name);
      }
    }
    return result;
  }

  bool _looksLikeVerseTable(DatabaseTableInfo table) {
    final columns = table.columns.map((column) => column.toLowerCase()).toSet();
    return _hasAny(
            columns, const ['book', 'book_name', 'bookname', 'book_id']) &&
        _hasAny(
            columns, const ['chapter', 'chapter_number', 'chapternumber']) &&
        _hasAny(columns, const ['verse', 'verse_number', 'versenumber']) &&
        _hasAny(columns,
            const ['text', 'verse_text', 'versetext', 'content', 'scripture']);
  }

  String? _findColumn(List<String> columns, List<String> candidates) => columns
      .where((column) => candidates.contains(column.toLowerCase()))
      .firstOrNull;
  bool _hasAny(Set<String> columns, List<String> candidates) =>
      candidates.any(columns.contains);

  static const _categories = [
    'Bible text tables',
    'book tables',
    'chapter tables',
    'verse tables',
    "Strong's tables",
    'lexicon tables',
    'morphology tables',
    'cross-reference tables',
    'geography tables',
    'topic tables',
    'original-language tables',
    'FTS5 tables',
  ];
  static const _categoryTables = <String, Set<String>>{
    'Bible text tables': {'kjv_verse', 'kjv_translation'},
    'book tables': {'BOOK_NAME'},
    'chapter tables': {},
    'verse tables': {'kjv_verse', 'VERSE'},
    "Strong's tables": {'STRONGS_WORD'},
    'lexicon tables': {'STRONGS_WORD'},
    'morphology tables': {'INTERLINEAR_WORD'},
    'cross-reference tables': {},
    'geography tables': {},
    'topic tables': {},
    'original-language tables': {
      'VERSE',
      'VERSE_TEXT',
      'INTERLINEAR_WORD',
    },
    'FTS5 tables': {},
  };
  static Map<String, List<String>> get _emptyCategories => {
        for (final category in _categories) category: <String>[],
      };

  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
