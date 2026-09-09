import 'package:eden_bible/features/eden_ai/domain/eden_ai_citation_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extracts common Scripture references without claiming verification', () {
    final citations = EdenAiCitationParser().extract('See John 3:16 and 1 Corinthians 13:4-7, plus Psalm 23.');

    expect(citations.map((citation) => citation.reference), containsAll(<String>['John 3:16', '1 Corinthians 13:4-7', 'Psalm 23']));
    expect(citations.every((citation) => !citation.verified), isTrue);
  });

  test('deduplicates repeated references', () {
    final citations = EdenAiCitationParser().extract('John 3:16 is repeated: John 3:16.');

    expect(citations, hasLength(1));
  });
}