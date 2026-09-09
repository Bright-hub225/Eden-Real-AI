import 'package:eden_bible/core/database/database_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Bible verse preserves database values', () {
    const verse = BibleVerse(book: 'Genesis', chapter: 1, verse: 1, text: 'Database text');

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
