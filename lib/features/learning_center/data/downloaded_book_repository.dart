import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../domain/downloaded_book.dart';

class DownloadedBookRepository {
  DownloadedBookRepository(this._databaseService);

  final UserDatabaseService _databaseService;

  Future<List<DownloadedBook>> all() async {
    final database = await _databaseService.open();
    final rows = await database.query(
      'learning_downloaded_books',
      orderBy: 'downloaded_at DESC',
    );
    final books = <DownloadedBook>[];
    for (final row in rows) {
      final decoded = jsonDecode(row['book_json'] as String);
      if (decoded is! Map) {
        throw const FormatException(
            'Stored downloaded book metadata is malformed.');
      }
      final book = DownloadedBook.fromJson(
        decoded.map((key, value) => MapEntry('$key', value)),
      );
      final available = await File(book.localPdfPath).exists();
      books.add(book.copyWith(localFileAvailable: available));
    }
    return List.unmodifiable(books);
  }

  Future<void> save(DownloadedBook book) async {
    final database = await _databaseService.open();
    await database.insert(
      'learning_downloaded_books',
      {
        'book_id': book.id,
        'book_json': jsonEncode(book.toJson()),
        'local_pdf_path': book.localPdfPath,
        'downloaded_at': book.downloadCompletedAt.millisecondsSinceEpoch,
        'last_opened_at': book.lastOpenedAt?.millisecondsSinceEpoch,
        'open_count': book.openCount,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(int id) async {
    final database = await _databaseService.open();
    await database.delete(
      'learning_downloaded_books',
      where: 'book_id = ?',
      whereArgs: [id],
    );
  }

  Future<DownloadedBook?> find(int id) async {
    final books = await all();
    for (final book in books) {
      if (book.id == id) return book;
    }
    return null;
  }

  Future<DownloadedBook> recordOpened(int id,
      {DateTime Function()? clock, String? localPdfPath}) async {
    final book = await find(id);
    if (book == null) {
      throw StateError('Downloaded book $id is not in the local library.');
    }
    if (!book.localFileAvailable) {
      throw FileSystemException(
        'The downloaded PDF is missing from this device.',
        book.localPdfPath,
      );
    }
    final updated = book.copyWith(
      localPdfPath: localPdfPath,
      lastOpenedAt: (clock ?? DateTime.now)().toUtc(),
      openCount: book.openCount + 1,
    );
    await save(updated);
    return updated;
  }
}
