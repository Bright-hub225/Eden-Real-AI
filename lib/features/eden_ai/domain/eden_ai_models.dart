import 'dart:convert';
import 'dart:typed_data';

import '../../../core/database/database_models.dart';
import 'eden_ai_conversation_state.dart';

export 'eden_ai_conversation_state.dart';

EdenConversationState deriveEdenConversationState({
  required String question,
  required List<EdenAiMessage> history,
  EdenConversationState? previous,
}) {
  return EdenConversationStateBuilder().derive(
    question: question,
    history: history,
    previous: previous,
  );
}

EdenConversationState updateEdenConversationStateAfterSuccess({
  required EdenConversationState state,
  required String question,
  required String answer,
}) {
  return EdenConversationStateBuilder().updateAfterSuccess(
    state: state,
    question: question,
    answer: answer,
  );
}

enum EdenAiMode {
  ask,
  study,
  research,
  compare,
}

extension EdenAiModeContract on EdenAiMode {
  String get apiValue => name;

  static EdenAiMode fromStoredValue(Object? value) => switch (value) {
        'ask' => EdenAiMode.ask,
        'study' => EdenAiMode.study,
        'research' => EdenAiMode.research,
        'compare' => EdenAiMode.compare,
        'wordStudy' || 'word_study' => EdenAiMode.research,
        'deepStudy' || 'deep_study' => EdenAiMode.study,
        _ => EdenAiMode.ask,
      };
}

enum EdenAiResearchOption { compare, crossReference, themeAnalysis }

extension EdenAiResearchOptionContract on EdenAiResearchOption {
  String get apiValue => switch (this) {
        EdenAiResearchOption.compare => 'compare',
        EdenAiResearchOption.crossReference => 'cross_reference',
        EdenAiResearchOption.themeAnalysis => 'theme_analysis',
      };
}

enum EdenAiStudyDepth { standard, deep }

class EdenAiRequestUnderstanding {
  const EdenAiRequestUnderstanding({
    required this.primaryIntent,
    this.secondaryIntents = const [],
    required this.subject,
    this.resolvedEntities = const [],
    this.knowledgeDomains = const [],
    required this.taskCategory,
    this.explicitConstraints = const [],
    this.responseFormat = 'natural',
    required this.requestedDepth,
    this.passageTargets = const [],
    this.followUpStatus = 'none',
    this.requiredEvidence = const [],
    this.ambiguities = const [],
    required this.confidence,
    this.clarificationRequired = false,
    required this.source,
  });

  final String primaryIntent;
  final List<String> secondaryIntents;
  final String subject;
  final List<String> resolvedEntities;
  final List<String> knowledgeDomains;
  final String taskCategory;
  final List<String> explicitConstraints;
  final String responseFormat;
  final EdenAiStudyDepth requestedDepth;
  final List<String> passageTargets;
  final String followUpStatus;
  final List<String> requiredEvidence;
  final List<String> ambiguities;
  final double confidence;
  final bool clarificationRequired;
  final String source;

  Map<String, dynamic> toJson() => {
        'primaryIntent': primaryIntent,
        'secondaryIntents': secondaryIntents,
        'subject': subject,
        'resolvedEntities': resolvedEntities,
        'knowledgeDomains': knowledgeDomains,
        'taskCategory': taskCategory,
        'explicitConstraints': explicitConstraints,
        'responseFormat': responseFormat,
        'requestedDepth': requestedDepth.name,
        'passageTargets': passageTargets,
        'followUpStatus': followUpStatus,
        'requiredEvidence': requiredEvidence,
        'ambiguities': ambiguities,
        'confidence': confidence,
        'clarificationRequired': clarificationRequired,
        'source': source,
      };

  static EdenAiRequestUnderstanding? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.cast<String, dynamic>();
    final primaryIntent = map['primaryIntent'];
    final subject = map['subject'];
    final taskCategory = map['taskCategory'];
    final confidence = map['confidence'];
    final source = map['source'];
    if (primaryIntent is! String ||
        primaryIntent.isEmpty ||
        subject is! String ||
        subject.isEmpty ||
        taskCategory is! String ||
        taskCategory.isEmpty ||
        confidence is! num ||
        source is! String ||
        source.isEmpty) {
      return null;
    }

