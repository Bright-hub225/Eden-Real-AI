import '../../bible/data/bible_search_repository.dart';
import '../domain/eden_ai_models.dart';

class BibleRetrievalResult {
  const BibleRetrievalResult({required this.items, required this.query, required this.referenceDetected});

  final List<EdenAiContextItem> items;
  final String query;
  final bool referenceDetected;
}

abstract interface class BibleCitationResolver {
  Future<EdenAiCitation?> resolve(String reference, {String? translation});
}

abstract interface class BibleContextRetriever {
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8});
}

abstract interface class TranslationAwareBibleContextRetriever {
  Future<BibleRetrievalResult> retrieveForTranslation(String query, {required String translation, int limit = 8});
}

class LocalBibleContextRetriever implements BibleContextRetriever, TranslationAwareBibleContextRetriever, BibleCitationResolver {
  LocalBibleContextRetriever(this._searchRepository);

  final BibleSearchRepository _searchRepository;

  @override
  Future<BibleRetrievalResult> retrieve(String query, {int limit = 8}) async {
    final results = await _searchRepository.search(query, limit: limit);
    final seen = <String>{};
    final items = <EdenAiContextItem>[];
    for (final result in results) {
      final verse = result.verse;
      final key = '${verse.book}:${verse.chapter}:${verse.verse}';
      if (!seen.add(key)) continue;
      items.add(EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: '${verse.book} ${verse.chapter}:${verse.verse}',
        content: verse.text,
        verified: true,
        source: 'local Bible database',
      ));
    }
    return BibleRetrievalResult(
      items: items,
      query: query,
      referenceDetected: _looksLikeReference(query),
    );
  }

  @override
  Future<BibleRetrievalResult> retrieveForTranslation(String query, {required String translation, int limit = 8}) async {
    final results = await _searchRepository.search(query, limit: limit, translation: translation);
    return _toRetrievalResult(results, query, translation);
  }

  @override
  Future<EdenAiCitation?> resolve(String reference, {String? translation}) async {
    final results = await _searchRepository.search(reference, limit: 1, translation: translation);
    if (results.isEmpty) return null;
    final verse = results.first.verse;
    final match = RegExp(r'^(.+?)\s+(\d+)(?::(\d+)(?:-(\d+))?)?$').firstMatch(reference.trim());
    final chapter = int.tryParse(match?.group(2) ?? '') ?? verse.chapter;
    final startVerse = int.tryParse(match?.group(3) ?? '');
    final endVerse = int.tryParse(match?.group(4) ?? '') ?? startVerse;
    final normalized = '${verse.book} $chapter${startVerse == null ? '' : ':$startVerse${endVerse == null || endVerse == startVerse ? '' : '-$endVerse'}'}';
    return EdenAiCitation(reference: normalized, book: verse.book, chapter: chapter, startVerse: startVerse, endVerse: endVerse, translation: translation, source: 'local Bible database', verified: true);
  }

  BibleRetrievalResult _toRetrievalResult(List<BibleSearchResult> results, String query, String? translation) {
    final seen = <String>{};
    final items = <EdenAiContextItem>[];
    for (final result in results) {
      final verse = result.verse;
      final key = '${verse.book}:${verse.chapter}:${verse.verse}';
      if (!seen.add(key)) continue;
      items.add(EdenAiContextItem(sourceType: EdenAiSourceType.scripture, label: '${verse.book} ${verse.chapter}:${verse.verse}', content: verse.text, translation: translation, verified: true, source: 'local Bible database'));
    }
    return BibleRetrievalResult(items: items, query: query, referenceDetected: _looksLikeReference(query));
  }

  bool _looksLikeReference(String value) => RegExp(r'^\s*(?:\d\s+)?[A-Za-z]+(?:\s+[A-Za-z]+)*\s+\d+(?::\d+)?(?:-\d+)?\s*$', caseSensitive: false).hasMatch(value);
}

