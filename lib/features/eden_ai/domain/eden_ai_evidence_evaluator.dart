import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'eden_ai_models.dart';

class EdenAiEvidenceEvaluationResult {
  const EdenAiEvidenceEvaluationResult({
    required this.keptItems,
    required this.duplicatePairs,
    required this.conflicts,
  });

  final List<EdenAiContextItem> keptItems;
  final List<EdenAiEvidenceDuplicatePair> duplicatePairs;
  final List<EdenAiEvidenceConflict> conflicts;
}

class EdenAiEvidenceDuplicatePair {
  const EdenAiEvidenceDuplicatePair({
    required this.keptEvidenceId,
    required this.duplicateEvidenceId,
    required this.identityBasis,
  });

  final String keptEvidenceId;
  final String duplicateEvidenceId;
  final String identityBasis;
}

class EdenAiEvidenceEvaluator {
  const EdenAiEvidenceEvaluator();

  EdenAiEvidenceEvaluationResult evaluate({
    required EdenAiMode mode,
    required String question,
    required List<EdenAiContextItem> items,
    List<EdenAiContextItem> protectedItems = const [],
  }) {
    if (items.isEmpty) {
      return EdenAiEvidenceEvaluationResult(
        keptItems: const [],
        duplicatePairs: const [],
        conflicts: const [],
      );
    }

    final indexed = <_IndexedEvidence>[
      for (var index = 0; index < items.length; index++)
        _IndexedEvidence(index, items[index]),
    ];

    final ranked = indexed.map((indexedItem) {
      final evaluation = _rank(
        indexedItem.item,
        mode: mode,
        question: question,
      );
      return _RankedEvidence(indexedItem, evaluation);
    }).toList();
    ranked.sort((a, b) {
      final score = b.evaluation.totalScore.compareTo(a.evaluation.totalScore);
      return score != 0 ? score : a.indexed.index.compareTo(b.indexed.index);
    });

    final kept = <_RankedEvidence>[];
    final duplicates = <EdenAiEvidenceDuplicatePair>[];
    final representativeByKey = <String, _RankedEvidence>{};
    for (final rankedItem in ranked) {
      final item = rankedItem.indexed.item;
      final key = _duplicateKey(item);
      if (key == null) {
        kept.add(rankedItem);
        continue;
      }
      final representative = representativeByKey[key];
      if (representative == null) {
        representativeByKey[key] = rankedItem;
        kept.add(rankedItem);
        continue;
      }
      final keptId = representative.indexed.item.evidence?.id ??
          'EV1-${representative.indexed.index}';
      final duplicateId =
          item.evidence?.id ?? 'EV1-${rankedItem.indexed.index}';
      duplicates.add(EdenAiEvidenceDuplicatePair(
        keptEvidenceId: keptId,
        duplicateEvidenceId: duplicateId,
        identityBasis: key,
      ));
    }

    kept.sort((a, b) => a.indexed.index.compareTo(b.indexed.index));

    final conflictItems = [
      ...protectedItems,
      ...kept.map((rankedItem) => rankedItem.indexed.item),
    ];
    final conflicts = _findConflicts(conflictItems);
    final conflictById = <String, List<EdenAiEvidenceConflict>>{};
    for (final conflict in conflicts) {
      for (final evidenceId in conflict.evidenceIds) {
        conflictById
            .putIfAbsent(evidenceId, () => <EdenAiEvidenceConflict>[])
            .add(conflict);
      }
    }

    final keptItems = kept.map((rankedItem) {
      final item = rankedItem.indexed.item;
      final envelope = item.evidence;
      if (envelope == null) return item;
      final conflictsForItem =
          conflictById[envelope.id] ?? const <EdenAiEvidenceConflict>[];
      final evaluatedEnvelope = EdenAiEvidenceEnvelope(
        id: envelope.id,
        category: envelope.category,
        sourceIdentity: envelope.sourceIdentity,
        sourceName: envelope.sourceName,
        retrievalMethod: envelope.retrievalMethod,
        retrievalStatus: envelope.retrievalStatus,
        verification: envelope.verification,
        completeness: envelope.completeness,
        relatedEntities: envelope.relatedEntities,
        relatedPassages: envelope.relatedPassages,
        limitations: envelope.limitations,
        sourceSpecific: envelope.sourceSpecific,
        evaluation: rankedItem.evaluation,
        conflicts: conflictsForItem,
      );
      return _withEnvelope(item, evaluatedEnvelope);
    }).toList();

    return EdenAiEvidenceEvaluationResult(
      keptItems: keptItems,
      duplicatePairs: duplicates,
      conflicts: conflicts,
    );
  }

