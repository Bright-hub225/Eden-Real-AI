import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/features/bible/domain/bible_reference_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final locations = [
    const BibleLocation(book: 'Genesis', chapter: 1),
    const BibleLocation(book: 'John', chapter: 3),
  ];
  final parser = BibleReferenceParser(locations);

  test('parses a database-resolved verse reference', () {
    final reference = parser.parse('John 3:16');

    expect(reference?.book, 'John');
    expect(reference?.chapter, 3);
    expect(reference?.startVerse, 16);
    expect(reference?.endVerse, 16);
  });

  test('rejects a reference not present in discovered locations', () {
    expect(parser.parse('Romans 8:1'), isNull);
  });
}
