import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_search_history_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late UserDatabaseService databaseService;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    databaseService = UserDatabaseService(
      databasePathProvider: () async => inMemoryDatabasePath,
    );
    await databaseService.open();
  });

  tearDown(() async {
    await databaseService.close();
  });

  test('records recent searches, deduplicates them, and clears per user',
      () async {
    final firstUser =
        BibleSearchHistoryRepository(databaseService, userId: 'first');
    final secondUser =
        BibleSearchHistoryRepository(databaseService, userId: 'second');

    await firstUser.record('  love  ');
    await secondUser.record('hope');
    await firstUser.record('LOVE');

    final firstUserHistory = await firstUser.load();
    expect(firstUserHistory, hasLength(1));
    expect(firstUserHistory.single.query, 'LOVE');
    expect((await secondUser.load()).single.query, 'hope');

    await firstUser.clear();

    expect(await firstUser.load(), isEmpty);
    expect((await secondUser.load()).single.query, 'hope');
  });

  test('supports history for an unauthenticated user', () async {
    final anonymous = BibleSearchHistoryRepository(databaseService);

    await anonymous.record('Genesis 1:1');

    expect((await anonymous.load()).single.query, 'Genesis 1:1');
    await anonymous.clear();
    expect(await anonymous.load(), isEmpty);
  });
}
