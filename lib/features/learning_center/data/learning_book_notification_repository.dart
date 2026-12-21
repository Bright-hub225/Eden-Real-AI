import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../../settings/domain/settings_keys.dart';
import '../../settings/data/settings_repository.dart';
import '../domain/learning_book.dart';
import '../domain/learning_book_notification.dart';

class LearningBookNotificationRepository {
  LearningBookNotificationRepository(this._databaseService);

  final UserDatabaseService _databaseService;

  Future<List<LearningBookNotification>> load() async {
    final database = await _databaseService.open();
    final rows = await database.query(
      'learning_book_notifications',
      orderBy: 'notified_at DESC',
    );
    return List.unmodifiable(rows.map(_fromRow));
  }

  Future<int> unreadCount() async {
    final database = await _databaseService.open();
    final rows = await database.rawQuery(
      'SELECT COUNT(*) AS count FROM learning_book_notifications '
      'WHERE is_read = 0',
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<LearningBook?> findBookSnapshot(int bookId) async {
    final database = await _databaseService.open();
    final rows = await database.query(
      'learning_book_notifications',
      columns: ['book_json'],
      where: 'book_id = ?',
      whereArgs: [bookId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _decodeBook(rows.single['book_json']);
  }

  Future<bool> observeFreshBooks(
    List<LearningBook> books, {
    required DateTime observedAt,
  }) async {
    final database = await _databaseService.open();
    final observedAtUtc = observedAt.toUtc();
    final observedAtMillis = observedAtUtc.millisecondsSinceEpoch;
    return database.transaction<bool>((transaction) async {
      final state = await transaction.query(
        'learning_book_notification_state',
        columns: ['baseline_at'],
        where: 'id = 1',
        limit: 1,
      );
      if (state.isEmpty) {
        await transaction.rawInsert(
          'INSERT OR IGNORE INTO learning_book_notification_seen '
          '(book_id, first_seen_at, publication_date) '
          'SELECT DISTINCT book_id, ?, NULL FROM learning_catalog_books',
          [observedAtMillis],
        );
        for (final book in books) {
          await transaction.insert(
            'learning_book_notification_seen',
            {
              'book_id': book.id,
              'first_seen_at': observedAtMillis,
              'publication_date':
                  book.publicationDate?.toUtc().millisecondsSinceEpoch,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        await transaction.insert('learning_book_notification_state', {
          'id': 1,
          'baseline_at': observedAtMillis,
        });
        return false;
      }

      final preference = await transaction.query(
        'user_preferences',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: [SettingsKeys.learningCenterNewBookNotifications],
        limit: 1,
      );
      final notificationsEnabled = preference.isEmpty ||
          SettingsRepository.decodeBool(
            '${preference.single['value']}',
            defaultValue: true,
          );
      final baselineAt = DateTime.fromMillisecondsSinceEpoch(
        state.single['baseline_at'] as int,
        isUtc: true,
      );

      var createdNotification = false;
      for (final book in books) {
        final seen = await transaction.query(
          'learning_book_notification_seen',
          columns: ['book_id'],
          where: 'book_id = ?',
          whereArgs: [book.id],
          limit: 1,
        );
        if (seen.isNotEmpty) continue;

        await transaction.insert('learning_book_notification_seen', {
          'book_id': book.id,
          'first_seen_at': observedAtMillis,
          'publication_date':
              book.publicationDate?.toUtc().millisecondsSinceEpoch,
        });
        final availableAt = _availabilityDate(book);
        if (!notificationsEnabled ||
            availableAt == null ||
            !availableAt.isAfter(baselineAt)) {
          continue;
        }
        final existingNotification = await transaction.query(
          'learning_book_notifications',
          columns: ['book_id'],
          where: 'book_id = ?',
          whereArgs: [book.id],
          limit: 1,
        );
        if (existingNotification.isNotEmpty) continue;
        await transaction.insert(
          'learning_book_notifications',
          {
            'book_id': book.id,
            'book_json': jsonEncode(book.toJson()),
            'notified_at': observedAtMillis,
            'is_read': 0,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        createdNotification = true;
      }
      return createdNotification;
    });
  }

  DateTime? _availabilityDate(LearningBook book) {
    final publicationDate = book.publicationDate?.toUtc();
    final updatedAt = book.updatedAt?.toUtc();
    if (publicationDate == null) return updatedAt;
    if (updatedAt == null || publicationDate.isAfter(updatedAt)) {
      return publicationDate;
    }
    return updatedAt;
  }

  Future<void> markRead(int bookId) async {
    final database = await _databaseService.open();
    await database.update(
      'learning_book_notifications',
      {'is_read': 1},
      where: 'book_id = ?',
      whereArgs: [bookId],
    );
  }

  Future<void> markAllRead() async {
    final database = await _databaseService.open();
    await database.update(
      'learning_book_notifications',
      {'is_read': 1},
      where: 'is_read = 0',
    );
  }

  LearningBookNotification _fromRow(Map<String, Object?> row) =>
      LearningBookNotification(
        book: _decodeBook(row['book_json']),
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row['notified_at'] as int,
          isUtc: true,
        ),
        isRead: row['is_read'] == 1,
      );

  LearningBook _decodeBook(Object? value) {
    final decoded = jsonDecode('$value');
    if (decoded is! Map) {
      throw const FormatException(
        'Stored Learning Center notification book is malformed.',
      );
    }
    return LearningBook.fromJson(
      decoded.map((key, value) => MapEntry('$key', value)),
    );
  }
}
