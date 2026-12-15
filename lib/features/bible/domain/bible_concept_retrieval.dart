enum BibleRetrievalClassification {
  exact,
  phrase,
  lexical,
  alias,
  relatedConcept,
  contextual,
  crossReference,
}

enum BibleConceptRetrievalDepth {
  focused,
  study,
  research,
}

class BibleConceptQuery {
  const BibleConceptQuery({
    required this.text,
    required this.asPhrase,
    required this.classification,
    required this.relationship,
    required this.reason,
  });

  final String text;
  final bool asPhrase;
  final BibleRetrievalClassification classification;
  final String relationship;
  final String reason;
}

class BibleConceptRetrieval {
  const BibleConceptRetrieval._();

  static const Map<String, List<BibleConceptQuery>> _expressions = {
    'justification by faith': [
      BibleConceptQuery(
        text: 'being justified by faith',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression is biblical wording for the request.',
      ),
      BibleConceptQuery(
        text: 'faith counted for righteousness',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This wording is retrieved as related doctrinal evidence, not as a synonym.',
      ),
      BibleConceptQuery(
        text: 'justified',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
      BibleConceptQuery(
        text: 'faith',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
    ],
    'grace and salvation': [
      BibleConceptQuery(
        text: 'by grace are ye saved',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression directly states the requested theme.',
      ),
      BibleConceptQuery(
        text: 'grace',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
      BibleConceptQuery(
        text: 'salvation',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
    ],
    'holiness and sanctification': [
      BibleConceptQuery(
        text: 'even your sanctification',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression directly names sanctification.',
      ),
      BibleConceptQuery(
        text: 'holiness',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
      BibleConceptQuery(
        text: 'sanctified',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'related word form',
        reason:
            'An attested English form is searched; it is not a semantic score.',
      ),
    ],
    'transformation into christ image': [
      BibleConceptQuery(
        text: 'conformed to the image of his Son',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is related to the request but is not its exact wording.',
      ),
      BibleConceptQuery(
        text: 'changed into the same image',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is related to the request but is not its exact wording.',
      ),
      BibleConceptQuery(
        text: 'renewing of your mind',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is retrieved as related transformation language, not as an equivalent phrase.',
      ),
    ],
    'faith and works': [
      BibleConceptQuery(
        text: 'faith without works is dead',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression directly addresses both terms.',
      ),
      BibleConceptQuery(
        text: 'faith',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
      BibleConceptQuery(
        text: 'works',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
      BibleConceptQuery(
        text: 'works of the law',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This phrase is a related discussion, not an asserted synonym for faith and works.',
      ),
    ],
    'holy spirit work in believers': [
      BibleConceptQuery(
        text: 'Spirit of God dwelleth in you',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is retrieved as evidence about the Spirit in believers.',
      ),
      BibleConceptQuery(
        text: 'led by the Spirit of God',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is retrieved as evidence about the Spirit in believers.',
      ),
      BibleConceptQuery(
        text: 'walk in the Spirit',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is retrieved as evidence about the Spirit in believers.',
      ),
    ],
    'kingdom of god': [
      BibleConceptQuery(
        text: 'kingdom of God',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression matches the requested phrase.',
      ),
      BibleConceptQuery(
        text: 'kingdom of heaven',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This is a distinct biblical expression retrieved as related evidence, not an asserted synonym.',
      ),
    ],
    'redemption and reconciliation': [
      BibleConceptQuery(
        text: 'redemption through his blood',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression directly names redemption.',
      ),
      BibleConceptQuery(
        text: 'reconciled to God',
        asPhrase: true,
        classification: BibleRetrievalClassification.phrase,
        relationship: 'direct wording',
        reason: 'The searched expression directly names reconciliation.',
      ),
      BibleConceptQuery(
        text: 'redemption',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
      BibleConceptQuery(
        text: 'reconciliation',
        asPhrase: false,
        classification: BibleRetrievalClassification.lexical,
        relationship: 'direct lexical term',
        reason: 'The exact English token is searched in the KJV corpus.',
      ),
    ],
    'becoming like christ': [
      BibleConceptQuery(
        text: 'conformed to the image of his Son',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is evidence for becoming like Christ, not an exact restatement.',
      ),
      BibleConceptQuery(
        text: 'changed into the same image',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This expression is related to Christlike transformation and is not an exact synonym.',
      ),
      BibleConceptQuery(
        text: 'renewing of your mind',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'Renewed-mind language is retrieved as supporting transformation evidence.',
      ),
    ],
    'spiritual maturity': [
      BibleConceptQuery(
        text: 'unto a perfect man',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This wording is treated as related evidence for maturity, not as an exact phrase.',
      ),
      BibleConceptQuery(
        text: 'full age',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'Biblical maturity language is retrieved explicitly as related wording.',
      ),
      BibleConceptQuery(
        text: 'grow in grace',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'Spiritual growth language is supporting evidence, not a semantic-equivalence claim.',
      ),
    ],
    'holy spirit indwelling believers': [
      BibleConceptQuery(
        text: 'Spirit of God dwelleth in you',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This is direct biblical language concerning the Spirit dwelling in believers.',
      ),
      BibleConceptQuery(
        text: 'body is the temple of the Holy Ghost',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'Temple/indwelling language is retrieved as supporting evidence.',
      ),
      BibleConceptQuery(
        text: 'sealed with that holy Spirit',
        asPhrase: true,
        classification: BibleRetrievalClassification.relatedConcept,
        relationship: 'related wording',
        reason:
            'This is evidence of the Spirit in believers, not a broader semantic definition.',
      ),
    ],
  };

  static List<BibleConceptQuery> queriesFor(String request) {
    final normalized = _normalize(request);
    for (final entry in _expressions.entries) {
      if (_containsConcept(normalized, entry.key)) return entry.value;
    }

    final words = RegExp(r'[a-z0-9]+')
        .allMatches(normalized)
        .map((match) => match.group(0)!)
        .where((word) => word.length > 2 && !_stopWords.contains(word))
        .toSet()
        .take(3)
        .toList();
    return [
      if (normalized.isNotEmpty)
        BibleConceptQuery(
          text: request.trim(),
          asPhrase: normalized.contains(' '),
          classification: normalized.contains(' ')
              ? BibleRetrievalClassification.phrase
              : BibleRetrievalClassification.lexical,
          relationship: 'direct query wording',
          reason: 'The user wording is searched without semantic expansion.',
        ),
      for (final word in words)
        BibleConceptQuery(
          text: word,
          asPhrase: false,
          classification: BibleRetrievalClassification.lexical,
          relationship: 'direct lexical term',
          reason: 'The exact English token is searched in the KJV corpus.',
        ),
    ];
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _containsConcept(String text, String concept) =>
      RegExp('(^| )${RegExp.escape(concept)}( |\$)').hasMatch(text) ||
      _isRelatedRequest(text, concept);

  static bool _isRelatedRequest(String text, String concept) {
    final words = text.split(' ').toSet();
    switch (concept) {
      case 'transformation into christ image':
        return words.any((word) => word.startsWith('transform')) &&
            words.contains('image') &&
            (words.contains('christ') || words.contains('his'));
      case 'holy spirit work in believers':
        return words.contains('spirit') &&
            (words.contains('work') ||
                words.contains('indwelling') ||
                words.contains('believers'));
      case 'redemption and reconciliation':
        return words.contains('redemption') && words.contains('reconciliation');
      case 'grace and salvation':
        return words.contains('grace') && words.contains('salvation');
      case 'holiness and sanctification':
        return words.contains('holiness') || words.contains('sanctification');
      case 'faith and works':
        return words.contains('faith') && words.contains('works');
      case 'becoming like christ':
        return (words.contains('christ') || words.contains('christlike')) &&
            (words.contains('becoming') ||
                words.contains('become') ||
                words.contains('like') ||
                words.contains('image') ||
                words.contains('transformed'));
      case 'spiritual maturity':
        return words.any((word) => word.startsWith('matur')) &&
                words.contains('spiritual') ||
            words.contains('mature') && words.contains('christian');
      case 'holy spirit indwelling believers':
        return words.contains('spirit') &&
            (words.contains('indwelling') ||
                words.contains('dwells') ||
                words.contains('dwelleth') ||
                words.contains('transform') ||
                words.contains('believer') ||
                words.contains('believers'));
      default:
        return false;
    }
  }

  static const _stopWords = {
    'about',
    'according',
    'and',
    'being',
    'between',
    'bible',
    'does',
    'explain',
    'for',
    'from',
    'how',
    'into',
    'is',
    'meaning',
    'of',
    'scripture',
    'the',
    'what',
    'with',
  };
}