  EdenAiEvidenceEvaluation _rank(
    EdenAiContextItem item, {
    required EdenAiMode mode,
    required String question,
  }) {
    final envelope = item.evidence;
    final content = '${item.label} ${item.content}'.toLowerCase();
    final subjectTerms = _terms(question);
    var relevance = 0;
    var matchedTerms = 0;
    for (final term in subjectTerms) {
      if (content.contains(term)) {
        matchedTerms++;
      }
    }
    if (subjectTerms.isNotEmpty) {
      relevance += ((matchedTerms / subjectTerms.length) * 35).round();
    }
    if (item.subject != null &&
        _terms(item.subject!).any((term) => subjectTerms.contains(term))) {
      relevance += 12;
    }
    final relatedPassages = envelope?.relatedPassages ?? const [];
    if (relatedPassages.isNotEmpty) {
      final passageText = relatedPassages.join(' ').toLowerCase();
      if (_terms(question).any(
          (term) => passageText.contains(term) || content.contains(term))) {
        relevance += 18;
      }
    }
    relevance = relevance.clamp(0, 65).toInt();

    var provenance = 0;
    final source =
        envelope?.sourceIdentity.toLowerCase() ?? item.source.toLowerCase();
    if (source.contains('local bible') ||
        source.contains('local_bible') ||
        source.contains('database')) {
      provenance += 18;
    } else if (source.contains('tavily') || source.startsWith('http')) {
      provenance += 10;
    } else if (item.sourceType == EdenAiSourceType.note ||
        item.sourceType == EdenAiSourceType.bookmark ||
        item.sourceType == EdenAiSourceType.highlight ||
        item.sourceType == EdenAiSourceType.ai) {
      provenance += 4;
    } else if (source != 'unknown_source' && source != 'unknown source') {
      provenance += 8;
    }

    var verification = 0;
    switch (envelope?.verification) {
      case EdenAiEvidenceVerification.locallyVerified:
      case EdenAiEvidenceVerification.citationVerified:
        verification = 20;
        break;
      case EdenAiEvidenceVerification.sourceMetadataVerified:
        verification = 14;
        break;
      case EdenAiEvidenceVerification.retrieved:
        verification = 6;
        break;
      case EdenAiEvidenceVerification.conflicting:
      case EdenAiEvidenceVerification.disputed:
        verification = 4;
        break;
      case EdenAiEvidenceVerification.verificationUnavailable:
      case EdenAiEvidenceVerification.invalid:
        verification = 0;
        break;
      default:
        verification = item.verified ? 20 : 4;
    }

    var completeness = 0;
    switch (envelope?.completeness) {
      case EdenAiEvidenceCompleteness.fullRecord:
        completeness = 15;
        break;
      case EdenAiEvidenceCompleteness.partialRecord:
        completeness = 9;
        break;
      case EdenAiEvidenceCompleteness.truncated:
        completeness = 5;
        break;
      case EdenAiEvidenceCompleteness.searchSnippet:
        completeness = 3;
        break;
      case EdenAiEvidenceCompleteness.metadataOnly:
        completeness = 2;
        break;
      default:
        completeness = 4;
    }

    var quality = 0;
    final category = envelope?.category;
    switch (category) {
      case EdenAiEvidenceCategory.scripture:
        quality = 15;
        break;
      case EdenAiEvidenceCategory.strong:
      case EdenAiEvidenceCategory.greekLexicon:
      case EdenAiEvidenceCategory.hebrewLexicon:
      case EdenAiEvidenceCategory.aramaicLexicon:
      case EdenAiEvidenceCategory.morphology:
      case EdenAiEvidenceCategory.interlinear:
        quality = 13;
        break;
      case EdenAiEvidenceCategory.crossReference:
        quality = source.contains('derived_eden') ? 5 : 9;
        break;
      case EdenAiEvidenceCategory.externalSource:
        quality = 8;
        break;
      case EdenAiEvidenceCategory.localResearch:
        quality = 8;
        break;
      case EdenAiEvidenceCategory.userSupplied:
      case EdenAiEvidenceCategory.conversation:
        quality = 3;
        break;
      default:
        quality = 4;
    }

    var temporal = 0;
    final lowerQuestion = question.toLowerCase();
    if (category == EdenAiEvidenceCategory.externalSource &&
        (lowerQuestion.contains('current') ||
            lowerQuestion.contains('latest') ||
            lowerQuestion.contains('recent') ||
            RegExp(r'\b20\d{2}\b').hasMatch(lowerQuestion))) {
      temporal = 5;
    }

    if (mode == EdenAiMode.research &&
        category == EdenAiEvidenceCategory.externalSource) {
      quality += 2;
    }
    if (mode == EdenAiMode.ask &&
        (category == EdenAiEvidenceCategory.userSupplied ||
            category == EdenAiEvidenceCategory.conversation)) {
      relevance += 3;
    }

    final total = (relevance +
            provenance +
            verification +
            completeness +
            quality +
            temporal)
        .clamp(0, 100)
        .toInt();
    final reasons = <String>[
      'relevance:$relevance',
      'provenance:$provenance',
      'verification:$verification',
      'completeness:$completeness',
      'sourceQuality:$quality',
      'temporal:$temporal',
    ];
    if (category == EdenAiEvidenceCategory.crossReference &&
        source.contains('derived_eden')) {
      reasons.add('derived_cross_reference_not_editorial');
    }
    if (envelope?.completeness == EdenAiEvidenceCompleteness.searchSnippet) {
      reasons.add('search_snippet_not_full_publication');
    }

    return EdenAiEvidenceEvaluation(
      totalScore: total,
      relevanceScore: relevance,
      provenanceScore: provenance,
      verificationScore: verification,
      completenessScore: completeness,
      qualityScore: quality,
      temporalScore: temporal,
      reasons: reasons,
    );
  }

