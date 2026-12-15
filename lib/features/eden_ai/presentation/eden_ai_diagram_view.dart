import 'package:flutter/material.dart';

import '../domain/eden_ai_diagram.dart';
import '../domain/eden_ai_pdf_text.dart';

class EdenAiDiagramCard extends StatelessWidget {
  const EdenAiDiagramCard({
    super.key,
    required this.spec,
    required this.onOpen,
  });

  final EdenAiDiagramSpec spec;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(spec.title, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text(
          'The passage does not fully specify an exact layout. This is a '
          'schematic visual reconstruction, not to scale or a definitive '
          'historical/geographic map; estimates and inferences are labeled.',
        ),
        const SizedBox(height: 8),
        EdenAiDiagramCanvas(spec: spec, height: 230),
        if (spec.insufficientInformation) ...[
          const SizedBox(height: 8),
          const Text(
            'The passage does not provide enough information for an exact '
            'measurement or layout.',
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final reference in spec.references)
              Chip(
                avatar: const Icon(Icons.menu_book_rounded, size: 16),
                label: Text(reference),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.open_in_full_rounded),
            label: const Text('Open diagram and export'),
          ),
        ),
      ],
    );
  }
}

class EdenAiDiagramCanvas extends StatelessWidget {
  const EdenAiDiagramCanvas({
    super.key,
    required this.spec,
    required this.height,
  });

  final EdenAiDiagramSpec spec;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: EdenAiDiagramPainter(
          spec: spec,
          background: colors.surface,
          fill: colors.primaryContainer,
          border: colors.primary,
          textColor: colors.onSurface,
        ),
      ),
    );
  }
}

class EdenAiDiagramPainter extends CustomPainter {
  const EdenAiDiagramPainter({
    required this.spec,
    required this.background,
    required this.fill,
    required this.border,
    required this.textColor,
  });

  final EdenAiDiagramSpec spec;
  final Color background;
  final Color fill;
  final Color border;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final inner = Rect.fromLTWH(
      1,
      1,
      size.width - 2,
      size.height - 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, const Radius.circular(12)),
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final padding = 12.0;
    final drawingWidth = size.width - padding * 2;
    final drawingHeight = size.height - padding * 2;
    for (final element in spec.elements) {
      final rect = Rect.fromLTWH(
        padding + drawingWidth * element.x,
        padding + drawingHeight * element.y,
        drawingWidth * element.width,
        drawingHeight * element.height,
      );
      final card = RRect.fromRectAndRadius(rect, const Radius.circular(7));
      canvas.drawRRect(card, Paint()..color = fill);
      canvas.drawRRect(
        card,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );

      final measurement = element.measurement == null
          ? ''
          : '\n${_measurementLabel(element)} ${element.measurement}';
      final evidenceLabel = switch (element.evidence) {
        'explicit' => 'Stated in passage',
        'estimated' => 'Estimated',
        _ => 'Inferred reconstruction',
      };
      final painter = TextPainter(
        text: TextSpan(
          style: TextStyle(color: textColor, fontSize: 11),
          children: [
            TextSpan(
              text: '${element.label}\n',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: '${element.detail}\n'),
            TextSpan(
              text: '$evidenceLabel$measurement\n${element.reference}',
              style: const TextStyle(fontSize: 9),
            ),
          ],
        ),
        textDirection: edenAiTextDirectionFor(
          '${element.label}\n${element.detail}\n$evidenceLabel\n'
          '${element.measurement ?? ''}\n${element.reference}',
        ),
        maxLines: 7,
        ellipsis: '…',
      )..layout(
          maxWidth: (rect.width - 12).clamp(20.0, size.width).toDouble(),
        );
      canvas
        ..save()
        ..clipRect(rect.deflate(2));
      painter.paint(canvas, Offset(rect.left + 6, rect.top + 6));
      canvas.restore();
    }
  }

  String _measurementLabel(EdenAiDiagramElement element) {
    if (element.evidence == 'estimated') return 'Estimated:';
    if (element.evidence == 'inferred') return 'Inferred:';
    return 'Measurement:';
  }

  @override
  bool shouldRepaint(covariant EdenAiDiagramPainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.background != background ||
      oldDelegate.fill != fill ||
      oldDelegate.border != border ||
      oldDelegate.textColor != textColor;
}
