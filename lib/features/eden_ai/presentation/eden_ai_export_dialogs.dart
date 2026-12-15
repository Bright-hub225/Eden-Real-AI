import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/eden_ai_diagram.dart';
import '../domain/eden_ai_document_generator.dart';
import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_pdf_text.dart';
import 'eden_ai_diagram_view.dart';
import 'eden_ai_markdown.dart';

class EdenAiDocumentDialog extends StatefulWidget {
  const EdenAiDocumentDialog({super.key, required this.content});

  final String content;

  @override
  State<EdenAiDocumentDialog> createState() => _EdenAiDocumentDialogState();
}

class _EdenAiDocumentDialogState extends State<EdenAiDocumentDialog> {
  final _titleController = TextEditingController(text: 'Eden AI Document');
  bool _isSaving = false;
  bool _isSaveSuccessful = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final textStyle =
        Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    return AlertDialog(
      title: const Text('Document preview'),
      content: SizedBox(
        width: size.width < 680 ? size.width - 48 : 600,
        height: (size.height * 0.62).clamp(240, 560),
        child: Column(
          children: [
            TextField(
              controller: _titleController,
              enabled: !_isSaving,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Document title',
                counterText: '',
              ),
            ),
            if (_isSaveSuccessful)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    const Text('Downloaded successfully.'),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText.rich(
                  edenAiMarkdownText(widget.content, textStyle),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        OutlinedButton.icon(
          onPressed: _isSaving ? null : () => _saveDocument('docx'),
          icon: const Icon(Icons.description_outlined),
          label: const Text('Download DOCX'),
        ),
        FilledButton.icon(
          onPressed: _isSaving ? null : () => _saveDocument('pdf'),
          icon: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Download PDF'),
        ),
      ],
    );
  }

  Future<void> _saveDocument(String extension) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _showMessage('Enter a title for the document.');
      return;
    }
    setState(() => _isSaving = true);
    try {
      final filename = safeEdenAiDocumentFileName(title, extension);
      final Uint8List bytes = extension == 'docx'
          ? generateEdenAiDocx(title: title, content: widget.content)
          : await generateEdenAiPdf(title: title, content: widget.content);
      final saved = await _saveBytes(
        dialogTitle: 'Save Eden AI document',
        filename: filename,
        extension: extension,
        bytes: bytes,
      );
      if (saved && mounted) {
        setState(() => _isSaveSuccessful = true);
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not create or save an Eden AI document.',
        name: 'eden.ai.document',
        error: error,
        stackTrace: stackTrace,
      );
      _showMessage(
          'Could not create or save the $extension document. Try again.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class EdenAiDiagramDialog extends StatefulWidget {
  const EdenAiDiagramDialog({
    super.key,
    required this.spec,
    required this.sources,
  });

  final EdenAiDiagramSpec spec;
  final List<EdenAiContextItem> sources;

  @override
  State<EdenAiDiagramDialog> createState() => _EdenAiDiagramDialogState();
}

class _EdenAiDiagramDialogState extends State<EdenAiDiagramDialog> {
  final _previewKey = GlobalKey();
  bool _isSaving = false;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final sources = [
      for (final reference in widget.spec.references)
        for (final source in widget.sources)
          if (source.label == reference) source,
    ];
    return AlertDialog(
      title: Text(widget.spec.title),
      content: SizedBox(
        width: size.width < 720 ? size.width - 48 : 640,
        height: (size.height * 0.68).clamp(260, 640),
        child: SingleChildScrollView(
          child: RepaintBoundary(
            key: _previewKey,
            child: Container(
              color: Theme.of(context).colorScheme.surface,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'The passage does not fully specify an exact layout. '
                    'This is a schematic visual reconstruction, not to scale '
                    'or a definitive historical/geographic map. Placement is '
                    'visual reconstruction unless the cited passage explicitly '
                    'describes it; estimates and inferences are labeled.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  EdenAiDiagramCanvas(spec: widget.spec, height: 360),
                  if (widget.spec.insufficientInformation) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'The passage does not provide enough information for an '
                      'exact measurement or layout.',
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text('KJV sources',
                      style: Theme.of(context).textTheme.titleSmall),
                  for (final source in sources) ...[
                    const SizedBox(height: 8),
                    Text(
                      source.label,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(source.content),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        OutlinedButton.icon(
          onPressed: _isSaving ? null : _savePng,
          icon: const Icon(Icons.image_outlined),
          label: const Text('Download PNG'),
        ),
        FilledButton.icon(
          onPressed: _isSaving ? null : _savePdf,
          icon: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Download PDF'),
        ),
      ],
    );
  }

  Future<Uint8List> _renderPng() async {
    await WidgetsBinding.instance.endOfFrame;
    final renderObject = _previewKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw StateError('The diagram preview is not ready to export.');
    }
    final image = await renderObject.toImage(pixelRatio: 2.5);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('The diagram image could not be encoded.');
      }
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _savePng() async {
    await _saveFile('png', _renderPng);
  }

  Future<void> _savePdf() async {
    await _saveFile('pdf', () async {
      final imageBytes = await _renderPng();
      final image = pw.MemoryImage(imageBytes);
      final pdf = pw.Document();
      final sources = [
        for (final reference in widget.spec.references)
          for (final source in widget.sources)
            if (source.label == reference) source,
      ];
      final pdfContent = <pw.Widget>[];

      Future<void> addText(
        String text, {
        double fontSize = 12,
        bool bold = false,
        bool paragraph = true,
      }) async {
        pdfContent.addAll(await edenAiPdfTextWidgets(
          text,
          fontSize: fontSize,
          bold: bold,
          paragraph: paragraph,
        ));
      }

      await addText(widget.spec.title,
          fontSize: 18, bold: true, paragraph: false);
      await addText(
        'The passage does not fully specify an exact layout. This is a '
        'schematic visual reconstruction, not to scale or a definitive '
        'historical/geographic map. Placement is visual reconstruction '
        'unless the cited passage explicitly describes it; estimates and '
        'inferences are labeled.',
      );
      pdfContent.add(pw.SizedBox(height: 12));
      pdfContent.add(pw.Center(
        child: pw.Image(image, fit: pw.BoxFit.contain, height: 420),
      ));
      pdfContent.add(pw.SizedBox(height: 12));
      if (widget.spec.insufficientInformation) {
        await addText(
          'The passage does not provide enough information for an '
          'exact measurement or layout.',
        );
      }
      await addText('KJV sources', fontSize: 14, bold: true, paragraph: false);
      for (final source in sources) {
        await addText('${source.label}\n${source.content}');
      }

      pdf.addPage(pw.MultiPage(
        margin: const pw.EdgeInsets.all(36),
        build: (context) => pdfContent,
      ));
      return Uint8List.fromList(await pdf.save());
    });
  }

  Future<void> _saveFile(
    String extension,
    Future<Uint8List> Function() createBytes,
  ) async {
    setState(() => _isSaving = true);
    try {
      final bytes = await createBytes();
      final saved = await _saveBytes(
        dialogTitle: 'Save Eden AI Bible diagram',
        filename: safeEdenAiDocumentFileName(widget.spec.title, extension),
        extension: extension,
        bytes: bytes,
      );
      if (saved) _showMessage('Diagram downloaded successfully.');
    } catch (error, stackTrace) {
      developer.log(
        'Could not create or save an Eden AI Bible diagram.',
        name: 'eden.ai.diagram',
        error: error,
        stackTrace: stackTrace,
      );
      _showMessage(
          'Could not create or save the $extension diagram. Try again.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

Future<bool> _saveBytes({
  required String dialogTitle,
  required String filename,
  required String extension,
  required Uint8List bytes,
}) async {
  final isDesktop =
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  final path = await FilePicker.platform.saveFile(
    dialogTitle: dialogTitle,
    fileName: filename,
    type: FileType.custom,
    allowedExtensions: [extension],
    bytes: isDesktop ? null : bytes,
  );
  if (path == null) return false;
  if (isDesktop) await File(path).writeAsBytes(bytes, flush: true);
  return true;
}
