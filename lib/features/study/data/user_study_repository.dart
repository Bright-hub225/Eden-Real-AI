import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_models.dart';
import '../../../core/database/user_database_service.dart';

class ReadingProgress {
  const ReadingProgress(
      {required this.book,
      required this.chapter,
      this.verse,
      required this.lastOpenedAt});

  final String book;
  final int chapter;
  final int? verse;
  final DateTime lastOpenedAt;
}

class UserBookmark {
  const UserBookmark(
      {required this.id,
      required this.book,
      required this.chapter,
      required this.verse,
      required this.createdAt});

  final int id;
  final String book;
  final int chapter;
  final int verse;
  final DateTime createdAt;
}

class UserHighlight {
  const UserHighlight(
      {required this.id,
      required this.book,
      required this.chapter,
      required this.verse,
      required this.color,
      required this.createdAt,
      required this.updatedAt});

  final int id;
  final String book;
  final int chapter;
  final int verse;
  final String color;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class UserNote {
  const UserNote(
      {required this.id,
      required this.book,
      required this.chapter,
      required this.verse,
      required this.body,
      required this.createdAt,
      required this.updatedAt});

  final int id;
  final String book;
  final int chapter;
  final int verse;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
}

enum UserStudyRecordType { bookmark, highlight, note }

class UserStudyRecord {
  const UserStudyRecord({
    required this.id,
    required this.type,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.recordedAt,
    this.content,
    this.color,
  });

  final int id;
  final UserStudyRecordType type;
  final String book;
  final int chapter;
  final int verse;
  final DateTime recordedAt;
  final String? content;
  final String? color;
}

class UserStudySummary {
  const UserStudySummary(
      {this.progress,
      required this.bookmarkCount,
      required this.highlightCount,
      required this.noteCount});

  final ReadingProgress? progress;
  final int bookmarkCount;
  final int highlightCount;
  final int noteCount;
}

class UserStudyContextRecord {
  const UserStudyContextRecord(
      {required this.sourceType,
      required this.reference,
      required this.content});

  final String sourceType;
  final String reference;
  final String content;
}

class UserStudyRepository {
  UserStudyRepository(this._service, {this.userId, this.databaseOpener});

  final UserDatabaseService _service;
  final String? userId;
  final Future<Database> Function()? databaseOpener;

  Future<Database> _openDatabase() => databaseOpener?.call() ?? _service.open();

  Future<ReadingProgress?> latestProgress() async {
    final database = await _openDatabase();
    final rows = await database.query('reading_progress',
        where: _userWhere,
        whereArgs: _userArgs,
        orderBy: 'last_opened_at DESC',
        limit: 1);
    if (rows.isEmpty) return null;
    return _progressFromRow(rows.first);
  }

  Future<UserStudySummary> summary() async {
    final database = await _openDatabase();
    final progress = await latestProgress();
    final bookmarkCount = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM bookmarks WHERE $_userWhere', _userArgs)) ??
        0;
    final highlightCount = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM highlights WHERE $_userWhere', _userArgs)) ??
        0;
    final noteCount = Sqflite.firstIntValue(await database.rawQuery(
            'SELECT COUNT(*) FROM notes WHERE $_userWhere', _userArgs)) ??
        0;
    return UserStudySummary(
        progress: progress,
        bookmarkCount: bookmarkCount,
        highlightCount: highlightCount,
        noteCount: noteCount);
  }

