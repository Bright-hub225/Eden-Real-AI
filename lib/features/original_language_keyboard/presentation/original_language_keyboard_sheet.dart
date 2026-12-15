import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../application/original_language_keyboard_controller.dart';
import '../domain/original_language.dart';

const _hebrewRows = <List<String>>[
  ['ק', 'ר', 'א', 'ט', 'ו', 'ן', 'ם', 'פ'],
  ['ש', 'ד', 'ג', 'כ', 'ע', 'י', 'ח', 'ל', 'ך'],
  ['ז', 'ס', 'ב', 'ה', 'נ', 'מ', 'צ', 'ת', 'ץ', 'ף'],
  ['ְ', 'ֱ', 'ֲ', 'ֳ', 'ִ', 'ֵ', '־', '׳'],
  ['ֶ', 'ַ', 'ָ', 'ֹ', 'ֻ', 'ּ', '״'],
];

const _greekRows = <List<String>>[
  ['Α', 'Β', 'Γ', 'Δ', 'Ε', 'Ζ', 'Η', 'Θ'],
  ['Ι', 'Κ', 'Λ', 'Μ', 'Ν', 'Ξ', 'Ο', 'Π'],
  ['Ρ', 'Σ', 'Τ', 'Υ', 'Φ', 'Χ', 'Ψ', 'Ω'],
  ['α', 'β', 'γ', 'δ', 'ε', 'ζ', 'η', 'θ'],
  ['ι', 'κ', 'λ', 'μ', 'ν', 'ξ', 'ο', 'π'],
  ['ρ', 'σ', 'ς', 'τ', 'υ', 'φ', 'χ', 'ψ', 'ω'],
  ['Ά', 'Έ', 'Ή', 'Ί', 'Ό', 'Ύ', 'Ώ'],
  ['ά', 'έ', 'ή', 'ί', 'ό', 'ύ', 'ώ'],
  [
    'ἄ',
    'ἁ',
    'ἔ',
    'ἑ',
    'ἤ',
    'ἡ',
    'ἴ',
  ],
  [
    'ἱ',
    'ὄ',
    'ὁ',
    'ὔ',
    'ὑ',
    'ὤ',
    'ὡ',
  ],
  [
    '́',
    '̓',
    '̔',
    '͂',
    'ͅ',
  ],
];

Future<void> showOriginalLanguageKeyboard({
  required BuildContext context,
  required OriginalLanguage language,
  required OriginalLanguageKeyboardController controller,
  required VoidCallback onSearch,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => OriginalLanguageKeyboardSheet(
      language: language,
      controller: controller,
      onSearch: onSearch,
    ),
  );
}

class OriginalLanguageKeyboardSheet extends StatelessWidget {
  const OriginalLanguageKeyboardSheet({
    required this.language,
    required this.controller,
    required this.onSearch,
    super.key,
  });

  final OriginalLanguage language;
  final OriginalLanguageKeyboardController controller;
  final VoidCallback onSearch;

  bool get _isHebrew => language == OriginalLanguage.hebrew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _isHebrew ? _hebrewRows : _greekRows;
    final title = _isHebrew ? 'Hebrew keyboard' : 'Greek keyboard';
    final direction = _isHebrew ? TextDirection.rtl : TextDirection.ltr;

    return FractionallySizedBox(
      heightFactor: 0.68,
      child: Directionality(
        textDirection: direction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss keyboard',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.keyboard_hide_rounded),
                  ),
                ],
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      child: Column(
                        children: [
                          for (final row in rows) ...[
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final key in row)
                                  _CharacterKey(
                                    value: key,
                                    width: math.min(
                                      48.0,
                                      (constraints.maxWidth -
                                              32 -
                                              (row.length - 1) * 4) /
                                          row.length,
                                    ),
                                    isMark: _isCombiningMark(key),
                                    onPressed: () => controller.insert(key),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => controller.insert(' '),
                      icon: const Icon(Icons.space_bar_rounded),
                      label: const Text('Space'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Backspace',
                    onPressed: controller.backspace,
                    icon: const Icon(Icons.backspace_outlined),
                  ),
                  IconButton(
                    tooltip: 'Search from keyboard',
                    onPressed: () {
                      Navigator.of(context).pop();
                      onSearch();
                    },
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _isCombiningMark(String value) =>
      value.runes.length == 1 &&
      RegExp(r'\p{M}', unicode: true)
          .hasMatch(String.fromCharCode(value.runes.single));
}

class _CharacterKey extends StatelessWidget {
  const _CharacterKey({
    required this.value,
    required this.width,
    required this.isMark,
    required this.onPressed,
  });

  final String value;
  final double width;
  final bool isMark;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      height: 42,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Text(
              isMark ? '◌$value' : value,
              style: theme.textTheme.titleMedium,
              textDirection: TextDirection.ltr,
            ),
          ),
        ),
      ),
    );
  }
}
