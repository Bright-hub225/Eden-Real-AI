import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'eden_ai_models.dart';

class EdenAiEvidenceNormalizer {
  const EdenAiEvidenceNormalizer();

  EdenAiContextItem normalize(EdenAiContextItem item) {
    if (item.evidence != null) return item;

    final category = _category(item);
    final completeness = _completeness(item, category);
    final verification = _verification(item, category);
    final sourceIdentity =
        item.source.trim().isEmpty ? 'unknown_source' : item.source.trim();
    final identitySeed = [
      category.name,
      sourceIdentity,
      item.translation ?? '',
      item.label,
      item.content,
    ].join('|');
    final digest = sha256.convert(utf8.encode(identitySeed)).toString();
    final stableId = 'EV1-${digest.substring(0, 16)}';
    final relatedPassages = category == EdenAiEvidenceCategory.scripture
        ? [item.label]
        : const <String>[];
    final limitations = <String>[];
    if (completeness == EdenAiEvidenceCompleteness.searchSnippet) {
      limitations.add('search_snippet_only');
    }
    if (item.translation == null &&
        category == EdenAiEvidenceCategory.scripture) {
      limitations.add('translation_metadata_missing');
    }
    if (item.source.contains('license') || item.source.contains('unknown')) {
      limitations.add('source_provenance_limited');
    }

    final envelope = EdenAiEvidenceEnvelope(
      id: stableId,
      category: category,
      sourceIdentity: sourceIdentity,
      sourceName: item.source.trim().isEmpty ? 'Unknown source' : item.source,
      retrievalMethod: item.retrievalMethod ?? _defaultMethod(item, category),
      retrievalStatus: 'retrieved',
      verification: verification,
      completeness: completeness,
      relatedEntities: item.subject == null ? const [] : [item.subject!],
      relatedPassages: relatedPassages,
      limitations: limitations,
      sourceSpecific: {
        if (item.translation != null) 'translation': item.translation,
        if (item.subject != null) 'subject': item.subject,
        if (item.retrievalClassification != null)
          'retrievalClassification': item.retrievalClassification,
        'label': item.label,
      },
    );
    return EdenAiContextItem(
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
  }

  EdenAiEvidenceCategory _category(EdenAiContextItem item) {
    if (item.sourceType == EdenAiSourceType.scripture) {
      return EdenAiEvidenceCategory.scripture;
    }
    if (item.sourceType == EdenAiSourceType.note ||
        item.sourceType == EdenAiSourceType.bookmark ||
        item.sourceType == EdenAiSourceType.highlight) {
      return EdenAiEvidenceCategory.userSupplied;
    }
    if (item.sourceType == EdenAiSourceType.ai) {
      return EdenAiEvidenceCategory.conversation;
    }
    if (item.sourceType == EdenAiSourceType.research ||
        item.source.toLowerCase().contains('tavily')) {
      return EdenAiEvidenceCategory.externalSource;
    }
    final classification = item.retrievalClassification?.toLowerCase() ?? '';
    final method = item.retrievalMethod?.toLowerCase() ?? '';
    final label = item.label.toLowerCase();
    if (classification.contains('cross') || label.contains('cross-reference')) {
      return EdenAiEvidenceCategory.crossReference;
    }
    if (classification.contains('strong') ||
        method.contains('strong') ||
        RegExp(r'\b[HG]\d+\b', caseSensitive: false).hasMatch(item.label)) {
      return EdenAiEvidenceCategory.strong;
    }
    if (classification.contains('greek') ||
        method.contains('greek') ||
        label.contains('greek lexicon')) {
      return EdenAiEvidenceCategory.greekLexicon;
    }
    if (classification.contains('hebrew') ||
        method.contains('hebrew') ||
        label.contains('hebrew lexicon')) {
      return EdenAiEvidenceCategory.hebrewLexicon;
    }
    if (classification.contains('aramaic') ||
        method.contains('aramaic') ||
        label.contains('aramaic lexicon')) {
      return EdenAiEvidenceCategory.aramaicLexicon;
    }
    if (classification.contains('morph') || method.contains('morph')) {
      return EdenAiEvidenceCategory.morphology;
    }
    if (classification.contains('interlinear') ||
        method.contains('interlinear')) {
      return EdenAiEvidenceCategory.interlinear;
    }
    if (item.sourceType == EdenAiSourceType.research ||
        item.sourceType == EdenAiSourceType.database) {
      return EdenAiEvidenceCategory.localResearch;
    }
    return EdenAiEvidenceCategory.unknown;
  }

  EdenAiEvidenceCompleteness _completeness(
    EdenAiContextItem item,
    EdenAiEvidenceCategory category,
  ) {
    if (item.sourceType == EdenAiSourceType.research &&
        item.source.toLowerCase().contains('tavily')) {
      return EdenAiEvidenceCompleteness.searchSnippet;
    }
    if (item.retrievalClassification?.toLowerCase() == 'search_snippet') {
      return EdenAiEvidenceCompleteness.searchSnippet;
    }
    if (category == EdenAiEvidenceCategory.scripture ||
        category == EdenAiEvidenceCategory.strong ||
        category == EdenAiEvidenceCategory.greekLexicon ||
        category == EdenAiEvidenceCategory.hebrewLexicon ||
        category == EdenAiEvidenceCategory.aramaicLexicon ||
        category == EdenAiEvidenceCategory.morphology ||
        category == EdenAiEvidenceCategory.interlinear ||
        category == EdenAiEvidenceCategory.crossReference ||
        category == EdenAiEvidenceCategory.localResearch) {
      return EdenAiEvidenceCompleteness.fullRecord;
    }
    return EdenAiEvidenceCompleteness.unknown;
  }

  EdenAiEvidenceVerification _verification(
    EdenAiContextItem item,
    EdenAiEvidenceCategory category,
  ) {
    if (category == EdenAiEvidenceCategory.scripture && item.verified) {
      return EdenAiEvidenceVerification.locallyVerified;
    }
    if (item.sourceType == EdenAiSourceType.note ||
        item.sourceType == EdenAiSourceType.bookmark ||
        item.sourceType == EdenAiSourceType.highlight ||
        item.sourceType == EdenAiSourceType.ai) {
      return EdenAiEvidenceVerification.retrieved;
    }
    if (category == EdenAiEvidenceCategory.externalSource ||
        item.sourceType == EdenAiSourceType.research) {
      return EdenAiEvidenceVerification.retrieved;
    }
    return EdenAiEvidenceVerification.retrieved;
  }

  String _defaultMethod(
    EdenAiContextItem item,
    EdenAiEvidenceCategory category,
  ) {
    if (item.sourceType == EdenAiSourceType.scripture) {
      return 'passage_retrieval';
    }
    if (category == EdenAiEvidenceCategory.strong) {
      return 'strong_lookup';
    }
    if (category == EdenAiEvidenceCategory.greekLexicon ||
        category == EdenAiEvidenceCategory.hebrewLexicon ||
        category == EdenAiEvidenceCategory.aramaicLexicon) {
      return 'lexicon_lookup';
    }
    if (category == EdenAiEvidenceCategory.crossReference) {
      return 'cross_reference_retrieval';
    }
    if (item.sourceType == EdenAiSourceType.research) {
      return 'external_search';
    }
    if (item.sourceType == EdenAiSourceType.ai) {
      return 'conversation_context';
    }
    return 'local_lookup';
  }
}