  Future<void> saveProgress(
      {required BibleLocation location, int? verse}) async {
    final database = await _openDatabase();
    final now = DateTime.now().millisecondsSinceEpoch;
    await database.insert(
        'reading_progress',
        {
          'user_id': userId,
          'book': location.book,
          'chapter': location.chapter,
          'verse': verse,
          'last_opened_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
    await database.insert('reading_history', {
      'user_id': userId,
      'book': location.book,
      'chapter': location.chapter,
      'verse': verse,
      'opened_at': now,
    });
  }

  Future<List<UserBookmark>> bookmarks() async {
    final database = await _openDatabase();
    final rows = await database.query('bookmarks',
        where: _userWhere, whereArgs: _userArgs, orderBy: 'created_at DESC');
    return rows.map(_bookmarkFromRow).toList();
  }

  Future<List<UserHighlight>> highlights({
    required String book,
    required int chapter,
  }) async {
    final database = await _openDatabase();
    final rows = await database.query(
      'highlights',
      where: _combineWhere('book = ? AND chapter = ?'),
      whereArgs: [..._userArgs, book, chapter],
      orderBy: 'updated_at DESC',
    );
    return rows.map(_highlightFromRow).toList();
  }

  Future<List<UserStudyRecord>> records({
    required UserStudyRecordType type,
    String? query,
    DateTime? fromDate,
    DateTime? throughDate,
  }) async {
    if (fromDate != null &&
        throughDate != null &&
        _dateOnly(fromDate).isAfter(_dateOnly(throughDate))) {
      throw ArgumentError.value(
        throughDate,
        'throughDate',
        'Must be on or after fromDate.',
      );
    }

    final (table, dateColumn) = switch (type) {
      UserStudyRecordType.bookmark => ('bookmarks', 'created_at'),
      UserStudyRecordType.highlight => ('highlights', 'updated_at'),
      UserStudyRecordType.note => ('notes', 'updated_at'),
    };
    final where = <String>[_userWhere];
    final whereArgs = <Object?>[..._userArgs];

    if (query != null && query.trim().isNotEmpty) {
      final search = '%${query.trim()}%';
      final searchColumns = <String>[
        "LOWER(book || ' ' || chapter || ':' || verse) LIKE LOWER(?)",
        'LOWER(book) LIKE LOWER(?)',
        if (type == UserStudyRecordType.note) 'LOWER(body) LIKE LOWER(?)',
      ];
      where.add('(${searchColumns.join(' OR ')})');
      whereArgs.addAll(List<Object?>.filled(searchColumns.length, search));
    }
    if (fromDate != null) {
      where.add('$dateColumn >= ?');
      whereArgs.add(_dateOnly(fromDate).millisecondsSinceEpoch);
    }
    if (throughDate != null) {
      where.add('$dateColumn < ?');
      whereArgs.add(
        _dateOnly(throughDate)
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
      );
    }

    final database = await _openDatabase();
    final rows = await database.query(
      table,
      where: where.join(' AND '),
      whereArgs: whereArgs,
      orderBy:
          '$dateColumn DESC, book COLLATE NOCASE ASC, chapter ASC, verse ASC',
    );
    return rows.map((row) {
      final recordedAt = row[dateColumn] as int;
      return UserStudyRecord(
        id: row['id'] as int,
        type: type,
        book: '${row['book']}',
        chapter: row['chapter'] as int,
        verse: row['verse'] as int,
        recordedAt: DateTime.fromMillisecondsSinceEpoch(recordedAt),
        content: type == UserStudyRecordType.note ? '${row['body']}' : null,
        color: type == UserStudyRecordType.highlight ? '${row['color']}' : null,
      );
    }).toList();
  }

  Future<List<UserStudyContextRecord>> contextForQuestion(
      {required String query,
      bool includeNotes = false,
      bool includeBookmarks = false,
      bool includeHighlights = false,
      int limit = 6}) async {
    if (!includeNotes && !includeBookmarks && !includeHighlights) {
      return const [];
    }
    final database = await _openDatabase();
    final records = <UserStudyContextRecord>[];
    final reference = RegExp(
            r'((?:[1-3]\s+)?[A-Za-z]+(?:\s+[A-Za-z]+)*)\s+(\d+)(?::\d+)?',
            caseSensitive: false)
        .firstMatch(query);
    final book = reference?.group(1);
    final chapter = int.tryParse(reference?.group(2) ?? '');
    String? verseWhere(String bookColumn, String chapterColumn) =>
        book == null || chapter == null
            ? null
            : '$bookColumn = ? AND $chapterColumn = ?';
    final verseArgs = book == null || chapter == null
        ? const <Object?>[]
        : <Object?>[book, chapter];
    if (includeNotes) {
      final rows = await database.query('notes',
          orderBy: 'updated_at DESC',
          limit: limit,
          where: _combineWhere(verseWhere('book', 'chapter')),
          whereArgs: [..._userArgs, ...verseArgs]);
      records.addAll(rows.map((row) => UserStudyContextRecord(
          sourceType: 'note',
          reference: '${row['book']} ${row['chapter']}:${row['verse']}',
          content: '${row['body']}')));
    }
    if (includeBookmarks) {
      final rows = await database.query('bookmarks',
          orderBy: 'created_at DESC',
          limit: limit,
          where: _combineWhere(verseWhere('book', 'chapter')),
          whereArgs: [..._userArgs, ...verseArgs]);
      records.addAll(rows.map((row) => UserStudyContextRecord(
          sourceType: 'bookmark',
          reference: '${row['book']} ${row['chapter']}:${row['verse']}',
          content:
              'Bookmarked Scripture at ${row['book']} ${row['chapter']}:${row['verse']}')));
    }
    if (includeHighlights) {
      final rows = await database.query('highlights',
          orderBy: 'updated_at DESC',
          limit: limit,
          where: _combineWhere(verseWhere('book', 'chapter')),
          whereArgs: [..._userArgs, ...verseArgs]);
      records.addAll(rows.map((row) => UserStudyContextRecord(
          sourceType: 'highlight',
          reference: '${row['book']} ${row['chapter']}:${row['verse']}',
          content:
              'Highlighted Scripture at ${row['book']} ${row['chapter']}:${row['verse']} (${row['color']})')));
    }
    return records.take(limit).toList();
  }

  Future<bool> toggleBookmark({required BibleVerse verse}) async {
    final database = await _openDatabase();
    final existing = await database.query('bookmarks',
        where: _combineWhere('book = ? AND chapter = ? AND verse = ?'),
        whereArgs: [..._userArgs, verse.book, verse.chapter, verse.verse],
        limit: 1);
    if (existing.isNotEmpty) {
      await database.delete('bookmarks',
          where: 'id = ?', whereArgs: [existing.first['id']]);
      return false;
    }
    await database.insert('bookmarks', {
      'user_id': userId,
      'book': verse.book,
      'chapter': verse.chapter,
      'verse': verse.verse,
      'created_at': DateTime.now().millisecondsSinceEpoch
    });
    return true;
  }

  Future<int> saveHighlight(
      {required BibleVerse verse, String color = 'blue'}) async {
    final database = await _openDatabase();
    final now = DateTime.now().millisecondsSinceEpoch;
    return database.insert(
        'highlights',
        {
          'user_id': userId,
          'book': verse.book,
          'chapter': verse.chapter,
          'verse': verse.verse,
          'color': color,
          'created_at': now,
          'updated_at': now
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> removeHighlight({required BibleVerse verse}) async {
    final database = await _openDatabase();
    final removed = await database.delete(
      'highlights',
      where: _combineWhere('book = ? AND chapter = ? AND verse = ?'),
      whereArgs: [..._userArgs, verse.book, verse.chapter, verse.verse],
    );
    return removed > 0;
  }

  Future<int> saveNote(
      {required BibleVerse verse, required String body}) async {
    final database = await _openDatabase();
    final now = DateTime.now().millisecondsSinceEpoch;
    return database.insert('notes', {
      'user_id': userId,
      'book': verse.book,
      'chapter': verse.chapter,
      'verse': verse.verse,
      'body': body,
      'created_at': now,
      'updated_at': now
    });
  }

  String get _userWhere => userId == null ? 'user_id IS NULL' : 'user_id = ?';

  List<Object?> get _userArgs => userId == null ? const [] : [userId];

  String _combineWhere(String? contentWhere) =>
      contentWhere == null ? _userWhere : '$_userWhere AND ($contentWhere)';

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  ReadingProgress _progressFromRow(Map<String, Object?> row) => ReadingProgress(
      book: '${row['book']}',
      chapter: row['chapter'] as int,
      verse: row['verse'] as int?,
      lastOpenedAt:
          DateTime.fromMillisecondsSinceEpoch(row['last_opened_at'] as int));
  UserBookmark _bookmarkFromRow(Map<String, Object?> row) => UserBookmark(
      id: row['id'] as int,
      book: '${row['book']}',
      chapter: row['chapter'] as int,
      verse: row['verse'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int));
  UserHighlight _highlightFromRow(Map<String, Object?> row) => UserHighlight(
        id: row['id'] as int,
        book: '${row['book']}',
        chapter: row['chapter'] as int,
        verse: row['verse'] as int,
        color: '${row['color']}',
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
      );
}
