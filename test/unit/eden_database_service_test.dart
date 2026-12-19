import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:eden_bible/core/constants/app_config.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MissingAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw FlutterError('Asset not found: $key');
  }
}

class _ChangedAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    return ByteData.sublistView(Uint8List.fromList([1, 2, 3, 4]));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory documentsDirectory;
  late File userDatabaseFile;
  late String userDatabaseHash;
  late EdenDatabaseService databaseService;
  late String runtimePath;
  late List<Database> simultaneousOpens;

  setUpAll(() async {
    documentsDirectory =
        await Directory.systemTemp.createTemp('eden_database_service_test_');
    userDatabaseFile = File(
        path.join(documentsDirectory.path, UserDatabaseService.databaseName));
    final userDatabase =
        await databaseFactory.openDatabase(userDatabaseFile.path);
    await userDatabase.execute(
      'CREATE TABLE protected_user_record (id INTEGER PRIMARY KEY, value TEXT)',
    );
    await userDatabase.insert('protected_user_record', {'value': 'preserve'});
    await userDatabase.close();
    userDatabaseHash =
        (await sha256.bind(userDatabaseFile.openRead()).first).toString();

    databaseService = EdenDatabaseService(
      documentsDirectoryProvider: () async => documentsDirectory,
    );
    runtimePath = await databaseService.databasePath();
    await File(runtimePath).writeAsString('incomplete previous runtime copy');
    simultaneousOpens = await Future.wait([
      databaseService.open(),
      databaseService.open(),
    ]);
  });

  tearDownAll(() async {
    await databaseService.close();
    if (await documentsDirectory.exists()) {
      await documentsDirectory.delete(recursive: true);
    }
  });

  test('asset configuration identifies the one verified database asset',
      () async {
    final assetFile = File(EdenDatabaseService.assetPath);
    expect(EdenDatabaseService.assetPath,
        'tools/database_audit/eden_bible_complete.db');
    expect(AppConfig.databaseAssetSha256, hasLength(64));
    expect(
      (await sha256.bind(assetFile.openRead()).first).toString(),
      AppConfig.databaseAssetSha256,
    );
    expect(EdenDatabaseService.fileName,
        'eden_bible_complete_${AppConfig.databaseAssetSha256}.db');
  });

  test('initialization validates and opens the actual KJV and HGIB schema',
      () async {
    final database = simultaneousOpens.first;
    final tableNames = (await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
        .map((row) => '${row['name']}')
        .toSet();
    expect(
      tableNames,
      containsAll([
        'BOOK_NAME',
        'VERSE',
        'VERSE_TEXT',
        'INTERLINEAR_WORD',
        'STRONGS_WORD',
        'kjv_translation',
        'kjv_verse',
        'hgib_kjv_verse_map',
        'eden_database_metadata',
      ]),
    );

    expect(
      Sqflite.firstIntValue(
        await database.rawQuery('SELECT COUNT(*) FROM kjv_verse'),
      ),
      31102,
    );
    expect(
      Sqflite.firstIntValue(
        await database.rawQuery('SELECT COUNT(*) FROM INTERLINEAR_WORD'),
      ),
      448105,
    );
    expect(
      Sqflite.firstIntValue(
        await database.rawQuery('SELECT COUNT(*) FROM STRONGS_WORD'),
      ),
      14197,
    );
    expect(
      (await database.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
    expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('coalesces concurrent opens and reuses the initialized connection',
      () async {
    expect(simultaneousOpens, hasLength(2));
    expect(identical(simultaneousOpens.first, simultaneousOpens.last), isTrue);
    expect(identical(await databaseService.open(), simultaneousOpens.first),
        isTrue);
  });

  test('coalesces installation across service instances', () async {
    final isolatedDirectory =
        await Directory.systemTemp.createTemp('eden_concurrent_install_test_');
    final firstService = EdenDatabaseService(
      documentsDirectoryProvider: () async => isolatedDirectory,
    );
    final secondService = EdenDatabaseService(
      documentsDirectoryProvider: () async => isolatedDirectory,
    );
    addTearDown(() async {
      await firstService.close();
      await secondService.close();
      await isolatedDirectory.delete(recursive: true);
    });

    final databases = await Future.wait([
      firstService.open(),
      secondService.open(),
    ]);
    expect(databases, hasLength(2));
    expect(identical(databases.first, databases.last), isFalse);
    expect(
      (await sha256
              .bind(File(await firstService.databasePath()).openRead())
              .first)
          .toString(),
      AppConfig.databaseAssetSha256,
    );
  });

  test('replaces an incomplete runtime copy only after validating the asset',
      () async {
    final runtimeFile = File(runtimePath);
    expect(await runtimeFile.exists(), isTrue);
    expect(
      (await sha256.bind(runtimeFile.openRead()).first).toString(),
      AppConfig.databaseAssetSha256,
    );

    final preservedCopies = documentsDirectory
        .listSync()
        .where((entity) => entity.path.startsWith('$runtimePath.replaced-'))
        .whereType<File>()
        .toList();
    expect(preservedCopies, hasLength(1));
    expect(
      await preservedCopies.single.readAsString(),
      'incomplete previous runtime copy',
    );
  });

  test('prunes accumulated replaced runtime copies after successful recovery',
      () async {
    await databaseService.close();
    await File(runtimePath)
        .writeAsString('incomplete runtime copy', flush: true);
    await File('$runtimePath.replaced-old-a').writeAsString('old copy a');
    await File('$runtimePath.replaced-old-b').writeAsString('old copy b');

    final recoveryService = EdenDatabaseService(
      documentsDirectoryProvider: () async => documentsDirectory,
    );
    await recoveryService.open();
    await recoveryService.close();

    final preservedCopies = documentsDirectory
        .listSync()
        .where((entity) => entity.path.startsWith('$runtimePath.replaced-'))
        .whereType<File>()
        .toList();
    expect(preservedCopies, hasLength(1));
  });

  test('does not modify the separate user database', () async {
    expect(UserDatabaseService.databaseName, 'eden_user_data.db');
    expect(UserDatabaseService.version, 12);
    expect(
        EdenDatabaseService.fileName, isNot(UserDatabaseService.databaseName));
    expect(
      (await sha256.bind(userDatabaseFile.openRead()).first).toString(),
      userDatabaseHash,
    );
    final userDatabase = await databaseFactory.openDatabase(
      userDatabaseFile.path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      final rows = await userDatabase.query('protected_user_record');
      expect(rows.single['value'], 'preserve');
    } finally {
      await userDatabase.close();
    }
  });

  test('reports a missing packaged asset without creating a runtime database',
      () async {
    final isolatedDirectory =
        await Directory.systemTemp.createTemp('eden_missing_asset_test_');
    final service = EdenDatabaseService(
      assetBundle: _MissingAssetBundle(),
      documentsDirectoryProvider: () async => isolatedDirectory,
    );
    addTearDown(() async {
      await service.close();
      await isolatedDirectory.delete(recursive: true);
    });

    await expectLater(service.open(), throwsA(isA<StateError>()));
    expect(await File(await service.databasePath()).exists(), isFalse);
    expect(isolatedDirectory.listSync(), isEmpty);
  });

  test('rejects a changed asset identity without installing it', () async {
    final isolatedDirectory =
        await Directory.systemTemp.createTemp('eden_changed_asset_test_');
    final service = EdenDatabaseService(
      assetBundle: _ChangedAssetBundle(),
      documentsDirectoryProvider: () async => isolatedDirectory,
    );
    final runtimeFile = File(await service.databasePath());
    final existingRuntime =
        await databaseFactory.openDatabase(runtimeFile.path);
    await existingRuntime.execute(
      'CREATE TABLE retained_runtime_record (value TEXT NOT NULL)',
    );
    await existingRuntime.insert(
      'retained_runtime_record',
      {'value': 'keep until replacement validates'},
    );
    await existingRuntime.close();
    final existingRuntimeHash =
        (await sha256.bind(runtimeFile.openRead()).first).toString();
    addTearDown(() async {
      await service.close();
      await isolatedDirectory.delete(recursive: true);
    });

    await expectLater(
      service.open(),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('identity'),
        ),
      ),
    );
    expect(await runtimeFile.exists(), isTrue);
    expect(
      (await sha256.bind(runtimeFile.openRead()).first).toString(),
      existingRuntimeHash,
    );
    final preservedRuntime = await databaseFactory.openDatabase(
      runtimeFile.path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      final records = await preservedRuntime.query('retained_runtime_record');
      expect(records.single['value'], 'keep until replacement validates');
    } finally {
      await preservedRuntime.close();
    }
  });
}
