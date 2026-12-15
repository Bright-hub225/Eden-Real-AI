import 'package:eden_bible/features/eden_ai/domain/eden_ai_citation_evidence_verifier.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_citation_parser.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = EdenAiCitationParser();
  const verifier = EdenAiCitationEvidenceVerifier();

  test('accepts a reference backed by verified supplied Scripture', () {
    final citation = parser.extract('John 3:16', translation: 'KJV').single;
    final context = [
      const EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: 'John 3:16',
        content: 'For God so loved the world...',
        translation: 'kjv',
        verified: true,
        source: 'local Bible database',
      ),
    ];

    expect(
      verifier.isSupportedByContext(citation,
          context: context, translation: 'KJV'),
      isTrue,
    );
  });

  test('requires every verse in a cited range to be supplied', () {
    final citation = parser.extract('John 3:16-18').single;
    final completeContext = [
      for (var verse = 16; verse <= 18; verse++)
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:$verse',
          content: 'Verse $verse',
          verified: true,
          source: 'local Bible database',
        ),
    ];
    final incompleteContext = [
      completeContext[0],
      completeContext[2],
    ];

    expect(
      verifier.isSupportedByContext(citation, context: completeContext),
      isTrue,
    );
    expect(
      verifier.isSupportedByContext(citation, context: incompleteContext),
      isFalse,
    );
  });

  test('does not trust notes, unverified context, or another translation', () {
    final citation = parser.extract('John 3:16', translation: 'KJV').single;
    final context = [
      const EdenAiContextItem(
        sourceType: EdenAiSourceType.note,
        label: 'John 3:16',
        content: 'User note',
        translation: 'KJV',
        verified: true,
        source: 'local Bible database',
      ),
      const EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: 'John 3:16',
        content: 'Unverified verse',
        translation: 'KJV',
        source: 'local Bible database',
      ),
      const EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: 'John 3:16',
        content: 'Different translation',
        translation: 'ESV',
        verified: true,
        source: 'local Bible database',
      ),
    ];

    expect(
      verifier.isSupportedByContext(citation,
          context: context, translation: 'KJV'),
      isFalse,
    );
  });

  test('a single verse does not substantiate a whole-chapter citation', () {
    final citation = parser.extract('John 3').single;
    const context = [
      EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: 'John 3:16',
        content: 'For God so loved the world...',
        verified: true,
        source: 'local Bible database',
      ),
    ];

    expect(verifier.isSupportedByContext(citation, context: context), isFalse);
  });

  test('ignores malformed or unrepresentable numeric references safely', () {
    expect(parser.extract('John 3:18-16'), hasLength(1));
    expect(parser.extract('John 999999999999999999999999999999:1'), isEmpty);
    final reversedRange = parser.extract('John 3:18-16').single;

    expect(
      verifier.isSupportedByContext(reversedRange, context: const [
        EdenAiContextItem(
          sourceType: EdenAiSourceType.scripture,
          label: 'John 3:16-18',
          content: 'Supplied range',
          verified: true,
          source: 'local Bible database',
        ),
      ]),
      isFalse,
    );
  });

  test('matches Psalm and Psalms aliases but rejects unverified provenance',
      () {
    final citation = parser.extract('Psalm 23:1').single;
    const verifiedEvidence = [
      EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: 'Psalms 23:1',
        content: 'The LORD is my shepherd...',
        verified: true,
        source: 'local Bible database',
      ),
    ];
    const claimedEvidence = [
      EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: 'Psalm 23:1',
        content: 'User-supplied text',
        verified: true,
        source: 'user-provided',
      ),
    ];

    expect(
      verifier.isSupportedByContext(citation, context: verifiedEvidence),
      isTrue,
    );
    expect(
      verifier.isSupportedByContext(citation, context: claimedEvidence),
      isFalse,
    );
  });
}
