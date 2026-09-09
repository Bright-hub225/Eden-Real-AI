import 'eden_ai_models.dart';

class EdenAiCitationParser {
  static final _referencePattern = RegExp(r'\b((?:[1-3]\s+)?(?:Genesis|Exodus|Leviticus|Numbers|Deuteronomy|Joshua|Judges|Ruth|Samuel|Kings|Chronicles|Ezra|Nehemiah|Esther|Job|Psalms?|Proverbs|Ecclesiastes|Song of Solomon|Isaiah|Jeremiah|Lamentations|Ezekiel|Daniel|Hosea|Joel|Amos|Obadiah|Jonah|Micah|Nahum|Habakkuk|Zephaniah|Haggai|Zechariah|Malachi|Matthew|Mark|Luke|John|Acts|Romans|Corinthians|Galatians|Ephesians|Philippians|Colossians|Thessalonians|Timothy|Titus|Philemon|Hebrews|James|Peter|Jude|Revelation))\s+(\d+)(?::(\d+)(?:-(\d+))?)?\b', caseSensitive: false);

  List<EdenAiCitation> extract(String text, {String? translation}) {
    final seen = <String>{};
    final citations = <EdenAiCitation>[];
    for (final match in _referencePattern.allMatches(text)) {
      final reference = '${match.group(1)!.trim()} ${match.group(2)}${match.group(3) == null ? '' : ':${match.group(3)}${match.group(4) == null ? '' : '-${match.group(4)}'}'}';
      if (!seen.add(reference.toLowerCase())) continue;
      citations.add(EdenAiCitation(reference: reference, book: match.group(1)!.trim(), chapter: int.parse(match.group(2)!), startVerse: match.group(3) == null ? null : int.parse(match.group(3)!), endVerse: match.group(4) == null ? null : int.parse(match.group(4)!), translation: translation, source: 'AI response', verified: false));
    }
    return citations;
  }
}