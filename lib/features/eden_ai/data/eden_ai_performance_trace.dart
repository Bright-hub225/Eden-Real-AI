import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

class EdenAiPerformanceTrace {
  EdenAiPerformanceTrace()
      : requestId = _newRequestId(),
        _elapsed = Stopwatch()..start();

  static const _allowedFields = <String>{
    'mode',
    'conversationType',
    'stage',
    'status',
    'success',
    'errorCategory',
    'cacheHit',
    'pageCount',
    'conversationCount',
    'localConversationCount',
    'messageCount',
    'localMessageCount',
    'remoteMessageCount',
    'contextItemCount',
    'scriptureCount',
    'researchRecordCount',
    'lexicalCount',
    'crossReferenceCount',
    'requestBytes',
    'attachmentPresent',
    'attachmentCount',
    'httpStatus',
    'eventType',
    'queryCount',
    'sourceCount',
    'evidenceCount',
    'intent',
    'taskCategory',
    'complexity',
    'translationSelected',
  };

  final String requestId;
  final Stopwatch _elapsed;
  final Set<String> _recordedOnce = <String>{};

  int get elapsedMs => _elapsed.elapsedMilliseconds;

  static bool hasMeaningfulAnswerText(String text) {
    final trimmed = text.trim();
    if (trimmed.length >= 24) return true;
    final withoutClosingPunctuation = trimmed.replaceFirst(
      RegExp(r"""["'”’)\]]+$"""),
      '',
    );
    return RegExp(r'[.!?]$').hasMatch(withoutClosingPunctuation);
  }

  void record(
    String event, {
    int? durationMs,
    Map<String, Object?> fields = const <String, Object?>{},
    bool once = false,
  }) {
    if (once && !_recordedOnce.add(event)) return;
    _write(
      requestId,
      event,
      elapsedMs: elapsedMs,
      durationMs: durationMs,
      fields: fields,
    );
  }

  static void recordExternal(
    String requestId,
    String event, {
    int? durationMs,
    Map<String, Object?> fields = const <String, Object?>{},
  }) {
    _write(
      requestId,
      event,
      durationMs: durationMs,
      fields: fields,
    );
  }

  static void _write(
    String requestId,
    String event, {
    int? elapsedMs,
    int? durationMs,
    Map<String, Object?> fields = const <String, Object?>{},
  }) {
    try {
      final safeFields = <String, Object?>{
        for (final entry in fields.entries)
          if (_allowedFields.contains(entry.key) &&
              (entry.value == null ||
                  entry.value is String ||
                  entry.value is num ||
                  entry.value is bool))
            entry.key: entry.value,
      };
      developer.log(
        jsonEncode(<String, Object?>{
          'requestId': requestId,
          'layer': 'flutter',
          'event': event,
          'timestampUtc': DateTime.now().toUtc().toIso8601String(),
          if (elapsedMs != null) 'elapsedMs': elapsedMs,
          if (durationMs != null) 'durationMs': durationMs,
          ...safeFields,
        }),
        name: 'eden_ai.performance',
      );
    } on Object {
      // Telemetry must not affect the request path.
    }
  }

  T measureSync<T>(
    String event,
    T Function() operation, {
    Map<String, Object?> fields = const <String, Object?>{},
  }) {
    final timer = Stopwatch()..start();
    var succeeded = false;
    try {
      final result = operation();
      succeeded = true;
      return result;
    } finally {
      record(
        event,
        durationMs: timer.elapsedMilliseconds,
        fields: <String, Object?>{
          ...fields,
          'success': succeeded,
        },
      );
    }
  }

  Future<T> measure<T>(
    String event,
    Future<T> Function() operation, {
    Map<String, Object?> fields = const <String, Object?>{},
  }) async {
    final timer = Stopwatch()..start();
    var succeeded = false;
    try {
      final result = await operation();
      succeeded = true;
      return result;
    } finally {
      record(
        event,
        durationMs: timer.elapsedMilliseconds,
        fields: <String, Object?>{
          ...fields,
          'success': succeeded,
        },
      );
    }
  }

  static String newRequestId() => _newRequestId();

  static String _newRequestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex =
        bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
