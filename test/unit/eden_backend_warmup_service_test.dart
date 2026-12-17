import 'dart:async';
import 'dart:io';

import 'package:eden_bible/app/eden_backend_warmup_host.dart';
import 'package:eden_bible/app/providers/eden_backend_warmup_provider.dart';
import 'package:eden_bible/core/services/eden_backend_warmup_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EdenBackendWarmupService', () {
    late _FakeConnectivity connectivity;
    late List<EdenBackendHealthResponse> responses;
    late int requestCount;
    late DateTime now;
    late EdenBackendWarmupService service;

    setUp(() {
      connectivity = _FakeConnectivity(online: true);
      responses = [_readyResponse];
      requestCount = 0;
      now = DateTime(2026, 12, 6);
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
      );
    });

    tearDown(() async {
      await service.dispose();
      await connectivity.close();
    });

    test('application launch warms the backend while online', () async {
      await service.initialize();

      expect(requestCount, 1);
      expect(service.state, EdenBackendState.ready);
    });

    test('warm-up uses the health endpoint for the configured OneBit gateway',
        () async {
      Uri? requestedUri;
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        gatewayUrl:
            'https://wanderingbrook-c73ce.app.onebit.ng/api/eden-ai/stream',
        healthRequest: (uri, _) async {
          requestedUri = uri;
          requestCount++;
          return _readyResponse;
        },
      );

      await service.initialize();

      expect(
        requestedUri,
        Uri.parse('https://wanderingbrook-c73ce.app.onebit.ng/health'),
      );
      expect(service.state, EdenBackendState.ready);
    });

    test('missing gateway configuration skips warm-up without throwing',
        () async {
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        gatewayUrl: '',
      );

      await expectLater(service.initialize(), completes);

      expect(requestCount, 0);
      expect(service.state, EdenBackendState.unavailable);
    });

    testWidgets('application host initializes without blocking its child',
        (tester) async {
      Widget createHost() => ProviderScope(
            overrides: [
              edenBackendWarmupServiceProvider.overrideWithValue(service),
            ],
            child: const EdenBackendWarmupHost(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text('Eden Bible'),
              ),
            ),
          );

      await tester.pumpWidget(createHost());
      expect(find.text('Eden Bible'), findsOneWidget);
      await _until(() => service.state == EdenBackendState.ready);

      await tester.pumpWidget(createHost());
      expect(requestCount, 1);
    });

    test('application launch skips the request while offline', () async {
      connectivity.online = false;

      await service.initialize();

      expect(requestCount, 0);
      expect(service.state, EdenBackendState.unavailable);
    });

    test('a sleeping backend is polled until the health contract is met',
        () async {
      responses
        ..clear()
        ..addAll([_unavailableResponse, _readyResponse]);

      await service.initialize();

      expect(requestCount, 2);
      expect(service.state, EdenBackendState.ready);
    });

    test('only the exact successful health response marks the backend ready',
        () async {
      responses
        ..clear()
        ..add(const EdenBackendHealthResponse(
          statusCode: HttpStatus.ok,
          body: '{"status":"ok"}',
        ));

      await service.initialize();

      expect(service.state, EdenBackendState.ready);
    });

    test('concurrent triggers share one in-flight warm-up', () async {
      final response = Completer<EdenBackendHealthResponse>();
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        healthRequest: (_, __) {
          requestCount++;
          return response.future;
        },
      );

      final launch = service.initialize();
      final edenAiEntry = service.onEdenAiEntry();
      await Future<void>.delayed(Duration.zero);

      expect(requestCount, 1);
      response.complete(_readyResponse);
      await Future.wait([launch, edenAiEntry]);
      expect(service.state, EdenBackendState.ready);
    });

    test(
        'Eden AI entry respects the cooldown at 3 and 8 minutes, then permits '
        'a request at 10 minutes', () async {
      responses
        ..clear()
        ..addAll([_unavailableResponse, _readyResponse]);
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        maximumWait: const Duration(milliseconds: 20),
        initialPollInterval: const Duration(seconds: 1),
      );

      await service.initialize();
      expect(requestCount, 1);

      now = now.add(const Duration(minutes: 3));
      await service.onEdenAiEntry();
      expect(requestCount, 1);

      now = now.add(const Duration(minutes: 5));
      await service.onEdenAiEntry();
      expect(requestCount, 1);

      now = now.add(const Duration(minutes: 2));
      await service.onEdenAiEntry();

      expect(requestCount, 2);
      expect(service.state, EdenBackendState.ready);
    });

    test('resuming the app retries when prior launch was offline', () async {
      connectivity.online = false;
      await service.initialize();
      connectivity.online = true;

      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await _until(() => service.state == EdenBackendState.ready);

      expect(requestCount, 1);
    });

    test('backgrounding stops polling and resume restarts an interrupted check',
        () async {
      final pendingResponse = Completer<EdenBackendHealthResponse>();
      final requestStarted = Completer<void>();
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        healthRequest: (_, __) {
          requestCount++;
          if (requestCount == 1) {
            requestStarted.complete();
            return pendingResponse.future;
          }
          return Future.value(_readyResponse);
        },
      );

      final launch = service.initialize();
      await requestStarted.future;
      service.didChangeAppLifecycleState(AppLifecycleState.paused);
      pendingResponse.complete(_unavailableResponse);
      await launch;

      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await _until(() => service.state == EdenBackendState.ready);

      expect(requestCount, 2);
    });

    test('connectivity recovery triggers warm-up', () async {
      connectivity.online = false;
      await service.initialize();

      connectivity.setOnline(true);
      await _until(() => service.state == EdenBackendState.ready);

      expect(requestCount, 1);
    });

    test('readiness polling stops at the configured maximum wait', () async {
      responses
        ..clear()
        ..add(_unavailableResponse);
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        maximumWait: const Duration(milliseconds: 35),
        initialPollInterval: const Duration(milliseconds: 10),
        maximumPollInterval: const Duration(milliseconds: 20),
      );

      final stopwatch = Stopwatch()..start();
      await service.initialize();

      expect(service.state, EdenBackendState.unavailable);
      expect(requestCount, greaterThan(1));
      expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 250)));
    });

    test('network request failures are contained and leave service unavailable',
        () async {
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        maximumWait: const Duration(milliseconds: 20),
        initialPollInterval: const Duration(seconds: 1),
        healthRequest: (_, __) async {
          requestCount++;
          throw const SocketException('network unavailable');
        },
      );

      await expectLater(service.initialize(), completes);

      expect(service.state, EdenBackendState.unavailable);
    });

    test('HTTP errors never mark the backend ready', () async {
      responses
        ..clear()
        ..add(const EdenBackendHealthResponse(
          statusCode: HttpStatus.internalServerError,
          body: '{"status":"ok"}',
        ));
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        maximumWait: const Duration(milliseconds: 20),
        initialPollInterval: const Duration(seconds: 1),
      );

      await service.initialize();

      expect(service.state, EdenBackendState.unavailable);
    });

    test('malformed health responses never mark the backend ready', () async {
      responses
        ..clear()
        ..add(const EdenBackendHealthResponse(
          statusCode: HttpStatus.ok,
          body: 'ok',
        ));
      service = _service(
        connectivity: connectivity,
        responses: responses,
        countRequest: () => requestCount++,
        clock: () => now,
        maximumWait: const Duration(milliseconds: 20),
        initialPollInterval: const Duration(seconds: 1),
      );

      await service.initialize();

      expect(service.state, EdenBackendState.unavailable);
    });
  });
}

