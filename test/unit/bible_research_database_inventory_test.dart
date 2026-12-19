import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database database;

  setUpAll(() async {
    final assetFile = File(
      'tools${Platform.pathSeparator}database_audit'
      '${Platform.pathSeparator}eden_bible_complete.db',
    ).absolute;
    expect(assetFile.existsSync(), isTrue);
    database = await databaseFactory.openDatabase(
      assetFile.path,
      options: OpenDatabaseOptions(readOnly: true),
    );
  });

  tearDownAll(() async {
    await database.close();
  });

  test('packaged database has a valid complete Bible schema', () async {
    final tables = await database.rawQuery(
      'SELECT name FROM sqlite_master WHERE type IN (\'table\', \'view\')',
    );
    final names = tables.map((row) => '${row['name']}').toSet();
    expect(
        names,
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
        ]));

    for (final (table, expectedRows) in [
      ('BOOK_NAME', 66),
      ('VERSE', 31103),
      ('VERSE_TEXT', 31103),
      ('INTERLINEAR_WORD', 448105),
      ('STRONGS_WORD', 14197),
      ('kjv_translation', 1),
      ('kjv_verse', 31102),
      ('hgib_kjv_verse_map', 31102),
      ('eden_database_metadata', 14),
    ]) {
      final count = Sqflite.firstIntValue(
        await database.rawQuery('SELECT COUNT(*) FROM "$table"'),
      );
      expect(count, expectedRows, reason: table);
    }

    expect(
      (await database.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
    expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);

    final kjvVerse = await database.rawQuery(
      'SELECT verse_text FROM kjv_verse '
      'WHERE book_number = 43 AND chapter_number = 3 AND verse_number = 16',
    );
    expect(kjvVerse.single['verse_text'], isNotEmpty);

    final unmappedVerse = await database.rawQuery(
      'SELECT v.ID FROM VERSE v '
      'JOIN BOOK_NAME b ON b.ID = v.BOOK_NUMBER '
      'LEFT JOIN hgib_kjv_verse_map m ON m.hgib_verse_id = v.ID '
      'WHERE b.BOOK_NAME = \'3 John\' AND v.CHAPTER_NUMBER = 1 '
      'AND v.VERSE_NUMBER = 15 AND m.hgib_verse_id IS NULL',
    );
    expect(unmappedVerse, hasLength(1));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
