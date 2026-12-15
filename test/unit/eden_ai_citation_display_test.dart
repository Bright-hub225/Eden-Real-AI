import 'package:eden_bible/features/eden_ai/domain/eden_ai_citation_display.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const display = EdenAiCitationDisplay();

  test('deduplicates citations and merges adjacent verses in answer order', () {
    final citations = [
      _citation('John 3:16', 'John', 3, 16),
      _citation('John 3:16', 'John', 3, 16),
      _citation('John 3:17', 'John', 3, 17),
      _citation('Romans 8:28', 'Romans', 8, 28),
    ];

    final visible = display.select(citations);

    expect(visible.map((citation) => citation.reference), [
      'John 3:16-17',
      'Romans 8:28',
    ]);
    expect(display.label(visible.first), 'John 3:16\u201317');
    expect(citations, hasLength(4));
  });

  test('shows at most five relevant unique citations in their original order',
      () {
    final citations = [
      _citation('John 3:16', 'John', 3, 16),
      _citation('Romans 8:28', 'Romans', 8, 28),
      _citation('Matthew 5:3', 'Matthew', 5, 3),
      _citation('Genesis 1:1', 'Genesis', 1, 1),
      _citation('Philippians 2:5', 'Philippians', 2, 5),
      _citation('Acts 4:12', 'Acts', 4, 12),
      _citation('John 3:16', 'John', 3, 16),
    ];

    final visible = display.select(citations);

    expect(visible, hasLength(5));
    expect(
      visible.map((citation) => citation.reference),
      [
        'John 3:16',
        'Romans 8:28',
        'Matthew 5:3',
        'Genesis 1:1',
        'Philippians 2:5',
      ],
    );
    expect(citations, hasLength(7));
  });

  test('omits unverified and chapter-only references', () {
    final citations = [
      _citation('John 3:16', 'John', 3, 16, verified: false),
      const EdenAiCitation(
        reference: 'Romans 8',
        book: 'Romans',
        chapter: 8,
        source: 'local Bible database',
        verified: true,
      ),
    ];

    expect(display.select(citations), isEmpty);
  });
}

EdenAiCitation _citation(
  String reference,
  String book,
  int chapter,
  int startVerse, {
  int? endVerse,
  bool verified = true,
}) =>
    EdenAiCitation(
      reference: reference,
      book: book,
      chapter: chapter,
      startVerse: startVerse,
      endVerse: endVerse,
      source: 'local Bible database',
      translation: 'KJV',
      verified: verified,
    );
