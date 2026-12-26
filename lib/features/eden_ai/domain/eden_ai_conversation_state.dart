import 'eden_ai_models.dart';

enum EdenReferenceResolutionStatus {
  resolved,
  partiallyResolved,
  ambiguous,
  unresolved,
  corrected,
}

class EdenReferenceResolution {
  const EdenReferenceResolution({
    required this.status,
    required this.originalExpression,
    this.candidates = const [],
    this.selectedEntity,
    required this.basis,
    required this.confidence,
    required this.clarificationRequired,
  });

  final EdenReferenceResolutionStatus status;
  final String originalExpression;
  final List<String> candidates;
  final String? selectedEntity;
  final String basis;
  final String confidence;
  final bool clarificationRequired;

  Map<String, dynamic> toJson() => {
        'status': status.name,
        'originalExpression': originalExpression,
        'candidates': candidates,
        if (selectedEntity != null) 'selectedEntity': selectedEntity,
        'basis': basis,
        'confidence': confidence,
        'clarificationRequired': clarificationRequired,
      };

  static EdenReferenceResolution? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.cast<String, dynamic>();
    EdenReferenceResolutionStatus? status;
    for (final item in EdenReferenceResolutionStatus.values) {
      if (item.name == map['status']) {
        status = item;
        break;
      }
    }
    if (status == null ||
        map['originalExpression'] is! String ||
        map['basis'] is! String ||
        map['confidence'] is! String) {
      return null;
    }
    return EdenReferenceResolution(
      status: status,
      originalExpression: map['originalExpression'] as String,
      candidates: map['candidates'] is List
          ? (map['candidates'] as List).whereType<String>().take(8).toList()
          : const [],
      selectedEntity: map['selectedEntity'] is String
          ? map['selectedEntity'] as String
          : null,
      basis: map['basis'] as String,
      confidence: map['confidence'] as String,
      clarificationRequired: map['clarificationRequired'] == true,
    );
  }
}

class EdenEstablishedClaim {
  const EdenEstablishedClaim({
    required this.text,
    required this.origin,
    this.evidenceReferences = const [],
    this.verificationStatus = 'not_independently_verified',
  });

  final String text;
  final String origin;
  final List<String> evidenceReferences;
  final String verificationStatus;

  Map<String, dynamic> toJson() => {
        'text': text,
        'origin': origin,
        'evidenceReferences': evidenceReferences,
        'verificationStatus': verificationStatus,
      };
}

class EdenConversationState {
  const EdenConversationState({
    required this.activeSubject,
    this.activeEntities = const [],
    this.activePassages = const [],
    this.relatedSubjects = const [],
    this.recentSubjects = const [],
    this.openQuestions = const [],
    this.relevantConstraints = const [],
    this.establishedClaims = const [],
    this.evidenceReferences = const [],
    this.topicLifecycle = 'continuing',
    this.resolution,
  });

  final String activeSubject;
  final List<String> activeEntities;
  final List<String> activePassages;
  final List<String> relatedSubjects;
  final List<String> recentSubjects;
  final List<String> openQuestions;
  final List<String> relevantConstraints;
  final List<EdenEstablishedClaim> establishedClaims;
  final List<String> evidenceReferences;
  final String topicLifecycle;
  final EdenReferenceResolution? resolution;

  Map<String, dynamic> toJson() => {
        'activeSubject': activeSubject,
        'activeEntities': activeEntities,
        'activePassages': activePassages,
        'relatedSubjects': relatedSubjects,
        'recentSubjects': recentSubjects,
        'openQuestions': openQuestions,
        'relevantConstraints': relevantConstraints,
        'establishedClaims':
            establishedClaims.map((claim) => claim.toJson()).toList(),
        'evidenceReferences': evidenceReferences,
        'topicLifecycle': topicLifecycle,
        if (resolution != null) 'resolution': resolution!.toJson(),
      };

