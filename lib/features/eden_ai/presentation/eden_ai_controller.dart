import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/eden_ai_providers.dart' as app_providers;
import '../../../app/providers/user_data_providers.dart';
import '../../bible/data/bible_search_repository.dart';
import '../data/bible_context_retriever.dart';
import '../data/eden_ai_conversation_repository.dart';
import '../data/eden_ai_gateway.dart';
import '../data/eden_ai_performance_trace.dart';
import '../domain/ai_context_builder.dart';
import '../domain/eden_ai_exceptions.dart';
import '../domain/eden_ai_citation_evidence_verifier.dart';
import '../domain/eden_ai_citation_parser.dart';
import '../domain/eden_ai_diagram.dart';
import '../domain/eden_ai_long_term_memory.dart';
import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_sources.dart';
import '../domain/eden_ai_study_context.dart';
import '../../study/data/user_study_repository.dart';

enum EdenAiMessageStatus {
  complete,
  streaming,
  failed,
  incomplete,
  partial,
  fallback,
  cancelled,
}

final _longTermMemoryRequestPattern = RegExp(
  r'\b(?:what do you remember about me|what do i (?:like|love|enjoy|prefer|want|hope|plan|aspire)|what (?:have|did) i (?:tell|told|say|said|ask|asked)|what are my (?:interests?|preferences?|goals?|plans?|study topics?)|do you remember (?:me|my)|remember what i|what was i (?:studying|working on|reading))\b',
  caseSensitive: false,
);

class _GenerationCancellation {
  bool cancelled = false;
  bool completed = false;
  Future<void> Function()? cancelStream;
}

class EdenAiChatMessage {
  const EdenAiChatMessage(
      {required this.id,
      required this.text,
      required this.fromUser,
      this.sourceBundle,
      this.sequenceNumber,
      this.requestMode,
      this.requestResearchOption,
      this.requestDepth,
      this.diagramRequest = false,
      this.supportingContext = const [],
      this.isReplacement = false,
      this.isProvisional = false,
      this.status = EdenAiMessageStatus.complete,
      this.citations = const [],
      this.persistenceWarning,
      this.performanceTrace});

  final String id;
  final String text;
  final bool fromUser;
  final EdenAiSourceBundle? sourceBundle;
  final int? sequenceNumber;
  final EdenAiMode? requestMode;
  final EdenAiResearchOption? requestResearchOption;
  final EdenAiStudyDepth? requestDepth;
  final bool diagramRequest;
  final List<EdenAiContextItem> supportingContext;
  final bool isReplacement;
  final bool isProvisional;
  final EdenAiMessageStatus status;
  final List<EdenAiCitation> citations;
  final String? persistenceWarning;
  final EdenAiPerformanceTrace? performanceTrace;

  EdenAiChatMessage copyWith(
          {String? text,
          int? sequenceNumber,
          bool clearSequenceNumber = false,
          EdenAiMessageStatus? status,
          List<EdenAiCitation>? citations,
          List<EdenAiContextItem>? supportingContext,
          EdenAiSourceBundle? sourceBundle,
          bool clearSourceBundle = false,
          bool? isReplacement,
          bool? isProvisional,
          bool? diagramRequest,
          String? persistenceWarning,
          bool clearPersistenceWarning = false,
          EdenAiPerformanceTrace? performanceTrace}) =>
      EdenAiChatMessage(
        id: id,
        text: text ?? this.text,
        fromUser: fromUser,
        sourceBundle:
            clearSourceBundle ? null : sourceBundle ?? this.sourceBundle,
        sequenceNumber:
            clearSequenceNumber ? null : sequenceNumber ?? this.sequenceNumber,
        requestMode: requestMode,
        requestResearchOption: requestResearchOption,
        requestDepth: requestDepth,
        diagramRequest: diagramRequest ?? this.diagramRequest,
        supportingContext: supportingContext ?? this.supportingContext,
        isReplacement: isReplacement ?? this.isReplacement,
        isProvisional: isProvisional ?? this.isProvisional,
        status: status ?? this.status,
        citations: citations ?? this.citations,
        persistenceWarning: clearPersistenceWarning
            ? null
            : persistenceWarning ?? this.persistenceWarning,
        performanceTrace: performanceTrace ?? this.performanceTrace,
      );
}

class EdenAiChatState {
  const EdenAiChatState(
      {this.messages = const [],
      this.context = const [],
      this.researchTrail = const [],
      this.investigationProgress,
      this.citations = const [],
      this.mode = EdenAiMode.ask,
      this.researchOption = EdenAiResearchOption.compare,
      this.depth = EdenAiStudyDepth.standard,
      this.translation,
      this.useNotes = false,
      this.useBookmarks = false,
      this.useHighlights = false,
      this.conversationId,
      this.isIncognito = false,
      this.incognitoDarkBackground = true,
      this.isLoading = false,
      this.isPreparingContext = false,
      this.hasMemory = false,
      this.isNetworkIssue = false,
      this.errorMessage});

  final List<EdenAiChatMessage> messages;
  final List<EdenAiContextItem> context;
  final List<String> researchTrail;
  final EdenAiInvestigationProgress? investigationProgress;
  final List<EdenAiCitation> citations;
  final EdenAiMode mode;
  final EdenAiResearchOption researchOption;
  final EdenAiStudyDepth depth;
  final String? translation;
  final bool useNotes;
  final bool useBookmarks;
  final bool useHighlights;
  final String? conversationId;
  final bool isIncognito;
  final bool incognitoDarkBackground;
  final bool isLoading;
  final bool isPreparingContext;
  final bool hasMemory;
  final bool isNetworkIssue;
  final String? errorMessage;

