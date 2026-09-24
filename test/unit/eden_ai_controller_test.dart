import 'dart:async';

import 'package:eden_bible/features/eden_ai/data/bible_context_retriever.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_conversation_repository.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_gateway.dart';
import 'package:eden_bible/features/eden_ai/domain/ai_context_builder.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_exceptions.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_controller.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGateway implements EdenAiGateway {
  _FakeGateway({this.failAfterToken = false, this.holdAfterCompleted = false});

  final bool failAfterToken;
  final bool holdAfterCompleted;
  final completionGate = Completer<void>();

  @override
  void cancelActiveRequest() {}

  @override
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request) async* {
    yield const EdenAiTextDelta('Jesus Christ is the Son of God.');
    if (failAfterToken) throw const EdenAiServerException();
    yield const EdenAiCompleted();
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

class _FakeCitationResolver implements BibleCitationResolver {
  @override
  Future<EdenAiCitation?> resolve(String reference,
          {String? translation}) async =>
      null;
}

class _FakeStudyRepository extends UserStudyRepository {
  _FakeStudyRepository() : super(UserDatabaseService());

  @override
  Future<List<UserStudyContextRecord>> contextForQuestion(
          {required String query,
          bool includeNotes = false,
          bool includeBookmarks = false,
          bool includeHighlights = false,
          int limit = 6}) async =>
      const [];
}

class _FakeConversationRepository extends EdenAiConversationRepository {
  _FakeConversationRepository({required this.failAssistantSave})
      : super(UserDatabaseService(), userId: 'user-1');

  final bool failAssistantSave;

  @override
  Future<List<Map<String, Object?>>> getMessages(String conversationId) async =>
      const [];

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
}

EdenAiChatController _createController(
        {bool failAssistantSave = false,
        bool failAfterToken = false,
        EdenAiGateway? gateway}) =>
    EdenAiChatController(
      gateway: gateway ?? _FakeGateway(failAfterToken: failAfterToken),
      contextBuilder: AIContextBuilder(_EmptyRetriever()),
      citationResolver: _FakeCitationResolver(),
      conversationRepository:
          _FakeConversationRepository(failAssistantSave: failAssistantSave),
      studyRepository: _FakeStudyRepository(),
      initialConversationId: 'conversation-1',
    );

Future<void> _waitForInitialization() async {
  await Future<void>.delayed(Duration.zero);
}

void main() {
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

  test('persistence failure does not fail a completed assistant response',
      () async {
    final controller = _createController(failAssistantSave: true);
    addTearDown(controller.dispose);
    await _waitForInitialization();

    await controller.submit('Who is Jesus Christ?');

    expect(controller.state.messages.last.status, EdenAiMessageStatus.complete);
    expect(
        controller.state.messages.last.text, 'Jesus Christ is the Son of God.');
    expect(controller.state.researchTrail, contains('Response completed'));
    expect(controller.state.errorMessage, isNull);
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
}