  static EdenConversationState? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.cast<String, dynamic>();
    if (map['activeSubject'] is! String ||
        (map['activeSubject'] as String).trim().isEmpty) {
      return null;
    }
    List<String> textList(Object? raw) => raw is List
        ? raw.whereType<String>().take(12).toList(growable: false)
        : const <String>[];
    final claims = map['establishedClaims'] is List
        ? (map['establishedClaims'] as List)
            .whereType<Map>()
            .take(6)
            .map((raw) {
              final claim = raw.cast<String, dynamic>();
              if (claim['text'] is! String ||
                  claim['origin'] is! String) {
                return null;
              }
              return EdenEstablishedClaim(
                text: claim['text'] as String,
                origin: claim['origin'] as String,
                evidenceReferences: raw['evidenceReferences'] is List
                    ? (raw['evidenceReferences'] as List)
                        .whereType<String>()
                        .take(8)
                        .toList()
                    : const [],
                verificationStatus: claim['verificationStatus'] is String
                    ? claim['verificationStatus'] as String
                    : 'not_independently_verified',
              );
            })
            .whereType<EdenEstablishedClaim>()
            .toList(growable: false)
        : const <EdenEstablishedClaim>[];
    return EdenConversationState(
      activeSubject: (map['activeSubject'] as String).trim(),
      activeEntities: textList(map['activeEntities']),
      activePassages: textList(map['activePassages']),
      relatedSubjects: textList(map['relatedSubjects']),
      recentSubjects: textList(map['recentSubjects']),
      openQuestions: textList(map['openQuestions']),
      relevantConstraints: textList(map['relevantConstraints']),
      establishedClaims: claims,
      evidenceReferences: textList(map['evidenceReferences']),
      topicLifecycle: map['topicLifecycle'] is String
          ? map['topicLifecycle'] as String
          : 'continuing',
      resolution: EdenReferenceResolution.tryParse(map['resolution']),
    );
  }
}

class EdenConversationStateBuilder {
  const EdenConversationStateBuilder();

