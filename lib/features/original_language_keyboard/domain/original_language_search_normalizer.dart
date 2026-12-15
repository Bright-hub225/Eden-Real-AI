import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'original_language.dart';

class OriginalLanguageSearchNormalizer {
  // Ignore cantillation and niqqud without stripping Hebrew punctuation.
  static final _hebrewSearchMarks =
      RegExp(r'[\u0591-\u05BD\u05BF\u05C1-\u05C2\u05C7]');
  // Ignore Greek accent and breathing marks; retain diaeresis and iota subscript.
  static final _greekSearchMarks =
      RegExp(r'[\u0300-\u0301\u0313-\u0314\u0342]');

  static String normalize(String value, OriginalLanguage language) {
    final canonical = unorm.nfc(value);
    return switch (language) {
      OriginalLanguage.hebrew => canonical
          .replaceAll(_hebrewSearchMarks, '')
          .replaceAll('ך', 'כ')
          .replaceAll('ם', 'מ')
          .replaceAll('ן', 'נ')
          .replaceAll('ף', 'פ')
          .replaceAll('ץ', 'צ'),
      OriginalLanguage.greek => unorm
          .nfc(
            unorm
                .nfd(canonical.toLowerCase())
                .replaceAll(_greekSearchMarks, ''),
          )
          .replaceAll('ς', 'σ'),
    };
  }
}
