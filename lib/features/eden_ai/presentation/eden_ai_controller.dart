import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/eden_ai_providers.dart' as app_providers;
import '../../../app/providers/user_data_providers.dart';
import '../data/bible_context_retriever.dart';
import '../data/eden_ai_conversation_repository.dart';
import '../data/eden_ai_gateway.dart';
import '../domain/ai_context_builder.dart';
import '../domain/eden_ai_exceptions.dart';
import '../domain/eden_ai_citation_parser.dart';
import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_study_context.dart';
import '../../study/data/user_study_repository.dart';

enum EdenAiMessageStatus { complete, streaming, failed }

class EdenAiChatMessage {
  const EdenAiChatMessage(
      {required this.id,
      required this.text,
      required this.fromUser,
      this.status = EdenAiMessageStatus.complete,
      this.citations = const []});

  final String id;
  final String text;
  final bool fromUser;
  final EdenAiMessageStatus status;
  final List<EdenAiCitation> citations;

  EdenAiChatMessage copyWith(
          {String? text,
          EdenAiMessageStatus? status,
          List<EdenAiCitation>? citations}) =>
      EdenAiChatMessage(
        id: id,
        text: text ?? this.text,
        fromUser: fromUser,
        status: status ?? this.status,
        citations: citations ?? this.citations,
      );
}

class EdenAiChatState {
  const EdenAiChatState(
      {this.messages = const [],
      this.context = const [],
      this.researchTrail = const [],
      this.citations = const [],
      this.mode = EdenAiMode.ask,
      this.translation,
      this.useNotes = false,
      this.useBookmarks = false,
      this.useHighlights = false,
      this.conversationId,
      this.isIncognito = false,
      this.isLoading = false,
      this.isPreparingContext = false,
      this.errorMessage});

  final List<EdenAiChatMessage> messages;
  final List<EdenAiContextItem> context;
  final List<String> researchTrail;
  final List<EdenAiCitation> citations;
  final EdenAiMode mode;
  final String? translation;
  final bool useNotes;
  final bool useBookmarks;
  final bool useHighlights;
  final String? conversationId;
  final bool isIncognito;
  final bool isLoading;
  final bool isPreparingContext;
  final String? errorMessage;

  EdenAiChatState copyWith(
          {List<EdenAiChatMessage>? messages,
          List<EdenAiContextItem>? context,
          List<String>? researchTrail,
          List<EdenAiCitation>? citations,
          EdenAiMode? mode,
          String? translation,
          bool? useNotes,
          bool? useBookmarks,
          bool? useHighlights,
          String? conversationId,
          bool clearConversationId = false,
          bool? isIncognito,
          bool? isLoading,
          bool? isPreparingContext,
          String? errorMessage,
          bool clearError = false}) =>
      EdenAiChatState(
        messages: messages ?? this.messages,
        context: context ?? this.context,
        researchTrail: researchTrail ?? this.researchTrail,
        citations: citations ?? this.citations,
        mode: mode ?? this.mode,
        translation: translation ?? this.translation,
        useNotes: useNotes ?? this.useNotes,
        useBookmarks: useBookmarks ?? this.useBookmarks,
        useHighlights: useHighlights ?? this.useHighlights,
        conversationId:
            clearConversationId ? null : conversationId ?? this.conversationId,
        isIncognito: isIncognito ?? this.isIncognito,
        isLoading: isLoading ?? this.isLoading,
        isPreparingContext: isPreparingContext ?? this.isPreparingContext,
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
    initialConversationId: arguments.conversationId,
  );
});

class EdenAiChatArguments {
  const EdenAiChatArguments({this.contextLabel, this.conversationId});

  final String? contextLabel;
  final String? conversationId;

  @override
  bool operator ==(Object other) =>
      other is EdenAiChatArguments &&
      other.contextLabel == contextLabel &&
      other.conversationId == conversationId;

  @override
  int get hashCode => Object.hash(contextLabel, conversationId);
}

class EdenAiChatController extends StateNotifier<EdenAiChatState> {
  EdenAiChatController(
      {required EdenAiGateway gateway,
      required AIContextBuilder contextBuilder,
      required BibleCitationResolver citationResolver,
      required EdenAiConversationRepository conversationRepository,
      required UserStudyRepository studyRepository,
      this.contextLabel,
      this.initialConversationId})
      : _gateway = gateway,
        _contextBuilder = contextBuilder,
        _citationResolver = citationResolver,
        _conversationRepository = conversationRepository,
        _studyRepository = studyRepository,
        super(EdenAiChatState(
            conversationId: initialConversationId,
            isPreparingContext: contextLabel?.isNotEmpty == true)) {
    unawaited(_initialize());
  }

