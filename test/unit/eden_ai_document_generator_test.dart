import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_document_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generates a valid DOCX package with the requested text', () {
    final bytes = generateEdenAiDocx(
      title: 'Field Notes',
      content: '# Findings\nThe river flooded.',
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    final document = archive.findFile('word/document.xml');

    expect(archive.findFile('[Content_Types].xml'), isNotNull);
    expect(document, isNotNull);
    expect(
      utf8.decode(document!.content as List<int>),
      contains('The river flooded.'),
    );
  });

  test('generates a PDF and a safe filename', () async {
    final bytes = await generateEdenAiPdf(
      title: 'Research notes',
      content: 'A readable document.',
    );

    expect(utf8.decode(bytes.take(5).toList()), '%PDF-');
    expect(
      safeEdenAiDocumentFileName('../../My Document!', 'pdf'),
      'my-document.pdf',
    );
  });
}
