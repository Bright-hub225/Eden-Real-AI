import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_sources.dart';

enum EdenAiPersistenceStatus {
  notReported,
  saved,
  notSaved,
  unknown,
  notRequired,
}

enum EdenAiTerminalOutcome { failed, incomplete, cancelled }

abstract interface class EdenAiGateway {
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request);

  void cancelActiveRequest();

  Stream<String> streamAnswer(
      {required String prompt, required EdenAiMode mode});
}

sealed class EdenAiStreamEvent {
  const EdenAiStreamEvent();
}

class EdenAiStarted extends EdenAiStreamEvent {
  const EdenAiStarted();
}

class EdenAiConversationCreated extends EdenAiStreamEvent {
  const EdenAiConversationCreated(this.conversationId);

  final String conversationId;
}

class EdenAiTextDelta extends EdenAiStreamEvent {
  const EdenAiTextDelta(this.text);

  final String text;
}

class EdenAiProvisionalTextDelta extends EdenAiStreamEvent {
  const EdenAiProvisionalTextDelta(this.text);

  final String text;
}

class EdenAiFinalAnswer extends EdenAiStreamEvent {
  const EdenAiFinalAnswer(this.text);

  final String text;
}

class EdenAiResearchStep extends EdenAiStreamEvent {
  const EdenAiResearchStep(
    this.step, {
    this.investigationId,
    this.status,
    this.evidenceCount,
    this.findingCount,
    this.unresolvedQuestionCount,
    this.completionRationale,
  });

  final String step;
  final String? investigationId;
  final String? status;
  final int? evidenceCount;
  final int? findingCount;
  final int? unresolvedQuestionCount;
  final String? completionRationale;
}

class EdenAiCitationEvent extends EdenAiStreamEvent {
  const EdenAiCitationEvent(this.reference);

  final String reference;
}

class EdenAiSourcesAvailable extends EdenAiStreamEvent {
  const EdenAiSourcesAvailable(this.bundle);

  final EdenAiSourceBundle bundle;
}

class EdenAiCompleted extends EdenAiStreamEvent {
  const EdenAiCompleted({
    this.persistenceStatus = EdenAiPersistenceStatus.notReported,
    this.answerStatus = EdenAiAnswerStatus.complete,
  });

  final EdenAiPersistenceStatus persistenceStatus;
  final EdenAiAnswerStatus answerStatus;
}

class EdenAiError extends EdenAiStreamEvent {
  const EdenAiError(
    this.message, {
    this.stage,
    this.outcome = EdenAiTerminalOutcome.failed,
    this.answerStatus = EdenAiAnswerStatus.failed,
  });

  final String message;
  final String? stage;
  final EdenAiTerminalOutcome outcome;
  final EdenAiAnswerStatus answerStatus;
}

class UnconfiguredEdenAiGateway implements EdenAiGateway {
  @override
  void cancelActiveRequest() {}

  @override
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request) async* {
    throw StateError('Eden AI gateway is not configured for this build.');
  }

  @override
  Stream<String> streamAnswer(
      {required String prompt, required EdenAiMode mode}) async* {
    throw StateError('Eden AI gateway is not configured for this build.');
  }
}
