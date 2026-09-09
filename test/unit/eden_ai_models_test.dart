import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AI request preserves typed mode and bounded context', () {
    const request = EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: 'Study this passage',
      context: [EdenAiContextItem(sourceType: EdenAiSourceType.scripture, label: 'John 3:16', content: 'Verified local verse')],
      incognito: true,
    );

    expect(request.mode, EdenAiMode.research);
    expect(request.context.single.sourceType, EdenAiSourceType.scripture);
    expect(request.incognito, isTrue);
  });
}
