import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loadDailyVerse resolves a verse from the bundled Bible view', () async {
    final repository = BibleRepository(EdenDatabaseService());

    final verse = await repository.loadDailyVerse();

    expect(verse, isNotNull);
    expect(verse!.book, isNotEmpty);
    expect(verse.chapter, greaterThan(0));
    expect(verse.verse, greaterThan(0));
    expect(verse.text, isNotEmpty);
  });
}