  final EdenAiGateway _gateway;
  final AIContextBuilder _contextBuilder;
  final BibleCitationResolver _citationResolver;
  final EdenAiConversationRepository _conversationRepository;
  final UserStudyRepository _studyRepository;
  final String? contextLabel;
  final String? initialConversationId;
  bool _cancelRequested = false;
  bool _generationCompleted = false;

  Future<void> _initialize() async {
    try {
      final loadedMessages = initialConversationId == null
          ? const <EdenAiChatMessage>[]
          : await _loadMessages(initialConversationId!);
      var nextState = state.copyWith(messages: loadedMessages);
      if (contextLabel?.isNotEmpty == true) {
        final result = await _contextBuilder.build(EdenAiRequest(
            mode: EdenAiMode.ask, userMessage: 'Research $contextLabel'));
        nextState = nextState.copyWith(
            context: result.request.context,
            researchTrail: result.researchTrail);
      }
      state = nextState.copyWith(isPreparingContext: false);
    } catch (_) {
      state = state.copyWith(
          isPreparingContext: false,
          errorMessage: 'Eden AI could not prepare local Bible context.');
    }
  }

  Future<List<EdenAiChatMessage>> _loadMessages(String conversationId) async {
    final rows = await _conversationRepository.getMessages(conversationId);
    return [
      for (final row in rows)
        EdenAiChatMessage(
            id: '${row['id']}',
            text: '${row['content']}',
            fromUser: row['role'] == 'user',
            status: row['status'] == 'failed'
                ? EdenAiMessageStatus.failed
                : EdenAiMessageStatus.complete)
    ];
  }

  void setMode(EdenAiMode mode) => state = state.copyWith(mode: mode);

  void setTranslation(String? translation) =>
      state = state.copyWith(translation: translation);

  void setStudyContext({bool? notes, bool? bookmarks, bool? highlights}) =>
      state = state.copyWith(
          useNotes: notes, useBookmarks: bookmarks, useHighlights: highlights);

  void setIncognito(bool enabled) => state =
      state.copyWith(isIncognito: enabled, clearConversationId: enabled);

  void cancelGeneration() {
    if (!state.isLoading || _generationCompleted) return;
    _cancelRequested = true;
    _gateway.cancelActiveRequest();
    state =
        state.copyWith(errorMessage: const EdenAiCancelledException().message);
  }

  Future<void> submit(String prompt) async {
    final question = prompt.trim();
    if (question.isEmpty || state.isLoading || state.isPreparingContext) return;
    await _submitQuestion(question);
  }

  Future<void> retryLast() async {
    if (state.isLoading) return;
    final failedIndex = state.messages.lastIndexWhere((message) =>
        message.status == EdenAiMessageStatus.failed && !message.fromUser);
    if (failedIndex < 1 || !state.messages[failedIndex - 1].fromUser) return;
    final prompt = state.messages[failedIndex - 1].text;
    final messages = [...state.messages]
      ..removeRange(failedIndex - 1, failedIndex + 1);
    state = state.copyWith(messages: messages, clearError: true);
    await _submitQuestion(prompt);
  }

