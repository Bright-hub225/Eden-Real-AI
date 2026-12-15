import '../../../core/database/database_models.dart';
import 'bible_book_names.dart';

class BibleReference {
  const BibleReference(
      {required this.book,
      required this.chapter,
      this.startVerse,
      this.endVerse,
      this.originalText});

  final String book;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
  final String? originalText;

  String get normalizedReference =>
      '$book $chapter${startVerse == null ? '' : ':$startVerse${endVerse == null || endVerse == startVerse ? '' : '-$endVerse'}'}';
}

class BibleChapterRange {
  const BibleChapterRange({
    required this.book,
    required this.startChapter,
    required this.endChapter,
  });

  final String book;
  final int startChapter;
  final int endChapter;

  String get normalizedReference => '$book $startChapter-$endChapter';
}

class BibleReferenceParser {
  BibleReferenceParser(this.locations);

  final List<BibleLocation> locations;

  static final RegExp _referenceInText = _buildReferenceInTextPattern();

  BibleReference? parse(String input) {
    final value = input.trim();
    final match =
        RegExp(r'^(.+?)\s+(\d+)(?:(?:\s*[:.]\s*)(\d+)(?:\s*[-–—]\s*(\d+))?)?$')
            .firstMatch(value);
    if (match == null) return null;
    final requestedBook = match.group(1)!.trim();
    final book = _resolveBook(requestedBook);
    if (book == null) return null;
    final chapter = int.tryParse(match.group(2)!);
    if (chapter == null || chapter < 1) return null;
    if (!locations.any(
        (location) => location.book == book && location.chapter == chapter)) {
      return null;
    }
    final startVerse =
        match.group(3) == null ? null : int.tryParse(match.group(3)!);
    final endVerse =
        match.group(4) == null ? startVerse : int.tryParse(match.group(4)!);
    if ((match.group(3) != null && (startVerse == null || startVerse < 1)) ||
        (match.group(4) != null && endVerse == null) ||
        (startVerse != null && endVerse != null && endVerse < startVerse)) {
      return null;
    }
    return BibleReference(
        book: book,
        chapter: chapter,
        startVerse: startVerse,
        endVerse: endVerse,
        originalText: value);
  }

  List<BibleReference> parseAll(String input) {
    final references = <BibleReference>[];
    final seen = <String>{};
    for (final referenceText in extractReferenceTexts(input)) {
      final reference = parse(referenceText);
      if (reference != null && seen.add(reference.normalizedReference)) {
        references.add(reference);
      }
    }
    return references;
  }

  static List<String> extractReferenceTexts(String input) {
    final references = <String>[];
    for (final match in _referenceInText.allMatches(input)) {
      final matchedText = match.group(0)!;
      final boundary = match.group(1) ?? '';
      final reference = matchedText.substring(boundary.length).trim();
      if (reference.isNotEmpty && !references.contains(reference)) {
        references.add(reference);
      }
    }
    return references;
  }

  static List<BibleChapterRange> extractChapterRanges(String input) {
    final bookForms = BibleBookNames.referenceForms.toSet().toList()
      ..sort((left, right) => right.length.compareTo(left.length));
    final names = bookForms.map(RegExp.escape).join('|');
    final pattern = RegExp(
      '(^|[^\\p{L}\\p{N}])($names)\\s+(\\d+)\\s*[-–—]\\s*(\\d+)'
      '(?![\\p{L}\\p{N}])',
      caseSensitive: false,
      unicode: true,
    );
    final ranges = <BibleChapterRange>[];
    final seen = <String>{};
    for (final match in pattern.allMatches(input)) {
      final book = BibleBookNames.canonicalName(match.group(2)!);
      final startChapter = int.tryParse(match.group(3)!);
      final endChapter = int.tryParse(match.group(4)!);
      if (book == null ||
          startChapter == null ||
          endChapter == null ||
          startChapter < 1 ||
          endChapter < startChapter) {
        continue;
      }
      final range = BibleChapterRange(
        book: book,
        startChapter: startChapter,
        endChapter: endChapter,
      );
      if (seen.add(range.normalizedReference.toLowerCase())) {
        ranges.add(range);
      }
    }
    return ranges;
  }

  bool looksLikeReference(String input) {
    final match = RegExp(
      r'^\s*(.+?)\s+(\d+)(?:(?:\s*[:.]\s*)[\w-]*)?\s*$',
    ).firstMatch(input);
    if (match == null) return false;
    final book = match.group(1)!.trim().toLowerCase();
    return !const {'book', 'chapter', 'verse', 'page'}.contains(book);
  }

  String? _resolveBook(String requested) {
    final normalized = _normalize(requested);
    final books = locations.map((location) => location.book).toSet();
    final canonical = BibleBookNames.canonicalName(requested);
    if (canonical != null) {
      final exact = books
          .where((book) => _normalize(book) == _normalize(canonical))
          .firstOrNull;
      if (exact != null) return exact;
    }
    return books.where((book) => _normalize(book) == normalized).firstOrNull;
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static RegExp _buildReferenceInTextPattern() {
    final bookForms = BibleBookNames.referenceForms.toSet().toList()
      ..sort((left, right) => right.length.compareTo(left.length));
    final names = bookForms.map(RegExp.escape).join('|');
    return RegExp(
      '(^|[^\\p{L}\\p{N}])($names)\\s+(\\d+)'
      '(?:(?:\\s*[:.]\\s*)(\\d+)(?:\\s*[-–—]\\s*(\\d+))?)?'
      '(?![\\p{L}\\p{N}])',
      caseSensitive: false,
      unicode: true,
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
