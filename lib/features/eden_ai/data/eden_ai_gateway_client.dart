import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_config.dart';
import '../domain/eden_ai_exceptions.dart';
import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_sources.dart';
import 'eden_ai_gateway.dart';
import 'eden_ai_performance_trace.dart';

class EdenAiGatewayClient implements EdenAiGateway {
  EdenAiGatewayClient(this._client, {HttpClient? httpClient})
      : _httpClient = httpClient ?? HttpClient();

  final SupabaseClient _client;
  final HttpClient _httpClient;
  HttpClientRequest? _activeRequest;
  int _requestGeneration = 0;

  @override
  void cancelActiveRequest() {
    _requestGeneration++;
    final request = _activeRequest;
    _activeRequest = null;
    request?.abort();
  }

  @override
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request) async* {
    if (!AppConfig.hasEdenGatewayConfig) {
      throw const EdenAiConfigurationException();
    }
    final session = _client.auth.currentSession;
    if (session == null) {
      throw const EdenAiAuthenticationException();
    }
    final requestGeneration = _requestGeneration;
    final requestTimer = Stopwatch()..start();
    HttpClientRequest? httpRequest;
    var succeeded = false;
    var receivedAnyEvent = false;
    int? responseStatus;
    try {
      final body = jsonEncode(request.toJson());
      if (request.requestId case final requestId?) {
        EdenAiPerformanceTrace.recordExternal(
          requestId,
          'gateway_request_started',
          fields: <String, Object?>{
            'mode': request.mode.apiValue,
            'requestBytes': utf8.encode(body).length,
          },
        );
      }
      httpRequest = await _httpClient
          .postUrl(Uri.parse(AppConfig.edenGatewayUrl))
          .timeout(const Duration(seconds: 15));
      if (requestGeneration != _requestGeneration) {
        httpRequest.abort();
        return;
      }
      _activeRequest = httpRequest;
      httpRequest.headers.contentType = ContentType.json;
      httpRequest.headers.set(
          HttpHeaders.authorizationHeader, 'Bearer ${session.accessToken}');
      if (request.requestId case final requestId?) {
        httpRequest.headers.set('x-eden-request-id', requestId);
      }
      httpRequest.write(body);
      final response = await httpRequest.close().timeout(
            request.attachments.isEmpty
                ? const Duration(seconds: 30)
                : const Duration(minutes: 2),
          );
      responseStatus = response.statusCode;
      if (request.requestId case final requestId?) {
        EdenAiPerformanceTrace.recordExternal(
          requestId,
          'gateway_response_headers_received',
          durationMs: requestTimer.elapsedMilliseconds,
          fields: <String, Object?>{'httpStatus': response.statusCode},
        );
      }
      if (requestGeneration != _requestGeneration) return;
      if (response.statusCode == HttpStatus.unauthorized) {
        throw const EdenAiAuthenticationException();
      }
      if (response.statusCode == HttpStatus.tooManyRequests) {
        throw const EdenAiRateLimitException();
      }
      if (response.statusCode == HttpStatus.badRequest ||
          response.statusCode == HttpStatus.requestEntityTooLarge) {
        final body = await response.transform(utf8.decoder).join();
        final message = (jsonDecode(body) as Map<String, dynamic>)['error'];
        throw EdenAiRequestException(message is String && message.isNotEmpty
            ? message
            : 'Eden AI could not accept this request.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode >= 500) {
          final body = await response.transform(utf8.decoder).join();
          final stage = _failureStageFromBody(body);
          if (stage != null) throw EdenAiStageException(stage);
        }
        throw const EdenAiServerException();
      }
      yield const EdenAiStarted();
      await for (final line in response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 45))) {
        if (requestGeneration != _requestGeneration) return;
        if (line.isEmpty) {
          continue;
        }
        final payload = jsonDecode(line) as Map<String, dynamic>;
        if (!receivedAnyEvent) {
          receivedAnyEvent = true;
          if (request.requestId case final requestId?) {
            EdenAiPerformanceTrace.recordExternal(
              requestId,
              'gateway_first_ndjson_event_received',
              durationMs: requestTimer.elapsedMilliseconds,
              fields: <String, Object?>{
                'eventType': _safeEventType(payload['type']),
              },
            );
          }
        }
        switch (payload['type']) {
          case 'conversation':
            final conversationId = payload['id'];
            if (conversationId is String && conversationId.isNotEmpty) {
              yield EdenAiConversationCreated(conversationId);
            }
          case 'started':
            yield const EdenAiStarted();
          case 'token':
            yield EdenAiTextDelta('${payload['text'] ?? ''}');
          case 'research_step':
            final step = '${payload['step'] ?? ''}';
            final data = payload['data'];
            final question = data is Map<String, dynamic>
                ? data['question']
                : null;
            yield EdenAiResearchStep(
              question is String && question.isNotEmpty
                  ? '$step: $question'
                  : step,
              investigationId: data is Map<String, dynamic> &&
                      data['investigationId'] is String
                  ? data['investigationId'] as String
                  : null,
              status: data is Map<String, dynamic> &&
                      data['status'] is String
                  ? data['status'] as String
                  : null,
              evidenceCount: data is Map<String, dynamic> &&
                      data['evidenceCount'] is int
                  ? data['evidenceCount'] as int
                  : null,
              findingCount: data is Map<String, dynamic> &&
                      data['findingCount'] is int
                  ? data['findingCount'] as int
                  : null,
              unresolvedQuestionCount:
                  data is Map<String, dynamic> &&
                          data['unresolvedQuestionCount'] is int
                      ? data['unresolvedQuestionCount'] as int
                      : null,
              completionRationale:
                  data is Map<String, dynamic> &&
                          data['completionRationale'] is String
                      ? data['completionRationale'] as String
                      : null,
            );
          case 'citation':
            yield EdenAiCitationEvent('${payload['reference'] ?? ''}');
          case 'sources':
            final bundle = EdenAiSourceBundle.tryParse(payload);
            if (bundle == null) {
              throw const FormatException('Eden AI source event is invalid.');
            }
            yield EdenAiSourcesAvailable(bundle);
          case 'completed':
            yield const EdenAiCompleted();
          case 'error':
            yield EdenAiError(
              '${payload['message'] ?? 'Eden AI generation failed.'}',
              stage: payload['stage'] is String
                  ? payload['stage'] as String
                  : null,
            );
        }
      }
      succeeded = true;
    } on TimeoutException {
      _recordGatewayFailure(request, 'timeout', requestTimer);
      throw const EdenAiTimeoutException();
    } on SocketException {
      _recordGatewayFailure(request, 'network', requestTimer);
      throw const EdenAiNetworkException();
    } on IOException {
      _recordGatewayFailure(request, 'network', requestTimer);
      throw const EdenAiNetworkException();
    } on FormatException {
      _recordGatewayFailure(request, 'invalid_response', requestTimer);
      throw const EdenAiServerException();
    } catch (error) {
      _recordGatewayFailure(request, 'other', requestTimer);
      rethrow;
    } finally {
      if (request.requestId case final requestId?) {
        EdenAiPerformanceTrace.recordExternal(
          requestId,
          'gateway_stream_ended',
          durationMs: requestTimer.elapsedMilliseconds,
          fields: <String, Object?>{
            'success': succeeded,
            'status': requestGeneration != _requestGeneration
                ? 'cancelled'
                : succeeded
                    ? 'completed'
                    : 'failed',
            if (responseStatus != null) 'httpStatus': responseStatus,
          },
        );
      }
      if (identical(_activeRequest, httpRequest)) {
        _activeRequest = null;
      }
    }
  }

  void _recordGatewayFailure(
    EdenAiRequest request,
    String category,
    Stopwatch timer,
  ) {
    final requestId = request.requestId;
    if (requestId == null) return;
    EdenAiPerformanceTrace.recordExternal(
      requestId,
      'gateway_request_failed',
      durationMs: timer.elapsedMilliseconds,
      fields: <String, Object?>{'errorCategory': category},
    );
  }

  String _safeEventType(Object? value) => switch (value) {
        'conversation' => 'conversation',
        'started' => 'started',
        'token' => 'token',
        'research_step' => 'research_step',
        'citation' => 'citation',
        'sources' => 'sources',
        'completed' => 'completed',
        'error' => 'error',
        _ => 'other',
      };

  @override
  Stream<String> streamAnswer(
      {required String prompt, required EdenAiMode mode}) async* {
    final request = EdenAiRequest(mode: mode, userMessage: prompt);
    await for (final event in streamRequest(request)) {
      if (event case EdenAiTextDelta(:final text)) yield text;
      if (event is EdenAiError) throw const EdenAiServerException();
    }
  }

  String? _failureStageFromBody(String body) {
    try {
      final payload = jsonDecode(body);
      if (payload is Map<String, dynamic> && payload['errorCode'] is String) {
        return payload['errorCode'] as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
