import '../domain/eden_ai_models.dart';

abstract interface class EdenAiGateway {
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request);

  void cancelActiveRequest();

  Stream<String> streamAnswer({required String prompt, required EdenAiMode mode});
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
  const EdenAiResearchStep(this.step);

  final String step;
}

class EdenAiCitationEvent extends EdenAiStreamEvent {
  const EdenAiCitationEvent(this.reference);

  final String reference;
}

class EdenAiCompleted extends EdenAiStreamEvent {
  const EdenAiCompleted();
}

class EdenAiError extends EdenAiStreamEvent {
  const EdenAiError(this.message);

  final String message;
}

class UnconfiguredEdenAiGateway implements EdenAiGateway {
  @override
  void cancelActiveRequest() {}

  @override
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request) async* {
    throw StateError('Eden AI gateway is not configured for this build.');
  }

  @override
  Stream<String> streamAnswer({required String prompt, required EdenAiMode mode}) async* {
    throw StateError('Eden AI gateway is not configured for this build.');
  }
}
