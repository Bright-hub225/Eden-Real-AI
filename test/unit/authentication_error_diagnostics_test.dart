import 'dart:async';
import 'dart:io';

import 'package:eden_bible/features/authentication/domain/authentication_error_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

void main() {
  group('diagnoseAuthenticationError', () {
    test('identifies direct DNS socket failures', () {
      final result = diagnoseAuthenticationError(
        const SocketException("Failed host lookup: 'auth.example.test'"),
      );

      expect(
          result.category, AuthenticationFailureCategory.dnsResolutionFailure);
      expect(result.isSocketException, isTrue);
    });

    test('identifies DNS failures wrapped by GoTrue', () {
      final result = diagnoseAuthenticationError(
        supabase.AuthRetryableFetchException(
          message: "SocketException: Failed host lookup: 'auth.example.test'",
        ),
      );

      expect(
          result.category, AuthenticationFailureCategory.dnsResolutionFailure);
      expect(result.isSupabaseAuthException, isTrue);
      expect(result.isSocketException, isFalse);
      expect(result.isWrappedSocketException, isTrue);
    });

    test('identifies TLS and timeout failures', () {
      final tls = diagnoseAuthenticationError(
        HandshakeException('TLS handshake failed'),
      );
      final timeout = diagnoseAuthenticationError(
        TimeoutException('Request timed out'),
      );
      final wrappedTimeout = diagnoseAuthenticationError(
        supabase.AuthRetryableFetchException(
          message: 'TimeoutException: request timed out',
        ),
      );

      expect(tls.category, AuthenticationFailureCategory.tlsFailure);
      expect(tls.isTlsException, isTrue);
      expect(timeout.category, AuthenticationFailureCategory.requestTimeout);
      expect(timeout.isTimeoutException, isTrue);
      expect(
        wrappedTimeout.category,
        AuthenticationFailureCategory.requestTimeout,
      );
      expect(wrappedTimeout.isWrappedTimeoutException, isTrue);
    });

    test('keeps auth rejections and server errors distinct', () {
      final rejection = diagnoseAuthenticationError(
        const supabase.AuthException(
          'Invalid credentials',
          statusCode: '401',
          code: 'invalid_credentials',
        ),
      );
      final serverError = diagnoseAuthenticationError(
        supabase.AuthRetryableFetchException(
          message: 'Server returned an error',
          statusCode: '503',
        ),
      );

      expect(
        rejection.category,
        AuthenticationFailureCategory.authenticationRejection,
      );
      expect(rejection.httpStatusCode, 401);
      expect(rejection.supabaseErrorCode, 'invalid_credentials');
      expect(
        rejection.userMessage(signingUp: false),
        'The email or password is incorrect. Check your details and try again.',
      );
      expect(
        rejection.userMessage(signingUp: false),
        isNot(contains('Supabase')),
      );
      expect(
        rejection.userMessage(signingUp: true),
        isNot(contains('Supabase')),
      );
      expect(
          serverError.category, AuthenticationFailureCategory.httpServerError);
      expect(serverError.httpStatusCode, 503);
    });

    test(
        'identifies configuration and unexpected failures without text heuristics',
        () {
      final configuration = diagnoseAuthenticationError(
        StateError('Online authentication is not configured for this build.'),
      );
      final unexpected = diagnoseAuthenticationError(
        Exception('A network-related application error'),
      );

      expect(
        configuration.category,
        AuthenticationFailureCategory.configurationError,
      );
      expect(
        configuration.userMessage(signingUp: false),
        'Account access is temporarily unavailable. Please try again later.',
      );
      expect(
        unexpected.category,
        AuthenticationFailureCategory.unexpectedApplicationError,
      );
      expect(
        unexpected.userMessage(signingUp: true),
        isNot(contains('network-related application error')),
      );
    });
  });
}
