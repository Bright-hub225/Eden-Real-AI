import 'eden_ai_citation_parser.dart';
import 'eden_ai_models.dart';

class EdenAiCitationEvidenceVerifier {
  const EdenAiCitationEvidenceVerifier(
      {EdenAiCitationParser parser = const EdenAiCitationParser()})
      : _parser = parser;

  final EdenAiCitationParser _parser;

  bool isSupportedByContext(
    EdenAiCitation citation, {
    required List<EdenAiContextItem> context,
    String? translation,
  }) {
    final target = _parseReference(citation.reference);
    if (target == null) return false;

    final evidence = <_ScriptureReference>[];
    for (final item in context) {
      if (item.sourceType != EdenAiSourceType.scripture ||
          !item.verified ||
          !_isTrustedLocalSource(item.source)) {
        continue;
      }
      if (!_sameTranslation(item.translation, translation)) continue;
      final reference = _parseReference(item.label);
      if (reference != null) evidence.add(reference);
    }

    if (target.startVerse == null) {
      return evidence.any((item) =>
          item.book == target.book &&
          item.chapter == target.chapter &&
          item.startVerse == null);
    }

    final intervals = evidence
        .where((item) =>
            item.book == target.book &&
            item.chapter == target.chapter &&
            item.startVerse != null)
        .map((item) => (item.startVerse!, item.endVerse ?? item.startVerse!))
        .toList()
      ..sort((left, right) => left.$1.compareTo(right.$1));
    var nextVerse = target.startVerse!;
    final endVerse = target.endVerse ?? target.startVerse!;
    for (final interval in intervals) {
      if (interval.$2 < nextVerse) continue;
      if (interval.$1 > nextVerse) return false;
      nextVerse = interval.$2 + 1;
      if (nextVerse > endVerse) return true;
    }
    return false;
  }

  _ScriptureReference? _parseReference(String value) {
    final parsed = _parser.extract(value);
    if (parsed.length != 1 ||
        _normalize(parsed.single.reference) != _normalize(value)) {
      return null;
    }
    final citation = parsed.single;
    if (citation.chapter < 1 ||
        (citation.startVerse != null && citation.startVerse! < 1) ||
        (citation.endVerse != null &&
            citation.endVerse! < citation.startVerse!)) {
      return null;
    }
    return _ScriptureReference(
      book: _canonicalBook(citation.book),
      chapter: citation.chapter,
      startVerse: citation.startVerse,
      endVerse: citation.endVerse,
    );
  }

  bool _sameTranslation(String? evidenceTranslation, String? requested) {
    if (requested == null) return evidenceTranslation == null;
    return evidenceTranslation?.toLowerCase() == requested.toLowerCase();
  }

  String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  String _canonicalBook(String value) {
    final normalized = _normalize(value);
    return normalized == 'psalm' ? 'psalms' : normalized;
  }

  bool _isTrustedLocalSource(String source) =>
      source == 'local Bible database' ||
      source.startsWith('local Bible database; comparison subject: ');
}

class _ScriptureReference {
  const _ScriptureReference({
    required this.book,
    required this.chapter,
    this.startVerse,
    this.endVerse,
  });

  final String book;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
}
