import 'package:flutter/widgets.dart';

class OriginalLanguageKeyboardController {
  OriginalLanguageKeyboardController(this.textController);

  final TextEditingController textController;

  void insert(String text) {
    final value = textController.value;
    final selection = _selection(value);
    final updatedText = value.text.replaceRange(
      selection.start,
      selection.end,
      text,
    );
    final cursor = selection.start + text.length;
    textController.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: cursor),
      composing: TextRange.empty,
    );
  }

  void backspace() {
    final value = textController.value;
    final selection = _selection(value);
    if (!selection.isCollapsed) {
      _replaceRange(value, selection.start, selection.end, '');
      return;
    }

    final cursor = selection.extentOffset;
    if (cursor == 0) return;

    var clusterStart = 0;
    var previousClusterStart = 0;
    var deleteStart = -1;
    var deleteEnd = -1;
    for (final cluster in value.text.characters) {
      final clusterEnd = clusterStart + cluster.length;
      if (cursor <= clusterEnd) {
        deleteStart = clusterStart;
        deleteEnd = clusterEnd;
        break;
      }
      previousClusterStart = clusterStart;
      clusterStart = clusterEnd;
    }

    if (deleteStart < 0) {
      deleteStart = previousClusterStart;
      deleteEnd = value.text.length;
    }
    _replaceRange(value, deleteStart, deleteEnd, '');
  }

  TextSelection _selection(TextEditingValue value) {
    final selection = value.selection;
    if (selection.isValid &&
        selection.start >= 0 &&
        selection.end <= value.text.length) {
      return selection;
    }
    return TextSelection.collapsed(offset: value.text.length);
  }

  void _replaceRange(
    TextEditingValue value,
    int start,
    int end,
    String replacement,
  ) {
    final updatedText = value.text.replaceRange(start, end, replacement);
    textController.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: start + replacement.length),
      composing: TextRange.empty,
    );
  }
}
