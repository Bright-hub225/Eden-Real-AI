import 'package:flutter/material.dart';

TextSpan edenAiMarkdownText(String text, TextStyle baseStyle) {
  final spans = <TextSpan>[];
  final lines = text.split('\n');
  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    var line = lines[lineIndex];
    TextStyle lineStyle = baseStyle;
    final heading = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(line);
    if (heading != null) {
      final level = heading.group(1)!.length;
      line = heading.group(2) ?? '';
      lineStyle = baseStyle.copyWith(
        fontSize: baseStyle.fontSize == null
            ? null
            : baseStyle.fontSize! +
                (level == 1
                    ? 4
                    : level == 2
                        ? 3
                        : 2),
        fontWeight: FontWeight.w800,
      );
    }

    var offset = 0;
    final matches = RegExp(r'\*\*(.+?)\*\*', dotAll: true).allMatches(line);
    for (final match in matches) {
      if (match.start > offset) {
        spans.add(TextSpan(
          text: line.substring(offset, match.start),
          style: lineStyle,
        ));
      }
      spans.add(TextSpan(
        text: match.group(1),
        style: lineStyle.copyWith(fontWeight: FontWeight.bold),
      ));
      offset = match.end;
    }
    if (offset < line.length) {
      spans.add(TextSpan(text: line.substring(offset), style: lineStyle));
    }
    if (lineIndex + 1 < lines.length) {
      spans.add(TextSpan(text: '\n', style: lineStyle));
    }
  }

  return TextSpan(style: baseStyle, children: spans);
}
