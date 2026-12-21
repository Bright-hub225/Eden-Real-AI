import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../application/learning_book_download_controller.dart';
import '../data/downloaded_book_library_service.dart';
import '../data/learning_center_storage.dart';
import '../domain/downloaded_book.dart';
import 'learning_book_widgets.dart';

class DownloadedBookDetailsScreen extends ConsumerWidget {
  const DownloadedBookDetailsScreen({required this.bookId, super.key});

  final int bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(downloadedBookLibraryProvider);
    return library.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Loading downloaded book details',
        ),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: LearningSectionEmpty(
            message: 'Downloaded book details could not be loaded: $error',
            icon: Icons.error_outline,
          ),
        ),
      ),
      data: (entries) {
        DownloadedBookLibraryEntry? entry;
        for (final item in entries) {
          if (item.book.id == bookId) {
            entry = item;
            break;
          }
        }
        if (entry == null) {
          return const Center(
            child: LearningSectionEmpty(
              message: 'This book is not in the downloaded library.',
              icon: Icons.menu_book_outlined,
            ),
          );
        }
        return _DownloadedBookDetails(entry: entry);
      },
    );
  }
}

class _DownloadedBookDetails extends ConsumerWidget {
  const _DownloadedBookDetails({required this.entry});

  final DownloadedBookLibraryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = entry.book;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final available = entry.fileStatus == LearningBookFileStatus.available;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        EdenSpacing.xl,
        EdenSpacing.lg,
        EdenSpacing.xl,
        EdenSpacing.xxxl,
      ),
      children: [
        Row(
          children: [
            const LearningBackButton(),
            const SizedBox(width: EdenSpacing.sm),
            Expanded(
              child: Text(
                'Downloaded book details',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: EdenSpacing.xl),
        Center(
          child: SizedBox(
            width: 184,
            child: LearningBookCover(
              coverUrl: book.coverUrl,
              title: book.title,
              aspectRatio: 0.72,
            ),
          ),
        ),
        const SizedBox(height: EdenSpacing.xl),
        Text(
          book.title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: EdenSpacing.xs),
        Text(
          book.author,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: EdenSpacing.md),
        Center(
          child: Chip(
            avatar: Icon(
              available ? Icons.offline_pin : Icons.error_outline,
              color: available ? colors.primary : colors.error,
              size: 18,
            ),
            label: Text(_fileStatusLabel(entry.fileStatus)),
          ),
        ),
        if (entry.fileStatusMessage != null) ...[
          const SizedBox(height: EdenSpacing.sm),
          Text(
            entry.fileStatusMessage!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.error),
          ),
        ],
        const SizedBox(height: EdenSpacing.xl),
        _MetadataCard(
          entries: [
            if (book.publisher != null) ('Publisher', book.publisher!),
            if (book.categories.isNotEmpty)
              ('Category', book.categories.map((item) => item.name).join(', ')),
            if (book.language != null) ('Language', book.language!),
            if (book.pageCount != null) ('Pages', '${book.pageCount}'),
            if (book.edition != null) ('Edition', book.edition!),
            if (book.version != null) ('Version', book.version!),
            if (book.isbn != null) ('ISBN', book.isbn!),
            ('File format', 'PDF'),
            if (entry.actualFileSizeBytes != null)
              ('File size', _formatFileSize(entry.actualFileSizeBytes!)),
            (
              'Downloaded',
              MaterialLocalizations.of(context)
                  .formatMediumDate(book.downloadCompletedAt.toLocal()),
            ),
            (
              'Last opened',
              book.lastOpenedAt == null
                  ? 'Not opened yet'
                  : MaterialLocalizations.of(context)
                      .formatMediumDate(book.lastOpenedAt!.toLocal()),
            ),
            ('Times opened', '${book.openCount}'),
          ],
        ),
        if (book.description.isNotEmpty) ...[
          const SizedBox(height: EdenSpacing.xl),
          Text(
            'Description',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: EdenSpacing.sm),
          Text(
            book.description,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
          ),
        ],
        if (book.keywords.isNotEmpty) ...[
          const SizedBox(height: EdenSpacing.xl),
          Text(
            'Topics',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: EdenSpacing.sm),
          Wrap(
            spacing: EdenSpacing.sm,
            runSpacing: EdenSpacing.sm,
            children: book.keywords
                .map((keyword) => Chip(label: Text(keyword)))
                .toList(),
          ),
        ],
        const SizedBox(height: EdenSpacing.xxl),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: available
                ? () => _openBook(context, book)
                : null,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Open PDF in reader'),
          ),
        ),
        if (available) ...[
          const SizedBox(height: EdenSpacing.sm),
          OutlinedButton.icon(
            onPressed: () => _saveToDevice(context, ref, book),
            icon: const Icon(Icons.save_alt_outlined),
            label: const Text('Save PDF to device'),
          ),
        ],
        if (entry.fileStatus == LearningBookFileStatus.missing) ...[
          const SizedBox(height: EdenSpacing.sm),
          OutlinedButton.icon(
            onPressed: () => context.push('/learning-center/books/${book.id}'),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Find book to re-download'),
          ),
        ],
        const SizedBox(height: EdenSpacing.sm),
        OutlinedButton.icon(
          onPressed: () => _confirmAndRemove(context, ref, book),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Remove download'),
        ),
      ],
    );
  }

  void _openBook(BuildContext context, DownloadedBook book) {
    context.push('/learning-center/reader/${book.id}');
  }

  Future<void> _saveToDevice(
    BuildContext context,
    WidgetRef ref,
    DownloadedBook book,
  ) async {
    try {
      final saved = await ref
          .read(downloadedBookLibraryServiceProvider)
          .exportBookToDevice(book.id);
      if (saved && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF saved to the selected folder.')),
        );
      }
    } on LearningBookOpenException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } on LearningBookExportException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _confirmAndRemove(
    BuildContext context,
    WidgetRef ref,
    DownloadedBook book,
  ) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove downloaded book?'),
        content: const Text(
          'This permanently removes the local PDF copy and saved book details from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep book'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (shouldRemove == true && context.mounted) {
      final controller =
          ref.read(learningBookDownloadControllerProvider.notifier);
      try {
        await controller.removeDownload(book.id);
        if (!context.mounted) return;
        final failure =
            ref.read(learningBookDownloadControllerProvider)[book.id];
        if (failure?.status == LearningBookDownloadStatus.failed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(failure!.error ?? 'The download could not be removed.'),
            ),
          );
          return;
        }
        if (context.mounted) context.pop();
      } on StateError catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.message)),
          );
        }
      }
    }
  }
}

class _MetadataCard extends StatelessWidget {
  const _MetadataCard({required this.entries});

  final List<(String, String)> entries;

  @override
  Widget build(BuildContext context) => Card(
        child: Column(
          children: entries
              .map(
                (entry) => Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EdenSpacing.lg,
                    vertical: EdenSpacing.md,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 112,
                        child: Text(
                          entry.$1,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.$2,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        ),
      );
}

String _fileStatusLabel(LearningBookFileStatus status) => switch (status) {
      LearningBookFileStatus.available => 'Available offline',
      LearningBookFileStatus.missing => 'PDF missing',
      LearningBookFileStatus.invalid => 'PDF invalid or incomplete',
      LearningBookFileStatus.unsafe => 'PDF path unsafe',
    };

String _formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
