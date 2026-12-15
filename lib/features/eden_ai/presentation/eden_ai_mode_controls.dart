import 'package:flutter/material.dart';

import '../domain/eden_ai_models.dart';

const _selectableAiModes = [
  EdenAiMode.ask,
  EdenAiMode.study,
  EdenAiMode.research,
];

class EdenAiModeControls extends StatelessWidget {
  const EdenAiModeControls({
    required this.mode,
    required this.enabled,
    required this.onModeChanged,
    super.key,
  });

  final EdenAiMode mode;
  final bool enabled;
  final ValueChanged<EdenAiMode> onModeChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _ChoiceRow<EdenAiMode>(
              label: 'AI mode',
              selected: mode,
              values: _selectableAiModes,
              enabled: enabled,
              labelFor: edenAiModeLabel,
              iconFor: _modeIcon,
              onSelected: onModeChanged,
            ),
          ],
        ),
      );

  IconData _modeIcon(EdenAiMode value) => switch (value) {
        EdenAiMode.ask => Icons.chat_bubble_outline_rounded,
        EdenAiMode.study => Icons.menu_book_rounded,
        EdenAiMode.research => Icons.search_rounded,
        EdenAiMode.compare => Icons.compare_arrows_rounded,
      };
}

class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.selected,
    required this.values,
    required this.enabled,
    required this.labelFor,
    required this.iconFor,
    required this.onSelected,
  });

  final String label;
  final T selected;
  final List<T> values;
  final bool enabled;
  final String Function(T) labelFor;
  final IconData Function(T) iconFor;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final value in values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    avatar: Icon(iconFor(value), size: 17),
                    label: Text(labelFor(value)),
                    selected: value == selected,
                    onSelected: enabled
                        ? (isSelected) {
                            if (isSelected) onSelected(value);
                          }
                        : null,
                  ),
                ),
            ],
          ),
        ),
      );
}

String edenAiModeLabel(EdenAiMode mode) => switch (mode) {
      EdenAiMode.ask => 'Ask',
      EdenAiMode.study => 'Study',
      EdenAiMode.research => 'Research',
      EdenAiMode.compare => 'Compare',
    };
