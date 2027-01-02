import 'dart:async';

import 'package:eden_bible/features/eden_ai/data/bible_context_retriever.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_conversation_repository.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_gateway.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_performance_trace.dart';
import 'package:eden_bible/features/eden_ai/domain/ai_context_builder.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_exceptions.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_controller.dart';
import 'package:eden_bible/features/bible/data/bible_search_repository.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGateway implements EdenAiGateway {
  _FakeGateway({
    this.failAfterToken = false,
    this.failFirstRequest = false,
    this.holdAfterCompleted = false,
    this.holdBeforeCompletion = false,
    this.holdAfterProvisional = false,
    this.omitCompletedEvent = false,
    this.streamError,
    this.failureStage,
    this.failureOutcome = EdenAiTerminalOutcome.failed,
    this.completionPersistenceStatus = EdenAiPersistenceStatus.notReported,
    this.finalAnswerText,
    this.responseText = 'Jesus Christ is the Son of God.',
    this.provisionalResponseText,
    this.citationReferences = const [],
    this.createdConversationId,
  });

  final bool failAfterToken;
  final bool failFirstRequest;
  final bool holdAfterCompleted;
  final bool holdBeforeCompletion;
  final bool holdAfterProvisional;
  final bool omitCompletedEvent;
  final Object? streamError;
  final String? failureStage;
  final EdenAiTerminalOutcome failureOutcome;
  final EdenAiPersistenceStatus completionPersistenceStatus;
  final String? finalAnswerText;
  final String responseText;
  final String? provisionalResponseText;
  final List<String> citationReferences;
  final String? createdConversationId;
  final requestedModes = <EdenAiMode>[];
  final requests = <EdenAiRequest>[];
  final completionGate = Completer<void>();

  @override
  void cancelActiveRequest() {}

  @override
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request) async* {
    requestedModes.add(request.mode);
    requests.add(request);
    if (createdConversationId case final conversationId?) {
      yield EdenAiConversationCreated(conversationId);
    }
    if (provisionalResponseText case final provisionalText?) {
      yield EdenAiProvisionalTextDelta(provisionalText);
      if (holdAfterProvisional) await completionGate.future;
    }
    yield EdenAiTextDelta(responseText);
    if (holdBeforeCompletion) await completionGate.future;
    if (streamError != null) throw streamError!;
    if (failAfterToken || (failFirstRequest && requestedModes.length == 1)) {
      throw const EdenAiServerException();
    }
    if (failureStage != null) {
      yield EdenAiError(
        'Eden AI generation failed.',
        stage: failureStage,
        outcome: failureOutcome,
      );
      return;
    }
    if (omitCompletedEvent) return;
    if (finalAnswerText case final answerText?) {
      yield EdenAiFinalAnswer(answerText);
    }
    for (final reference in citationReferences) {
      yield EdenAiCitationEvent(reference);
    }
    yield EdenAiCompleted(persistenceStatus: completionPersistenceStatus);
    if (holdAfterCompleted) await completionGate.future;
  }

  @override
  Stream<String> streamAnswer(
      {required String prompt, required EdenAiMode mode}) async* {}
}

class _EmptyRetriever implements BibleContextRetriever {
  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async =>
      const BibleRetrievalResult(
          items: [], query: '', referenceDetected: false);
}

class _UnavailableRetriever implements BibleContextRetriever {
  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async =>
      throw const BibleSearchUnavailableException(
          'No compatible Bible verse table was found.');
}

class _FakeCitationResolver implements BibleCitationResolver {
  _FakeCitationResolver(
      {this.returnVerified = false,
      this.returnUnverified = false,
      this.evidenceMatches = true,
      this.throwOnResolve = false,
      this.translation});

  final bool returnVerified;
  final bool returnUnverified;
  final bool evidenceMatches;
  final bool throwOnResolve;
  final String? translation;

  @override
  Future<EdenAiCitation?> resolve(String reference,
      {String? translation}) async {
    if (throwOnResolve) {
      throw StateError('local citation verification unavailable');
    }
    if (!returnVerified && !returnUnverified) return null;
    final citation =
        RegExp(r'^(.+?)\s+(\d+)(?::(\d+))?$').firstMatch(reference);
    if (citation == null) return null;
    return EdenAiCitation(
      reference: reference,
      book: citation.group(1)!,
      chapter: int.parse(citation.group(2)!),
      startVerse:
          citation.group(3) == null ? null : int.parse(citation.group(3)!),
      translation: this.translation ?? translation,
      source: 'local Bible database',
      verified: returnVerified,
    );
  }

