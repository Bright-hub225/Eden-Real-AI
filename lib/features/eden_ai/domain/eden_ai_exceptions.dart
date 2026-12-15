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
          'response_persistence' =>
            'Eden AI generated a response but could not finalize it. Please check the conversation before retrying.',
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