    List<String> textList(Object? raw) => raw is List
        ? raw.whereType<String>().take(12).toList(growable: false)
        : const <String>[];
    return EdenAiRequestUnderstanding(
      primaryIntent: primaryIntent,
      secondaryIntents: textList(map['secondaryIntents']),
      subject: subject,
      resolvedEntities: textList(map['resolvedEntities']),
      knowledgeDomains: textList(map['knowledgeDomains']),
      taskCategory: taskCategory,
      explicitConstraints: textList(map['explicitConstraints']),
      responseFormat: map['responseFormat'] is String
          ? map['responseFormat'] as String
          : 'natural',
      requestedDepth: map['requestedDepth'] == 'deep'
          ? EdenAiStudyDepth.deep
          : EdenAiStudyDepth.standard,
      passageTargets: textList(map['passageTargets']),
      followUpStatus: map['followUpStatus'] is String
          ? map['followUpStatus'] as String
          : 'none',
      requiredEvidence: textList(map['requiredEvidence']),
      ambiguities: textList(map['ambiguities']),
      confidence: confidence.toDouble().clamp(0, 1).toDouble(),
      clarificationRequired: map['clarificationRequired'] == true,
      source: source,
    );
  }
}

enum EdenAiBibleRetrievalStatus {
  notRequested,
  unavailable,
  failed,
  empty,
  partial,
  complete,
}

extension EdenAiBibleRetrievalStatusContract on EdenAiBibleRetrievalStatus {
  String get apiValue => switch (this) {
        EdenAiBibleRetrievalStatus.notRequested => 'not_requested',
        EdenAiBibleRetrievalStatus.unavailable => 'unavailable',
        EdenAiBibleRetrievalStatus.failed => 'failed',
        EdenAiBibleRetrievalStatus.empty => 'empty',
        EdenAiBibleRetrievalStatus.partial => 'partial',
        EdenAiBibleRetrievalStatus.complete => 'complete',
      };

  static EdenAiBibleRetrievalStatus? tryParse(Object? value) => switch (value) {
        'not_requested' => EdenAiBibleRetrievalStatus.notRequested,
        'unavailable' => EdenAiBibleRetrievalStatus.unavailable,
        'failed' => EdenAiBibleRetrievalStatus.failed,
        'empty' => EdenAiBibleRetrievalStatus.empty,
        'partial' => EdenAiBibleRetrievalStatus.partial,
        'complete' => EdenAiBibleRetrievalStatus.complete,
        _ => null,
      };
}

class EdenAiMessage {
  const EdenAiMessage({required this.text, required this.fromUser});

  final String text;
  final bool fromUser;
}

