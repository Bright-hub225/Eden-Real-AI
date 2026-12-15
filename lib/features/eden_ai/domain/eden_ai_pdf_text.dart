import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;

const double _pdfMargin = 36;
const double _rasterScale = 2.5;
const int _maxRunesPerRaster = 700;

double get edenAiPdfContentWidth =>
    pdf.PdfPageFormat.a4.width - (_pdfMargin * 2);

/// Uses Flutter's text engine when the PDF package's built-in fonts would not
/// cover the text. Flutter supplies platform font fallback and script shaping;
/// the resulting image keeps that rendering when embedded in the PDF.
Future<List<pw.Widget>> edenAiPdfTextWidgets(
  String text, {
  double fontSize = 12,
  bool bold = false,
  bool paragraph = true,
  double width = 0,
}) async {
  final resolvedWidth = width > 0 ? width : edenAiPdfContentWidth;
  final style = pw.TextStyle(
    fontSize: fontSize,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
  );

  if (!_requiresPlatformTextRendering(text)) {
    return [
      paragraph
          ? pw.Paragraph(text: text, style: style)
          : pw.Text(text, style: style),
    ];
  }

  final widgets = <pw.Widget>[];
  for (final chunk in _runeChunks(text, _maxRunesPerRaster)) {
    final rendered = await _renderText(chunk, fontSize, bold, resolvedWidth);
    widgets.add(pw.Image(
      pw.MemoryImage(rendered.bytes),
      width: resolvedWidth,
      height: rendered.height / _rasterScale,
    ));
  }
  return widgets;
}

TextDirection edenAiTextDirectionFor(String text) {
  for (final rune in text.runes) {
    if (_isRightToLeftRune(rune)) return TextDirection.rtl;
    if (_unicodeLetterOrNumber.hasMatch(String.fromCharCode(rune))) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.ltr;
}

bool _requiresPlatformTextRendering(String text) =>
    text.runes.any((rune) => rune > 0x7e);

final RegExp _unicodeLetterOrNumber = RegExp(r'[\p{L}\p{N}]', unicode: true);

bool _isRightToLeftRune(int rune) =>
    (rune >= 0x0590 && rune <= 0x08ff) ||
    (rune >= 0xfb1d && rune <= 0xfdff) ||
    (rune >= 0xfe70 && rune <= 0xfeff) ||
    (rune >= 0x10800 && rune <= 0x10fff) ||
    (rune >= 0x1e800 && rune <= 0x1eeff);

Iterable<String> _runeChunks(String text, int maxRunes) sync* {
  final runes = text.runes.toList(growable: false);
  for (var offset = 0; offset < runes.length; offset += maxRunes) {
    final end = (offset + maxRunes).clamp(0, runes.length).toInt();
    yield String.fromCharCodes(runes.sublist(offset, end));
  }
}

Future<_RenderedText> _renderText(
  String text,
  double fontSize,
  bool bold,
  double width,
) async {
  final pixelWidth = (width * _rasterScale).ceil();
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: const ui.Color(0xff111111),
        fontSize: fontSize * _rasterScale,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      ),
    ),
    textAlign: TextAlign.start,
    textDirection: edenAiTextDirectionFor(text),
    textWidthBasis: TextWidthBasis.parent,
  )..layout(maxWidth: pixelWidth.toDouble());

  final pixelHeight = (painter.height.ceil() + 4).clamp(1, 10000).toInt();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, pixelWidth.toDouble(), pixelHeight.toDouble()),
  );
  painter.paint(canvas, const ui.Offset(0, 2));
  final picture = recorder.endRecording();
  final image = await picture.toImage(pixelWidth, pixelHeight);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('Unicode PDF text could not be encoded.');
    }
    return _RenderedText(data.buffer.asUint8List(), pixelHeight.toDouble());
  } finally {
    image.dispose();
    picture.dispose();
  }
}

class _RenderedText {
  const _RenderedText(this.bytes, this.height);

  final Uint8List bytes;
  final double height;
}