  String? _duplicateKey(EdenAiContextItem item) {
    final envelope = item.evidence;
    if (envelope == null) return null;
    final category = envelope.category;
    final normalizedContent =
        item.content.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    switch (category) {
      case EdenAiEvidenceCategory.scripture:
        final translation =
            item.translation?.toLowerCase() ?? 'translation_unknown';
        final key = 'scripture|$translation|${item.label.toLowerCase()}';
        return normalizedContent.isEmpty ? key : '$key|$normalizedContent';
      case EdenAiEvidenceCategory.externalSource:
        final url = envelope.sourceSpecific['url'] is String
            ? envelope.sourceSpecific['url'] as String
            : envelope.sourceIdentity;
        final normalizedUrl = _normalizeExternalUrl(url);
        if (normalizedUrl.isEmpty) return null;
        return 'external|$normalizedUrl';
      case EdenAiEvidenceCategory.strong:
        return 'strong|${envelope.sourceIdentity}|'
            '${item.label.toLowerCase()}|$normalizedContent';
      case EdenAiEvidenceCategory.greekLexicon:
      case EdenAiEvidenceCategory.hebrewLexicon:
      case EdenAiEvidenceCategory.aramaicLexicon:
      case EdenAiEvidenceCategory.morphology:
      case EdenAiEvidenceCategory.interlinear:
      case EdenAiEvidenceCategory.crossReference:
        return '${envelope.category.name}|${envelope.sourceIdentity}|'
            '${item.label.toLowerCase()}|$normalizedContent';
      case EdenAiEvidenceCategory.userSupplied:
      case EdenAiEvidenceCategory.conversation:
        return '${envelope.category.name}|${envelope.sourceIdentity}|'
            '${item.label.toLowerCase()}|$normalizedContent';
      default:
        return 'local|${envelope.sourceIdentity}|'
            '${item.label.toLowerCase()}|$normalizedContent';
    }
  }