class EdenAiAttachment {
  const EdenAiAttachment({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;

  Map<String, dynamic> toJson() => {
        'name': name,
        'mimeType': mimeType,
        'sizeBytes': bytes.length,
        'base64': base64Encode(bytes),
      };
}

enum EdenAiSourceType {
  scripture,
  note,
  bookmark,
  highlight,
  database,
  research,
  ai
}

enum EdenAiEvidenceCategory {
  scripture,
  crossReference,
  strong,
  greekLexicon,
  hebrewLexicon,
  aramaicLexicon,
  morphology,
  interlinear,
  localResearch,
  externalSource,
  conversation,
  userSupplied,
  unknown,
}

enum EdenAiEvidenceCompleteness {
  fullRecord,
  partialRecord,
  searchSnippet,
  metadataOnly,
  truncated,
  unknown,
}

enum EdenAiEvidenceVerification {
  retrieved,
  locallyVerified,
  citationVerified,
  sourceMetadataVerified,
  conflicting,
  disputed,
  verificationUnavailable,
  invalid,
}

class EdenAiEvidenceEvaluation {
  const EdenAiEvidenceEvaluation({
    required this.totalScore,
    required this.relevanceScore,
    required this.provenanceScore,
    required this.verificationScore,
    required this.completenessScore,
    required this.qualityScore,
    required this.temporalScore,
    this.reasons = const [],
  });

  final int totalScore;
  final int relevanceScore;
  final int provenanceScore;
  final int verificationScore;
  final int completenessScore;
  final int qualityScore;
  final int temporalScore;
  final List<String> reasons;

  Map<String, dynamic> toJson() => {
        'contractVersion': EdenAiEvidenceEnvelope.contractVersion,
        'totalScore': totalScore,
        'relevanceScore': relevanceScore,
        'provenanceScore': provenanceScore,
        'verificationScore': verificationScore,
        'completenessScore': completenessScore,
        'qualityScore': qualityScore,
        'temporalScore': temporalScore,
        'reasons': reasons,
      };

  static EdenAiEvidenceEvaluation? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.cast<String, dynamic>();
    int readScore(String key) =>
        map[key] is num ? (map[key] as num).toInt().clamp(0, 100) : 0;
    return EdenAiEvidenceEvaluation(
      totalScore: readScore('totalScore'),
      relevanceScore: readScore('relevanceScore'),
      provenanceScore: readScore('provenanceScore'),
      verificationScore: readScore('verificationScore'),
      completenessScore: readScore('completenessScore'),
      qualityScore: readScore('qualityScore'),
      temporalScore: readScore('temporalScore'),
      reasons: map['reasons'] is List
          ? (map['reasons'] as List)
              .whereType<String>()
              .take(12)
              .toList(growable: false)
          : const [],
    );
  }
}

enum EdenAiEvidenceConflictStatus {
  directContradiction,
  apparentDisagreement,
  differentPerspectives,
  differentHistoricalReconstructions,
  insufficientInformation,
}

class EdenAiEvidenceConflict {
  const EdenAiEvidenceConflict({
    required this.id,
    required this.status,
    required this.evidenceIds,
    required this.reason,
    this.relatedPassages = const [],
    this.provenance = const [],
    this.resolutionHint,
  });

  final String id;
  final EdenAiEvidenceConflictStatus status;
  final List<String> evidenceIds;
  final String reason;
  final List<String> relatedPassages;
  final List<String> provenance;
  final String? resolutionHint;

  Map<String, dynamic> toJson() => {
        'contractVersion': EdenAiEvidenceEnvelope.contractVersion,
        'id': id,
        'status': switch (status) {
          EdenAiEvidenceConflictStatus.directContradiction =>
            'direct_contradiction',
          EdenAiEvidenceConflictStatus.apparentDisagreement =>
            'apparent_disagreement',
          EdenAiEvidenceConflictStatus.differentPerspectives =>
            'different_perspectives',
          EdenAiEvidenceConflictStatus.differentHistoricalReconstructions =>
            'different_historical_reconstructions',
          EdenAiEvidenceConflictStatus.insufficientInformation =>
            'insufficient_information',
        },
        'evidenceIds': evidenceIds,
        'reason': reason,
        'relatedPassages': relatedPassages,
        'provenance': provenance,
        if (resolutionHint != null) 'resolutionHint': resolutionHint,
      };

  static EdenAiEvidenceConflict? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.cast<String, dynamic>();
    final status = switch (map['status']) {
      'direct_contradiction' =>
        EdenAiEvidenceConflictStatus.directContradiction,
      'apparent_disagreement' =>
        EdenAiEvidenceConflictStatus.apparentDisagreement,
      'different_perspectives' =>
        EdenAiEvidenceConflictStatus.differentPerspectives,
      'different_historical_reconstructions' =>
        EdenAiEvidenceConflictStatus.differentHistoricalReconstructions,
      'insufficient_information' =>
        EdenAiEvidenceConflictStatus.insufficientInformation,
      _ => null,
    };
    if (status == null ||
        map['id'] is! String ||
        map['evidenceIds'] is! List ||
        map['reason'] is! String) {
      return null;
    }
    List<String> textList(Object? raw) => raw is List
        ? raw.whereType<String>().take(12).toList(growable: false)
        : const <String>[];
    return EdenAiEvidenceConflict(
      id: map['id'] as String,
      status: status,
      evidenceIds: textList(map['evidenceIds']),
      reason: map['reason'] as String,
      relatedPassages: textList(map['relatedPassages']),
      provenance: textList(map['provenance']),
      resolutionHint: map['resolutionHint'] is String
          ? map['resolutionHint'] as String
          : null,
    );
  }
}

