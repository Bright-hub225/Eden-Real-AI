import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_sources.dart';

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
  const EdenAiCompleted();
}

class EdenAiError extends EdenAiStreamEvent {
  const EdenAiError(this.message, {this.stage});

  final String message;
  final String? stage;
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
