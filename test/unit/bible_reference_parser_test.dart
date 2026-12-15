import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/features/bible/domain/bible_reference_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final locations = [
    const BibleLocation(book: 'Genesis', chapter: 1),
    const BibleLocation(book: 'John', chapter: 3),
    const BibleLocation(book: 'Romans', chapter: 8),
    const BibleLocation(book: 'Psalms', chapter: 23),
    const BibleLocation(book: '1 Corinthians', chapter: 13),
    const BibleLocation(book: 'Ephesians', chapter: 2),
  ];
  final parser = BibleReferenceParser(locations);

  test('parses a database-resolved verse reference', () {
    final reference = parser.parse('John 3:16');

    expect(reference?.book, 'John');
    expect(reference?.chapter, 3);
    expect(reference?.startVerse, 16);
    expect(reference?.endVerse, 16);
  });

  test('resolves common book abbreviations and Unicode verse ranges', () {
    final reference = parser.parse('Jhn 3:16–17');

    expect(reference?.book, 'John');
    expect(reference?.chapter, 3);
    expect(reference?.startVerse, 16);
    expect(reference?.endVerse, 17);
  });

  test('resolves a different book and chapter exactly', () {
    final reference = parser.parse('Romans 8:28');

    expect(reference?.book, 'Romans');
    expect(reference?.chapter, 8);
    expect(reference?.startVerse, 28);
  });

  test('resolves singular Psalm references to the database book name', () {
    expect(parser.parse('Psalm 23:1')?.book, 'Psalms');
  });

  test('normalizes dot-separated and Roman numeral references', () {
    expect(parser.parse('Jn 3.16')?.normalizedReference, 'John 3:16');
    expect(
      parser.parse('I Corinthians 13:4-7')?.normalizedReference,
      '1 Corinthians 13:4-7',
    );
  });

  test('extracts multiple references in their original order', () {
    final references = parser.parseAll(
      'Compare Romans 8:28–39 with John 3:16 and Ephesians 2:8-9.',
    );

    expect(
      references.map((reference) => reference.normalizedReference),
      [
        'Romans 8:28-39',
        'John 3:16',
        'Ephesians 2:8-9',
      ],
    );
  });

  test('rejects a reference not present in discovered locations', () {
    expect(parser.parse('Romans 99:1'), isNull);
    expect(parser.parse('Unknown 8:1'), isNull);
  });

  test('rejects invalid numeric boundaries without throwing', () {
    expect(parser.parse('John 0'), isNull);
    expect(parser.parse('John 3:0'), isNull);
    expect(parser.parse('John 3:18-16'), isNull);
    expect(parser.parse('John 999999999999999999999999999999:1'), isNull);
  });
}