class EdenAiOriginalLanguageEvidence {
  const EdenAiOriginalLanguageEvidence({
    this.surfaceForm,
    this.originalScript,
    this.transliteration,
    this.lemma,
    this.strongIdentifier,
    this.language,
    this.morphologyCode,
    this.strongDefinition,
    this.englishAlignmentGloss,
    this.book,
    this.chapter,
    this.verse,
    this.immediateContext,
    required this.completeness,
    required this.lookupStatus,
    this.sourceRecordIds = const [],
  });

  final String? surfaceForm;
  final String? originalScript;
  final String? transliteration;
  final String? lemma;
  final String? strongIdentifier;
  final String? language;
  final String? morphologyCode;
  final String? strongDefinition;
  final String? englishAlignmentGloss;
  final String? book;
  final int? chapter;
  final int? verse;
  final String? immediateContext;
  final String completeness;
  final String lookupStatus;
  final List<String> sourceRecordIds;

  Map<String, dynamic> toJson() => {
        if (surfaceForm != null) 'surfaceForm': surfaceForm,
        if (originalScript != null) 'originalScript': originalScript,
        if (transliteration != null) 'transliteration': transliteration,
        if (lemma != null) 'lemma': lemma,
        if (strongIdentifier != null) 'strongIdentifier': strongIdentifier,
        if (language != null) 'language': language,
        if (morphologyCode != null) 'morphologyCode': morphologyCode,
        if (strongDefinition != null) 'strongDefinition': strongDefinition,
        if (englishAlignmentGloss != null)
          'englishAlignmentGloss': englishAlignmentGloss,
        if (book != null) 'book': book,
        if (chapter != null) 'chapter': chapter,
        if (verse != null) 'verse': verse,
        if (immediateContext != null) 'immediateContext': immediateContext,
        'completeness': completeness,
        'lookupStatus': lookupStatus,
        'sourceRecordIds': sourceRecordIds,
      };
}

class EdenAiEvidenceEnvelope {
  const EdenAiEvidenceEnvelope({
    required this.id,
    required this.category,
    required this.sourceIdentity,
    required this.sourceName,
    required this.retrievalMethod,
    required this.retrievalStatus,
    required this.verification,
    required this.completeness,
    this.relatedEntities = const [],
    this.relatedPassages = const [],
    this.limitations = const [],
    this.sourceSpecific = const {},
    this.evaluation,
    this.conflicts = const [],
  });

  static const contractVersion = 1;

  final String id;
  final EdenAiEvidenceCategory category;
  final String sourceIdentity;
  final String sourceName;
  final String retrievalMethod;
  final String retrievalStatus;
  final EdenAiEvidenceVerification verification;
  final EdenAiEvidenceCompleteness completeness;
  final List<String> relatedEntities;
  final List<String> relatedPassages;
  final List<String> limitations;
  final Map<String, Object?> sourceSpecific;
  final EdenAiEvidenceEvaluation? evaluation;
  final List<EdenAiEvidenceConflict> conflicts;

  Map<String, dynamic> toJson() => {
        'contractVersion': contractVersion,
        'id': id,
        'category': _categoryValue(category),
        'provenance': {
          'sourceIdentity': sourceIdentity,
          'sourceName': sourceName,
        },
        'retrieval': {
          'method': retrievalMethod,
          'status': retrievalStatus,
        },
        'verification': _verificationValue(verification),
        'completeness': _completenessValue(completeness),
        'relatedEntities': relatedEntities,
        'relatedPassages': relatedPassages,
        'limitations': limitations,
        'sourceSpecific': sourceSpecific,
        if (evaluation != null) 'evaluation': evaluation!.toJson(),
        'conflicts': conflicts.map((conflict) => conflict.toJson()).toList(),
      };

