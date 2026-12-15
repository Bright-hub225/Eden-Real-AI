import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../application/learning_book_download_controller.dart';
import '../data/learning_catalog_api_client.dart';
import '../data/learning_catalog_repository.dart';
import '../domain/downloaded_book.dart';
import '../domain/learning_book.dart';
import 'learning_book_widgets.dart';

class LearningBookDetailsScreen extends ConsumerWidget {
  const LearningBookDetailsScreen({required this.bookId, super.key});

  final int bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(learningBookDetailsProvider(bookId));
    final downloadedState = ref.watch(downloadedBooksProvider);
    DownloadedBook? localBook;
    for (final item
        in downloadedState.valueOrNull ?? const <DownloadedBook>[]) {
      if (item.id == bookId) {
        localBook = item;
        break;
      }
    }
    final downloadState =
        ref.watch(learningBookDownloadControllerProvider)[bookId] ??
            const LearningBookDownloadState();
    return details.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Loading book details',
        ),
      ),
      error: (error, _) => _BookDetailsError(
        error: error,
        onRetry: () => ref.invalidate(learningBookDetailsProvider(bookId)),
      ),
      data: (result) => _BookDetailsContent(
        book: result.book,
        source: result.source,
        refreshedAt: result.refreshedAt,
        isStale: result.isStale,
        refreshError: result.refreshError?.message,
        localBook: localBook,
        downloadState: downloadState,
        onDownload: (book) => unawaited(
          ref.read(learningBookDownloadControllerProvider.notifier).download(
                book,
              ),
        ),
        onCancelDownload: () => ref
            .read(learningBookDownloadControllerProvider.notifier)
            .cancel(bookId),
        onRetryDownload: () => unawaited(
          ref
              .read(learningBookDownloadControllerProvider.notifier)
              .retry(bookId),
        ),
        onRemoveDownload: () => _confirmAndRemoveDownload(
          context,
          () => ref
              .read(learningBookDownloadControllerProvider.notifier)
              .removeDownload(bookId),
        ),
        onCategorySelected: (categorySlug) {
          ref.read(learningCatalogQueryProvider.notifier).state =
              LearningCatalogQuery(category: categorySlug);
          context.push('/learning-center/catalogue');
        },
        onRefresh: () => ref.invalidate(learningBookDetailsProvider(bookId)),
      ),
    );
  }
}

