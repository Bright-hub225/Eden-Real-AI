import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../constants/app_config.dart';

enum EdenBackendState {
  unknown,
  sleeping,
  warmingUp,
  ready,
  unavailable,
}

class EdenBackendHealthResponse {
  const EdenBackendHealthResponse({
    required this.statusCode,
    required this.body,
  });

  final int statusCode;
  final String body;
}

abstract interface class EdenBackendConnectivity {
  Future<bool> isOnline();

  Stream<bool> get changes;
}

typedef EdenBackendHealthRequest = Future<EdenBackendHealthResponse> Function(
  Uri uri,
  Duration timeout,
);

class EdenBackendWarmupService with WidgetsBindingObserver {
  EdenBackendWarmupService({
    EdenBackendConnectivity? connectivity,
    EdenBackendHealthRequest? healthRequest,
    DateTime Function()? clock,
    Uri? healthUri,
    String? gatewayUrl,
    this.cooldown = const Duration(minutes: 10),
    this.requestTimeout = const Duration(seconds: 20),
    this.maximumWait = const Duration(seconds: 90),
    this.initialPollInterval = const Duration(seconds: 5),
    this.maximumPollInterval = const Duration(seconds: 20),
    this.connectionTimeout = const Duration(seconds: 10),
  })  : _connectivity = connectivity ?? _ConnectivityPlusMonitor(),
        _healthRequest = healthRequest,
        _clock = clock ?? DateTime.now,
        healthUri = healthUri ??
            AppConfig.healthUriForGateway(
              gatewayUrl ?? AppConfig.edenGatewayUrl,
              requireHttps: AppConfig.isRelease,
            );

  static const _logName = 'EdenBackendWarmupService';

  final EdenBackendConnectivity _connectivity;
  final EdenBackendHealthRequest? _healthRequest;
  final DateTime Function() _clock;
  final Uri? healthUri;
  final Duration cooldown;
  final Duration requestTimeout;
  final Duration maximumWait;
  final Duration initialPollInterval;
  final Duration maximumPollInterval;
  final Duration connectionTimeout;

  EdenBackendState _state = EdenBackendState.unknown;
  EdenBackendState get state => _state;

  StreamSubscription<bool>? _connectivitySubscription;
  Future<void>? _inFlight;
  DateTime? _lastAttemptAt;
  bool? _isConnected;
  bool _initialized = false;
  bool _disposed = false;
  bool _isAppActive = true;
  bool _resumeRetryScheduled = false;
  bool _resumeAfterInterruptedCycle = false;
  HttpClient? _activeHttpClient;
  Timer? _pollTimer;
  Completer<void>? _pollCompleter;

  Future<void> initialize() {
    if (_disposed) return Future<void>.value();
    if (_initialized) return _inFlight ?? Future<void>.value();

    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    _connectivitySubscription = _connectivity.changes.listen(
      _handleConnectivityChange,
      onError: (Object error, StackTrace stackTrace) {
        _log('Connectivity monitoring failed.', error, stackTrace);
      },
    );
    return warmUp();
  }

