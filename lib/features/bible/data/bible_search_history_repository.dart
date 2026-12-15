import '../../../core/database/user_database_service.dart';

class BibleSearchHistoryEntry {
  const BibleSearchHistoryEntry({
    required this.query,
    required this.searchedAt,
  });

  final String query;
  final DateTime searchedAt;
}

abstract interface class BibleSearchHistoryDataSource {
  Future<List<BibleSearchHistoryEntry>> load({int limit = 30});
  Future<void> record(String query);
  Future<void> clear();
}

class BibleSearchHistoryRepository implements BibleSearchHistoryDataSource {
  BibleSearchHistoryRepository(this._databaseService, {this.userId});

  final UserDatabaseService _databaseService;
  final String? userId;

  String get _userIdPredicate =>
      userId == null ? 'user_id IS NULL' : 'user_id = ?';

  List<Object> get _userIdArguments => userId == null ? const [] : [userId!];

  @override
  Future<List<BibleSearchHistoryEntry>> load({int limit = 30}) async {
    if (limit <= 0) return const [];
    final database = await _databaseService.open();
    final rows = await database.query(
      'local_search_history',
      columns: ['query', 'searched_at'],
      where: _userIdPredicate,
      whereArgs: _userIdArguments,
      orderBy: 'searched_at DESC, id DESC',
      limit: limit,
    );
    return rows
        .map((row) => BibleSearchHistoryEntry(
              query: '${row['query']}',
              searchedAt: DateTime.fromMillisecondsSinceEpoch(
                row['searched_at'] as int,
              ),
            ))
        .toList();
  }

  @override
  Future<void> record(String query) async {
    final normalizedQuery = query.trim();
    if (normalizedQuery.isEmpty) return;
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      await transaction.delete(
        'local_search_history',
        where: '$_userIdPredicate AND query = ? COLLATE NOCASE',
        whereArgs: [..._userIdArguments, normalizedQuery],
      );
      await transaction.insert('local_search_history', {
        'user_id': userId,
        'query': normalizedQuery,
        'searched_at': DateTime.now().millisecondsSinceEpoch,
      });
      await transaction.execute(
        'DELETE FROM local_search_history '
        'WHERE $_userIdPredicate AND id NOT IN ('
        'SELECT id FROM local_search_history '
        'WHERE $_userIdPredicate ORDER BY searched_at DESC, id DESC LIMIT 30)',
        [..._userIdArguments, ..._userIdArguments],
      );
    });
  }

  @override
  Future<void> clear() async {
    final database = await _databaseService.open();
    await database.delete(
      'local_search_history',
      where: _userIdPredicate,
      whereArgs: _userIdArguments,
    );
  }
}
