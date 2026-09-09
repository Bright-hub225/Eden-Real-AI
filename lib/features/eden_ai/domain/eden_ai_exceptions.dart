sealed class EdenAiException implements Exception {
  const EdenAiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class EdenAiConfigurationException extends EdenAiException {
  const EdenAiConfigurationException() : super('Eden AI is not configured for this build.');
}

class EdenAiAuthenticationException extends EdenAiException {
  const EdenAiAuthenticationException() : super('Sign in to use Eden AI.');
}

class EdenAiNetworkException extends EdenAiException {
  const EdenAiNetworkException() : super('Eden AI requires an internet connection.');
}

class EdenAiTimeoutException extends EdenAiException {
  const EdenAiTimeoutException() : super('Eden AI took too long to respond.');
}

class EdenAiCancelledException extends EdenAiException {
  const EdenAiCancelledException() : super('Eden AI generation was cancelled.');
}

class EdenAiServerException extends EdenAiException {
  const EdenAiServerException() : super('Eden AI is temporarily unavailable.');
}

class EdenAiRateLimitException extends EdenAiException {
  const EdenAiRateLimitException() : super('Eden AI is busy right now. Please try again shortly.');
}

class EdenAiRequestException extends EdenAiException {
  const EdenAiRequestException(super.message);
}