  @override
  Future<bool> verifyEvidence(EdenAiCitation citation,
          {required List<EdenAiContextItem> context,
          String? translation}) async =>
      evidenceMatches;
}

class _ScriptureRetriever
    implements BibleContextRetriever, TranslationAwareBibleContextRetriever {
  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async =>
      _result();

  @override
  Future<BibleRetrievalResult> retrieveForTranslation(String query,
          {required String translation, int limit = 8}) async =>
      _result(translation: translation);

  BibleRetrievalResult _result({String? translation}) => BibleRetrievalResult(
        items: [
          EdenAiContextItem(
            sourceType: EdenAiSourceType.scripture,
            label: 'John 3:16',
            content: 'For God so loved the world...',
            translation: translation,
            verified: true,
            source: 'local Bible database',
          ),
        ],
        query: 'John 3:16',
        referenceDetected: true,
      );
}

class _FakeStudyRepository extends UserStudyRepository {
  _FakeStudyRepository({this.failContextRetrieval = false})
      : super(UserDatabaseService());

  final bool failContextRetrieval;

  @override
  Future<List<UserStudyContextRecord>> contextForQuestion(
      {required String query,
      bool includeNotes = false,
      bool includeBookmarks = false,
      bool includeHighlights = false,
      int limit = 6}) async {
    if (failContextRetrieval) {
      throw StateError('Saved study context is unavailable.');
    }
    return const [];
  }
}

class _FakeConversationRepository extends EdenAiConversationRepository {
  _FakeConversationRepository({
    required this.failAssistantSave,
    this.failConversationCreate = false,
    this.pendingSync,
    this.messageRows = const [],
    this.memoryHistory = const EdenAiMemoryHistory(
      messages: [],
      isCloudComplete: true,
    ),
  }) : super(UserDatabaseService(), userId: 'user-1');

  final bool failAssistantSave;
  final bool failConversationCreate;
  final Future<void> Function()? pendingSync;
  final EdenAiMemoryHistory memoryHistory;
  final List<Map<String, Object?>> messageRows;
  int allUserMessagesCalls = 0;
  final replacedTurns = <Map<String, Object?>>[];
  final createConversationSyncCloudValues = <bool>[];

  @override
  Future<EdenAiMemoryHistory> getAllUserMessages(
      {EdenAiPerformanceTrace? trace}) async {
    allUserMessagesCalls++;
    return memoryHistory;
  }

  @override
  Future<List<Map<String, Object?>>> getMessages(String conversationId) async =>
      messageRows;

  @override
  Future<EdenConversation?> getConversation(String id) async => null;

  @override
  Future<void> createConversation(EdenConversation conversation,
      {EdenAiPerformanceTrace? trace, bool syncCloud = true}) async {
    createConversationSyncCloudValues.add(syncCloud);
    if (failConversationCreate) {
      throw StateError('local conversation store unavailable');
    }
  }

  @override
  Future<void> syncPendingChanges({EdenAiPerformanceTrace? trace}) async {
    if (pendingSync case final sync?) await sync();
  }

  @override
  Future<int> saveMessage(
      {required String id,
      required String conversationId,
      required String role,
      required String content,
      required String status}) async {
    if (failAssistantSave && role == 'assistant') {
      throw StateError('local history unavailable');
    }
    return 1;
  }

  @override
  Future<void> replaceMessagePair({
    required String userMessageId,
    required String assistantMessageId,
    required String conversationId,
    required int userSequenceNumber,
    required String question,
    required String answer,
    required String answerStatus,
  }) async {
    replacedTurns.add({
      'userMessageId': userMessageId,
      'assistantMessageId': assistantMessageId,
      'conversationId': conversationId,
      'userSequenceNumber': userSequenceNumber,
      'question': question,
      'answer': answer,
      'answerStatus': answerStatus,
    });
  }
}