  EdenAiChatState copyWith(
          {List<EdenAiChatMessage>? messages,
          List<EdenAiContextItem>? context,
          List<String>? researchTrail,
          EdenAiInvestigationProgress? investigationProgress,
          bool clearInvestigationProgress = false,
          List<EdenAiCitation>? citations,
          EdenAiMode? mode,
          EdenAiResearchOption? researchOption,
          EdenAiStudyDepth? depth,
          String? translation,
          bool? useNotes,
          bool? useBookmarks,
          bool? useHighlights,
          String? conversationId,
          bool clearConversationId = false,
          bool clearTranslation = false,
          bool? isIncognito,
          bool? incognitoDarkBackground,
          bool? isLoading,
          bool? isPreparingContext,
          bool? hasMemory,
          bool? isNetworkIssue,
          String? errorMessage,
          bool clearError = false}) =>
      EdenAiChatState(
        messages: messages ?? this.messages,
        context: context ?? this.context,
        researchTrail: researchTrail ?? this.researchTrail,
        investigationProgress: clearInvestigationProgress
            ? null
            : investigationProgress ?? this.investigationProgress,
        citations: citations ?? this.citations,
        mode: mode ?? this.mode,
        researchOption: researchOption ?? this.researchOption,
        depth: depth ?? this.depth,
        translation: clearTranslation ? null : translation ?? this.translation,
        useNotes: useNotes ?? this.useNotes,
        useBookmarks: useBookmarks ?? this.useBookmarks,
        useHighlights: useHighlights ?? this.useHighlights,
        conversationId:
            clearConversationId ? null : conversationId ?? this.conversationId,
        isIncognito: isIncognito ?? this.isIncognito,
        incognitoDarkBackground:
            incognitoDarkBackground ?? this.incognitoDarkBackground,
        isLoading: isLoading ?? this.isLoading,
        isPreparingContext: isPreparingContext ?? this.isPreparingContext,
        hasMemory: hasMemory ?? this.hasMemory,
        isNetworkIssue:
            clearError ? false : isNetworkIssue ?? this.isNetworkIssue,
        errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      );
}

final edenAiChatProvider = StateNotifierProvider.autoDispose
    .family<EdenAiChatController, EdenAiChatState, EdenAiChatArguments>(
        (ref, arguments) {
  return EdenAiChatController(
    gateway: ref.watch(app_providers.edenAiGatewayProvider),
    contextBuilder: ref.watch(app_providers.aiContextBuilderProvider),
    citationResolver: ref.watch(app_providers.bibleCitationResolverProvider),
    conversationRepository:
        ref.watch(app_providers.edenAiConversationRepositoryProvider),
    studyRepository: ref.watch(userStudyRepositoryProvider),
    contextLabel: arguments.contextLabel,
    passageContext: arguments.passageContext,
    passageTranslation: arguments.passageTranslation,
    initialConversationId: arguments.conversationId,
    autoThemeAnalysis: arguments.autoThemeAnalysis,
  );
});

class EdenAiChatArguments {
  const EdenAiChatArguments({
    this.contextLabel,
    this.passageContext,
    this.passageTranslation,
    this.conversationId,
    this.autoThemeAnalysis = false,
    this.userId,
  });

  final String? contextLabel;
  final String? passageContext;
  final String? passageTranslation;
  final String? conversationId;
  final bool autoThemeAnalysis;
  final String? userId;

  @override
  bool operator ==(Object other) =>
      other is EdenAiChatArguments &&
      other.contextLabel == contextLabel &&
      other.passageContext == passageContext &&
      other.passageTranslation == passageTranslation &&
      other.conversationId == conversationId &&
      other.autoThemeAnalysis == autoThemeAnalysis &&
      other.userId == userId;

  @override
  int get hashCode => Object.hash(
        contextLabel,
        passageContext,
        passageTranslation,
        conversationId,
        autoThemeAnalysis,
        userId,
      );
}

class EdenAiChatController extends StateNotifier<EdenAiChatState> {
  EdenAiChatController(
      {required EdenAiGateway gateway,
      required AIContextBuilder contextBuilder,
      required BibleCitationResolver citationResolver,
      required EdenAiConversationRepository conversationRepository,
      required UserStudyRepository studyRepository,
      this.contextLabel,
      this.passageContext,
      this.passageTranslation,
      this.initialConversationId,
      this.autoThemeAnalysis = false})
      : _gateway = gateway,
        _contextBuilder = contextBuilder,
        _citationResolver = citationResolver,
        _conversationRepository = conversationRepository,
        _studyRepository = studyRepository,
        _initialContextPending = contextLabel?.isNotEmpty == true,
        super(EdenAiChatState(
            conversationId: initialConversationId,
            mode: autoThemeAnalysis ? EdenAiMode.research : EdenAiMode.ask,
            depth: autoThemeAnalysis
                ? EdenAiStudyDepth.deep
                : EdenAiStudyDepth.standard,
            researchOption: autoThemeAnalysis
                ? EdenAiResearchOption.themeAnalysis
                : EdenAiResearchOption.compare,
            isPreparingContext: contextLabel?.isNotEmpty == true)) {
    unawaited(_initialize());
  }

  final EdenAiGateway _gateway;
  final AIContextBuilder _contextBuilder;
  final BibleCitationResolver _citationResolver;
  final EdenAiConversationRepository _conversationRepository;
  final UserStudyRepository _studyRepository;
  final String? passageContext;
  final String? passageTranslation;
  bool _initialContextPending;
  int _initializationEpoch = 0;
  bool _autoThemeAnalysisStarted = false;
  List<EdenAiMessage> _carriedMemory = const [];
  EdenConversationState? _conversationState;
  final Map<String, List<EdenAiAttachment>> _failedAttachments = {};
  _GenerationCancellation? _activeGeneration;
  final String? contextLabel;
  final String? initialConversationId;
  final bool autoThemeAnalysis;