  static EdenAiEvidenceEnvelope? tryParse(Object? value) {
    if (value is! Map) return null;
    final map = value.cast<String, dynamic>();
    final version = map['contractVersion'];
    if (version != null && version != contractVersion) return null;
    final id = map['id'];
    final provenance = map['provenance'];
    final retrieval = map['retrieval'];
    if (id is! String ||
        id.trim().isEmpty ||
        provenance is! Map ||
        retrieval is! Map) {
      return null;
    }
    final category = _parseCategory(map['category']);
    final verification = _parseVerification(map['verification']);
    final completeness = _parseCompleteness(map['completeness']);
    final provenanceMap = provenance.cast<String, dynamic>();
    final retrievalMap = retrieval.cast<String, dynamic>();
    List<String> textList(Object? raw) => raw is List
        ? raw.whereType<String>().take(12).toList(growable: false)
        : const <String>[];
    final sourceIdentity = provenanceMap['sourceIdentity'];
    final sourceName = provenanceMap['sourceName'];
    final method = retrievalMap['method'];
    final status = retrievalMap['status'];
    if (sourceIdentity is! String ||
        sourceIdentity.isEmpty ||
        sourceName is! String ||
        sourceName.isEmpty ||
        method is! String ||
        status is! String) {
      return null;
    }
    final sourceSpecific = map['sourceSpecific'] is Map
        ? Map<String, Object?>.from(
            (map['sourceSpecific'] as Map).map(
              (key, value) => MapEntry('$key', value),
            ),
          )
        : const <String, Object?>{};
    final evaluation = EdenAiEvidenceEvaluation.tryParse(map['evaluation']);
    final conflicts = map['conflicts'] is List
        ? (map['conflicts'] as List)
            .map(EdenAiEvidenceConflict.tryParse)
            .whereType<EdenAiEvidenceConflict>()
            .take(12)
            .toList(growable: false)
        : const <EdenAiEvidenceConflict>[];
    return EdenAiEvidenceEnvelope(
      id: id.trim(),
      category: category,
      sourceIdentity: sourceIdentity,
      sourceName: sourceName,
      retrievalMethod: method,
      retrievalStatus: status,
      verification: verification,
      completeness: completeness,
      relatedEntities: textList(map['relatedEntities']),
      relatedPassages: textList(map['relatedPassages']),
      limitations: textList(map['limitations']),
      sourceSpecific: sourceSpecific,
      evaluation: evaluation,
      conflicts: conflicts,
    );
  }

  static EdenAiEvidenceCategory _parseCategory(Object? value) =>
      switch (value) {
        'scripture' => EdenAiEvidenceCategory.scripture,
        'cross_reference' => EdenAiEvidenceCategory.crossReference,
        'strong' => EdenAiEvidenceCategory.strong,
        'greek_lexicon' => EdenAiEvidenceCategory.greekLexicon,
        'hebrew_lexicon' => EdenAiEvidenceCategory.hebrewLexicon,
        'aramaic_lexicon' => EdenAiEvidenceCategory.aramaicLexicon,
        'morphology' => EdenAiEvidenceCategory.morphology,
        'interlinear' => EdenAiEvidenceCategory.interlinear,
        'local_research' => EdenAiEvidenceCategory.localResearch,
        'external_source' => EdenAiEvidenceCategory.externalSource,
        'conversation' => EdenAiEvidenceCategory.conversation,
        'user_supplied' => EdenAiEvidenceCategory.userSupplied,
        _ => EdenAiEvidenceCategory.unknown,
      };

  static EdenAiEvidenceVerification _parseVerification(Object? value) =>
      switch (value) {
        'locally_verified' => EdenAiEvidenceVerification.locallyVerified,
        'citation_verified' => EdenAiEvidenceVerification.citationVerified,
        'source_metadata_verified' =>
          EdenAiEvidenceVerification.sourceMetadataVerified,
        'conflicting' => EdenAiEvidenceVerification.conflicting,
        'disputed' => EdenAiEvidenceVerification.disputed,
        'verification_unavailable' =>
          EdenAiEvidenceVerification.verificationUnavailable,
        'invalid' => EdenAiEvidenceVerification.invalid,
        _ => EdenAiEvidenceVerification.retrieved,
      };