  String _normalizeExternalUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return url.trim().toLowerCase();
    final retained = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      if (!RegExp(r'^utm_|^fbclid$|^gclid$', caseSensitive: false)
          .hasMatch(key)) {
        retained[key] = value;
      }
    });
    var path = uri.path;
    if (path != '/') path = path.replaceFirst(RegExp(r'/+$'), '');
    final normalized = Uri(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host.toLowerCase(),
      port: uri.hasPort ? uri.port : null,
      path: path,
      queryParameters: retained.isEmpty ? null : retained,
    );
    return normalized.toString();
  }

  List<EdenAiEvidenceConflict> _findConflicts(
    List<EdenAiContextItem> items,
  ) {
    final conflicts = <EdenAiEvidenceConflict>[];
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        final first = items[i];
        final second = items[j];
        final firstEnvelope = first.evidence;
        final secondEnvelope = second.evidence;
        if (firstEnvelope == null || secondEnvelope == null) continue;
        if (firstEnvelope.id == secondEnvelope.id) continue;

        final firstAnchor = _anchorSet(firstEnvelope);
        final secondAnchor = _anchorSet(secondEnvelope);
        final anchorsOverlap = firstAnchor.any(secondAnchor.contains);
        if (!anchorsOverlap) continue;

        final firstDates = _historicalDates(
          '${first.label} ${first.content}',
        );
        final secondDates = _historicalDates(
          '${second.label} ${second.content}',
        );
        if (firstDates.isNotEmpty && secondDates.isNotEmpty) {
          final commonYear = firstDates.keys.where(secondDates.containsKey);
          if (commonYear.isNotEmpty) {
            final firstEra = firstDates[commonYear.first];
            final secondEra = secondDates[commonYear.first];
            if (firstEra != null &&
                secondEra != null &&
                firstEra != secondEra) {
              conflicts.add(_makeConflict(
                first: firstEnvelope,
                second: secondEnvelope,
                status: EdenAiEvidenceConflictStatus.directContradiction,
                reason:
                    'The records use opposite era markers for the same historical year.',
                hint:
                    'Verify the original date notation and supporting chronology.',
              ));
              continue;
            }
          }
          final firstYears = firstDates.keys.toSet();
          final secondYears = secondDates.keys.toSet();
          if (firstYears.intersection(secondYears).isEmpty &&
              firstYears.length == 1 &&
              secondYears.length == 1) {
            conflicts.add(_makeConflict(
              first: firstEnvelope,
              second: secondEnvelope,
              status: EdenAiEvidenceConflictStatus
                  .differentHistoricalReconstructions,
              reason:
                  'The records provide different historical year reconstructions.',
              hint:
                  'Compare source chronology, publication context, and underlying assumptions.',
            ));
            continue;
          }
        }

        final category = firstEnvelope.category;
        if ((category == EdenAiEvidenceCategory.strong ||
                category == EdenAiEvidenceCategory.greekLexicon ||
                category == EdenAiEvidenceCategory.hebrewLexicon ||
                category == EdenAiEvidenceCategory.aramaicLexicon) &&
            first.label.toLowerCase() == second.label.toLowerCase() &&
            first.content.trim() != second.content.trim()) {
          conflicts.add(_makeConflict(
            first: firstEnvelope,
            second: secondEnvelope,
            status: EdenAiEvidenceConflictStatus.insufficientInformation,
            reason:
                'Lexical records share an anchor but contain different metadata or definitions.',
            hint:
                'Compare the original entry identity, source corpus, and contextual usage.',
          ));
        }
      }
    }
    return conflicts;
  }

  EdenAiEvidenceConflict _makeConflict({
    required EdenAiEvidenceEnvelope first,
    required EdenAiEvidenceEnvelope second,
    required EdenAiEvidenceConflictStatus status,
    required String reason,
    required String hint,
  }) {
    final evidenceIds = [first.id, second.id]..sort();
    final digest = sha256
        .convert(utf8.encode('${status.name}|${evidenceIds.join('|')}'))
        .toString();
    final passages = {
      ...first.relatedPassages,
      ...second.relatedPassages,
    }.take(12).toList();
    final provenance = {
      first.sourceIdentity,
      first.sourceName,
      second.sourceIdentity,
      second.sourceName,
    }.take(12).toList();
    return EdenAiEvidenceConflict(
      id: 'EC1-${digest.substring(0, 12)}',
      status: status,
      evidenceIds: evidenceIds,
      reason: reason,
      relatedPassages: passages,
      provenance: provenance,
      resolutionHint: hint,
    );
  }

  Set<String> _anchorSet(EdenAiEvidenceEnvelope envelope) => {
        ...envelope.relatedEntities.map((item) => item.toLowerCase()),
        ...envelope.relatedPassages.map((item) => item.toLowerCase()),
      };

  Map<int, String> _historicalDates(String text) {
    final result = <int, String>{};
    final matches = RegExp(
      r'\b([0-9]{3,4})\s*(BCE|BC|CE|AD)\b',
      caseSensitive: false,
    ).allMatches(text);
    for (final match in matches) {
      final year = int.tryParse(match.group(1)!);
      final era = match.group(2)!.toUpperCase();
      if (year == null) continue;
      result[year] = era.startsWith('B') ? 'BCE' : 'CE';
    }
    return result;
  }

  EdenAiContextItem _withEnvelope(
    EdenAiContextItem item,
    EdenAiEvidenceEnvelope envelope,
  ) =>
      EdenAiContextItem(
        sourceType: item.sourceType,
        label: item.label,
        content: item.content,
        translation: item.translation,
        verified: item.verified,
        source: item.source,
        subject: item.subject,
        retrievalMethod: item.retrievalMethod,
        retrievalClassification: item.retrievalClassification,
        evidence: envelope,
        originalLanguageEvidence: item.originalLanguageEvidence,
      );

  Set<String> _terms(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
      .split(RegExp(r'\s+'))
      .where((term) => term.length > 2)
      .toSet();
}

class _IndexedEvidence {
  const _IndexedEvidence(this.index, this.item);

  final int index;
  final EdenAiContextItem item;
}

class _RankedEvidence {
  const _RankedEvidence(this.indexed, this.evaluation);

  final _IndexedEvidence indexed;
  final EdenAiEvidenceEvaluation evaluation;
}
