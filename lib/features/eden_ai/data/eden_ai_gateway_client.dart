import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_config.dart';
import '../domain/eden_ai_exceptions.dart';
import '../domain/eden_ai_models.dart';
import 'eden_ai_gateway.dart';

class EdenAiGatewayClient implements EdenAiGateway {
  EdenAiGatewayClient(this._client, {HttpClient? httpClient}) : _httpClient = httpClient ?? HttpClient();

  final SupabaseClient _client;
  final HttpClient _httpClient;
  HttpClientRequest? _activeRequest;

  @override
  void cancelActiveRequest() {
    _activeRequest?.abort();
  }

  @override
  Stream<EdenAiStreamEvent> streamRequest(EdenAiRequest request) async* {
    if (!AppConfig.hasEdenGatewayConfig) throw const EdenAiConfigurationException();
    final session = _client.auth.currentSession;
    if (session == null) throw const EdenAiAuthenticationException();
    try {
      final httpRequest = await _httpClient.postUrl(Uri.parse(AppConfig.edenGatewayUrl)).timeout(const Duration(seconds: 15));
      _activeRequest = httpRequest;
      httpRequest.headers.contentType = ContentType.json;
      httpRequest.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${session.accessToken}');
      httpRequest.write(jsonEncode({'conversationId': request.conversationId, 'mode': request.mode.name, 'question': request.userMessage, 'incognito': request.incognito, 'translation': request.translation, 'previousMessages': request.previousMessages.take(12).map((item) => {'role': item.fromUser ? 'user' : 'assistant', 'content': item.text}).toList(), 'context': request.context.map((item) => {'sourceType': item.sourceType.name, 'label': item.label, 'content': item.content, 'translation': item.translation, 'verified': item.verified, 'source': item.source}).toList()}));
      final response = await httpRequest.close().timeout(const Duration(seconds: 30));
      if (response.statusCode == HttpStatus.unauthorized) throw const EdenAiAuthenticationException();
      if (response.statusCode == HttpStatus.tooManyRequests) throw const EdenAiRateLimitException();
      if (response.statusCode == HttpStatus.badRequest || response.statusCode == HttpStatus.requestEntityTooLarge) {
        final body = await response.transform(utf8.decoder).join();
        final message = (jsonDecode(body) as Map<String, dynamic>)['error'];
        throw EdenAiRequestException(message is String && message.isNotEmpty ? message : 'Eden AI could not accept this request.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) throw const EdenAiServerException();
      yield const EdenAiStarted();
      await for (final line in response.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 45))) {
        if (line.isEmpty) continue;
        final payload = jsonDecode(line) as Map<String, dynamic>;
        switch (payload['type']) {
          case 'conversation':
            final conversationId = payload['id'];
            if (conversationId is String && conversationId.isNotEmpty) yield EdenAiConversationCreated(conversationId);
          case 'started':
            yield const EdenAiStarted();
          case 'token':
            yield EdenAiTextDelta('${payload['text'] ?? ''}');
          case 'research_step':
            yield EdenAiResearchStep('${payload['step'] ?? ''}');
          case 'citation':
            yield EdenAiCitationEvent('${payload['reference'] ?? ''}');
          case 'completed':
            yield const EdenAiCompleted();
          case 'error':
            yield EdenAiError('${payload['message'] ?? 'Eden AI generation failed.'}');
        }
      }
    } on TimeoutException {
      throw const EdenAiTimeoutException();
    } on SocketException {
      throw const EdenAiNetworkException();
    } on FormatException {
      throw const EdenAiServerException();
    } finally {
      _activeRequest = null;
    }
  }

  @override
  Stream<String> streamAnswer({required String prompt, required EdenAiMode mode}) async* {
    final request = EdenAiRequest(mode: mode, userMessage: prompt);
    await for (final event in streamRequest(request)) {
      if (event case EdenAiTextDelta(:final text)) yield text;
      if (event is EdenAiError) throw const EdenAiServerException();
    }
  }
}
