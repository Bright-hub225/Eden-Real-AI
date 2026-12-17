import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

enum AuthenticationFailureCategory {
  dnsResolutionFailure,
  socketConnectionFailure,
  tlsFailure,
  requestTimeout,
  authenticationRejection,
  httpServerError,
  configurationError,
  unexpectedApplicationError,
}

class AuthenticationErrorDiagnostics {
  const AuthenticationErrorDiagnostics({
    required this.category,
    required this.isSocketException,
    required this.isTimeoutException,
    required this.isTlsException,
    required this.isSupabaseAuthException,
    required this.isWrappedSocketException,
    required this.isWrappedTimeoutException,
    this.httpStatusCode,
    this.supabaseErrorCode,
  });

  final AuthenticationFailureCategory category;
  final bool isSocketException;
  final bool isTimeoutException;
  final bool isTlsException;
  final bool isSupabaseAuthException;
  final bool isWrappedSocketException;
  final bool isWrappedTimeoutException;
  final int? httpStatusCode;
  final String? supabaseErrorCode;

  String userMessage({required bool signingUp}) {
    switch (category) {
      case AuthenticationFailureCategory.dnsResolutionFailure:
      case AuthenticationFailureCategory.socketConnectionFailure:
        return "Eden's authentication service could not be reached. Please check your connection and try again.";
      case AuthenticationFailureCategory.tlsFailure:
        return "A secure connection to Eden's authentication service could not be established. Please try again later.";
      case AuthenticationFailureCategory.requestTimeout:
        return "Eden's authentication service took too long to respond. Please try again.";
      case AuthenticationFailureCategory.authenticationRejection:
        return signingUp
            ? "We couldn't create your account. Check your email and password, then try again."
            : 'The email or password is incorrect. Check your details and try again.';
      case AuthenticationFailureCategory.httpServerError:
        return "Eden's authentication service is temporarily unavailable. Please try again later.";
      case AuthenticationFailureCategory.configurationError:
        return 'Account access is temporarily unavailable. Please try again later.';
      case AuthenticationFailureCategory.unexpectedApplicationError:
        return "Eden couldn't complete the authentication request. Please try again later.";
    }
  }
}

AuthenticationErrorDiagnostics diagnoseAuthenticationError(Object error) {
  final authError = error is supabase.AuthException ? error : null;
  final statusCode = _httpStatusCode(authError?.statusCode);
  final errorCode = _safeErrorCode(authError?.code);
  final wrappedMessage =
      error is supabase.AuthRetryableFetchException ? error.message : null;

  final AuthenticationFailureCategory category;
  if (statusCode != null && statusCode >= 500) {
    category = AuthenticationFailureCategory.httpServerError;
  } else if (error is SocketException) {
    category = _transportCategory(error.message) ??
        AuthenticationFailureCategory.socketConnectionFailure;
  } else if (error is TimeoutException) {
    category = AuthenticationFailureCategory.requestTimeout;
  } else if (error is HandshakeException) {
    category = AuthenticationFailureCategory.tlsFailure;
  } else if (wrappedMessage != null) {
    category = _transportCategory(wrappedMessage) ??
        (statusCode != null
            ? AuthenticationFailureCategory.authenticationRejection
            : AuthenticationFailureCategory.socketConnectionFailure);
  } else if (authError != null) {
    category = AuthenticationFailureCategory.authenticationRejection;
  } else if (error is FormatException ||
      (error is StateError &&
          error.message.toLowerCase().contains('not configured'))) {
    category = AuthenticationFailureCategory.configurationError;
  } else if (error is HttpException) {
    category = AuthenticationFailureCategory.socketConnectionFailure;
  } else {
    category = AuthenticationFailureCategory.unexpectedApplicationError;
  }

  return AuthenticationErrorDiagnostics(
    category: category,
    isSocketException: error is SocketException,
    isTimeoutException: error is TimeoutException,
    isTlsException: error is HandshakeException,
    isSupabaseAuthException: authError != null,
    isWrappedSocketException: wrappedMessage != null &&
        _hasSocketSignature(wrappedMessage.toLowerCase()),
    isWrappedTimeoutException: wrappedMessage != null &&
        _hasTimeoutSignature(wrappedMessage.toLowerCase()),
    httpStatusCode: statusCode,
    supabaseErrorCode: errorCode,
  );
}

AuthenticationFailureCategory? _transportCategory(String message) {
  final normalized = message.toLowerCase();
  if (_hasDnsSignature(normalized)) {
    return AuthenticationFailureCategory.dnsResolutionFailure;
  }
  if (_hasTlsSignature(normalized)) {
    return AuthenticationFailureCategory.tlsFailure;
  }
  if (_hasTimeoutSignature(normalized)) {
    return AuthenticationFailureCategory.requestTimeout;
  }
  if (_hasSocketSignature(normalized)) {
    return AuthenticationFailureCategory.socketConnectionFailure;
  }
  if (normalized.contains('formatexception') ||
      normalized.contains('invalid uri') ||
      normalized.contains('no host specified') ||
      normalized.contains('unsupported scheme')) {
    return AuthenticationFailureCategory.configurationError;
  }
  return null;
}

bool _hasDnsSignature(String message) =>
    message.contains('failed host lookup') ||
    message.contains('unknownhostexception') ||
    message.contains('no address associated with hostname') ||
    message.contains('nodename nor servname') ||
    message.contains('eai_again') ||
    message.contains('eai_noname');

bool _hasTlsSignature(String message) =>
    message.contains('handshakeexception') ||
    message.contains('sslhandshakeexception') ||
    message.contains('certpathvalidatorexception') ||
    message.contains('certificate_verify_failed') ||
    message.contains('certificate verify failed') ||
    message.contains('bad certificate') ||
    message.contains('tls exception');

bool _hasTimeoutSignature(String message) =>
    message.contains('timeoutexception') ||
    message.contains('sockettimeoutexception') ||
    message.contains('etimedout') ||
    message.contains('timed out') ||
    message.contains('timeout');

bool _hasSocketSignature(String message) =>
    message.contains('socketexception') ||
    message.contains('connection refused') ||
    message.contains('connection reset') ||
    message.contains('connection closed') ||
    message.contains('network is unreachable') ||
    message.contains('broken pipe');

int? _httpStatusCode(String? value) {
  final status = int.tryParse(value ?? '');
  return status != null && status >= 100 && status <= 599 ? status : null;
}

String? _safeErrorCode(String? value) {
  if (value == null) return null;
  final code = value.trim();
  return RegExp(r'^[A-Za-z0-9_.-]{1,64}$').hasMatch(code) ? code : null;
}