const _readyResponse = EdenBackendHealthResponse(
  statusCode: HttpStatus.ok,
  body: '{"status":"ok"}',
);
const _unavailableResponse = EdenBackendHealthResponse(
  statusCode: HttpStatus.serviceUnavailable,
  body: '{"status":"unavailable"}',
);

EdenBackendWarmupService _service({
  required _FakeConnectivity connectivity,
  required List<EdenBackendHealthResponse> responses,
  required void Function() countRequest,
  required DateTime Function() clock,
  EdenBackendHealthRequest? healthRequest,
  String? gatewayUrl = 'https://gateway.example.test/api/eden-ai/stream',
  Duration maximumWait = const Duration(seconds: 1),
  Duration initialPollInterval = const Duration(milliseconds: 1),
  Duration maximumPollInterval = const Duration(milliseconds: 5),
}) {
  return EdenBackendWarmupService(
    connectivity: connectivity,
    healthRequest: healthRequest ??
        (_, __) async {
          countRequest();
          return responses.removeAt(0);
        },
    clock: clock,
    gatewayUrl: gatewayUrl,
    maximumWait: maximumWait,
    initialPollInterval: initialPollInterval,
    maximumPollInterval: maximumPollInterval,
  );
}

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 1));
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(condition(), isTrue);
}

class _FakeConnectivity implements EdenBackendConnectivity {
  _FakeConnectivity({required this.online});

  final StreamController<bool> _changes = StreamController<bool>.broadcast();
  bool online;

  @override
  Stream<bool> get changes => _changes.stream;

  @override
  Future<bool> isOnline() async => online;

  void setOnline(bool value) {
    online = value;
    _changes.add(value);
  }

  Future<void> close() => _changes.close();
}