EdenAiChatController _createController(
        {bool failAssistantSave = false,
        bool failConversationCreate = false,
        bool failAfterToken = false,
        bool failStudyContextRetrieval = false,
        EdenAiGateway? gateway,
        BibleContextRetriever? retriever,
        BibleCitationResolver? citationResolver,
        EdenAiConversationRepository? conversationRepository,
        String? contextLabel,
        String? passageContext,
        String? passageTranslation,
        bool autoThemeAnalysis = false,
        String? initialConversationId = 'conversation-1',
        EdenAiMemoryHistory? memoryHistory,
        List<Map<String, Object?>> conversationMessages = const []}) =>
    EdenAiChatController(
      gateway: gateway ?? _FakeGateway(failAfterToken: failAfterToken),
      contextBuilder: AIContextBuilder(retriever ?? _EmptyRetriever()),
      citationResolver: citationResolver ?? _FakeCitationResolver(),
      conversationRepository: conversationRepository ??
          _FakeConversationRepository(
            failAssistantSave: failAssistantSave,
            failConversationCreate: failConversationCreate,
            messageRows: conversationMessages,
            memoryHistory: memoryHistory ??
                const EdenAiMemoryHistory(
                  messages: [],
                  isCloudComplete: true,
                ),
          ),
      studyRepository: _FakeStudyRepository(
        failContextRetrieval: failStudyContextRetrieval,
      ),
      contextLabel: contextLabel,
      passageContext: passageContext,
      passageTranslation: passageTranslation,
      initialConversationId: initialConversationId,
      autoThemeAnalysis: autoThemeAnalysis,
    );

Future<void> _waitForInitialization() async {
  await Future<void>.delayed(Duration.zero);
}

