sealed class EdenAiException implements Exception {
  const EdenAiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class EdenAiConfigurationException extends EdenAiException {
  const EdenAiConfigurationException()
      : super('Eden AI is not configured for this build.');
}

class EdenAiAuthenticationException extends EdenAiException {
  const EdenAiAuthenticationException() : super('Sign in to use Eden AI.');
}

class EdenAiNetworkException extends EdenAiException {
  const EdenAiNetworkException()
      : super(
            'Eden AI could not connect. Check your internet connection and try again.');
}

class EdenAiTimeoutException extends EdenAiException {
  const EdenAiTimeoutException()
      : super(
            'Eden AI is taking longer than expected. This may be due to a slow or unstable internet connection. Check your network and try again.');
}

class EdenAiCancelledException extends EdenAiException {
  const EdenAiCancelledException() : super('Eden AI question was cancelled.');
}

class EdenAiIncompleteException extends EdenAiException {
  const EdenAiIncompleteException()
      : super(
            'Eden AI stopped before completing the answer. Any text shown may be incomplete. Please retry.');
}

class EdenAiServerException extends EdenAiException {
  const EdenAiServerException() : super('Eden AI is temporarily unavailable.');
}

class EdenAiStageException extends EdenAiException {
  EdenAiStageException(String? stage)
      : super(switch (stage) {
          'conversation_setup' =>
            'Eden AI could not prepare this conversation. Please try again.',
          'provider_generation' =>
            'Eden AI could not finish generating the response. Any text shown may be incomplete.',
          'answer_review' ||
          'answer_re_review' =>
            'Eden AI could not verify the answer. Please retry.',
          'answer_correction' =>
            'Eden AI could not complete its answer correction. Any draft shown may be incomplete.',
          'response_delivery' =>
            'Eden AI could not deliver the validated response completely.',
          'response_persistence' =>
            'Eden AI generated a response but could not confirm that it was saved.',
          'research_persistence' =>
            'Eden AI completed the answer, but could not save the full Research progress.',
          _ => 'Eden AI could not complete this request. Please try again.',
        });
}

class EdenAiRateLimitException extends EdenAiException {
  const EdenAiRateLimitException()
      : super('Eden AI is busy right now. Please try again shortly.');
}

class EdenAiRequestException extends EdenAiException {
  const EdenAiRequestException(super.message);
}