  Future<void> onEdenAiEntry() => warmUp();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
      return;
    }

    _isAppActive = false;
    if (_state != EdenBackendState.ready) {
      _resumeAfterInterruptedCycle = _inFlight != null;
      if (_state == EdenBackendState.warmingUp) {
        _state = EdenBackendState.sleeping;
      }
    }
    _activeHttpClient?.close(force: true);
    _cancelPollTimer();
  }

  void _resume() {
    _isAppActive = true;
    final running = _inFlight;
    if (running == null) {
      final bypassCooldown = _resumeAfterInterruptedCycle;
      _resumeAfterInterruptedCycle = false;
      unawaited(warmUp(bypassCooldown: bypassCooldown));
      return;
    }
    if (_resumeRetryScheduled) return;

    _resumeRetryScheduled = true;
    unawaited(running.whenComplete(() async {
      await Future<void>.delayed(Duration.zero);
      _resumeRetryScheduled = false;
      if (!_isAppActive || _disposed) return;
      final bypassCooldown = _resumeAfterInterruptedCycle;
      _resumeAfterInterruptedCycle = false;
      unawaited(warmUp(bypassCooldown: bypassCooldown));
    }));
  }

  Future<void> warmUp({bool bypassCooldown = false}) {
    if (_disposed || _state == EdenBackendState.ready) {
      return Future<void>.value();
    }

    final running = _inFlight;
    if (running != null) {
      _log('Duplicate warm-up prevented.');
      return running;
    }

    final previousAttempt = _lastAttemptAt;
    if (!bypassCooldown &&
        previousAttempt != null &&
        _clock().difference(previousAttempt) < cooldown) {
      _log('Cooldown prevented an unnecessary warm-up request.');
      return Future<void>.value();
    }

    final operation = _runReadinessChecks();
    _inFlight = operation;
    return operation.whenComplete(() {
      if (identical(_inFlight, operation)) _inFlight = null;
    });
  }

  void _handleConnectivityChange(bool connected) {
    final wasConnected = _isConnected;
    _isConnected = connected;
    if (!connected) {
      _log('No internet connection.');
      if (_state != EdenBackendState.ready) {
        _state = EdenBackendState.unavailable;
      }
      return;
    }

    if (wasConnected == false &&
        _state != EdenBackendState.ready &&
        _isAppActive) {
      unawaited(warmUp(bypassCooldown: true));
    }
  }

  Future<void> _runReadinessChecks() async {
    final healthUri = this.healthUri;
    if (healthUri == null) {
      _state = EdenBackendState.unavailable;
      _log('Warm-up skipped because EDEN_GATEWAY_URL is missing or invalid.');
      return;
    }

    final stopwatch = Stopwatch()..start();
    var pollInterval = initialPollInterval;

    bool connected;
    try {
      connected = await _connectivity.isOnline();
    } catch (error, stackTrace) {
      _state = EdenBackendState.unavailable;
      _log('Warm-up failed while checking connectivity.', error, stackTrace);
      return;
    }
    if (_disposed || !_isAppActive) return;
    _isConnected = connected;

    if (!connected) {
      _state = EdenBackendState.unavailable;
      _log('No internet connection.');
      return;
    }

    _lastAttemptAt = _clock();
    _log('Warm-up initiated.');
    _log('Backend waking up.');

    while (!_disposed && _isAppActive) {
      final remaining = maximumWait - stopwatch.elapsed;
      if (remaining <= Duration.zero) {
        _markTimedOut();
        return;
      }

      _state = EdenBackendState.warmingUp;
      final timeout = remaining < requestTimeout ? remaining : requestTimeout;
      try {
        final response = await _performHealthRequest(timeout, healthUri);
        if (_isReadyResponse(response)) {
          _state = EdenBackendState.ready;
          _log(
            'Backend ready. The health endpoint confirms process readiness, '
            'not AI provider availability.',
          );
          return;
        }
        _state = EdenBackendState.sleeping;
        _log(
          'Health response did not confirm readiness '
          '(HTTP ${response.statusCode}).',
        );
      } catch (error, stackTrace) {
        if (!_isAppActive || _disposed) return;
        _state = EdenBackendState.sleeping;
        _log('Warm-up health request failed.', error, stackTrace);
      }

      if (!_isAppActive || _disposed) return;
      if (stopwatch.elapsed >= maximumWait) {
        _markTimedOut();
        return;
      }

      try {
        connected = await _connectivity.isOnline();
      } catch (error, stackTrace) {
        _state = EdenBackendState.unavailable;
        _log(
            'Warm-up failed while rechecking connectivity.', error, stackTrace);
        return;
      }
      if (_disposed || !_isAppActive) return;
      _isConnected = connected;
      if (!connected) {
        _state = EdenBackendState.unavailable;
        _log('No internet connection.');
        return;
      }

      final wait = maximumWait - stopwatch.elapsed;
      if (wait <= Duration.zero) {
        _markTimedOut();
        return;
      }
      await _wait(wait < pollInterval ? wait : pollInterval);
      if (_disposed || !_isAppActive) return;
      final doubledMilliseconds = pollInterval.inMilliseconds * 2;
      final minimumPollMilliseconds = initialPollInterval.inMilliseconds;
      final configuredMaximumPollMilliseconds =
          maximumPollInterval.inMilliseconds;
      final maximumPollMilliseconds =
          configuredMaximumPollMilliseconds < minimumPollMilliseconds
              ? minimumPollMilliseconds
              : configuredMaximumPollMilliseconds;
      pollInterval = Duration(
        milliseconds: doubledMilliseconds
            .clamp(
              minimumPollMilliseconds,
              maximumPollMilliseconds,
            )
            .toInt(),
      );
    }
  }

  bool _isReadyResponse(EdenBackendHealthResponse response) {
    if (response.statusCode != HttpStatus.ok) return false;
    try {
      final body = jsonDecode(response.body);
      return body is Map<String, dynamic> && body['status'] == 'ok';
    } on FormatException {
      return false;
    }
  }

  Future<EdenBackendHealthResponse> _performHealthRequest(
    Duration timeout,
    Uri healthUri,
  ) async {
    final injectedRequest = _healthRequest;
    if (injectedRequest != null) {
      return injectedRequest(healthUri, timeout);
    }

    final client = HttpClient()
      ..connectionTimeout =
          timeout < connectionTimeout ? timeout : connectionTimeout;
    _activeHttpClient = client;
    try {
      return await (() async {
        final request = await client.getUrl(healthUri);
        request.headers.set(
          HttpHeaders.acceptHeader,
          ContentType.json.mimeType,
        );
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        return EdenBackendHealthResponse(
          statusCode: response.statusCode,
          body: body,
        );
      })()
          .timeout(timeout);
    } finally {
      if (identical(_activeHttpClient, client)) _activeHttpClient = null;
      client.close(force: true);
    }
  }

  void _markTimedOut() {
    _state = EdenBackendState.unavailable;
    _log('Warm-up timed out.');
  }

  Future<void> _wait(Duration duration) {
    if (_disposed || duration <= Duration.zero) {
      return Future<void>.value();
    }
    final completer = Completer<void>();
    _pollCompleter = completer;
    _pollTimer = Timer(duration, () {
      _pollTimer = null;
      _pollCompleter = null;
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  void _cancelPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
    final pollCompleter = _pollCompleter;
    _pollCompleter = null;
    if (pollCompleter != null && !pollCompleter.isCompleted) {
      pollCompleter.complete();
    }
  }

  void _log(String message, [Object? error, StackTrace? stackTrace]) {
    developer.log(
      message,
      name: _logName,
      error: error,
      stackTrace: stackTrace,
    );
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_initialized) WidgetsBinding.instance.removeObserver(this);
    _activeHttpClient?.close(force: true);
    _cancelPollTimer();
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
  }
}

class _ConnectivityPlusMonitor implements EdenBackendConnectivity {
  _ConnectivityPlusMonitor() : _connectivity = Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> isOnline() async =>
      _hasConnection(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get changes =>
      _connectivity.onConnectivityChanged.map(_hasConnection);

  bool _hasConnection(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);
}