void main() {
  test('complex Study serializes the context-planner deep depth', () async {
    final gateway = _FakeGateway(responseText: 'A deep Study explanation.');
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setMode(EdenAiMode.study);
    await controller.submit(
      'Provide a comprehensive historical, geographical, theological, and Greek word analysis of Romans 5.',
    );

    expect(gateway.requests.single.mode, EdenAiMode.study);
    expect(gateway.requests.single.depth, EdenAiStudyDepth.deep);
  });

  test('continues with a useful Study answer when saved context is unavailable',
      () async {
    final gateway = _FakeGateway(responseText: 'A useful Study explanation.');
    final controller = _createController(
      gateway: gateway,
      failStudyContextRetrieval: true,
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setMode(EdenAiMode.study);
    controller.setStudyContext(notes: true);
    await controller.submit('Explain grace.');

    expect(gateway.requests.single.mode, EdenAiMode.study);
    expect(controller.state.messages.last.text, 'A useful Study explanation.');
    expect(
      controller.state.messages.last.status,
      EdenAiMessageStatus.complete,
    );
    expect(controller.state.errorMessage, isNull);
  });

  test('editing a question replaces only its answer and preserves later turns',
      () async {
    final gateway = _FakeGateway(responseText: 'Revised answer');
    final repository = _FakeConversationRepository(
      failAssistantSave: false,
      messageRows: [
        {
          'id': 'question-1',
          'content': 'First question',
          'role': 'user',
          'sequence_number': 1
        },
        {
          'id': 'answer-1',
          'content': 'First answer',
          'role': 'assistant',
          'sequence_number': 2
        },
        {
          'id': 'question-2',
          'content': 'Original question',
          'role': 'user',
          'sequence_number': 3
        },
        {
          'id': 'answer-2',
          'content': 'Original answer',
          'role': 'assistant',
          'sequence_number': 4
        },
        {
          'id': 'question-3',
          'content': 'Later question',
          'role': 'user',
          'sequence_number': 5
        },
        {
          'id': 'answer-3',
          'content': 'Later answer',
          'role': 'assistant',
          'sequence_number': 6
        },
      ],
    );
    final controller = EdenAiChatController(
      gateway: gateway,
      contextBuilder: AIContextBuilder(_EmptyRetriever()),
      citationResolver: _FakeCitationResolver(),
      conversationRepository: repository,
      studyRepository: _FakeStudyRepository(),
      initialConversationId: 'conversation-1',
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    expect(controller.editQuestion('question-2', 'Edited question'), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(
      controller.state.messages.map((message) => message.text).toList(),
      [
        'First question',
        'First answer',
        'Edited question',
        'Revised answer',
        'Later question',
        'Later answer',
      ],
    );
    expect(gateway.requests.single.replaceSequenceNumber, 3);
    expect(
      gateway.requests.single.previousMessages
          .map((message) => message.text)
          .toList(),
      ['First question', 'First answer'],
    );
    expect(repository.replacedTurns.single['answer'], 'Revised answer');
  });

  test('supplies saved cross-session history as request context', () async {
    final gateway = _FakeGateway();
    final repository = _FakeConversationRepository(
      failAssistantSave: false,
      memoryHistory: const EdenAiMemoryHistory(
        messages: [
          {
            'role': 'user',
            'content': 'I love hiking and studying the Gospel of John.',
          },
          {
            'role': 'user',
            'content': 'Explain another passage in the Gospel of John.',
          },
        ],
        isCloudComplete: true,
      ),
    );
    final controller = _createController(
      gateway: gateway,
      conversationRepository: repository,
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('What do I enjoy?');

    final memory = gateway.requests.single.context.single;
    expect(memory.label, 'Long-term user study memory');
    expect(memory.content, contains('"I love hiking'));
    expect(memory.content, contains('john (2)'));
    expect(repository.allUserMessagesCalls, 1);
  });

  test('does not load cross-session memory for an ordinary Ask', () async {
    final gateway = _FakeGateway();
    final repository = _FakeConversationRepository(
      failAssistantSave: false,
      memoryHistory: const EdenAiMemoryHistory(
        messages: [
          {'role': 'user', 'content': 'I love hiking.'},
        ],
        isCloudComplete: true,
      ),
    );
    final controller = _createController(
      gateway: gateway,
      conversationRepository: repository,
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Why is the sky blue?');

    expect(repository.allUserMessagesCalls, 0);
    expect(
      gateway.requests.single.context
          .where((item) => item.label == 'Long-term user study memory'),
      isEmpty,
    );
  });

  test('does not attach cross-session history to incognito requests', () async {
    final gateway = _FakeGateway();
    final controller = _createController(
      gateway: gateway,
      memoryHistory: const EdenAiMemoryHistory(
        messages: [
          {'role': 'user', 'content': 'I love hiking.'},
        ],
        isCloudComplete: true,
      ),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();
    controller.setIncognito(true);

    await controller.submit('What do I enjoy?');

    expect(
      gateway.requests.single.context
          .where((item) => item.label == 'Long-term user study memory'),
      isEmpty,
    );
  });

  test('successful generation and persistence completes the assistant message',
      () async {
    final controller = _createController();
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus Christ?');

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
    expect(controller.state.errorMessage, isNull);
  });

  test('starting a new chat clears conversation data and keeps preferences',
      () async {
    final controller = _createController(
      retriever: _ScriptureRetriever(),
      contextLabel: 'John 3:16',
    );
    addTearDown(controller.dispose);
    while (controller.state.isPreparingContext) {
      await Future<void>.delayed(Duration.zero);
    }

    controller.setMode(EdenAiMode.study);
    controller.setTranslation('KJV');
    controller.setStudyContext(notes: true);
    await controller.submit('What does this verse mean?');
    expect(controller.state.messages, isNotEmpty);
    expect(controller.state.context, isNotEmpty);

    controller.startNewChat();

    expect(controller.state.messages, isEmpty);
    expect(controller.state.context, isEmpty);
    expect(controller.state.conversationId, isNull);
    expect(controller.state.errorMessage, isNull);
    expect(controller.state.mode, EdenAiMode.study);
    expect(controller.state.translation, 'KJV');
    expect(controller.state.useNotes, isTrue);
  });

  test('sends reader-selected passage text with Research requests', () async {
    final gateway = _FakeGateway();
    final controller = _createController(
      gateway: gateway,
      contextLabel: 'Acts 13:10',
      passageContext: 'Acts 13:9: Paul was filled with the Holy Ghost.\n'
          'Acts 13:10 [selected verse]: O full of all subtilty and all mischief.',
    );
    addTearDown(controller.dispose);
    while (controller.state.isPreparingContext) {
      await Future<void>.delayed(Duration.zero);
    }

    controller.setMode(EdenAiMode.research);
    await controller.submit('Analyze the themes in Acts 13:10.');

    expect(gateway.requests, hasLength(1));
    final request = gateway.requests.single;
    expect(
      request.requestId,
      matches(RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      )),
    );
    expect(request.toJson().containsKey('requestId'), isFalse);
    expect(request.translation, isNull);
    expect(
      request.context.any(
        (item) =>
            item.sourceType == EdenAiSourceType.scripture &&
            item.content.contains('[selected verse]'),
      ),
      isTrue,
    );
  });

  test('incognito background defaults to black and can be changed to white',
      () async {
    final controller = _createController();
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setIncognito(true);
    expect(controller.state.incognitoDarkBackground, isTrue);

    controller.setIncognitoDarkBackground(false);
    expect(controller.state.incognitoDarkBackground, isFalse);

    controller.setIncognito(false);
    controller.setIncognito(true);
    expect(controller.state.incognitoDarkBackground, isTrue);
  });

  test('persistence failure does not fail a completed assistant response',
      () async {
    final controller = _createController(failAssistantSave: true);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus Christ?');

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
    expect(
      controller.state.messages.last.persistenceWarning,
      'This response could not be saved on this device.',
    );
    expect(controller.state.researchTrail, contains('Response completed'));
    expect(controller.state.errorMessage, isNull);
  });

  test('server persistence failure does not fail a completed answer', () async {
    final controller = _createController(
      gateway: _FakeGateway(
        completionPersistenceStatus: EdenAiPersistenceStatus.unknown,
      ),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus Christ?');

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
    expect(
      controller.state.messages.last.persistenceWarning,
      'This answer was generated, but Eden AI could not confirm that it was saved.',
    );
    expect(controller.state.errorMessage, isNull);
    await controller.retryLast();
    expect(controller.state.messages.where((message) => !message.fromUser),
        hasLength(1));
  });

  test('stream failure keeps the existing failed-response behavior', () async {
    final controller = _createController(failAfterToken: true);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus Christ?');

    expect(controller.state.messages.last.status, EdenAiMessageStatus.failed);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
    expect(
        controller.state.errorMessage, const EdenAiServerException().message);
  });

  test('identifies network and timeout failures with connection guidance',
      () async {
    final cases = <(Object, String)>[
      (
        const EdenAiNetworkException(),
        'Eden AI could not connect. Check your internet connection and try again.'
      ),
      (
        const EdenAiTimeoutException(),
        'Eden AI is taking longer than expected. This may be due to a slow or unstable internet connection. Check your network and try again.'
      ),
    ];

    for (final (error, message) in cases) {
      final controller = _createController(
        gateway: _FakeGateway(streamError: error),
      );
      addTearDown(controller.dispose);
      await _waitForInitialization();

      await controller.submit('Who is Jesus Christ?');

      expect(controller.state.isNetworkIssue, isTrue);
      expect(controller.state.errorMessage, message);
    }
  });

  test('shows a safe, phase-specific gateway error without leaking details',
      () async {
    final controller = _createController(
      gateway: _FakeGateway(failureStage: 'provider_generation'),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Explain this topic.');

    expect(
      controller.state.errorMessage,
      'Eden AI could not finish generating the response. Any text shown may be incomplete.',
    );
  });

  test('keeps an explicit incomplete terminal distinct from generation failure',
      () async {
    final controller = _createController(
      gateway: _FakeGateway(
        failureStage: 'provider_generation',
        failureOutcome: EdenAiTerminalOutcome.incomplete,
      ),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Explain this topic.');

    expect(
      controller.state.messages.last.status,
      EdenAiMessageStatus.incomplete,
    );
    expect(
      controller.state.errorMessage,
      const EdenAiIncompleteException().message,
    );
  });

  test('failed question is not reused as context for the next request',
      () async {
    final gateway = _FakeGateway(failFirstRequest: true);
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Hophni?');
    expect(controller.state.messages.last.status, EdenAiMessageStatus.failed);

    await controller.submit('Who were the Bereans?');

    expect(gateway.requests, hasLength(2));
    expect(gateway.requests.last.userMessage, 'Who were the Bereans?');
    expect(gateway.requests.last.previousMessages, isEmpty);
  });

  test('Research mode automatically selects depth and strategy', () async {
    final gateway = _FakeGateway();
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setMode(EdenAiMode.research);
    await controller.submit('Find related passages for John 3:16');

    expect(gateway.requests, hasLength(1));
    expect(gateway.requests.single.mode, EdenAiMode.research);
    expect(gateway.requests.single.researchOption,
        EdenAiResearchOption.crossReference);
    expect(gateway.requests.single.depth, EdenAiStudyDepth.deep);
    expect(gateway.requests.single.translation, isNull);
  });

  test('Research handles a lexical question and completes the response',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setMode(EdenAiMode.research);
    await controller.submit('What does Strong’s G25 mean?');

    expect(gateway.requests, hasLength(1));
    expect(gateway.requests.single.mode, EdenAiMode.research);
    expect(gateway.requests.single.depth, EdenAiStudyDepth.deep);
    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
  });

  test('Research proceeds without asking for a comparison sub-option',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setMode(EdenAiMode.research);
    await controller.submit('Compare Jesus’ message');

    expect(gateway.requests, hasLength(1));
    expect(gateway.requests.single.mode, EdenAiMode.research);
    expect(gateway.requests.single.userMessage, 'Compare Jesus’ message');
    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
  });

  test('replaces provisional study text with the completed answer', () async {
    final gateway = _FakeGateway(
      provisionalResponseText: 'Draft awaiting validation.',
      responseText: 'Final validated answer.',
      holdAfterProvisional: true,
    );
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();
    controller.setMode(EdenAiMode.study);

    final submission = controller.submit('Explain this Bible study question.');
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(controller.state.messages.last.text, 'Draft awaiting validation.');
    expect(controller.state.messages.last.isProvisional, isTrue);
    expect(
      controller.state.messages.last.status,
      EdenAiMessageStatus.streaming,
    );

    gateway.completionGate.complete();
    await submission;

    expect(controller.state.messages.last.text, 'Final validated answer.');
    expect(controller.state.messages.last.isProvisional, isFalse);
    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
  });

  test('new conversation cloud sync does not block provisional text', () async {
    final syncStarted = Completer<void>();
    final syncGate = Completer<void>();
    final repository = _FakeConversationRepository(
      failAssistantSave: false,
      pendingSync: () {
        syncStarted.complete();
        return syncGate.future;
      },
    );
    final gateway = _FakeGateway(
      createdConversationId: 'new-conversation',
      provisionalResponseText: 'Draft awaiting validation.',
      responseText: 'Final validated answer.',
      holdAfterProvisional: true,
    );
    final controller = _createController(
      gateway: gateway,
      conversationRepository: repository,
      initialConversationId: null,
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();
    controller.setMode(EdenAiMode.study);

    final submission = controller.submit('Explain this Bible study question.');
    await syncStarted.future;
    await Future<void>.delayed(Duration.zero);
    final visibleDraft = controller.state.messages.last.text;
    final isProvisional = controller.state.messages.last.isProvisional;

    syncGate.complete();
    gateway.completionGate.complete();
    await submission;

    expect(visibleDraft, 'Draft awaiting validation.');
    expect(isProvisional, isTrue);
    expect(repository.createConversationSyncCloudValues, [false]);
  });

  test('stream ending without completion fails the assistant response',
      () async {
    final controller = _createController(
      gateway: _FakeGateway(omitCompletedEvent: true),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus Christ?');

    expect(
        controller.state.messages.last.status, EdenAiMessageStatus.incomplete);
    expect(
      controller.state.errorMessage,
      const EdenAiIncompleteException().message,
    );
  });

  test('final answer event replaces streamed text instead of appending',
      () async {
    final controller = _createController(
      gateway: _FakeGateway(finalAnswerText: 'Validated final answer.'),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Explain this topic.');

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(controller.state.messages.last.text, 'Validated final answer.');
  });

  test('continues generation when local Bible retrieval is unavailable',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(
      gateway: gateway,
      retriever: _UnavailableRetriever(),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();
    controller.setTranslation('KJV');

    await controller.submit('What does John 3:16 mean?');

    expect(
      controller.state.messages.last.status,
      EdenAiMessageStatus.complete,
    );
    expect(gateway.requests, hasLength(1));
    expect(gateway.requests.single.bibleRetrievalFailed, isTrue);
    expect(
      controller.state.researchTrail,
      contains('Local Bible retrieval failed; no search result is available'),
    );
    expect(controller.state.errorMessage, isNull);
  });

  test('does not duplicate the current question in conversation history',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('First question');
    await controller.submit('Follow-up question');

    expect(gateway.requests, hasLength(2));
    expect(
      gateway.requests.first.previousMessages.map((message) => message.text),
      isEmpty,
    );
    expect(
      gateway.requests.last.previousMessages.map((message) => message.text),
      ['First question', 'Jesus Christ is the Son of God.'],
    );
  });

  test('starting a new chat with memory carries context into the next request',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(
      gateway: gateway,
      retriever: _ScriptureRetriever(),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('What does John 3:16 say?');
    final answerId = controller.state.messages.last.id;
    await controller.submit('Why does it matter?');

    controller.startNewChatWithMemory(answerId);
    expect(controller.state.messages, isEmpty);
    expect(controller.state.conversationId, isNull);
    expect(controller.state.hasMemory, isTrue);

    await controller.submit('What should I read next?');

    expect(gateway.requests, hasLength(3));
    expect(
      gateway.requests.last.previousMessages.map((message) => message.text),
      [
        'What does John 3:16 say?',
        'Jesus Christ is the Son of God.',
      ],
    );
    expect(controller.state.hasMemory, isTrue);
    expect(controller.state.messages.last.fromUser, isFalse);

    await controller.submit('Can you explain that further?');
    expect(
      gateway.requests.last.previousMessages.map((message) => message.text),
      [
        'What does John 3:16 say?',
        'Jesus Christ is the Son of God.',
        'What should I read next?',
        'Jesus Christ is the Son of God.',
      ],
    );
    expect(controller.state.hasMemory, isTrue);
  });

  test('does not reuse prior Scripture context or add a Scripture disclaimer',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(
      gateway: gateway,
      retriever: _ScriptureRetriever(),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus?');
    await controller.submit('What is 25 percent of 800?');

    expect(gateway.requests.first.context, isEmpty);
    expect(gateway.requests.last.context, isEmpty);
    expect(
      gateway.requests.last.previousMessages.map((message) => message.text),
      ['Who is Jesus?', 'Jesus Christ is the Son of God.'],
    );
  });

  test('preserves an explicitly attached route context for the first question',
      () async {
    final gateway = _FakeGateway();
    final controller = _createController(
      gateway: gateway,
      retriever: _ScriptureRetriever(),
      contextLabel: 'John 3:16',
    );
    addTearDown(controller.dispose);
    controller.setTranslation('KJV');
    while (controller.state.isPreparingContext) {
      await Future<void>.delayed(Duration.zero);
    }

    await controller.submit('What does this verse mean?');

    expect(gateway.requests.single.context, isNotEmpty);
    expect(gateway.requests.single.context.single.label, 'John 3:16');
  });

  test('automatically sends theme analysis for a verse route context',
      () async {
    final gateway = _FakeGateway(
      createdConversationId: 'new-conversation',
      responseText: 'Themes of love are central in John 3:16.',
    );
    final controller = _createController(
      gateway: gateway,
      retriever: _ScriptureRetriever(),
      citationResolver: _FakeCitationResolver(throwOnResolve: true),
      contextLabel: 'John 3:16',
      autoThemeAnalysis: true,
      initialConversationId: null,
      failConversationCreate: true,
    );
    addTearDown(controller.dispose);
    controller.setTranslation('KJV');
    while (controller.state.isPreparingContext) {
      await Future<void>.delayed(Duration.zero);
    }
    controller.startAutoThemeAnalysis();
    while (controller.state.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }

    expect(gateway.requests, hasLength(1));
    expect(gateway.requests.single.mode, EdenAiMode.research);
    expect(gateway.requests.single.researchOption,
        EdenAiResearchOption.themeAnalysis);
    expect(
      gateway.requests.single.userMessage,
      'Analyze the themes in John 3:16',
    );
    expect(
      gateway.requests.single.context.any((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.label == 'John 3:16'),
      isTrue,
    );
    expect(controller.state.mode, EdenAiMode.research);
    expect(controller.state.researchOption, EdenAiResearchOption.themeAnalysis);
    expect(controller.state.messages.last.text,
        'Themes of love are central in John 3:16.');
    expect(controller.state.messages.last.fromUser, isFalse);
    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(controller.state.messages.last.citations.single.verified, isFalse);
    expect(controller.state.errorMessage, isNull);
  });

  test('does not present gateway context events as answer citations', () async {
    final controller = _createController(
      gateway: _FakeGateway(
        citationReferences: const ['John 3:16'],
      ),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('A general question');

    expect(controller.state.messages.last.citations, isEmpty);
    expect(controller.state.citations, isEmpty);
  });

  test(
      'marks an answer citation verified only when supplied and locally resolved',
      () async {
    final controller = _createController(
      gateway: _FakeGateway(
        responseText: 'John 3:16 says God loved the world.',
        citationReferences: const ['Romans 8:1'],
      ),
      retriever: _ScriptureRetriever(),
      citationResolver: _FakeCitationResolver(returnVerified: true),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();
    controller.setTranslation('KJV');

    await controller.submit('What does John 3:16 mean?');

    expect(controller.state.messages.last.citations, hasLength(1));
    expect(
        controller.state.messages.last.citations.single.reference, 'John 3:16');
    expect(controller.state.messages.last.citations.single.verified, isTrue);
    expect(
        controller.state.citations, controller.state.messages.last.citations);
  });

  test('does not trust an unverified resolver result', () async {
    final controller = _createController(
      gateway: _FakeGateway(
        responseText: 'John 3:16 says God loved the world.',
      ),
      retriever: _ScriptureRetriever(),
      citationResolver: _FakeCitationResolver(returnUnverified: true),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('What does John 3:16 mean?');

    expect(controller.state.messages.last.citations, hasLength(1));
    expect(controller.state.messages.last.citations.single.verified, isFalse);
  });

  test(
      'does not verify a citation when supplied text differs from the database',
      () async {
    final controller = _createController(
      gateway: _FakeGateway(
        responseText: 'John 3:16 says God loved the world.',
      ),
      retriever: _ScriptureRetriever(),
      citationResolver: _FakeCitationResolver(
        returnVerified: true,
        evidenceMatches: false,
      ),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('What does John 3:16 mean?');

    expect(controller.state.messages.last.citations, hasLength(1));
    expect(controller.state.messages.last.citations.single.verified, isFalse);
  });

  test('does not trust a resolver result for another translation', () async {
    final controller = _createController(
      gateway: _FakeGateway(
        responseText: 'John 3:16 says God loved the world.',
      ),
      retriever: _ScriptureRetriever(),
      citationResolver:
          _FakeCitationResolver(returnVerified: true, translation: 'ESV'),
    );
    addTearDown(controller.dispose);
    await _waitForInitialization();
    controller.setTranslation('KJV');

    await controller.submit('What does John 3:16 mean?');

    expect(controller.state.messages.last.citations, hasLength(1));
    expect(controller.state.messages.last.citations.single.verified, isFalse);
  });

  test('retry preserves the mode selected for the failed request', () async {
    final gateway = _FakeGateway(failFirstRequest: true);
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    controller.setMode(EdenAiMode.research);
    controller.setResearchOption(EdenAiResearchOption.compare);
    controller.setDepth(EdenAiStudyDepth.deep);
    await controller.submit('Compare faith and works');
    expect(controller.state.messages.last.status, EdenAiMessageStatus.failed);

    controller.setResearchOption(EdenAiResearchOption.themeAnalysis);
    controller.setDepth(EdenAiStudyDepth.standard);
    await controller.retryLast();

    expect(gateway.requestedModes, [EdenAiMode.research, EdenAiMode.research]);
    expect(gateway.requests.last.researchOption, EdenAiResearchOption.compare);
    expect(gateway.requests.last.depth, EdenAiStudyDepth.deep);
    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
  });

  test('cancellation cannot overwrite a received completed event', () async {
    final gateway = _FakeGateway(holdAfterCompleted: true);
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    final submission = controller.submit('Who is Jesus Christ?');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(controller.state.isLoading, isTrue);
    controller.cancelGeneration();

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
    expect(controller.state.errorMessage, isNull);

    gateway.completionGate.complete();
    await submission;
  });

  test('stopping an active response prevents later stream events', () async {
    final gateway = _FakeGateway(
      responseText: 'Partial response',
      holdBeforeCompletion: true,
    );
    final controller = _createController(gateway: gateway);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    final submission = controller.submit('Who is Jesus Christ?');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.messages.last.text, 'Partial response');
    expect(controller.state.isLoading, isTrue);

    controller.cancelGeneration();
    expect(controller.state.isLoading, isFalse);
    expect(
        controller.state.messages.last.status, EdenAiMessageStatus.cancelled);
    expect(
      controller.state.errorMessage,
      'Eden AI question was cancelled.',
    );

    gateway.completionGate.complete();
    await submission;

    expect(controller.state.messages.last.text, 'Partial response');
    expect(
        controller.state.messages.last.status, EdenAiMessageStatus.cancelled);
    expect(controller.state.isLoading, isFalse);
  });
}