  Future<void> _initialize() async {
    final initializationEpoch = _initializationEpoch;
    try {
      final conversation = initialConversationId == null
          ? null
          : await _conversationRepository
              .getConversation(initialConversationId!);
      final loadedMessages = initialConversationId == null
          ? const <EdenAiChatMessage>[]
          : await _loadMessages(initialConversationId!);
      if (initializationEpoch != _initializationEpoch) return;
      var nextState = state.copyWith(
        messages: loadedMessages,
        mode: conversation?.mode,
        depth: conversation == null ? null : _depthForMode(conversation.mode),
      );
      if (!state.isIncognito && initialConversationId != null) {
        try {
          final progress = await _conversationRepository
              .loadInvestigationProgress(initialConversationId!);
          if (progress != null) {
            nextState = nextState.copyWith(investigationProgress: progress);
          }
        } catch (error, stackTrace) {
          developer.log(
            'Could not load persisted Eden AI investigation progress.',
            name: 'eden_ai.investigation',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
      if (contextLabel?.isNotEmpty == true) {
        nextState = nextState.copyWith(
          context: [
            EdenAiContextItem(
              sourceType: EdenAiSourceType.ai,
              label: 'Attached Bible reference',
              content: contextLabel!,
              source: 'Bible reader route',
            ),
            if (passageContext?.trim().isNotEmpty == true)
              EdenAiContextItem(
                sourceType: EdenAiSourceType.scripture,
                label: 'Selected verse and surrounding passage',
                content: passageContext!,
                translation: passageTranslation,
                verified: true,
                source: 'local Bible database; reader-selected text',
              ),
          ],
        );
      }
      state = nextState.copyWith(isPreparingContext: false);
      if (!state.isIncognito) {
        final history = deriveEdenConversationState(
          question: '',
          history: loadedMessages
              .where(
                  (message) => message.status == EdenAiMessageStatus.complete)
              .map((message) =>
                  EdenAiMessage(text: message.text, fromUser: message.fromUser))
              .toList(growable: false),
        );
        _conversationState = history.activeSubject.isEmpty ? null : history;
      } else {
        _conversationState = null;
      }
    } catch (_) {
      if (initializationEpoch != _initializationEpoch) return;
      state = state.copyWith(
          isPreparingContext: false,
          errorMessage: 'Eden AI could not prepare local Bible context.');
    }
  }

  Future<List<EdenAiChatMessage>> _loadMessages(String conversationId) async {
    final rows = await _conversationRepository.getMessages(conversationId);
    final messages = <EdenAiChatMessage>[];
    for (final row in rows) {
      final decoded =
          EdenAiSourceBundle.decodeStoredAnswer('${row['content']}');
      final isDiagram = row['role'] != 'user' &&
          EdenAiDiagramSpec.isDiagramPayload(decoded.content);
      final supportingContext = <EdenAiContextItem>[];
      final retriever = _citationResolver;
      if (isDiagram) {
        if (retriever is TranslationAwareBibleContextRetriever) {
          final translationRetriever =
              retriever as TranslationAwareBibleContextRetriever;
          for (final reference
              in EdenAiDiagramSpec.referenceLabels(decoded.content)) {
            try {
              final result = await translationRetriever.retrieveForTranslation(
                reference,
                translation: 'KJV',
                limit: 1,
              );
              supportingContext.addAll(result.items.where(
                (item) =>
                    item.translation?.toUpperCase() == 'KJV' &&
                    item.verified &&
                    item.source.startsWith('local Bible database'),
              ));
            } catch (error, stackTrace) {
              developer.log(
                'Could not reload KJV sources for a saved Eden AI diagram.',
                name: 'eden.ai.diagram',
                error: error,
                stackTrace: stackTrace,
              );
            }
          }
        }
      }
      messages.add(EdenAiChatMessage(
        id: '${row['id']}',
        text: decoded.content,
        fromUser: row['role'] == 'user',
        sourceBundle: decoded.sourceBundle,
        sequenceNumber: row['sequence_number'] is int
            ? row['sequence_number'] as int
            : null,
        diagramRequest: isDiagram,
        supportingContext: supportingContext,
        status: switch (decoded.sourceBundle?.answerStatus) {
          EdenAiAnswerStatus.partial => EdenAiMessageStatus.partial,
          EdenAiAnswerStatus.fallback => EdenAiMessageStatus.fallback,
          EdenAiAnswerStatus.failed => EdenAiMessageStatus.failed,
          _ => row['status'] == 'failed'
              ? EdenAiMessageStatus.failed
              : row['status'] == 'partial'
                  ? EdenAiMessageStatus.partial
                  : row['status'] == 'fallback'
                      ? EdenAiMessageStatus.fallback
                      : EdenAiMessageStatus.complete,
        },
      ));
    }
    return messages;
  }

  void setMode(EdenAiMode mode) => state = state.copyWith(
        mode: mode,
        depth: _depthForMode(mode),
      );

  void setResearchOption(EdenAiResearchOption option) =>
      state = state.copyWith(researchOption: option);

  void setDepth(EdenAiStudyDepth depth) => state = state.copyWith(depth: depth);

  void setTranslation(String? translation) {
    final normalized = translation?.trim();
    state = state.copyWith(
      translation: normalized == null || normalized.isEmpty ? null : normalized,
      clearTranslation: normalized == null || normalized.isEmpty,
    );
  }

  void startAutoThemeAnalysis() {
    if (!autoThemeAnalysis ||
        _autoThemeAnalysisStarted ||
        state.isPreparingContext ||
        contextLabel?.isNotEmpty != true) {
      return;
    }
    _autoThemeAnalysisStarted = true;
    unawaited(_submitQuestion(
      'Analyze the themes in $contextLabel',
      requestMode: EdenAiMode.research,
      requestResearchOption: EdenAiResearchOption.themeAnalysis,
    ));
  }

  void setStudyContext({bool? notes, bool? bookmarks, bool? highlights}) =>
      state = state.copyWith(
          useNotes: notes, useBookmarks: bookmarks, useHighlights: highlights);

  void startNewChat() {
    if (state.isLoading) return;
    _initializationEpoch++;
    _initialContextPending = false;
    _carriedMemory = const [];
    _conversationState = null;
    _failedAttachments.clear();
    state = state.copyWith(
        messages: const [],
        context: const [],
        researchTrail: const [],
        clearInvestigationProgress: true,
        citations: const [],
        clearConversationId: true,
        isPreparingContext: false,
        hasMemory: false,
        clearError: true);
  }

  bool startNewChatWithMemory(String assistantMessageId) {
    if (state.isLoading) return false;
    final memory = _completedConversationHistory(
      '',
      throughAssistantMessageId: assistantMessageId,
    );
    if (memory.isEmpty) return false;

    _initializationEpoch++;
    _initialContextPending = state.context.isNotEmpty;
    _carriedMemory = memory;
    _conversationState = null;
    _failedAttachments.clear();
    state = state.copyWith(
      messages: const [],
      researchTrail: const [],
      clearInvestigationProgress: true,
      citations: const [],
      clearConversationId: true,
      isPreparingContext: false,
      hasMemory: true,
      clearError: true,
    );
    return true;
  }

  void setIncognito(bool enabled) {
    if (enabled) {
      _failedAttachments.clear();
      _conversationState = null;
    }
    state = state.copyWith(
      isIncognito: enabled,
      clearConversationId: enabled,
      clearInvestigationProgress: enabled,
      incognitoDarkBackground: true,
    );
  }

  void setIncognitoDarkBackground(bool enabled) {
    if (!state.isIncognito) return;
    state = state.copyWith(incognitoDarkBackground: enabled);
  }

  void cancelGeneration() {
    final generation = _activeGeneration;
    if (!state.isLoading ||
        generation == null ||
        generation.completed ||
        generation.cancelled) {
      return;
    }

    final activeMessages = state.messages
        .where((message) =>
            !message.fromUser &&
            message.status == EdenAiMessageStatus.streaming)
        .toList();
    if (activeMessages.isNotEmpty) {
      final trace = activeMessages.last.performanceTrace;
      if (trace != null) {
        trace.record(
          'request_cancelled',
          durationMs: trace.elapsedMs,
          fields: const <String, Object?>{'status': 'cancelled'},
        );
      }
    }
    generation.cancelled = true;
    _gateway.cancelActiveRequest();
    final cancelStream = generation.cancelStream;
    generation.cancelStream = null;
    if (cancelStream != null) unawaited(cancelStream());

    final messages = [...state.messages];
    final streamingIndex = messages.lastIndexWhere((message) =>
        !message.fromUser && message.status == EdenAiMessageStatus.streaming);
    if (streamingIndex >= 0) {
      messages[streamingIndex] = messages[streamingIndex].copyWith(
        status: EdenAiMessageStatus.cancelled,
        clearSequenceNumber: !messages[streamingIndex].isReplacement,
      );
    }
    state = state.copyWith(
      messages: messages,
      isLoading: false,
      errorMessage: const EdenAiCancelledException().message,
    );
  }

  Future<void> submit(
    String prompt, {
    List<EdenAiAttachment> attachments = const [],
    bool diagramRequest = false,
  }) async {
    final question = prompt.trim();
    if (question.isEmpty || state.isLoading || state.isPreparingContext) return;
    await _submitQuestion(
      question,
      attachments: attachments,
      diagramRequest: diagramRequest,
    );
  }

  Future<void> retryLast() async {
    if (state.isLoading) return;
    final failedIndex = state.messages.lastIndexWhere((message) =>
        (message.status == EdenAiMessageStatus.failed ||
            message.status == EdenAiMessageStatus.incomplete) &&
        !message.fromUser);
    if (failedIndex < 1 || !state.messages[failedIndex - 1].fromUser) return;
    final failedUserMessage = state.messages[failedIndex - 1];
    final prompt = failedUserMessage.text;
    final failedMessage = state.messages[failedIndex];
    if (failedMessage.isReplacement) {
      await _submitQuestion(
        prompt,
        requestMode: failedMessage.requestMode,
        requestResearchOption: failedMessage.requestResearchOption,
        requestDepth: failedMessage.requestDepth,
        includePreviousContext: true,
        replaceUserMessageId: failedUserMessage.id,
        replaceAssistantMessageId: failedMessage.id,
        replaceSequenceNumber: failedUserMessage.sequenceNumber,
        attachments: _failedAttachments[failedUserMessage.id] ?? const [],
        diagramRequest: failedMessage.diagramRequest,
      );
      return;
    }

    final nextSequenceNumber = _nextSequenceNumber();
    final messages = [...state.messages]
      ..removeRange(failedIndex - 1, failedIndex + 1);
    state = state.copyWith(messages: messages, clearError: true);
    await _submitQuestion(
      prompt,
      requestMode: failedMessage.requestMode,
      requestResearchOption: failedMessage.requestResearchOption,
      requestDepth: failedMessage.requestDepth,
      includePreviousContext: true,
      startingSequenceNumber: nextSequenceNumber,
      attachments: _failedAttachments[failedUserMessage.id] ?? const [],
      diagramRequest: failedMessage.diagramRequest,
    );
  }

  Future<void> resumeInvestigation() async {
    final progress = state.investigationProgress;
    if (state.isLoading ||
        state.isIncognito ||
        state.conversationId == null ||
        progress == null ||
        !progress.canResume) {
      return;
    }
    final mode = EdenAiModeContract.fromStoredValue(progress.mode);
    await _submitQuestion(
      'Continue the saved investigation.',
      requestMode: mode,
      requestDepth: _depthForMode(mode),
      resumeInvestigationId: progress.id,
    );
  }

  bool editQuestion(String userMessageId, String prompt) {
    final question = prompt.trim();
    if (question.isEmpty || state.isLoading || state.isPreparingContext) {
      return false;
    }

    final userIndex =
        state.messages.indexWhere((message) => message.id == userMessageId);
    if (userIndex < 0 || userIndex + 1 >= state.messages.length) return false;
    final userMessage = state.messages[userIndex];
    final assistantMessage = state.messages[userIndex + 1];
    if (!userMessage.fromUser ||
        assistantMessage.fromUser ||
        assistantMessage.status != EdenAiMessageStatus.complete) {
      return false;
    }

    final replaceSequenceNumber = userMessage.sequenceNumber;
    if (!state.isIncognito &&
        (state.conversationId == null ||
            replaceSequenceNumber == null ||
            assistantMessage.sequenceNumber != replaceSequenceNumber + 1)) {
      return false;
    }

    unawaited(_submitQuestion(
      question,
      requestMode: userMessage.requestMode,
      requestResearchOption: userMessage.requestResearchOption,
      requestDepth: userMessage.requestDepth,
      diagramRequest: userMessage.diagramRequest,
      replaceUserMessageId: userMessage.id,
      replaceAssistantMessageId: assistantMessage.id,
      replaceSequenceNumber: state.isIncognito ? null : replaceSequenceNumber,
    ));
    return true;
  }

  Future<void> _submitQuestion(String question,
      {EdenAiMode? requestMode,
      EdenAiResearchOption? requestResearchOption,
      EdenAiStudyDepth? requestDepth,
      bool includePreviousContext = false,
      String? resumeInvestigationId,
      String? replaceUserMessageId,
      String? replaceAssistantMessageId,
      int? replaceSequenceNumber,
      int? startingSequenceNumber,
      List<EdenAiAttachment> attachments = const [],
      bool diagramRequest = false}) async {
    final selectedMode = requestMode ?? state.mode;
    final selectedResearchOption =
        requestResearchOption ?? state.researchOption;
    final selectedDepth = requestDepth ?? state.depth;
    final trace = EdenAiPerformanceTrace();
    final requestTimer = Stopwatch()..start();
    trace.record('send_initiated', fields: <String, Object?>{
      'mode': selectedMode.apiValue,
      'conversationType': state.isIncognito
          ? 'incognito'
          : state.conversationId == null
              ? 'new'
              : 'existing',
      'attachmentPresent': attachments.isNotEmpty,
      'attachmentCount': attachments.length,
    });
    final generation = _GenerationCancellation();
    _activeGeneration = generation;
    int? contextPreparationMs;
    var loggedFirstToken = false;
    final existingMessages = [...state.messages];
    final userIndex = replaceUserMessageId == null
        ? -1
        : existingMessages
            .indexWhere((message) => message.id == replaceUserMessageId);
    final assistantIndex = replaceAssistantMessageId == null
        ? -1
        : existingMessages
            .indexWhere((message) => message.id == replaceAssistantMessageId);
    final nextSequenceNumber = startingSequenceNumber ?? _nextSequenceNumber();
    final oldUserMessage = userIndex < 0 ? null : existingMessages[userIndex];
    final oldAssistantMessage =
        assistantIndex < 0 ? null : existingMessages[assistantIndex];
    final userMessage = oldUserMessage?.copyWith(text: question) ??
        EdenAiChatMessage(
          id: _newId(),
          text: question,
          fromUser: true,
          sequenceNumber: nextSequenceNumber,
          requestMode: selectedMode,
          requestResearchOption: selectedResearchOption,
          requestDepth: selectedDepth,
          diagramRequest: diagramRequest,
        );
    if (attachments.isNotEmpty) {
      _failedAttachments[userMessage.id] = attachments;
    }
    final assistantMessage = oldAssistantMessage?.copyWith(
          text: '',
          status: EdenAiMessageStatus.streaming,
          citations: const [],
          isReplacement: replaceUserMessageId != null,
          isProvisional: false,
          clearPersistenceWarning: true,
          performanceTrace: trace,
        ) ??
        EdenAiChatMessage(
          id: _newId(),
          text: '',
          fromUser: false,
          sequenceNumber: nextSequenceNumber + 1,
          requestMode: selectedMode,
          requestResearchOption: selectedResearchOption,
          requestDepth: selectedDepth,
          diagramRequest: diagramRequest,
          status: EdenAiMessageStatus.streaming,
          performanceTrace: trace,
        );
    if (userIndex >= 0 && assistantIndex == userIndex + 1) {
      existingMessages[userIndex] = userMessage;
      existingMessages[assistantIndex] = assistantMessage;
    } else {
      existingMessages
        ..add(userMessage)
        ..add(assistantMessage);
    }
    state = state.copyWith(
        messages: existingMessages,
        isLoading: true,
        researchTrail: ['Question received'],
        citations: const [],
        clearError: true);
    try {
      if (replaceUserMessageId == null &&
          !state.isIncognito &&
          state.conversationId != null) {
        await trace.measure(
          'local_user_message_persistence',
          () => _saveUserMessage(userMessage, question),
        );
      }
      if (generation.cancelled) return;
      final conversationHistory = [
        ..._carriedMemory,
        ..._completedConversationHistory(
          userMessage.id,
          beforeUserMessageId: replaceUserMessageId,
        ),
      ];
      final previousMessages = conversationHistory;
      final conversationState = state.isIncognito
          ? null
          : deriveEdenConversationState(
              question: question,
              history: previousMessages,
              previous: _conversationState,
            );
      final attachedContextLabels =
          _initialContextPending || includePreviousContext
              ? state.context.map((item) => item.label).join(' ')
              : '';
      final shouldLoadLongTermMemory = selectedMode != EdenAiMode.ask ||
          state.hasMemory ||
          _longTermMemoryRequestPattern.hasMatch(question);
      final memoryContextFuture = state.isIncognito || !shouldLoadLongTermMemory
          ? Future<EdenAiContextItem?>.value()
          : _longTermMemoryContext(trace);
      final studyRecordsFuture = trace.measure(
        'study_context_retrieval',
        () => _studyRepository.contextForQuestion(
          query: '$question $attachedContextLabels',
          includeNotes: state.useNotes,
          includeBookmarks: state.useBookmarks,
          includeHighlights: state.useHighlights,
        ),
      );
      List<UserStudyContextRecord> studyRecords;
      try {
        studyRecords = await studyRecordsFuture;
      } catch (error, stackTrace) {
        developer.log(
          'Could not load optional saved study context; continuing without it.',
          name: 'eden_ai.context',
          error: error,
          stackTrace: stackTrace,
        );
        studyRecords = const [];
      }
      if (generation.cancelled) return;
      final studyContext = EdenAiStudyContextAdapter()
          .select(studyRecords,
              includeNotes: state.useNotes,
              includeBookmarks: state.useBookmarks,
              includeHighlights: state.useHighlights)
          .map((item) => EdenAiContextItem(
              sourceType: item.sourceType,
              label: item.label,
              content: item.content,
              source: item.source))
          .toList();
      final memoryContext = await memoryContextFuture;
      if (generation.cancelled) return;
      final requestContext = <EdenAiContextItem>[
        if (memoryContext != null) memoryContext,
        if (_initialContextPending || includePreviousContext) ...state.context,
        ...studyContext,
      ];
      final result = await _contextBuilder.build(
          EdenAiRequest(
            mode: selectedMode,
            researchOption: selectedResearchOption,
            depth: selectedDepth,
            userMessage: question,
            conversationId: state.conversationId,
            resumeInvestigationId: resumeInvestigationId,
            context: requestContext,
            previousMessages: previousMessages,
            incognito: state.isIncognito,
            replaceSequenceNumber: replaceSequenceNumber,
            translation: diagramRequest ? 'KJV' : state.translation,
            attachments: attachments,
            diagramRequest: diagramRequest,
            requestId: trace.requestId,
          ),
          trace: trace);
      if (generation.cancelled) return;
      contextPreparationMs = requestTimer.elapsedMilliseconds;
      developer.log(
        'Eden AI request context prepared in ${contextPreparationMs}ms.',
        name: 'eden_ai.performance',
      );
      _initialContextPending = false;
      state = state.copyWith(
          context: result.request.context, researchTrail: result.researchTrail);
      final iterator = StreamIterator<EdenAiStreamEvent>(
        _gateway.streamRequest(result.request),
      );
      trace.record('gateway_stream_subscription_started',
          fields: <String, Object?>{
            'mode': selectedMode.apiValue,
          });
      generation.cancelStream = iterator.cancel;
      EdenAiSourceBundle? sourceBundle;
      try {
        while (await iterator.moveNext()) {
          if (generation.cancelled) break;
          final event = iterator.current;
          if (event is! EdenAiStarted) {
            trace.record(
              'gateway_stream_event_processed',
              fields: <String, Object?>{
                'eventType': switch (event) {
                  EdenAiConversationCreated() => 'conversation',
                  EdenAiResearchStep() => 'research_step',
                  EdenAiSourcesAvailable() => 'sources',
                  EdenAiTextDelta() => 'token',
                  EdenAiProvisionalTextDelta() => 'draft_token',
                  EdenAiFinalAnswer() => 'final_answer',
                  EdenAiCompleted() => 'completed',
                  EdenAiError() => 'error',
                  _ => 'other',
                },
              },
            );
          }
          if (event is EdenAiConversationCreated) {
            trace.record('conversation_event_received');
            final wasNewConversation = state.conversationId == null;
            state = state.copyWith(conversationId: event.conversationId);
            if (wasNewConversation) {
              await trace.measure(
                'conversation_local_creation_and_message_persistence',
                () => _saveConversation(event.conversationId, question,
                    userMessage.id, selectedMode,
                    trace: trace),
              );
            }
            trace.record('conversation_event_processing_completed');
            if (generation.cancelled) return;
          } else if (event is EdenAiResearchStep) {
            final progress = state.investigationProgress;
            final investigationId = event.investigationId ?? progress?.id;
            if (investigationId != null) {
              state = state.copyWith(
                investigationProgress: EdenAiInvestigationProgress(
                  id: investigationId,
                  question: progress?.question ?? question,
                  mode: progress?.mode ?? selectedMode.apiValue,
                  status: event.status ?? progress?.status ?? 'in_progress',
                  evidenceCount:
                      event.evidenceCount ?? progress?.evidenceCount ?? 0,
                  findingCount:
                      event.findingCount ?? progress?.findingCount ?? 0,
                  actionCount: progress?.actionCount ?? 0,
                  unresolvedQuestions:
                      progress?.unresolvedQuestions ?? const [],
                  completionRationale: event.completionRationale ??
                      progress?.completionRationale,
                ),
              );
            }
            state = state
                .copyWith(researchTrail: [...state.researchTrail, event.step]);
          } else if (event is EdenAiSourcesAvailable) {
            sourceBundle = event.bundle;
            final messages = [...state.messages];
            final index = messages
                .lastIndexWhere((message) => message.id == assistantMessage.id);
            if (index >= 0) {
              messages[index] =
                  messages[index].copyWith(sourceBundle: sourceBundle);
            }
            state = state.copyWith(messages: messages);
          } else if (event is EdenAiTextDelta ||
              event is EdenAiProvisionalTextDelta ||
              event is EdenAiFinalAnswer) {
            final (text, isProvisional) = switch (event) {
              EdenAiTextDelta(:final text) => (text, false),
              EdenAiProvisionalTextDelta(:final text) => (text, true),
              EdenAiFinalAnswer(:final text) => (text, false),
              _ => throw StateError('Unexpected Eden AI text event.'),
            };
            if (!loggedFirstToken && text.isNotEmpty) {
              loggedFirstToken = true;
              trace.record('first_answer_text_received',
                  durationMs: trace.elapsedMs, once: true);
              trace.record('first_answer_event_received', once: true);
              developer.log(
                'Eden AI first token received in '
                '${requestTimer.elapsedMilliseconds}ms '
                '(context preparation: ${contextPreparationMs}ms).',
                name: 'eden_ai.performance',
              );
            }
            final messages = [...state.messages];
            final index = messages
                .lastIndexWhere((message) => message.id == assistantMessage.id);
            if (index >= 0) {
              final current = messages[index];
              final answerText = event is EdenAiFinalAnswer
                  ? text
                  : isProvisional || !current.isProvisional
                      ? current.text + text
                      : text;
              messages[index] = current.copyWith(
                text: answerText,
                isProvisional: isProvisional,
              );
              if (EdenAiPerformanceTrace.hasMeaningfulAnswerText(answerText)) {
                trace.record(
                  'first_meaningful_answer_state_updated',
                  durationMs: trace.elapsedMs,
                  once: true,
                );
              }
            }
            state = state.copyWith(messages: messages);
          } else if (event is EdenAiCompleted) {
            generation.completed = true;
            trace.record('answer_completion_event_received');
            await _completeAssistant(
              assistantMessage.id,
              result.request.context,
              sourceBundle: sourceBundle,
              translation: result.request.translation,
              replaceUserMessageId: replaceUserMessageId,
              replaceSequenceNumber: replaceSequenceNumber,
              question: question,
              conversationState: conversationState,
              trace: trace,
              persistenceStatus: event.persistenceStatus,
              answerStatus: event.answerStatus,
            );
          } else if (event is EdenAiError) {
            throw switch (event.outcome) {
              EdenAiTerminalOutcome.cancelled =>
                const EdenAiCancelledException(),
              EdenAiTerminalOutcome.incomplete =>
                const EdenAiIncompleteException(),
              EdenAiTerminalOutcome.failed => EdenAiStageException(event.stage),
            };
          }
        }
      } finally {
        generation.cancelStream = null;
        await iterator.cancel();
      }
      if (generation.cancelled) return;
      if (!generation.completed) {
        throw const EdenAiIncompleteException();
      }
      developer.log(
        'Eden AI response completed in '
        '${requestTimer.elapsedMilliseconds}ms.',
        name: 'eden_ai.performance',
      );
      trace.record('request_completed',
          durationMs: trace.elapsedMs,
          fields: <String, Object?>{
            'success': true,
            'mode': selectedMode.apiValue,
          });
      _failedAttachments.remove(userMessage.id);
      state = state.copyWith(isLoading: false);
    } catch (error) {
      if (generation.cancelled || !identical(_activeGeneration, generation)) {
        return;
      }
      developer.log(
        'Eden AI request failed after ${requestTimer.elapsedMilliseconds}ms.',
        name: 'eden_ai.performance',
        error: error,
      );
      trace.record('request_failed',
          durationMs: trace.elapsedMs,
          fields: <String, Object?>{
            'success': false,
            'errorCategory': _performanceErrorCategory(error),
          });
      final messages = [...state.messages];
      final index = messages
          .lastIndexWhere((message) => message.id == assistantMessage.id);
      if (index >= 0) {
        final status = error is EdenAiCancelledException
            ? EdenAiMessageStatus.cancelled
            : error is EdenAiIncompleteException
                ? EdenAiMessageStatus.incomplete
                : EdenAiMessageStatus.failed;
        messages[index] = messages[index].copyWith(
          status: status,
          text: messages[index].text,
          clearSequenceNumber: replaceUserMessageId == null,
        );
      }
      if (attachments.isNotEmpty) {
        _failedAttachments[userMessage.id] = attachments;
      }
      state = state.copyWith(
          messages: messages,
          isLoading: false,
          isNetworkIssue: error is EdenAiNetworkException ||
              error is EdenAiTimeoutException,
          errorMessage: _safeError(error));
    } finally {
      if (identical(_activeGeneration, generation)) {
        _activeGeneration = null;
      }
    }
  }

  List<EdenAiMessage> _completedConversationHistory(
    String currentUserMessageId, {
    String? throughAssistantMessageId,
    String? beforeUserMessageId,
  }) {
    final history = <EdenAiMessage>[];
    var index = 0;
    while (index + 1 < state.messages.length) {
      final userMessage = state.messages[index];
      final assistantMessage = state.messages[index + 1];
      if (userMessage.id == beforeUserMessageId) break;
      if (userMessage.id == currentUserMessageId ||
          !userMessage.fromUser ||
          userMessage.status != EdenAiMessageStatus.complete ||
          assistantMessage.fromUser ||
          assistantMessage.status != EdenAiMessageStatus.complete) {
        index++;
        continue;
      }

      history
        ..add(EdenAiMessage(text: userMessage.text, fromUser: true))
        ..add(EdenAiMessage(text: assistantMessage.text, fromUser: false));
      index += 2;
      if (assistantMessage.id == throughAssistantMessageId) break;
    }

    return history.length <= 12
        ? history
        : history.sublist(history.length - 12);
  }

  Future<EdenAiContextItem?> _longTermMemoryContext(
      EdenAiPerformanceTrace trace) async {
    final timer = Stopwatch()..start();
    try {
      final history =
          await _conversationRepository.getAllUserMessages(trace: trace);
      final memory = const EdenAiLongTermMemoryBuilder().build(
        messages: history.messages,
        isCloudComplete: history.isCloudComplete,
      );
      trace.record('memory_preparation',
          durationMs: timer.elapsedMilliseconds,
          fields: const <String, Object?>{'success': true});
      if (memory == null) return null;
      return EdenAiContextItem(
        sourceType: EdenAiSourceType.database,
        label: 'Long-term user study memory',
        content: memory,
        source: 'Saved Eden AI conversation history',
      );
    } catch (error, stackTrace) {
      trace.record('memory_preparation',
          durationMs: timer.elapsedMilliseconds,
          fields: <String, Object?>{
            'success': false,
            'errorCategory': 'history_unavailable',
          });
      developer.log(
        'Could not load long-term Eden AI conversation memory.',
        name: 'eden_ai.memory',
        error: error,
        stackTrace: stackTrace,
      );
      return const EdenAiContextItem(
        sourceType: EdenAiSourceType.database,
        label: 'Long-term user study memory unavailable',
        content:
            'Prior conversation history could not be loaded for this request. Do not claim to remember personal details or past study topics that are not in the current conversation.',
        source: 'Memory retrieval failure',
      );
    }
  }

  Future<void> _saveConversation(
      String conversationId, String question, String messageId, EdenAiMode mode,
      {required EdenAiPerformanceTrace trace}) async {
    if (state.isIncognito) return;
    var conversationCreated = false;
    try {
      await _conversationRepository.createConversation(
          EdenConversation(
              id: conversationId,
              title:
                  question.length > 80 ? question.substring(0, 80) : question,
              mode: mode,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
              incognito: false,
              contextSummary:
                  state.context.map((item) => item.label).join(', '),
              depth: _depthForMode(mode)),
          trace: trace,
          syncCloud: false);
      conversationCreated = true;
      await trace.measure(
        'new_conversation_user_message_persistence',
        () => _conversationRepository.saveMessage(
          id: messageId,
          conversationId: conversationId,
          role: 'user',
          content: question,
          status: 'complete',
        ),
      );
    } catch (error, stackTrace) {
      developer.log(
        'Could not save the new Eden AI conversation; continuing the response.',
        name: 'eden_ai.persistence',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      if (conversationCreated) {
        unawaited(_syncConversationInBackground(trace));
      }
    }
  }

  Future<void> _syncConversationInBackground(
      EdenAiPerformanceTrace trace) async {
    try {
      await _conversationRepository.syncPendingChanges(trace: trace);
    } catch (error, stackTrace) {
      developer.log(
        'Failed to sync the new Eden AI conversation in the background.',
        name: 'eden_ai.persistence',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _saveUserMessage(
    EdenAiChatMessage message,
    String question,
  ) async {
    try {
      await _conversationRepository.saveMessage(
        id: message.id,
        conversationId: state.conversationId!,
        role: 'user',
        content: question,
        status: 'complete',
      );
    } catch (error, stackTrace) {
      developer.log(
        'Failed to persist Eden AI question.',
        name: 'eden_ai.persistence',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _completeAssistant(
    String messageId,
    List<EdenAiContextItem> evidence, {
    required EdenAiSourceBundle? sourceBundle,
    required String? translation,
    String? replaceUserMessageId,
    int? replaceSequenceNumber,
    required String question,
    EdenConversationState? conversationState,
    required EdenAiPerformanceTrace trace,
    required EdenAiPersistenceStatus persistenceStatus,
    required EdenAiAnswerStatus answerStatus,
  }) async {
    final messages = [...state.messages];
    final index = messages.lastIndexWhere((message) => message.id == messageId);
    if (index < 0) return;
    final extracted = EdenAiCitationParser()
        .extract(messages[index].text, translation: translation);
    final citationTimer = Stopwatch()..start();
    final verified = <EdenAiCitation>[];
    final seen = <String>{};
    const evidenceVerifier = EdenAiCitationEvidenceVerifier();
    for (final citation in extracted) {
      if (!seen.add(citation.reference.toLowerCase())) continue;
      if (!evidenceVerifier.isSupportedByContext(citation,
          context: evidence, translation: translation)) {
        verified.add(EdenAiCitation(
            reference: citation.reference,
            book: citation.book,
            chapter: citation.chapter,
            startVerse: citation.startVerse,
            endVerse: citation.endVerse,
            translation: citation.translation,
            source:
                'AI response; not present in supplied verified Scripture context',
            verified: false));
        continue;
      }
      EdenAiCitation? resolved;
      var evidenceMatchesDatabase = false;
      try {
        resolved = await _citationResolver.resolve(citation.reference,
            translation: translation);
        evidenceMatchesDatabase = resolved?.verified == true &&
            await _citationResolver.verifyEvidence(citation,
                context: evidence, translation: translation);
      } catch (error, stackTrace) {
        developer.log(
          'Could not verify an Eden AI citation; keeping the response and '
          'marking the citation unverified.',
          name: 'eden_ai.citations',
          error: error,
          stackTrace: stackTrace,
        );
      }
      if (resolved?.verified == true &&
          evidenceMatchesDatabase &&
          _matchesRequestedTranslation(resolved, translation)) {
        verified.add(resolved!);
      } else {
        verified.add(EdenAiCitation(
            reference: citation.reference,
            book: citation.book,
            chapter: citation.chapter,
            startVerse: citation.startVerse,
            endVerse: citation.endVerse,
            translation: citation.translation,
            source: resolved?.source ??
                'AI response; local verification unavailable',
            verified: false));
      }
    }
    trace.record('citation_verification_completed',
        durationMs: citationTimer.elapsedMilliseconds,
        fields: <String, Object?>{
          'success': true,
          'evidenceCount': verified.length,
        });
    final completed = messages[index].copyWith(
      status: switch (answerStatus) {
        EdenAiAnswerStatus.complete => EdenAiMessageStatus.complete,
        EdenAiAnswerStatus.partial => EdenAiMessageStatus.partial,
        EdenAiAnswerStatus.fallback => EdenAiMessageStatus.fallback,
        EdenAiAnswerStatus.failed => EdenAiMessageStatus.failed,
      },
      isProvisional: false,
      citations: verified,
      sourceBundle: sourceBundle,
      persistenceWarning: _persistenceWarning(persistenceStatus),
      supportingContext: messages[index].diagramRequest
          ? evidence
              .where((item) =>
                  item.sourceType == EdenAiSourceType.scripture &&
                  item.translation?.toUpperCase() == 'KJV' &&
                  item.verified &&
                  item.source.startsWith('local Bible database'))
              .toList()
          : const [],
    );
    messages[index] = completed;
    if (!state.isIncognito && conversationState != null) {
      _conversationState = updateEdenConversationStateAfterSuccess(
        state: conversationState,
        question: question,
        answer: completed.text,
      );
    }
    state = state.copyWith(
        messages: messages,
        citations: verified,
        researchTrail: [...state.researchTrail, 'Response completed']);
    if (!state.isIncognito && state.conversationId != null) {
      try {
        if (replaceUserMessageId != null && replaceSequenceNumber != null) {
          await trace.measure(
            'answer_persistence',
            () => _conversationRepository.replaceMessagePair(
              userMessageId: replaceUserMessageId,
              assistantMessageId: completed.id,
              conversationId: state.conversationId!,
              userSequenceNumber: replaceSequenceNumber,
              question: question,
              answer: sourceBundle?.attachToStoredAnswer(completed.text) ??
                  completed.text,
              answerStatus: switch (answerStatus) {
                EdenAiAnswerStatus.complete => 'complete',
                EdenAiAnswerStatus.partial => 'partial',
                EdenAiAnswerStatus.fallback => 'fallback',
                EdenAiAnswerStatus.failed => 'failed',
              },
            ),
          );
        } else {
          await trace.measure(
            'answer_persistence',
            () => _conversationRepository.saveMessage(
              id: completed.id,
              conversationId: state.conversationId!,
              role: 'assistant',
              content: sourceBundle?.attachToStoredAnswer(completed.text) ??
                  completed.text,
              status: switch (answerStatus) {
                EdenAiAnswerStatus.complete => 'complete',
                EdenAiAnswerStatus.partial => 'partial',
                EdenAiAnswerStatus.fallback => 'fallback',
                EdenAiAnswerStatus.failed => 'failed',
              },
            ),
          );
        }
      } catch (error, stackTrace) {
        developer.log('Failed to persist completed Eden AI response.',
            name: 'eden_ai.persistence', error: error, stackTrace: stackTrace);
        final currentMessages = [...state.messages];
        final currentIndex = currentMessages
            .lastIndexWhere((message) => message.id == messageId);
        if (currentIndex >= 0) {
          final current = currentMessages[currentIndex];
          const localWarning =
              'This response could not be saved on this device.';
          currentMessages[currentIndex] = current.copyWith(
            persistenceWarning: current.persistenceWarning == null
                ? localWarning
                : '${current.persistenceWarning} $localWarning',
          );
          state = state.copyWith(messages: currentMessages);
        }
      }
    }
  }

  String? _persistenceWarning(EdenAiPersistenceStatus status) =>
      switch (status) {
        EdenAiPersistenceStatus.notSaved =>
          'This answer was generated but was not saved to your conversation.',
        EdenAiPersistenceStatus.unknown =>
          'This answer was generated, but Eden AI could not confirm that it was saved.',
        EdenAiPersistenceStatus.notReported ||
        EdenAiPersistenceStatus.saved ||
        EdenAiPersistenceStatus.notRequired =>
          null,
      };

  String _safeError(Object error) {
    if (error is EdenAiException) return error.message;
    if (error is BibleSearchUnavailableException) {
      return 'Local Bible retrieval is unavailable in this database.';
    }
    return 'Eden AI could not complete this request. Please try again.';
  }

  String _performanceErrorCategory(Object error) {
    if (error is EdenAiTimeoutException) return 'timeout';
    if (error is EdenAiNetworkException) return 'network';
    if (error is EdenAiAuthenticationException) return 'authentication';
    if (error is EdenAiRateLimitException) return 'rate_limited';
    if (error is EdenAiIncompleteException) return 'incomplete';
    if (error is EdenAiCancelledException) return 'cancelled';
    if (error is EdenAiRequestException) return 'invalid_request';
    if (error is EdenAiException) return 'eden_ai_error';
    return 'request_failed';
  }

  bool _matchesRequestedTranslation(
      EdenAiCitation? citation, String? translation) {
    if (translation == null) return citation?.translation == null;
    return citation?.translation?.toLowerCase() == translation.toLowerCase();
  }

  EdenAiStudyDepth _depthForMode(EdenAiMode mode) => switch (mode) {
        EdenAiMode.ask => EdenAiStudyDepth.standard,
        EdenAiMode.study => EdenAiStudyDepth.standard,
        EdenAiMode.research || EdenAiMode.compare => EdenAiStudyDepth.deep,
      };

  int _nextSequenceNumber() {
    if (!state.isIncognito && state.conversationId == null) return 1;
    return state.messages
            .map((message) => message.sequenceNumber ?? 0)
            .fold<int>(
                0, (highest, value) => value > highest ? value : highest) +
        1;
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
