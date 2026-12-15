import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../domain/learning_book.dart';
import '../domain/learning_category.dart';
import 'learning_catalog_api_client.dart';

class CachedLearningCatalogue {
  CachedLearningCatalogue({
    required this.books,
    required this.categories,
    required this.pagination,
    required this.schemaVersion,
    required this.refreshedAt,
    required this.stale,
  });

  final List<LearningBook> books;
  final List<LearningCategory> categories;
  final LearningPagination pagination;
  final String schemaVersion;
  final DateTime refreshedAt;
  final bool stale;
}

class CachedLearningBook {
  const CachedLearningBook({
    required this.book,
    required this.refreshedAt,
    required this.stale,
  });

  final LearningBook book;
  final DateTime refreshedAt;
  final bool stale;
}

class LearningCatalogCacheRepository {
  LearningCatalogCacheRepository(
    this._databaseService, {
    DateTime Function()? clock,
    this.maxAge = const Duration(hours: 24),
  }) : _clock = clock ?? DateTime.now;

  final UserDatabaseService _databaseService;
  final DateTime Function() _clock;
  final Duration maxAge;

  Future<void> save({
    required LearningCatalogQuery query,
    required LearningCatalogPage page,
    required List<LearningCategory> categories,
    required DateTime refreshedAt,
  }) async {
    final database = await _databaseService.open();
    final cacheKey = query.cacheKey;
    await database.transaction((transaction) async {
      await transaction.insert(
        'learning_catalog_snapshots',
        {
          'cache_key': cacheKey,
          'schema_version': page.schemaVersion,
          'refreshed_at': refreshedAt.millisecondsSinceEpoch,
          'pagination_json': jsonEncode(page.pagination.toJson()),
          'categories_json': jsonEncode(
            categories.map((category) => category.toJson()).toList(),
          ),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await transaction.delete(
        'learning_catalog_books',
        where: 'cache_key = ?',
        whereArgs: [cacheKey],
      );
      for (var index = 0; index < page.books.length; index++) {
        final book = page.books[index];
        await transaction.insert('learning_catalog_books', {
          'cache_key': cacheKey,
          'book_id': book.id,
          'position': index,
          'book_json': jsonEncode(book.toJson()),
        });
      }
    });
  }

  Future<CachedLearningCatalogue?> read(LearningCatalogQuery query) async {
    final database = await _databaseService.open();
    final cacheKey = query.cacheKey;
    final snapshots = await database.query(
      'learning_catalog_snapshots',
      where: 'cache_key = ?',
      whereArgs: [cacheKey],
      limit: 1,
    );
    if (snapshots.isEmpty) return null;

    final snapshot = snapshots.single;
    final bookRows = await database.query(
      'learning_catalog_books',
      where: 'cache_key = ?',
      whereArgs: [cacheKey],
      orderBy: 'position ASC',
    );
    final books = bookRows
        .map((row) => LearningBook.fromJson(_decodeMap(row['book_json'])))
        .toList(growable: false);
    final pagination = LearningPagination.fromJson(
      _decodeMap(snapshot['pagination_json']),
    );
    final categoryJson = jsonDecode('${snapshot['categories_json']}');
    if (categoryJson is! List) {
      throw const FormatException(
          'Stored Learning Center categories are malformed.');
    }
    final categories = categoryJson.map((item) {
      if (item is! Map) {
        throw const FormatException(
            'Stored Learning Center category is malformed.');
      }
      return LearningCategory.fromJson(
        item.map((key, value) => MapEntry('$key', value)),
      );
    }).toList(growable: false);
    final refreshedAt = DateTime.fromMillisecondsSinceEpoch(
      snapshot['refreshed_at'] as int,
      isUtc: true,
    );

    return CachedLearningCatalogue(
      books: books,
      categories: List.unmodifiable(categories),
      pagination: pagination,
      schemaVersion: '${snapshot['schema_version']}',
      refreshedAt: refreshedAt,
      stale: _clock().toUtc().difference(refreshedAt) > maxAge,
    );
  }

  Future<CachedLearningBook?> findBook(int bookId) async {
    final database = await _databaseService.open();
    final rows = await database.rawQuery(
      'SELECT b.book_json, s.refreshed_at '
      'FROM learning_catalog_books b '
      'JOIN learning_catalog_snapshots s ON s.cache_key = b.cache_key '
      'WHERE b.book_id = ? ORDER BY s.refreshed_at DESC LIMIT 1',
      [bookId],
    );
    if (rows.isEmpty) return null;

    final row = rows.single;
    final refreshedAt = DateTime.fromMillisecondsSinceEpoch(
      row['refreshed_at'] as int,
      isUtc: true,
    );
    return CachedLearningBook(
      book: LearningBook.fromJson(_decodeMap(row['book_json'])),
      refreshedAt: refreshedAt,
      stale: _clock().toUtc().difference(refreshedAt) > maxAge,
    );
  }

  Map<String, Object?> _decodeMap(Object? value) {
    final decoded = jsonDecode('$value');
    if (decoded is! Map) {
      throw const FormatException(
          'Stored Learning Center cache record is malformed.');
    }
    return decoded.map((key, value) => MapEntry('$key', value));
  }
}
