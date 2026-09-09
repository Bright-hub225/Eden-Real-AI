import '../../../core/database/database_models.dart';

class BibleReference {
  const BibleReference({required this.book, required this.chapter, this.startVerse, this.endVerse});

  final String book;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
}

class BibleReferenceParser {
  BibleReferenceParser(this.locations);

  final List<BibleLocation> locations;

  BibleReference? parse(String input) {
    final value = input.trim();
    final match = RegExp(r'^(.+?)\s+(\d+)(?::(\d+)(?:-(\d+))?)?$').firstMatch(value);
    if (match == null) return null;
    final requestedBook = match.group(1)!.trim();
    final book = _resolveBook(requestedBook);
    if (book == null) return null;
    final chapter = int.parse(match.group(2)!);
    if (!locations.any((location) => location.book == book && location.chapter == chapter)) return null;
    final startVerse = match.group(3) == null ? null : int.parse(match.group(3)!);
    final endVerse = match.group(4) == null ? startVerse : int.parse(match.group(4)!);
    return BibleReference(book: book, chapter: chapter, startVerse: startVerse, endVerse: endVerse);
  }

  String? _resolveBook(String requested) {
    final normalized = _normalize(requested);
    final books = locations.map((location) => location.book).toSet();
    return books.where((book) => _normalize(book) == normalized || _normalize(book).startsWith(normalized)).firstOrNull;
  }

  String _normalize(String value) => value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