  static EdenAiEvidenceCompleteness _parseCompleteness(Object? value) =>
      switch (value) {
        'full_record' => EdenAiEvidenceCompleteness.fullRecord,
        'partial_record' => EdenAiEvidenceCompleteness.partialRecord,
        'search_snippet' => EdenAiEvidenceCompleteness.searchSnippet,
        'metadata_only' => EdenAiEvidenceCompleteness.metadataOnly,
        'truncated' => EdenAiEvidenceCompleteness.truncated,
        _ => EdenAiEvidenceCompleteness.unknown,
      };
}

String _categoryValue(EdenAiEvidenceCategory category) => switch (category) {
      EdenAiEvidenceCategory.scripture => 'scripture',
      EdenAiEvidenceCategory.crossReference => 'cross_reference',
      EdenAiEvidenceCategory.strong => 'strong',
      EdenAiEvidenceCategory.greekLexicon => 'greek_lexicon',
      EdenAiEvidenceCategory.hebrewLexicon => 'hebrew_lexicon',
      EdenAiEvidenceCategory.aramaicLexicon => 'aramaic_lexicon',
      EdenAiEvidenceCategory.morphology => 'morphology',
      EdenAiEvidenceCategory.interlinear => 'interlinear',
      EdenAiEvidenceCategory.localResearch => 'local_research',
      EdenAiEvidenceCategory.externalSource => 'external_source',
      EdenAiEvidenceCategory.conversation => 'conversation',
      EdenAiEvidenceCategory.userSupplied => 'user_supplied',
      EdenAiEvidenceCategory.unknown => 'unknown',
    };

String _verificationValue(EdenAiEvidenceVerification value) => switch (value) {
      EdenAiEvidenceVerification.retrieved => 'retrieved',
      EdenAiEvidenceVerification.locallyVerified => 'locally_verified',
      EdenAiEvidenceVerification.citationVerified => 'citation_verified',
      EdenAiEvidenceVerification.sourceMetadataVerified =>
        'source_metadata_verified',
      EdenAiEvidenceVerification.conflicting => 'conflicting',
      EdenAiEvidenceVerification.disputed => 'disputed',
      EdenAiEvidenceVerification.verificationUnavailable =>
        'verification_unavailable',
      EdenAiEvidenceVerification.invalid => 'invalid',
    };

String _completenessValue(EdenAiEvidenceCompleteness value) => switch (value) {
      EdenAiEvidenceCompleteness.fullRecord => 'full_record',
      EdenAiEvidenceCompleteness.partialRecord => 'partial_record',
      EdenAiEvidenceCompleteness.searchSnippet => 'search_snippet',
      EdenAiEvidenceCompleteness.metadataOnly => 'metadata_only',
      EdenAiEvidenceCompleteness.truncated => 'truncated',
      EdenAiEvidenceCompleteness.unknown => 'unknown',
    };

class EdenAiContextItem {
  const EdenAiContextItem(
      {required this.sourceType,
      required this.label,
      required this.content,
      this.translation,
      this.verified = false,
      this.source = 'local',
      this.subject,
      this.retrievalMethod,
      this.retrievalClassification,
      this.evidence,
      this.originalLanguageEvidence});

  final EdenAiSourceType sourceType;
  final String label;
  final String content;
  final String? translation;
  final bool verified;
  final String source;
  final String? subject;
  final String? retrievalMethod;
  final String? retrievalClassification;
  final EdenAiEvidenceEnvelope? evidence;
  final EdenAiOriginalLanguageEvidence? originalLanguageEvidence;
}

class EdenAiCitation {
  const EdenAiCitation(
      {required this.reference,
      required this.book,
      required this.chapter,
      this.startVerse,
      this.endVerse,
      this.translation,
      required this.source,
      required this.verified});