Future<void> _confirmAndRemoveDownload(
  BuildContext context,
  Future<void> Function() remove,
) async {
  final shouldRemove = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Remove downloaded book?'),
      content: const Text(
        'The local PDF and its saved details will be removed from this device.',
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
  if (shouldRemove == true && context.mounted) await remove();
}

class InvalidLearningBookRouteScreen extends StatelessWidget {
  const InvalidLearningBookRouteScreen({super.key});

  @override
  Widget build(BuildContext context) => const Center(
        child: LearningSectionEmpty(
          message: 'That book link is not valid.',
          icon: Icons.link_off_outlined,
        ),
      );
}

class _BookDetailsContent extends StatelessWidget {
  const _BookDetailsContent({
    required this.book,
    required this.source,
    required this.refreshedAt,
    required this.isStale,
    required this.downloadState,
    required this.onDownload,
    required this.onCancelDownload,
    required this.onRetryDownload,
    required this.onRemoveDownload,
    required this.onCategorySelected,
    required this.onRefresh,
    this.localBook,
    this.refreshError,
  });

  final LearningBook book;
  final LearningCatalogueSource source;
  final DateTime refreshedAt;
  final bool isStale;
  final DownloadedBook? localBook;
  final LearningBookDownloadState downloadState;
  final ValueChanged<LearningBook> onDownload;
  final VoidCallback onCancelDownload;
  final VoidCallback onRetryDownload;
  final VoidCallback onRemoveDownload;
  final String? refreshError;
  final ValueChanged<String> onCategorySelected;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasLocalPdf = localBook?.localFileAvailable == true;
    final hasSavedRecord = localBook != null;
    final isActive = downloadState.isActive;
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
                'Book details',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: EdenSpacing.md),
        LearningCatalogueStatus(
          source: source.name,
          refreshedAt: refreshedAt,
          isStale: isStale,
          refreshError: refreshError,
          onRefresh: onRefresh,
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
        if (book.featured) ...[
          const SizedBox(height: EdenSpacing.md),
          Center(
            child: Chip(
              avatar: Icon(Icons.star, color: colors.primary, size: 18),
              label: const Text('Featured resource'),
            ),
          ),
        ],
        const SizedBox(height: EdenSpacing.xl),
        _MetadataCard(
          entries: [
            if (book.publisher != null) ('Publisher', book.publisher!),
            if (book.language != null) ('Language', book.language!),
            if (book.pageCount != null) ('Pages', '${book.pageCount}'),
            if (book.edition != null) ('Edition', book.edition!),
            if (book.version != null) ('Version', book.version!),
            if (book.isbn != null) ('ISBN', book.isbn!),
            if (book.publicationDate != null)
              (
                'Published',
                MaterialLocalizations.of(context)
                    .formatMediumDate(book.publicationDate!.toLocal()),
              ),
            if (book.pdfFileSizeBytes != null ||
                localBook?.fileSizeBytes != null)
              (
                'File size',
                _formatFileSize(
                  book.pdfFileSizeBytes ?? localBook!.fileSizeBytes!,
                ),
              ),
            ('File format', 'PDF'),
          ],
        ),
        if (book.categories.isNotEmpty) ...[
          const SizedBox(height: EdenSpacing.xl),
          const LearningSectionHeading(title: 'Categories'),
          Wrap(
            spacing: EdenSpacing.sm,
            runSpacing: EdenSpacing.sm,
            children: book.categories
                .map(
                  (category) => ActionChip(
                    label: Text(category.name),
                    onPressed: () => onCategorySelected(category.slug),
                  ),
                )
                .toList(growable: false),
          ),
        ],
        if (book.shortDescription != null &&
            book.shortDescription != book.description) ...[
          const SizedBox(height: EdenSpacing.xl),
          Text(
            'About this book',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: EdenSpacing.sm),
          Text(
            book.shortDescription!,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
        ],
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
        const SizedBox(height: EdenSpacing.xxl),
        _DownloadAction(
          book: book,
          state: downloadState,
          hasLocalPdf: hasLocalPdf,
          hasSavedRecord: hasSavedRecord,
          onDownload: onDownload,
          onCancel: onCancelDownload,
          onRetry: onRetryDownload,
          onRemove: onRemoveDownload,
        ),
        if (hasSavedRecord && !hasLocalPdf) ...[
          const SizedBox(height: EdenSpacing.sm),
          LearningSectionEmpty(
            message:
                'The saved PDF is missing from this device. Download it again to restore offline access.',
            icon: Icons.error_outline,
          ),
        ],
        if (!isActive &&
            (downloadState.status == LearningBookDownloadStatus.failed ||
                downloadState.status == LearningBookDownloadStatus.cancelled) &&
            downloadState.error != null) ...[
          const SizedBox(height: EdenSpacing.sm),
          LearningSectionEmpty(
            message: downloadState.error!,
            icon: Icons.cloud_off_outlined,
          ),
        ],
        if (downloadState.status == LearningBookDownloadStatus.completed) ...[
          const SizedBox(height: EdenSpacing.sm),
          Text(
            downloadState.alreadyPresent
                ? 'This PDF is already saved on this device.'
                : 'PDF saved for offline access.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.primary,
            ),
          ),
        ],
      ],
    );
  }
}

class _DownloadAction extends StatelessWidget {
  const _DownloadAction({
    required this.book,
    required this.state,
    required this.hasLocalPdf,
    required this.hasSavedRecord,
    required this.onDownload,
    required this.onCancel,
    required this.onRetry,
    required this.onRemove,
  });

