import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/eden_database_service.dart';

class BibleRepository {
  BibleRepository(this._databaseService);

  final EdenDatabaseService _databaseService;

  Future<DatabaseDiagnostics> inspectDatabase() => _databaseService.diagnostics();

  Future<BibleVerse?> loadDailyVerse({DateTime? date}) async {
    final database = await _databaseService.open();
    final defaultTranslationId = await _defaultTranslationId(database);
    final count = Sqflite.firstIntValue(
      await database.rawQuery(
        'SELECT COUNT(*) FROM verse v JOIN chapter c ON c.chapter_id = v.chapter_id JOIN bible_text bt ON bt.verse_id = v.verse_id WHERE bt.translation_id = ?',
        [defaultTranslationId],
      ),
    ) ?? 0;
    if (count == 0) return null;

    final day = (date ?? DateTime.now()).difference(DateTime(1970)).inDays;
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE bt.translation_id = ? '
      'ORDER BY v.verse_id '
      'LIMIT 1 OFFSET ?',
      [defaultTranslationId, day.remainder(count)],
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
    final database = await _databaseService.open();
    final rows = await database.rawQuery(
      'SELECT DISTINCT b.name AS book_name, c.chapter_number '
      'FROM chapter c '
      'JOIN book b ON b.book_id = c.book_id '
      'ORDER BY b.name, c.chapter_number',
    );
    return rows.map((row) => BibleLocation(
      book: '${row['book_name']}',
      chapter: int.tryParse('${row['chapter_number']}') ?? 0,
    )).where((location) => location.chapter > 0).toList();
  }

  Future<List<BibleVerse>> loadChapter({required String book, required int chapter}) async {
    final database = await _databaseService.open();
    final defaultTranslationId = await _defaultTranslationId(database);
    final rows = await database.rawQuery(
      'SELECT b.name AS book_name, c.chapter_number, v.verse_number, bt.text '
      'FROM verse v '
      'JOIN chapter c ON c.chapter_id = v.chapter_id '
      'JOIN book b ON b.book_id = c.book_id '
      'JOIN bible_text bt ON bt.verse_id = v.verse_id '
      'WHERE b.name = ? AND c.chapter_number = ? AND bt.translation_id = ? '
      'ORDER BY v.verse_number ASC',
      [book, chapter, defaultTranslationId],
    );
    return rows.map((row) => BibleVerse(
      book: '${row['book_name']}',
      chapter: int.tryParse('${row['chapter_number']}') ?? chapter,
      verse: int.tryParse('${row['verse_number']}') ?? 0,
      text: '${row['text']}',
    )).toList();
  }

  Future<int> _defaultTranslationId(Database database) async {
    final kJvRows = await database.rawQuery('SELECT translation_id FROM translation WHERE LOWER(name) = ? LIMIT 1', ['kjv']);
    if (kJvRows.isNotEmpty) {
      final value = kJvRows.first['translation_id'];
      return value is int ? value : int.tryParse('$value') ?? 1;
    }

    final rows = await database.rawQuery('SELECT translation_id FROM translation ORDER BY translation_id ASC LIMIT 1');
    if (rows.isEmpty) return 1;
    final value = rows.first['translation_id'];
    return value is int ? value : int.tryParse('$value') ?? 1;
  }

}
