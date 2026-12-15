import 'package:eden_bible/features/eden_ai/data/eden_ai_performance_trace.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generates distinct version-four request correlation IDs', () {
    final requestIds = List<String>.generate(
      64,
      (_) => EdenAiPerformanceTrace.newRequestId(),
    );

    expect(
      requestIds,
      everyElement(matches(RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ))),
    );
    expect(requestIds.toSet(), hasLength(requestIds.length));
  });
}