  final LearningBook book;
  final LearningBookDownloadState state;
  final bool hasLocalPdf;
  final bool hasSavedRecord;
  final ValueChanged<LearningBook> onDownload;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final active = state.isActive;
    final downloaded =
        hasLocalPdf || state.status == LearningBookDownloadStatus.completed;
    final failed = state.status == LearningBookDownloadStatus.failed ||
        state.status == LearningBookDownloadStatus.cancelled;
    final actionLabel = switch (state.status) {
      LearningBookDownloadStatus.waiting ||
      LearningBookDownloadStatus.downloading ||
      LearningBookDownloadStatus.retrying =>
        'Cancel download',
      LearningBookDownloadStatus.cancelling => 'Cancelling download…',
      LearningBookDownloadStatus.saving => 'Adding to your library…',
      LearningBookDownloadStatus.removing => 'Removing download…',
      _ when downloaded => 'Download complete',
      _ when failed => 'Retry download',
      _ when hasSavedRecord && !hasLocalPdf => 'Download again',
      _ => 'Download PDF',
    };
    final action = switch (state.status) {
      LearningBookDownloadStatus.cancelling ||
      LearningBookDownloadStatus.saving ||
      LearningBookDownloadStatus.removing =>
        null,
      LearningBookDownloadStatus.waiting ||
      LearningBookDownloadStatus.downloading =>
        onCancel,
      LearningBookDownloadStatus.retrying => onCancel,
      _ when downloaded => null,
      _ when failed => onRetry,
      _ => () => onDownload(book),
    };
    final activityLabel = switch (state.status) {
      LearningBookDownloadStatus.waiting => 'Preparing download',
      LearningBookDownloadStatus.retrying => 'Retrying download',
      LearningBookDownloadStatus.cancelling => 'Cancelling download',
      LearningBookDownloadStatus.saving => 'Saving to library',
      LearningBookDownloadStatus.removing => 'Removing download',
      _ => 'Downloading',
    };
    final bytesLabel = state.totalBytes == null
        ? '${_formatFileSize(state.receivedBytes)} downloaded'
        : '${_formatFileSize(state.receivedBytes)} of '
            '${_formatFileSize(state.totalBytes!)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: action,
            icon: Icon(
              downloaded
                  ? Icons.download_done
                  : state.status == LearningBookDownloadStatus.saving
                      ? Icons.save_outlined
                      : active
                          ? Icons.close
                          : failed
                              ? Icons.refresh
                              : Icons.download,
            ),
            label: Text(actionLabel),
          ),
        ),
        if (active) ...[
          const SizedBox(height: EdenSpacing.md),
          if (state.status == LearningBookDownloadStatus.downloading)
            LinearProgressIndicator(
              value: state.progress,
              semanticsLabel: 'Downloading ${book.title}',
            )
          else
            LinearProgressIndicator(
              semanticsLabel: switch (state.status) {
                LearningBookDownloadStatus.waiting => 'Preparing download',
                LearningBookDownloadStatus.retrying => 'Retrying download',
                LearningBookDownloadStatus.cancelling => 'Cancelling download',
                LearningBookDownloadStatus.saving => 'Saving to library',
                LearningBookDownloadStatus.removing => 'Removing download',
                _ => 'Downloading ${book.title}',
              },
            ),
          const SizedBox(height: EdenSpacing.xs),
          Text(
            '$activityLabel · $bytesLabel',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
        if (hasSavedRecord) ...[
          const SizedBox(height: EdenSpacing.sm),
          OutlinedButton.icon(
            onPressed: active ? null : onRemove,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove download'),
          ),
        ],
      ],
    );
  }
}

class _MetadataCard extends StatelessWidget {
  const _MetadataCard({required this.entries});

  final List<(String, String)> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: EdenSpacing.lg,
          vertical: EdenSpacing.sm,
        ),
        child: Column(
          children: entries
              .map(
                (entry) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: EdenSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 96,
                        child: Text(
                          entry.$1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.$2,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }
}

class _BookDetailsError extends StatelessWidget {
  const _BookDetailsError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LearningSectionEmpty(
                message: error is LearningCatalogException
                    ? (error as LearningCatalogException).message
                    : 'Book details are unavailable.',
                icon: Icons.menu_book_outlined,
              ),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
}

String _formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
