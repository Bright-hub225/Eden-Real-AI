import '../data/bible_context_retriever.dart';
import 'eden_ai_models.dart';

class AIContextBuildResult {
  const AIContextBuildResult({required this.request, required this.researchTrail});

  final EdenAiRequest request;
  final List<String> researchTrail;
}

class AIContextBuilder {
  const AIContextBuilder(this._retriever);

  final BibleContextRetriever _retriever;

  Future<AIContextBuildResult> build(EdenAiRequest request, {int maxItems = 8}) async {
    final existing = request.context.take(maxItems).toList();
    final retrieval = request.translation != null && _retriever is TranslationAwareBibleContextRetriever
      ? await (_retriever as TranslationAwareBibleContextRetriever).retrieveForTranslation(request.userMessage, translation: request.translation!, limit: maxItems)
      : await _retriever.retrieve(request.userMessage, limit: maxItems);
    final seen = <String>{for (final item in existing) '${item.sourceType.name}:${item.label}:${item.content}'};
    final context = <EdenAiContextItem>[...existing];
    for (final item in retrieval.items) {
      final key = '${item.sourceType.name}:${item.label}:${item.content}';
      if (seen.add(key) && context.length < maxItems) context.add(item);
    }

    final trail = <String>['Question received', if (retrieval.referenceDetected) 'Bible reference detected', if (retrieval.items.isNotEmpty) '${retrieval.items.length} Scripture record(s) retrieved' else 'No matching local Scripture record found', if (request.translation != null) 'Translation selected: ${request.translation}'];
    if (retrieval.items.isEmpty) trail.add('Additional research domains unavailable until verified adapters exist');
    return AIContextBuildResult(
      request: EdenAiRequest(
        conversationId: request.conversationId,
        mode: request.mode,
        userMessage: request.userMessage,
        context: context,
        previousMessages: request.previousMessages,
        incognito: request.incognito,
        translation: request.translation,
      ),
      researchTrail: trail,
    );
  }
}
