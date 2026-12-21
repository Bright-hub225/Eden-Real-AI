import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';

import '../../../app/providers/learning_center_providers.dart';
import '../data/downloaded_book_library_service.dart';
import '../domain/downloaded_book.dart';

class DownloadedBookPdfReaderScreen extends ConsumerStatefulWidget {
  const DownloadedBookPdfReaderScreen({required this.bookId, super.key});

  final int bookId;

  @override
  ConsumerState<DownloadedBookPdfReaderScreen> createState() =>
      _DownloadedBookPdfReaderScreenState();
}

class _DownloadedBookPdfReaderScreenState
    extends ConsumerState<DownloadedBookPdfReaderScreen> {
  late Future<DownloadedBook> _bookFuture;
  PdfControllerPinch? _controller;
  String? _documentError;

  @override
  void initState() {
    super.initState();
    _bookFuture = _loadBook();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<DownloadedBook> _loadBook() async {
    final book = await ref
        .read(downloadedBookLibraryServiceProvider)
        .prepareBookForReading(widget.bookId);
    if (!mounted) return book;
    ref
      ..invalidate(downloadedBooksProvider)
      ..invalidate(downloadedBookLibraryProvider)
      ..invalidate(learningCenterStorageReportProvider);
    _controller?.dispose();
    _controller = PdfControllerPinch(
      document: PdfDocument.openFile(book.localPdfPath),
    );
    return book;
  }

  void _retry() {
    setState(() {
      _documentError = null;
      _controller?.dispose();
      _controller = null;
      _bookFuture = _loadBook();
    });
  }

  void _onDocumentError(Object error) {
    if (!mounted) return;
    setState(() => _documentError = error.toString());
  }

  Future<void> _saveToDevice(DownloadedBook book) async {
    try {
      final saved = await ref
          .read(downloadedBookLibraryServiceProvider)
          .exportBookToDevice(book.id);
      if (saved && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF saved to the selected folder.')),
        );
      }
    } on LearningBookOpenException catch (error) {
      _showSaveError(error.message);
    } on LearningBookExportException catch (error) {
      _showSaveError(error.message);
    }
  }

  void _showSaveError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<DownloadedBook>(
        future: _bookFuture,
        builder: (context, snapshot) {
          final book = snapshot.data;
          return Scaffold(
            appBar: AppBar(
              title: Text(book?.title ?? 'PDF reader'),
              actions: [
                if (book != null)
                  IconButton(
                    tooltip: 'Save PDF to device',
                    onPressed: () => _saveToDevice(book),
                    icon: const Icon(Icons.save_alt_outlined),
                  ),
              ],
            ),
            body: _buildBody(snapshot),
          );
        },
      );

  Widget _buildBody(AsyncSnapshot<DownloadedBook> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Opening downloaded PDF',
        ),
      );
    }
    if (snapshot.hasError) {
      return _ReaderMessage(
        message: snapshot.error.toString(),
        onRetry: _retry,
      );
    }
    if (_documentError case final error?) {
      return _ReaderMessage(
        message: 'This PDF could not be opened: $error',
        onRetry: _retry,
      );
    }

    final controller = _controller;
    if (controller == null) {
      return _ReaderMessage(
        message: 'The PDF reader could not be initialized.',
        onRetry: _retry,
      );
    }
    return PdfViewPinch(
      controller: controller,
      onDocumentError: _onDocumentError,
    );
  }
}

class _ReaderMessage extends StatelessWidget {
  const _ReaderMessage({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.picture_as_pdf_outlined, size: 40),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
}
