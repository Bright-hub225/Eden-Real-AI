import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/painting.dart' as flutter;
import 'package:pdf/widgets.dart' as pw;

import 'eden_ai_pdf_text.dart';

Uint8List generateEdenAiDocx({
  required String title,
  required String content,
}) {
  final body = <String>[
    _paragraph(title, style: 'Title'),
    for (final line in content.split('\n')) _contentParagraph(line),
  ].join();
  final documentXml = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    $body
    <w:sectPr>
      <w:pgSz w:w="11906" w:h="16838"/>
      <w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134"/>
    </w:sectPr>
  </w:body>
</w:document>
''';
  final archive = Archive()
    ..addFile(_archiveFile(
      '[Content_Types].xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''',
    ))
    ..addFile(_archiveFile(
      '_rels/.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''',
    ))
    ..addFile(_archiveFile('word/document.xml', documentXml));
  final encoded = ZipEncoder().encode(archive);
  if (encoded == null) {
    throw StateError('The DOCX archive could not be encoded.');
  }
  return Uint8List.fromList(encoded);
}

Future<Uint8List> generateEdenAiPdf({
  required String title,
  required String content,
}) async {
  final document = pw.Document();
  final widgets = <pw.Widget>[];
  for (final widget in await edenAiPdfTextWidgets(
    title,
    fontSize: 22,
    bold: true,
    paragraph: false,
  )) {
    widgets.add(pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: widget,
    ));
  }
  for (final line in content.split('\n')) {
    if (line.trim().isEmpty) {
      widgets.add(pw.SizedBox(height: 8));
    } else {
      widgets.addAll(await _pdfParagraphWidgets(line));
    }
  }
  document.addPage(pw.MultiPage(
    margin: const pw.EdgeInsets.all(36),
    build: (context) => widgets,
  ));
  return document.save();
}

String safeEdenAiDocumentFileName(String title, String extension) {
  final slug = _unicodeFileSlug(title);
  final safeSlug = slug.isEmpty ? 'eden-ai-document' : slug;
  return '$safeSlug.$extension';
}

ArchiveFile _archiveFile(String name, String content) {
  final bytes = utf8.encode(content);
  return ArchiveFile(name, bytes.length, bytes);
}

String _paragraph(String text, {String? style}) {
  final isRtl = edenAiTextDirectionFor(text) == flutter.TextDirection.rtl;
  final paragraphProperties = [
    if (style != null) '<w:pStyle w:val="$style"/>',
    if (isRtl) '<w:bidi/>',
  ];
  final runProperties = isRtl ? '<w:rPr><w:rtl/></w:rPr>' : '';
  final styleXml = paragraphProperties.isEmpty
      ? ''
      : '<w:pPr>${paragraphProperties.join()}</w:pPr>';
  return '<w:p>$styleXml<w:r>$runProperties'
      '<w:t xml:space="preserve">${_escapeXml(text)}</w:t></w:r></w:p>';
}

String _contentParagraph(String line) {
  final heading = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(line);
  if (heading != null) {
    final style = 'Heading${heading.group(1)!.length}';
    return _paragraph(heading.group(2)!, style: style);
  }
  if (line.trim().isEmpty) return '<w:p/>';
  return _paragraph(line);
}

Future<List<pw.Widget>> _pdfParagraphWidgets(String line) async {
  final heading = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(line);
  if (heading != null) {
    final rendered = await edenAiPdfTextWidgets(
      heading.group(2)!,
      fontSize: (16 - heading.group(1)!.length).toDouble(),
      bold: true,
      paragraph: false,
    );
    return [
      for (var index = 0; index < rendered.length; index++)
        pw.Padding(
          padding: pw.EdgeInsets.only(
            top: index == 0 ? 10 : 0,
            bottom: index == rendered.length - 1 ? 4 : 0,
          ),
          child: rendered[index],
        ),
    ];
  }

  final bullet = RegExp(r'^[-*]\s+(.+)$').firstMatch(line);
  if (bullet != null) {
    return edenAiPdfTextWidgets('• ${bullet.group(1)!}');
  }
  return edenAiPdfTextWidgets(line);
}

String _unicodeFileSlug(String title) {
  final output = StringBuffer();
  var hasContent = false;
  var pendingSeparator = false;
  const forbiddenFilenameRunes = {
    0x22, // "
    0x2a, // *
    0x2f, // /
    0x3a, // :
    0x3c, // <
    0x3e, // >
    0x3f, // ?
    0x5c, // \
    0x7c, // |
  };

  for (final rune in title.toLowerCase().runes) {
    final character = String.fromCharCode(rune);
    final isAsciiAlphaNumeric =
        (rune >= 0x30 && rune <= 0x39) || (rune >= 0x61 && rune <= 0x7a);
    final isControl = rune <= 0x1f || (rune >= 0x7f && rune <= 0x9f);
    final isUnicodeWhitespace = character.trim().isEmpty;
    final canKeep = isAsciiAlphaNumeric ||
        (rune > 0x7e && !isControl && !isUnicodeWhitespace);

    if (canKeep && !forbiddenFilenameRunes.contains(rune)) {
      if (pendingSeparator && hasContent) output.write('-');
      output.write(character);
      hasContent = true;
      pendingSeparator = false;
    } else {
      pendingSeparator = true;
    }
  }
  return output.toString();
}

String _escapeXml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
