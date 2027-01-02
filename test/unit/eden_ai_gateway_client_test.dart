import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:eden_bible/features/eden_ai/data/eden_ai_gateway.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_gateway_client.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_performance_trace.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_exceptions.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('accepts one completed terminal and preserves persistence status',
      () async {
    final events = await _clientFor(
      '{"type":"token","text":"Answer"}\n'
      '{"type":"completed","persistenceStatus":"unknown"}\n'
      '{"type":"error","outcome":"failed"}\n',
    ).streamRequest(_request).toList();

    expect(events.whereType<EdenAiTextDelta>().single.text, 'Answer');
    expect(events.whereType<EdenAiCompleted>().single.persistenceStatus,
        EdenAiPersistenceStatus.unknown);
    expect(events.whereType<EdenAiError>(), isEmpty);
  });

  test('treats clean EOF without a terminal event as incomplete', () async {
    await expectLater(
      _clientFor('{"type":"token","text":"Partial"}\n')
          .streamRequest(_request)
          .toList(),
      throwsA(isA<EdenAiIncompleteException>()),
    );
  });

  test('preserves failed, incomplete, and cancelled terminal outcomes',
      () async {
    for (final outcome in EdenAiTerminalOutcome.values) {
      final events = await _clientFor(
        '{"type":"error","outcome":"${outcome.name}","stage":"provider_generation"}\n',
      ).streamRequest(_request).toList();

      expect(events.whereType<EdenAiError>().single.outcome, outcome);
    }
  });

  test('preserves unavailable review status separately from provisional text',
      () async {
    final events = await _clientFor(
      '{"type":"research_step","step":"answer_review_unavailable",'
      '"data":{"status":"unavailable"}}\n'
      '{"type":"draft_token","text":"A preliminary answer without enough detail."}\n'
      '{"type":"completed"}\n',
    ).streamRequest(_request).toList();

    expect(events.whereType<EdenAiResearchStep>().single.status, 'unavailable');
    expect(events.whereType<EdenAiProvisionalTextDelta>().single.text,
        'A preliminary answer without enough detail.');
  });

  test('meaningful-answer threshold rejects status-only and whitespace content',
      () {
    expect(EdenAiPerformanceTrace.hasMeaningfulAnswerText(''), isFalse);
    expect(EdenAiPerformanceTrace.hasMeaningfulAnswerText('   '), isFalse);
    expect(EdenAiPerformanceTrace.hasMeaningfulAnswerText('Answer.'), isTrue);
    expect(
      EdenAiPerformanceTrace.hasMeaningfulAnswerText(
          'A meaningful answer fragment long enough to show.'),
      isTrue,
    );
  });
}

const _request = EdenAiRequest(
  mode: EdenAiMode.ask,
  userMessage: 'Test question',
);

EdenAiGatewayClient _clientFor(String body) => EdenAiGatewayClient(
      _StubSupabaseClient(),
      httpClient: _StubHttpClient(body),
    );

class _StubSupabaseClient implements SupabaseClient {
  @override
  GoTrueClient get auth => _StubGoTrueClient();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubGoTrueClient implements GoTrueClient {
  @override
  Session? get currentSession => Session(
        accessToken: 'test-access-token',
        tokenType: 'bearer',
        user: User(
          id: 'user-1',
          appMetadata: const {},
          userMetadata: const {},
          aud: 'authenticated',
          createdAt: '2026-01-01T00:00:00Z',
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubHttpClient implements HttpClient {
  _StubHttpClient(this.body);

  final String body;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _StubHttpRequest(body);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubHttpRequest implements HttpClientRequest {
  _StubHttpRequest(this.body);

  final String body;

  @override
  HttpHeaders get headers => _StubHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _StubHttpResponse(body);

  @override
  void write(Object? object) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubHttpHeaders implements HttpHeaders {
  @override
  ContentType? get contentType => null;

  @override
  set contentType(ContentType? value) {}

  @override
  void set(
    String name,
    Object value, {
    bool preserveHeaderCase = false,
  }) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _StubHttpResponse(String body)
      : _chunks = _splitIntoChunks(utf8.encode(body));

  final List<List<int>> _chunks;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.fromIterable(_chunks).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<List<int>> _splitIntoChunks(List<int> bytes) {
  final chunks = <List<int>>[];
  for (var start = 0; start < bytes.length; start += 7) {
    final end = start + 7 < bytes.length ? start + 7 : bytes.length;
    chunks.add(bytes.sublist(start, end));
  }
  return chunks;
}
