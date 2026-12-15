import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/core/constants/app_config.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'database manifest identifies the actual packaged asset without inventing source metadata',
      () {
    expect(AppConfig.databaseManifest['manifestFormatVersion'], 1);
    expect(AppConfig.databaseManifest['logicalDatabaseName'],
        'eden_bible_complete');
    expect(AppConfig.databaseManifest['packagedAssetSha256'],
        AppConfig.databaseAssetSha256);
    expect(
        AppConfig.databaseAsset, 'tools/database_audit/eden_bible_complete.db');
    expect(
        EdenDatabaseService.fileName, contains(AppConfig.databaseAssetSha256));
    expect(
        AppConfig.databaseManifest.containsKey('sourceArchiveHash'), isFalse);
  });
  test(
      'runtime identity classification distinguishes current, stale, and unverifiable databases',
      () {
    expect(
      EdenDatabaseService.runtimeStatusForHashes(
        AppConfig.databaseAssetSha256,
        AppConfig.databaseAssetSha256,
      ),
      DatabaseRuntimeStatus.validCurrent,
    );
    expect(
      EdenDatabaseService.runtimeStatusForHashes(
        'different-runtime-hash',
        AppConfig.databaseAssetSha256,
      ),
      DatabaseRuntimeStatus.validOutdated,
    );
    expect(
      EdenDatabaseService.runtimeStatusForHashes(
        null,
        AppConfig.databaseAssetSha256,
      ),
      DatabaseRuntimeStatus.identityUnverifiable,
    );
  });
  test('Bible verse preserves database values', () {
    const verse = BibleVerse(
        book: 'Genesis', chapter: 1, verse: 1, text: 'Database text');

    expect(verse.book, 'Genesis');
    expect(verse.chapter, 1);
    expect(verse.verse, 1);
    expect(verse.text, 'Database text');
  });

  test('Bible location preserves discovered navigation values', () {
    const location = BibleLocation(book: 'John', chapter: 3);

    expect(location.book, 'John');
    expect(location.chapter, 3);
  });
}
