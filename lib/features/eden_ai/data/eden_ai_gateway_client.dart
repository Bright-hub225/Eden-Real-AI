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

const _streamIdleTimeout = Duration(minutes: 5);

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
    var terminalEventReceived = false;
    var terminalOutcome = 'incomplete';
    var answerTextReceived = '';
    var firstAnswerTextRecorded = false;
    var firstMeaningfulAnswerTextRecorded = false;
    int? responseStatus;
    void recordAnswerText(String text, String eventType) {
      if (text.isEmpty) return;
      if (answerTextReceived.length < 24) {
        final remainingCharacters = 24 - answerTextReceived.length;
        final chunkLength = text.length < remainingCharacters
            ? text.length
            : remainingCharacters;
        answerTextReceived += text.substring(0, chunkLength);
      }
      final requestId = request.requestId;
      if (requestId == null) return;
      if (!firstAnswerTextRecorded) {
        firstAnswerTextRecorded = true;
        EdenAiPerformanceTrace.recordExternal(
          requestId,
          'gateway_first_answer_text_event_received',
          durationMs: requestTimer.elapsedMilliseconds,
          fields: <String, Object?>{'eventType': eventType},
        );
      }
      if (!firstMeaningfulAnswerTextRecorded &&
          EdenAiPerformanceTrace.hasMeaningfulAnswerText(answerTextReceived)) {
        firstMeaningfulAnswerTextRecorded = true;
        EdenAiPerformanceTrace.recordExternal(
          requestId,
          'gateway_first_meaningful_answer_text_received',
          durationMs: requestTimer.elapsedMilliseconds,
          fields: <String, Object?>{'eventType': eventType},
        );
      }
    }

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
      final responseFuture = httpRequest.close();
      if (request.requestId case final requestId?) {
        EdenAiPerformanceTrace.recordExternal(
          requestId,
          'gateway_request_submitted',
          durationMs: requestTimer.elapsedMilliseconds,
        );
      }
      final response = await responseFuture.timeout(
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
          .timeout(_streamIdleTimeout)) {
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
            final text = '${payload['text'] ?? ''}';
            recordAnswerText(text, 'token');
            yield EdenAiTextDelta(text);
          case 'draft_token':
            final text = '${payload['text'] ?? ''}';
            recordAnswerText(text, 'draft_token');
            yield EdenAiProvisionalTextDelta(text);
          case 'final_answer':
            final text = '${payload['text'] ?? ''}';
            recordAnswerText(text, 'final_answer');
            yield EdenAiFinalAnswer(text);
          case 'research_step':
            final step = '${payload['step'] ?? ''}';
            final data = payload['data'];
            final question =
                data is Map<String, dynamic> ? data['question'] : null;
            yield EdenAiResearchStep(
              question is String && question.isNotEmpty
                  ? '$step: $question'
                  : step,
              investigationId: data is Map<String, dynamic> &&
                      data['investigationId'] is String
                  ? data['investigationId'] as String
                  : null,
              status: data is Map<String, dynamic> && data['status'] is String
                  ? data['status'] as String
                  : null,
              evidenceCount:
                  data is Map<String, dynamic> && data['evidenceCount'] is int
                      ? data['evidenceCount'] as int
                      : null,
              findingCount:
                  data is Map<String, dynamic> && data['findingCount'] is int
                      ? data['findingCount'] as int
                      : null,
              unresolvedQuestionCount: data is Map<String, dynamic> &&
                      data['unresolvedQuestionCount'] is int
                  ? data['unresolvedQuestionCount'] as int
                  : null,
              completionRationale: data is Map<String, dynamic> &&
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
            terminalEventReceived = true;
            terminalOutcome = 'completed';
            yield EdenAiCompleted(
              persistenceStatus: switch (payload['persistenceStatus']) {
                'saved' => EdenAiPersistenceStatus.saved,
                'not_saved' => EdenAiPersistenceStatus.notSaved,
                'unknown' => EdenAiPersistenceStatus.unknown,
                'not_required' => EdenAiPersistenceStatus.notRequired,
                _ => EdenAiPersistenceStatus.notReported,
              },
              answerStatus: switch (payload['answerStatus']) {
                'partial' => EdenAiAnswerStatus.partial,
                'fallback' => EdenAiAnswerStatus.fallback,
                'failed' => EdenAiAnswerStatus.failed,
                _ => EdenAiAnswerStatus.complete,
              },
            );
          case 'error':
            terminalEventReceived = true;
            final outcome = switch (payload['outcome']) {
              'incomplete' => EdenAiTerminalOutcome.incomplete,
              'cancelled' => EdenAiTerminalOutcome.cancelled,
              _ => EdenAiTerminalOutcome.failed,
            };
            terminalOutcome = switch (outcome) {
              EdenAiTerminalOutcome.failed => 'failed',
              EdenAiTerminalOutcome.incomplete => 'incomplete',
              EdenAiTerminalOutcome.cancelled => 'cancelled',
            };
            yield EdenAiError(
              '${payload['message'] ?? 'Eden AI generation failed.'}',
              stage: payload['stage'] is String
                  ? payload['stage'] as String
                  : null,
              outcome: outcome,
              answerStatus: EdenAiAnswerStatus.failed,
            );
        }
        if (terminalEventReceived) break;
      }
      if (!terminalEventReceived) {
        throw const EdenAiIncompleteException();
      }
      succeeded = terminalOutcome == 'completed';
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
                    : terminalOutcome,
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
        'draft_token' => 'draft_token',
        'final_answer' => 'final_answer',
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
      if (event is EdenAiError) {
        throw switch (event.outcome) {
          EdenAiTerminalOutcome.cancelled => const EdenAiCancelledException(),
          EdenAiTerminalOutcome.incomplete => const EdenAiIncompleteException(),
          EdenAiTerminalOutcome.failed => EdenAiStageException(event.stage),
        };
      }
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