  EdenConversationState derive({
    required String question,
    required List<EdenAiMessage> history,
    EdenConversationState? previous,
  }) {
    final normalizedQuestion = question.trim();
    final lowerQuestion = normalizedQuestion.toLowerCase();
    final historyMessages = history;
    final recentUserMessages = history
        .where((message) => message.fromUser)
        .map((message) => message.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();

    final currentPassages = _passages(normalizedQuestion);
    final currentEntities = _entities(normalizedQuestion);
    final correction = _explicitCorrection(normalizedQuestion, previous);
    final returnSubject = _returnSubject(normalizedQuestion, previous);
    final resetsPriorContext = previous != null &&
        returnSubject == null &&
        (correction != null || !_isFollowUp(normalizedQuestion));

    final passages = [...currentPassages];
    if (!resetsPriorContext) {
      for (final message in historyMessages.reversed
          .where((message) => message.fromUser)
          .take(6)) {
        passages.addAll(_passages(message.text));
      }
      passages.addAll(previous?.activePassages ?? const <String>[]);
    }
    final uniquePassages = passages.toSet().take(6).toList();

    final entities = [...currentEntities];
    if (!resetsPriorContext) {
      for (final message in historyMessages.reversed
          .where((message) => message.fromUser)
          .take(6)) {
        entities.addAll(_entities(message.text));
      }
      entities.addAll(previous?.activeEntities ?? const <String>[]);
    }
    final uniqueEntities = entities.toSet().take(12).toList();

    final subjects = <String>[];
    if (resetsPriorContext) {
      final currentSubject = correction?.selectedEntity ??
          (currentEntities.isNotEmpty
              ? currentEntities.first
              : _subjectLabel(normalizedQuestion));
      subjects
        ..add(currentSubject)
        ..addAll(previous.recentSubjects);
    } else {
      if (previous != null) subjects.addAll(previous.recentSubjects);
      if (uniquePassages.isNotEmpty) subjects.add(uniquePassages.first);
      subjects.addAll(recentUserMessages.reversed.take(4).map(_subjectLabel));
    }
    final recentSubjects = subjects
        .where((subject) => subject.isNotEmpty)
        .toSet()
        .take(6)
        .toList();

    final topicChange =
        resetsPriorContext || _topicChange(normalizedQuestion, previous);
    final resolution = _resolveReference(
      question: normalizedQuestion,
      entities: uniqueEntities,
      passages: uniquePassages,
      recentSubjects: recentSubjects,
      previous: previous,
    );
    final effectiveResolution = resolution ??
        ((lowerQuestion.contains('it') || lowerQuestion.contains('that')) &&
                previous != null &&
                previous.activeSubject.isNotEmpty &&
                !lowerQuestion.contains('capital')
            ? EdenReferenceResolution(
                status: EdenReferenceResolutionStatus.resolved,
                originalExpression:
                    lowerQuestion.contains('it') ? 'it' : 'that',
                candidates: [previous.activeSubject],
                selectedEntity: previous.activeSubject,
                basis: 'previous_active_subject',
                confidence: 'high',
                clarificationRequired: false,
              )
            : null);

    String activeSubject;
    String topicLifecycle;
    if (correction != null) {
      activeSubject = correction.selectedEntity ??
          previous?.activeSubject ??
          normalizedQuestion;
      topicLifecycle = 'correcting';
    } else if (returnSubject != null) {
      activeSubject = returnSubject;
      topicLifecycle = 'returning';
    } else if (topicChange) {
      final currentEntities = _entities(normalizedQuestion);
      activeSubject = currentEntities.isNotEmpty
          ? currentEntities.first
          : _subjectLabel(normalizedQuestion);
      topicLifecycle = 'changing';
    } else if ((lowerQuestion.contains('capital') ||
            lowerQuestion.contains('population')) &&
        _entities(normalizedQuestion).isNotEmpty) {
      activeSubject = _entities(normalizedQuestion).first;
      topicLifecycle = 'changing';
    } else if (effectiveResolution?.selectedEntity != null) {
      activeSubject = effectiveResolution!.selectedEntity!;
      topicLifecycle = 'continuing';
    } else if (uniquePassages.isNotEmpty &&
        (lowerQuestion.contains('second verse') ||
            lowerQuestion.contains('first verse') ||
            lowerQuestion.contains('it') ||
            lowerQuestion.contains('that'))) {
      activeSubject = uniquePassages.first;
      topicLifecycle = 'continuing';
    } else if (uniqueEntities.isNotEmpty &&
        (lowerQuestion.contains('it') ||
            lowerQuestion.contains('that') ||
            lowerQuestion.contains('another example'))) {
      activeSubject = uniqueEntities.first;
      topicLifecycle = 'continuing';
    } else if (uniquePassages.isNotEmpty) {
      activeSubject = uniquePassages.first;
      topicLifecycle = 'continuing';
    } else if (uniqueEntities.isNotEmpty) {
      activeSubject = uniqueEntities.first;
      topicLifecycle = 'continuing';
    } else {
      activeSubject = _subjectLabel(normalizedQuestion);
      topicLifecycle = 'continuing';
    }

    final relatedSubjects = resetsPriorContext
        ? <String>[]
        : <String>[
            for (final subject in recentSubjects)
              if (subject != activeSubject) subject,
          ].take(5).toList();

    final constraints = <String>[];
    if (lowerQuestion.contains('briefly') ||
        lowerQuestion.contains('short answer')) {
      constraints.add('brief');
    }
    if (lowerQuestion.contains('one sentence')) {
      constraints.add('one_sentence');
    }
    if (lowerQuestion.contains('one line')) constraints.add('one_line');
    if (lowerQuestion.contains('no bible references') ||
        lowerQuestion.contains('without bible references')) {
      constraints.add('no_bible_references');
    }
    if (previous != null && !resetsPriorContext) {
      for (final constraint in previous.relevantConstraints) {
        if (!constraints.contains(constraint)) constraints.add(constraint);
      }
    }

    final openQuestions = <String>[
      if (effectiveResolution?.clarificationRequired == true)
        'Clarify reference: ${effectiveResolution!.originalExpression}',
      for (final subject in resetsPriorContext
          ? const <String>[]
          : previous?.openQuestions ?? const <String>[])
        if (subject.isNotEmpty && !lowerQuestion.contains('resolved')) subject,
    ].take(6).toList();

    return EdenConversationState(
      activeSubject: activeSubject,
      activeEntities: uniqueEntities,
      activePassages: uniquePassages,
      relatedSubjects: relatedSubjects,
      recentSubjects: recentSubjects,
      openQuestions: openQuestions,
      relevantConstraints: constraints.take(8).toList(),
      establishedClaims: resetsPriorContext
          ? const <EdenEstablishedClaim>[]
          : previous?.establishedClaims.take(6).toList() ??
              const <EdenEstablishedClaim>[],
      evidenceReferences: resetsPriorContext
          ? const <String>[]
          : previous?.evidenceReferences.take(8).toList() ?? const <String>[],
      topicLifecycle: topicLifecycle,
      resolution: effectiveResolution ?? correction,
    );
  }

  EdenConversationState updateAfterSuccess({
    required EdenConversationState state,
    required String question,
    required String answer,
  }) {
    if (answer.trim().isEmpty) return state;
    final openQuestions = state.openQuestions
        .where((item) => item.toLowerCase().contains('clarify reference'))
        .toList();
    final claimText = answer.replaceAll(RegExp(r'\s+'), ' ').trim();
    final claim = EdenEstablishedClaim(
      text: claimText.length <= 500
          ? claimText
          : '${claimText.substring(0, 499)}…',
      origin: 'assistant',
      verificationStatus: 'not_independently_verified',
    );
    final claims = [
      claim,
      ...state.establishedClaims,
    ].take(6).toList();
    return EdenConversationState(
      activeSubject: state.activeSubject,
      activeEntities: state.activeEntities,
      activePassages: state.activePassages,
      relatedSubjects: state.relatedSubjects,
      recentSubjects: <String>{
        _subjectLabel(question),
        ...state.recentSubjects,
      }.take(6).toList(),
      openQuestions: openQuestions,
      relevantConstraints: state.relevantConstraints,
      establishedClaims: claims,
      evidenceReferences: state.evidenceReferences,
      topicLifecycle: state.topicLifecycle,
      resolution: state.resolution,
    );
  }

  EdenReferenceResolution? _explicitCorrection(
    String question,
    EdenConversationState? previous,
  ) {
    final match = RegExp(
      r'\bi\s+(?:meant|mean)\s+([^,.!?]+)',
      caseSensitive: false,
    ).firstMatch(question);
    if (match == null) return null;
    final corrected = match.group(1)?.trim();
    if (corrected == null || corrected.isEmpty) return null;
    return EdenReferenceResolution(
      status: EdenReferenceResolutionStatus.corrected,
      originalExpression: 'he/she/it',
      candidates: previous?.activeEntities ?? const [],
      selectedEntity: corrected,
      basis: 'explicit_user_correction',
      confidence: 'high',
      clarificationRequired: false,
    );
  }

  String? _returnSubject(
    String question,
    EdenConversationState? previous,
  ) {
    if (!RegExp(r'\b(?:return to|go back to|revisit|resume)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      return null;
    }
    final subjects = previous?.recentSubjects ?? const <String>[];
    if (subjects.isEmpty) return null;
    if (subjects.length > 1) return subjects[1];
    return subjects.first;
  }

  bool _isFollowUp(String question) =>
      RegExp(
        r'\b(?:it|that|this|its|they|them|their|he|she|him|her|his|those|these|conditions|meaning|continue|expand|elaborate|another example|the other one|first word|first term|first verse|second verse)\b',
        caseSensitive: false,
      ).hasMatch(question) ||
      RegExp(
        r'\b(?:what about|explain further|go deeper|give me (?:the )?(?:original language|greek|hebrew)|compare the two|what happened next)\b',
        caseSensitive: false,
      ).hasMatch(question);

  bool _topicChange(
    String question,
    EdenConversationState? previous,
  ) {
    if (previous == null) return false;
    if (RegExp(r'\b(?:capital|population|country)\b',
            caseSensitive: false)
        .hasMatch(question)) {
      return true;
    }
    final explicitlyNew =
        RegExp(r'\b(?:now|instead|new topic|separate question)\b',
                caseSensitive: false)
            .hasMatch(question);
    if (!explicitlyNew) return false;
    final newSubject = _subjectLabel(question);
    return newSubject.isNotEmpty && newSubject != previous.activeSubject;
  }

  EdenReferenceResolution? _resolveReference({
    required String question,
    required List<String> entities,
    required List<String> passages,
    required List<String> recentSubjects,
    EdenConversationState? previous,
  }) {
    final lower = question.toLowerCase();
    if (lower.contains('i meant') || lower.contains('i mean')) {
      return null;
    }
    if (RegExp(r'\b(?:first word|first term)\b', caseSensitive: false)
            .hasMatch(question) &&
        recentSubjects.length >= 2) {
      return EdenReferenceResolution(
        status: EdenReferenceResolutionStatus.resolved,
        originalExpression: 'first word',
        candidates: recentSubjects.take(2).toList(),
        selectedEntity: recentSubjects[1],
        basis: 'ordinal_reference',
        confidence: 'high',
        clarificationRequired: false,
      );
    }
    if (RegExp(r'\b(?:it|that)\b', caseSensitive: false).hasMatch(question) &&
        passages.isEmpty &&
        entities.isNotEmpty) {
      final people = entities
          .where((entity) => _isPerson(entity))
          .toSet()
          .toList();
      if (people.isEmpty) {
        final candidates = entities.take(4).toList();
        final selected =
            candidates.firstWhere(
              (entity) => !RegExp(r'^(Moses|Elijah|Elisha|Paul|Peter|Jesus|'
                      r'David|Solomon|Abraham|Isaac|Jacob)$',
                      caseSensitive: false)
                  .hasMatch(entity),
              orElse: () => candidates.first,
            );
        return EdenReferenceResolution(
          status: EdenReferenceResolutionStatus.resolved,
          originalExpression: lower.contains('it') ? 'it' : 'that',
          candidates: candidates,
          selectedEntity: selected,
          basis: 'active_entity',
          confidence: 'high',
          clarificationRequired: false,
        );
      }
    }
    if (RegExp(r'\b(?:it|that)\b', caseSensitive: false).hasMatch(question) &&
        recentSubjects.isNotEmpty &&
        passages.isEmpty &&
        entities.isEmpty) {
      final candidate = recentSubjects.first;
      return EdenReferenceResolution(
        status: EdenReferenceResolutionStatus.resolved,
        originalExpression: lower.contains('it') ? 'it' : 'that',
        candidates: [candidate],
        selectedEntity: candidate,
        basis: 'active_subject',
        confidence: 'high',
        clarificationRequired: false,
      );
    }
    if (RegExp(r'\b(?:first word|first term)\b', caseSensitive: false)
            .hasMatch(question) &&
        recentSubjects.length >= 2) {
      return EdenReferenceResolution(
        status: EdenReferenceResolutionStatus.resolved,
        originalExpression: 'first word',
        candidates: recentSubjects.take(2).toList(),
        selectedEntity: recentSubjects[1],
        basis: 'ordinal_reference',
        confidence: 'high',
        clarificationRequired: false,
      );
    }
    if (lower.contains('second verse') && passages.length >= 2) {
      return EdenReferenceResolution(
        status: EdenReferenceResolutionStatus.resolved,
        originalExpression: 'second verse',
        candidates: passages.take(2).toList(),
        selectedEntity: passages[1],
        basis: 'ordinal_reference',
        confidence: 'high',
        clarificationRequired: false,
      );
    }
    if (RegExp(r'\b(?:he|she|him|her)\b', caseSensitive: false)
            .hasMatch(question) &&
        entities.isNotEmpty) {
      final people = entities
          .where((entity) => _isPerson(entity))
          .toSet()
          .toList();
      if (people.length > 1) {
        return EdenReferenceResolution(
          status: EdenReferenceResolutionStatus.ambiguous,
          originalExpression: lower.contains('he') ? 'he' : 'person_pronoun',
          candidates: people,
          basis: 'multiple_person_antecedents',
          confidence: 'low',
          clarificationRequired: true,
        );
      }
      if (people.length == 1) {
        return EdenReferenceResolution(
          status: EdenReferenceResolutionStatus.resolved,
          originalExpression: 'person_pronoun',
          candidates: people,
          selectedEntity: people.first,
          basis: 'single_person_antecedent',
          confidence: 'high',
          clarificationRequired: false,
        );
      }
    }
    if (recentSubjects.isEmpty && passages.isEmpty &&
        RegExp(r'\b(?:it|that|this)\b', caseSensitive: false)
            .hasMatch(question)) {
      return EdenReferenceResolution(
        status: EdenReferenceResolutionStatus.unresolved,
        originalExpression: 'it/that/this',
        basis: 'no_reliable_antecedent',
        confidence: 'low',
        clarificationRequired: true,
      );
    }
    return null;
  }

  List<String> _passages(String text) {
    final matches = RegExp(
      r'\b(?:[1-3]\s+)?(?:Genesis|Exodus|Leviticus|Numbers|Deuteronomy|Joshua|Judges|Ruth|Samuel|Kings|Chronicles|Ezra|Nehemiah|Esther|Job|Psalms?|Proverbs|Ecclesiastes|Isaiah|Jeremiah|Lamentations|Ezekiel|Daniel|Hosea|Joel|Amos|Obadiah|Jonah|Micah|Nahum|Habakkuk|Zephaniah|Haggai|Zechariah|Malachi|Matthew|Mark|Luke|John|Acts|Romans|Corinthians|Galatians|Ephesians|Philippians|Colossians|Thessalonians|Timothy|Titus|Philemon|Hebrews|James|Peter|Jude|Revelation)\s+\d+(?::\d+(?:[-–]\d+)?)?',
      caseSensitive: false,
    ).allMatches(text);
    return matches.map((match) => match.group(0)!.trim()).toList();
  }

  List<String> _entities(String text) {
    final entities = <String>[];
    entities.addAll(_passages(text));
    for (final name in [
      'Moses',
      'Elijah',
      'Elisha',
      'Paul',
      'Peter',
      'Jesus',
      'Christ',
      'David',
      'Solomon',
      'Abraham',
      'Isaac',
      'Jacob',
      'Japan',
      'Antioch',
      'Nineveh',
      'Babylon',
      'Rome',
      'parousia',
      'epiphaneia',
    ]) {
      if (RegExp(r'\b' + RegExp.escape(name) + r'\b',
              caseSensitive: false)
          .hasMatch(text)) {
        entities.add(name);
      }
    }
    return entities;
  }

  bool _isPerson(String entity) =>
      RegExp(r'^(?:Moses|Elijah|Elisha|Paul|Peter|Jesus|Christ|David|'
              r'Solomon|Abraham|Isaac|Jacob)$',
              caseSensitive: false)
          .hasMatch(entity);

  String _subjectLabel(String text) {
    final trimmed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isEmpty) return 'unknown';
    final placeMatch = RegExp(
      r'\b(?:capital|population)\s+(?:of\s+)?([A-Z][\p{L}-]*(?:\s+[A-Z][\p{L}-]*)?)',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(trimmed);
    if (placeMatch != null) {
      final place = placeMatch.group(1)?.trim();
      if (place != null && place.isNotEmpty) return place;
    }
    final withoutInstruction = trimmed.replaceFirst(
      RegExp(
        r'^(?:please\s+)?(?:explain|describe|analy(?:se|ze)|compare|study|'
        r'research|investigate|now|return to|go back to)\s+',
        caseSensitive: false,
      ),
      '',
    );
    return withoutInstruction.length <= 160
        ? withoutInstruction
        : '${withoutInstruction.substring(0, 159)}…';
  }
}
