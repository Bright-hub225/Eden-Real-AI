import 'package:eden_bible/features/eden_ai/presentation/eden_ai_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('renders paired bold markdown markers as bold text', () {
    final span = edenAiMarkdownText(
      '**Hophni**\n**Available evidence:** Scripture details',
      const TextStyle(fontSize: 14),
    );

    expect(
      span.toPlainText(),
      'Hophni\nAvailable evidence: Scripture details',
    );
    expect(span.children![0].style!.fontWeight, FontWeight.bold);
    expect(span.children![2].style!.fontWeight, FontWeight.bold);
  });

  test('preserves unmatched bold markers literally', () {
    const text = 'An unfinished **bold marker';

    expect(
      edenAiMarkdownText(text, const TextStyle()).toPlainText(),
      text,
    );
  });

  test('renders Study headings as larger bold text', () {
    final span = edenAiMarkdownText(
      '## Immediate context\nPaul explains the verse.',
      const TextStyle(fontSize: 14),
    );

    expect(span.toPlainText(), 'Immediate context\nPaul explains the verse.');
    expect(span.children, isNotNull);
    expect(
      span.children!.first.style!.fontSize,
      17,
    );
  });
}
