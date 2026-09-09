import 'package:eden_bible/features/eden_ai/data/bible_context_retriever.dart';
import 'package:eden_bible/features/eden_ai/domain/ai_context_builder.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRetriever implements BibleContextRetriever {
  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async => const BibleRetrievalResult(
    query: 'John 3:16',
    referenceDetected: true,
    items: [EdenAiContextItem(sourceType: EdenAiSourceType.scripture, label: 'John 3:16', content: 'Verified verse')],
  );
}

void main() {
  test('context builder preserves typed mode and adds bounded Scripture context', () async {
    const request = EdenAiRequest(mode: EdenAiMode.research, userMessage: 'What does John 3:16 mean?');
    final result = await AIContextBuilder(_FakeRetriever()).build(request, maxItems: 1);

    expect(result.request.mode, EdenAiMode.research);
    expect(result.request.context.single.label, 'John 3:16');
    expect(result.researchTrail, contains('Bible reference detected'));
  });
}