  Future<void> _submitQuestion(String question) async {
    _cancelRequested = false;
    _generationCompleted = false;
    final userMessage =
        EdenAiChatMessage(id: _newId(), text: question, fromUser: true);
    final assistantMessage = EdenAiChatMessage(
        id: _newId(),
        text: '',
        fromUser: false,
        status: EdenAiMessageStatus.streaming);
    state = state.copyWith(
        messages: [...state.messages, userMessage, assistantMessage],
        isLoading: true,
        researchTrail: ['Question received'],
        citations: const [],
        clearError: true);
    try {
      final previousMessages = state.messages
          .where((message) => message.status == EdenAiMessageStatus.complete)
          .toList()
          .reversed
          .take(12)
          .toList()
          .reversed
          .map((message) =>
              EdenAiMessage(text: message.text, fromUser: message.fromUser))
          .toList();
      final studyRecords = await _studyRepository.contextForQuestion(
          query:
              '$question ${state.context.map((item) => item.label).join(' ')}',
          includeNotes: state.useNotes,
          includeBookmarks: state.useBookmarks,
          includeHighlights: state.useHighlights);
      final studyContext = EdenAiStudyContextAdapter()
          .select(studyRecords,
              includeNotes: state.useNotes,
              includeBookmarks: state.useBookmarks,
              includeHighlights: state.useHighlights)
          .map((item) => EdenAiContextItem(
              sourceType: item.sourceType,
              label: item.label,
              content: item.content,
              translation: state.translation,
              source: item.source))
          .toList();
      final result = await _contextBuilder.build(EdenAiRequest(
          mode: state.mode,
          userMessage: question,
          conversationId: state.conversationId,
          context: [...state.context, ...studyContext],
          previousMessages: previousMessages,
          incognito: state.isIncognito,
          translation: state.translation));
      state = state.copyWith(
          context: result.request.context, researchTrail: result.researchTrail);
      await for (final event in _gateway.streamRequest(result.request)) {
        if (event is EdenAiConversationCreated) {
          final wasNewConversation = state.conversationId == null;
          state = state.copyWith(conversationId: event.conversationId);
          if (wasNewConversation) {
            await _saveConversation(
                event.conversationId, question, userMessage.id);
          }
        } else if (event is EdenAiResearchStep) {
          state = state
              .copyWith(researchTrail: [...state.researchTrail, event.step]);
        } else if (event is EdenAiCitationEvent) {
          final resolved = await _citationResolver.resolve(event.reference,
              translation: state.translation);
          final citations = [
            ...state.citations,
            resolved ??
                EdenAiCitation(
                    reference: event.reference,
                    book: event.reference,
                    chapter: 0,
                    translation: state.translation,
                    source: 'gateway context',
                    verified: false)
          ];
          final messages = [...state.messages];
          final index = messages
              .lastIndexWhere((message) => message.id == assistantMessage.id);
          if (index >= 0) {
            messages[index] = messages[index].copyWith(citations: citations);
          }
          state = state.copyWith(messages: messages, citations: citations);
        } else if (event is EdenAiTextDelta) {
          final messages = [...state.messages];
          final index = messages
              .lastIndexWhere((message) => message.id == assistantMessage.id);
          if (index >= 0) {
            messages[index] = messages[index]
                .copyWith(text: messages[index].text + event.text);
          }
          state = state.copyWith(messages: messages);
        } else if (event is EdenAiCompleted) {
          _generationCompleted = true;
          await _completeAssistant(assistantMessage.id);
        } else if (event is EdenAiError) {
          throw EdenAiServerException();
        }
      }
      if (state.messages.last.status == EdenAiMessageStatus.streaming) {
        _generationCompleted = true;
        await _completeAssistant(assistantMessage.id);
      }
      state = state.copyWith(isLoading: false);
    } catch (error) {
      final messages = [...state.messages];
      final index = messages
          .lastIndexWhere((message) => message.id == assistantMessage.id);
      if (index >= 0) {
        messages[index] = messages[index].copyWith(
            status: EdenAiMessageStatus.failed, text: messages[index].text);
      }
      state = state.copyWith(
          messages: messages,
          isLoading: false,
          errorMessage: _cancelRequested
              ? const EdenAiCancelledException().message
              : _safeError(error));
    }
  }

  Future<void> _saveConversation(
      String conversationId, String question, String messageId) async {
    if (state.isIncognito) return;
    await _conversationRepository.createConversation(EdenConversation(
        id: conversationId,
        title: question.length > 80 ? question.substring(0, 80) : question,
        mode: state.mode,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        incognito: false,
        contextSummary: state.context.map((item) => item.label).join(', ')));
    await _conversationRepository.saveMessage(
        id: messageId,
        conversationId: conversationId,
        role: 'user',
        content: question,
        status: 'complete');
  }

  Future<void> _completeAssistant(String messageId) async {
    final messages = [...state.messages];
    final index = messages.lastIndexWhere((message) => message.id == messageId);
    if (index < 0) return;
    final extracted = EdenAiCitationParser()
        .extract(messages[index].text, translation: state.translation);
    final candidates = [...state.citations, ...extracted];
    final verified = <EdenAiCitation>[];
    final seen = <String>{};
    for (final citation in candidates) {
      if (!seen.add(citation.reference.toLowerCase())) continue;
      final resolved = await _citationResolver.resolve(citation.reference,
          translation: state.translation);
      verified.add(resolved ?? citation);
    }
    final completed = messages[index]
        .copyWith(status: EdenAiMessageStatus.complete, citations: verified);
    messages[index] = completed;
    state = state.copyWith(
        messages: messages,
        researchTrail: [...state.researchTrail, 'Response completed']);
    if (!state.isIncognito && state.conversationId != null) {
      try {
        await _conversationRepository.saveMessage(
            id: completed.id,
            conversationId: state.conversationId!,
            role: 'assistant',
            content: completed.text,
            status: 'complete');
      } catch (error, stackTrace) {
        developer.log('Failed to persist completed Eden AI response.',
            name: 'eden_ai.persistence', error: error, stackTrace: stackTrace);
      }
    }
  }

  String _safeError(Object error) {
    if (error is EdenAiException) return error.message;
    return 'Eden AI could not complete this request. Please try again.';
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
