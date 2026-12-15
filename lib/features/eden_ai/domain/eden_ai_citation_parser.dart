import '../../bible/domain/bible_book_names.dart';
import 'eden_ai_models.dart';

class EdenAiCitationParser {
  const EdenAiCitationParser();

  static final _bookPattern = BibleBookNames.referenceForms.toList()
    ..sort((left, right) => right.length.compareTo(left.length));
  static final _referencePattern = RegExp(
    '\\b(${_bookPattern.map((book) => RegExp.escape(book).replaceAll(' ', r'\s+').replaceAll(r'\ ', r'\s+')).join('|')})\\.?\\s+(\\d+)(?::(\\d+)(?:[-–—](\\d+))?)?\\b',
    caseSensitive: false,
  );

  List<EdenAiCitation> extract(String text, {String? translation}) {
    final seen = <String>{};
    final citations = <EdenAiCitation>[];
    for (final match in _referencePattern.allMatches(text)) {
      final chapter = int.tryParse(match.group(2)!);
      final startVerse =
          match.group(3) == null ? null : int.tryParse(match.group(3)!);
      final endVerse =
          match.group(4) == null ? null : int.tryParse(match.group(4)!);
      if (chapter == null ||
          (match.group(3) != null && startVerse == null) ||
          (match.group(4) != null && endVerse == null)) {
        continue;
      }
      final book = BibleBookNames.canonicalName(match.group(1)!.trim());
      if (book == null) continue;
      final reference =
          '$book $chapter${startVerse == null ? '' : ':$startVerse${endVerse == null ? '' : '-$endVerse'}'}';
      if (!seen.add(reference.toLowerCase())) continue;
      citations.add(EdenAiCitation(
          reference: reference,
          book: book,
          chapter: chapter,
          startVerse: startVerse,
          endVerse: endVerse,
          translation: translation,
          source: 'AI response',
          verified: false));
    }
    return citations;
  }
}
