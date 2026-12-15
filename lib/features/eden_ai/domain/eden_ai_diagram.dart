import 'dart:convert';

import 'eden_ai_models.dart';

class EdenAiDiagramElement {
  const EdenAiDiagramElement({
    required this.label,
    required this.detail,
    required this.reference,
    required this.evidence,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.measurement,
  });

  final String label;
  final String detail;
  final String reference;
  final String evidence;
  final String? measurement;
  final double x;
  final double y;
  final double width;
  final double height;
}

class EdenAiDiagramSpec {
  const EdenAiDiagramSpec({
    required this.title,
    required this.references,
    required this.elements,
    required this.insufficientInformation,
  });

  final String title;
  final List<String> references;
  final List<EdenAiDiagramElement> elements;
  final bool insufficientInformation;

  static EdenAiDiagramSpec? tryParse(
    String response, {
    required List<EdenAiContextItem> context,
  }) {
    final payload = _decodePayload(response);
    if (payload == null) return null;
    final title = payload['title'];
    final rawReferences = payload['references'];
    final rawElements = payload['elements'];
    final sourceLabels = {
      for (final item in context)
        if (item.sourceType == EdenAiSourceType.scripture &&
            item.verified &&
            item.translation?.toUpperCase() == 'KJV' &&
            item.source.startsWith('local Bible database'))
          item.label.toLowerCase(): item.label,
    };
    if (title is! String ||
        title.trim().isEmpty ||
        title.length > 120 ||
        rawReferences is! List ||
        rawElements is! List ||
        rawElements.length > 12) {
      return null;
    }

    final references = <String>[];
    for (final value in rawReferences.take(8)) {
      if (value is! String) continue;
      final label = sourceLabels[value.trim().toLowerCase()];
      if (label != null && !references.contains(label)) references.add(label);
    }
    if (references.isEmpty) return null;
    final allowedReferences =
        references.map((value) => value.toLowerCase()).toSet();
    final elements = <EdenAiDiagramElement>[];
    for (final value in rawElements) {
      if (value is! Map<String, dynamic>) continue;
      final label = value['label'];
      final detail = value['detail'];
      final reference = value['reference'];
      final evidence = value['evidence'];
      final measurement = value['measurement'];
      final x = _finiteNumber(value['x']);
      final y = _finiteNumber(value['y']);
      final width = _finiteNumber(value['width']);
      final height = _finiteNumber(value['height']);
      if (label is! String ||
          label.trim().isEmpty ||
          label.length > 100 ||
          detail is! String ||
          detail.length > 240 ||
          reference is! String ||
          evidence is! String ||
          !const {'explicit', 'estimated', 'inferred'}.contains(evidence) ||
          (measurement != null &&
              (measurement is! String || measurement.length > 100)) ||
          x == null ||
          y == null ||
          width == null ||
          height == null ||
          x < 0 ||
          y < 0 ||
          width <= 0 ||
          height <= 0 ||
          x + width > 1 ||
          y + height > 1) {
        continue;
      }
      final referenceLabel = sourceLabels[reference.trim().toLowerCase()];
      if (referenceLabel == null ||
          !allowedReferences.contains(referenceLabel.toLowerCase())) {
        continue;
      }
      elements.add(EdenAiDiagramElement(
        label: label.trim(),
        detail: detail.trim(),
        reference: referenceLabel,
        evidence: evidence,
        measurement: measurement is String && measurement.trim().isNotEmpty
            ? measurement.trim()
            : null,
        x: x,
        y: y,
        width: width,
        height: height,
      ));
    }
    if (elements.isEmpty) return null;
    return EdenAiDiagramSpec(
      title: title.trim(),
      references: references,
      elements: elements,
      insufficientInformation: payload['insufficientInformation'] == true,
    );
  }

  static bool isDiagramPayload(String response) {
    final payload = _decodePayload(response);
    return payload?['title'] is String &&
        payload?['references'] is List &&
        payload?['elements'] is List;
  }

  static List<String> referenceLabels(String response) {
    final references = _decodePayload(response)?['references'];
    if (references is! List) return const [];
    return references
        .whereType<String>()
        .map((reference) => reference.trim())
        .where((reference) => reference.isNotEmpty)
        .take(8)
        .toList();
  }
}

Map<String, dynamic>? _decodePayload(String response) {
  final firstBrace = response.indexOf('{');
  final lastBrace = response.lastIndexOf('}');
  if (firstBrace < 0 ||
      lastBrace <= firstBrace ||
      lastBrace - firstBrace > 50000) {
    return null;
  }
  try {
    final decoded = jsonDecode(response.substring(firstBrace, lastBrace + 1));
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

double? _finiteNumber(Object? value) {
  if (value is! num) return null;
  final result = value.toDouble();
  return result.isFinite ? result : null;
}
