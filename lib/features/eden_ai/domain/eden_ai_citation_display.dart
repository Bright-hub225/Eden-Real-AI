import 'eden_ai_models.dart';

class EdenAiCitationDisplay {
  const EdenAiCitationDisplay();

  List<EdenAiCitation> select(
    List<EdenAiCitation> citations, {
    int limit = 5,
  }) {
    if (limit <= 0) return const [];

    final seen = <String>{};
    final unique = <EdenAiCitation>[];
    for (final citation in citations) {
      final startVerse = citation.startVerse;
      final endVerse = citation.endVerse ?? startVerse;
      if (!citation.verified ||
          startVerse == null ||
          startVerse < 1 ||
          endVerse == null ||
          endVerse < startVerse) {
        continue;
      }
      final key = [
        _normalizeBook(citation.book),
        citation.chapter,
        startVerse,
        endVerse,
      ].join(':');
      if (seen.add(key)) unique.add(citation);
    }

    final grouped = <EdenAiCitation>[];
    for (final citation in unique) {
      if (grouped.isEmpty) {
        grouped.add(citation);
        continue;
      }
      final previous = grouped.last;
      final previousEnd = previous.endVerse ?? previous.startVerse!;
      final citationEnd = citation.endVerse ?? citation.startVerse!;
      final canMerge =
          _normalizeBook(previous.book) == _normalizeBook(citation.book) &&
              previous.chapter == citation.chapter &&
              previous.source == citation.source &&
              previous.translation == citation.translation &&
              citation.startVerse! <= previousEnd + 1 &&
              citationEnd >= previous.startVerse! - 1;
      if (!canMerge) {
        grouped.add(citation);
        continue;
      }

      final startVerse = citation.startVerse! < previous.startVerse!
          ? citation.startVerse!
          : previous.startVerse!;
      final endVerse = citationEnd > previousEnd ? citationEnd : previousEnd;
      grouped[grouped.length - 1] = EdenAiCitation(
        reference:
            _reference(previous.book, previous.chapter, startVerse, endVerse),
        book: previous.book,
        chapter: previous.chapter,
        startVerse: startVerse,
        endVerse: endVerse == startVerse ? null : endVerse,
        translation: previous.translation,
        source: previous.source,
        verified: true,
      );
    }
    return grouped.take(limit).toList(growable: false);
  }

  String label(EdenAiCitation citation) =>
      citation.reference.replaceAll('-', '\u2013');

  String _reference(String book, int chapter, int startVerse, int endVerse) =>
      '$book $chapter:$startVerse${endVerse == startVerse ? '' : '-$endVerse'}';

  String _normalizeBook(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}