  final String reference;
  final String book;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
  final String? translation;
  final String source;
  final bool verified;

  String get displayReference =>
      translation == null ? reference : '$reference - $translation';
}

class EdenAiRequest {
  const EdenAiRequest(
      {required this.mode,
      required this.userMessage,
      this.researchOption,
      this.depth = EdenAiStudyDepth.standard,
      this.conversationId,
      this.resumeInvestigationId,
      this.context = const [],
      this.previousMessages = const [],
      this.incognito = false,
      this.replaceSequenceNumber,
      this.bibleRetrievalFailed = false,
      this.bibleRetrievalStatus,
      this.relevantScriptureContextIncomplete = false,
      this.researchRetrievalFailed = false,
      this.translation,
      this.diagramRequest = false,
      this.attachments = const [],
      this.preliminaryInterpretation,
      this.conversationState,
      this.requestId});

  final EdenAiMode mode;
  final String userMessage;
  final EdenAiResearchOption? researchOption;
  final EdenAiStudyDepth depth;
  final String? conversationId;
  final String? resumeInvestigationId;
  final List<EdenAiContextItem> context;
  final List<EdenAiMessage> previousMessages;
  final bool incognito;
  final int? replaceSequenceNumber;
  final bool bibleRetrievalFailed;
  final EdenAiBibleRetrievalStatus? bibleRetrievalStatus;
  final bool relevantScriptureContextIncomplete;
  final bool researchRetrievalFailed;
  final String? translation;
  final bool diagramRequest;
  final List<EdenAiAttachment> attachments;
  final EdenAiRequestUnderstanding? preliminaryInterpretation;
  final EdenConversationState? conversationState;
  final String? requestId;

  Map<String, dynamic> toJson() => {
        if (conversationId != null) 'conversationId': conversationId,
        if (resumeInvestigationId != null)
          'resumeInvestigationId': resumeInvestigationId,
        'mode': mode.apiValue,
        if (mode == EdenAiMode.research && researchOption != null)
          'researchOption': researchOption!.apiValue,
        'depth': depth.name,
        'question': userMessage,
        'incognito': incognito,
        if (replaceSequenceNumber != null)
          'replaceSequenceNumber': replaceSequenceNumber,
        if (bibleRetrievalFailed) 'bibleRetrievalFailed': true,
        if (bibleRetrievalStatus != null)
          'bibleRetrievalStatus': bibleRetrievalStatus!.apiValue,
        if (relevantScriptureContextIncomplete)
          'relevantScriptureContextIncomplete': true,
        if (researchRetrievalFailed) 'researchRetrievalFailed': true,
        if (translation != null) 'translation': translation,
        if (diagramRequest) 'diagramRequest': true,
        if (preliminaryInterpretation != null)
          'preliminaryInterpretation': preliminaryInterpretation!.toJson(),
        if (conversationState != null)
          'conversationState': conversationState!.toJson(),
        if (attachments.isNotEmpty)
          'attachments':
              attachments.map((attachment) => attachment.toJson()).toList(),
        'previousMessages': previousMessages
            .map((item) => {
                  'role': item.fromUser ? 'user' : 'assistant',
                  'content': item.text
                })
            .toList(),
        'context': context
            .map((item) => {
                  'sourceType': item.sourceType.name,
                  'label': item.label,
                  'content': item.content,
                  if (item.translation != null) 'translation': item.translation,
                  'verified': item.verified,
                  'source': item.source,
                  if (item.subject != null) 'subject': item.subject,
                  if (item.retrievalMethod != null)
                    'retrievalMethod': item.retrievalMethod,
                  if (item.retrievalClassification != null)
                    'retrievalClassification': item.retrievalClassification,
                  if (item.evidence != null)
                    'evidence': item.evidence!.toJson(),
                  if (item.originalLanguageEvidence != null)
                    'originalLanguageEvidence':
                        item.originalLanguageEvidence!.toJson(),
                })
            .toList(),
      };
}

class BibleContext {
  const BibleContext({required this.verses});

  final List<BibleVerse> verses;
}
