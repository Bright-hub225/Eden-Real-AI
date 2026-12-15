class EdenAiLongTermMemoryBuilder {
  const EdenAiLongTermMemoryBuilder();

  String? build({
    required List<Map<String, Object?>> messages,
    required bool isCloudComplete,
  }) {
    final userMessages = messages
        .where((message) => message['role'] == 'user')
        .map((message) => '${message['content']}'.trim())
        .where((content) => content.isNotEmpty)
        .toList(growable: false);
    if (userMessages.isEmpty) return null;

    final disclosures = <String>[];
    final seenDisclosures = <String>{};
    for (final message in userMessages) {
      for (final match in _selfDisclosurePattern.allMatches(message)) {
        final statement = match.group(0)?.trim();
        if (statement == null || statement.isEmpty) continue;
        final key = statement.toLowerCase();
        if (seenDisclosures.add(key)) disclosures.add(statement);
        if (disclosures.length == 12) break;
      }
      if (disclosures.length == 12) break;
    }

    final topicCounts = <String, int>{};
    for (final message in userMessages) {
      final withoutReferences = message.replaceAll(_bibleReferencePattern, ' ');
      final terms = _tokens
          .allMatches(withoutReferences.toLowerCase())
          .map((match) => match.group(0)!)
          .where((term) => term.length > 2 && !_stopWords.contains(term))
          .toSet();
      for (final term in terms) {
        topicCounts.update(term, (count) => count + 1, ifAbsent: () => 1);
      }
    }

    final frequentTopics = topicCounts.entries
        .where((entry) => entry.value > 1)
        .toList()
      ..sort((first, second) {
        final countOrder = second.value.compareTo(first.value);
        return countOrder != 0 ? countOrder : first.key.compareTo(second.key);
      });
    final recentQuestions = userMessages.reversed.take(6).toList().reversed;
    final sections = <String>[
      'Long-term study memory from ${userMessages.length} saved user questions across Eden AI chats.',
      'Treat direct self-descriptions below as user-provided statements. Repeated topics are only evidence of study interest, not proof of personal likes, dislikes, ambitions, beliefs, or identity. When asked to describe the user, separate explicit statements from tentative observations, cite the relevant wording or topic pattern, acknowledge missing evidence, and never invent confidence percentages.',
      if (!isCloudComplete)
        'History coverage may be incomplete because some cloud conversations could not be loaded.',
      if (disclosures.isNotEmpty)
        'Explicit self-descriptions from prior questions:\n${disclosures.map((statement) => '- "$statement"').join('\n')}',
      if (frequentTopics.isNotEmpty)
        'Repeated study/request topics (number of separate user messages containing the term): ${frequentTopics.take(12).map((entry) => '${entry.key} (${entry.value})').join(', ')}.',
      'Recent user questions:\n${recentQuestions.map((question) => '- ${_truncate(question, 220)}').join('\n')}',
    ];
    final memory = sections.join('\n\n');
    return memory.length <= _maxMemoryLength
        ? memory
        : '${memory.substring(0, _maxMemoryLength - 1)}…';
  }

  String _truncate(String value, int length) =>
      value.length <= length ? value : '${value.substring(0, length - 1)}…';

  static const _maxMemoryLength = 4000;
  static final _tokens = RegExp(r"[a-z][a-z'-]*");
  static final _bibleReferencePattern = RegExp(
    r'\b(?:[1-3]\s+)?[a-z]+\s+\d+(?::\d+(?:-\d+)?)?\b',
    caseSensitive: false,
  );
  static final _selfDisclosurePattern = RegExp(
    r'\b(?:I\s+(?:(?:really|truly|always)\s+)?(?:love|like|enjoy|prefer|'
    r'dislike|hate|am passionate about|am interested in|want|hope|plan|'
    r'aspire to)|my\s+(?:ambition|goal|dream|aspiration)\s+(?:is|is to))'
    r'\s+[^.!?\n;]{2,160}',
    caseSensitive: false,
  );
  static const _stopWords = {
    'about',
    'after',
    'again',
    'also',
    'and',
    'are',
    'ask',
    'asking',
    'before',
    'being',
    'between',
    'chapter',
    'chapters',
    'does',
    'doing',
    'explain',
    'for',
    'from',
    'give',
    'given',
    'have',
    'help',
    'how',
    'into',
    'just',
    'more',
    'most',
    'need',
    'not',
    'meaning',
    'passage',
    'please',
    'question',
    'questions',
    'read',
    'really',
    'said',
    'should',
    'some',
    'studied',
    'studies',
    'study',
    'tell',
    'than',
    'that',
    'the',
    'their',
    'them',
    'there',
    'these',
    'they',
    'this',
    'those',
    'through',
    'verse',
    'verses',
    'bible',
    'scripture',
    'what',
    'when',
    'where',
    'which',
    'while',
    'with',
    'would',
    'you',
    'your',
  };
}
