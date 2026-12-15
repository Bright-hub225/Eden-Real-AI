import 'package:eden_bible/features/original_language_keyboard/application/original_language_keyboard_controller.dart';
import 'package:eden_bible/features/original_language_keyboard/domain/original_language.dart';
import 'package:eden_bible/features/original_language_keyboard/domain/original_language_search_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

void main() {
  group('original language configuration', () {
    test('only exposes Hebrew and Greek lexicon categories', () {
      expect(OriginalLanguage.values, [
        OriginalLanguage.hebrew,
        OriginalLanguage.greek,
      ]);
      expect(
        originalLanguageForResearchCategory('hebrew_lexicon'),
        OriginalLanguage.hebrew,
      );
      expect(
        originalLanguageForResearchCategory('greek_lexicon'),
        OriginalLanguage.greek,
      );
      expect(originalLanguageForResearchCategory('morphology'), isNull);
    });
  });

  group('original language text editing', () {
    late TextEditingController textController;
    late OriginalLanguageKeyboardController keyboardController;

    setUp(() {
      textController = TextEditingController();
      keyboardController = OriginalLanguageKeyboardController(textController);
    });

    tearDown(() => textController.dispose());

    test('inserts at the cursor and replaces selected text', () {
      textController.value = const TextEditingValue(
        text: 'אבג',
        selection: TextSelection.collapsed(offset: 1),
      );

      keyboardController.insert('ד');
      expect(textController.text, 'אדבג');
      expect(textController.selection.baseOffset, 2);

      textController.selection =
          const TextSelection(baseOffset: 1, extentOffset: 3);
      keyboardController.insert('λ');
      expect(textController.text, 'אλג');
      expect(textController.selection.baseOffset, 2);
    });

    test('backspace removes selected text and complete grapheme clusters', () {
      textController.value = const TextEditingValue(
        text: 'אבג',
        selection: TextSelection(baseOffset: 1, extentOffset: 3),
      );
      keyboardController.backspace();
      expect(textController.text, 'א');

      const familyEmoji = '👨‍👩‍👧‍👦';
      textController.value = TextEditingValue(
        text: 'x${familyEmoji}y',
        selection: TextSelection.collapsed(offset: 1 + familyEmoji.length),
      );
      keyboardController.backspace();
      expect(textController.text, 'xy');

      textController.value = const TextEditingValue(
        text: 'שָׁ',
        selection: TextSelection.collapsed(offset: 3),
      );
      keyboardController.backspace();
      expect(textController.text, isEmpty);

      textController.value = const TextEditingValue(
        text: 'שָׁב',
        selection: TextSelection.collapsed(offset: 3),
      );
      keyboardController.backspace();
      expect(textController.text, 'ב');

      textController.value = const TextEditingValue(
        text: 'α\u0301β',
        selection: TextSelection.collapsed(offset: 2),
      );
      keyboardController.backspace();
      expect(textController.text, 'β');
    });

    test(
        'inserts Greek and Hebrew keyboard characters without normalizing display text',
        () {
      keyboardController.insert('ἄ');
      keyboardController.insert(' ');
      keyboardController.insert('ך');

      expect(textController.text, 'ἄ ך');
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          textController.text,
          OriginalLanguage.hebrew,
        ),
        'ἄ כ',
      );
    });
  });

  group('original language search normalization', () {
    test('strips Hebrew vowel marks and equates final-letter forms', () {
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'אֱלֹהִים',
          OriginalLanguage.hebrew,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          'אלהים',
          OriginalLanguage.hebrew,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'מֶלֶךְ',
          OriginalLanguage.hebrew,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          'מלכ',
          OriginalLanguage.hebrew,
        ),
      );
    });

    test(
        'normalizes Hebrew canonical forms and cantillation but preserves punctuation',
        () {
      const pointed = 'מֶלֶךְ';
      final decomposed = String.fromCharCodes([
        0x05de,
        0x05b6,
        0x05dc,
        0x05b6,
        0x05da,
        0x05b0,
      ]);
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          pointed,
          OriginalLanguage.hebrew,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          decomposed,
          OriginalLanguage.hebrew,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          String.fromCharCode(0xfb1d),
          OriginalLanguage.hebrew,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          String.fromCharCodes([0x05d9, 0x05b4]),
          OriginalLanguage.hebrew,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'מֶ֖לֶךְ',
          OriginalLanguage.hebrew,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          'מֶלֶךְ',
          OriginalLanguage.hebrew,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'אב־גד',
          OriginalLanguage.hebrew,
        ),
        isNot(
          OriginalLanguageSearchNormalizer.normalize(
            'אבגד',
            OriginalLanguage.hebrew,
          ),
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'אב׃',
          OriginalLanguage.hebrew,
        ),
        isNot(
          OriginalLanguageSearchNormalizer.normalize(
            'אב',
            OriginalLanguage.hebrew,
          ),
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          String.fromCharCodes([0x05d0, 0x05c4]),
          OriginalLanguage.hebrew,
        ),
        isNot(
          OriginalLanguageSearchNormalizer.normalize(
            'א',
            OriginalLanguage.hebrew,
          ),
        ),
      );
    });

    test('normalizes Greek canonical forms, accents, and final sigma', () {
      final accented = OriginalLanguageSearchNormalizer.normalize(
        'λόγος',
        OriginalLanguage.greek,
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'λο\u0301γος',
          OriginalLanguage.greek,
        ),
        accented,
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'λογοσ',
          OriginalLanguage.greek,
        ),
        accented,
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'ἄνθρωπος',
          OriginalLanguage.greek,
        ),
        'ανθρωποσ',
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          '\u03ac',
          OriginalLanguage.greek,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          '\u1f71',
          OriginalLanguage.greek,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'ἄλφα',
          OriginalLanguage.greek,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          'άλφα',
          OriginalLanguage.greek,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'ΐ',
          OriginalLanguage.greek,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          'ι\u0308\u0301',
          OriginalLanguage.greek,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'ϊ',
          OriginalLanguage.greek,
        ),
        isNot(
          OriginalLanguageSearchNormalizer.normalize(
            'ι',
            OriginalLanguage.greek,
          ),
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'ᾳ',
          OriginalLanguage.greek,
        ),
        OriginalLanguageSearchNormalizer.normalize(
          'α\u0345',
          OriginalLanguage.greek,
        ),
      );
      expect(
        OriginalLanguageSearchNormalizer.normalize(
          'ᾳ',
          OriginalLanguage.greek,
        ),
        isNot(
          OriginalLanguageSearchNormalizer.normalize(
            'α',
            OriginalLanguage.greek,
          ),
        ),
      );
    });
  });
}
