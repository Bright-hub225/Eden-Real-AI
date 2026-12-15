import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../application/learning_book_download_controller.dart';
import '../data/downloaded_book_library_service.dart';
import '../data/learning_center_storage.dart';
import 'learning_book_widgets.dart';

enum DownloadedBookSort { title, downloadDate, lastOpened }

class DownloadedBooksScreen extends ConsumerStatefulWidget {
  const DownloadedBooksScreen({super.key});

  @override
  ConsumerState<DownloadedBooksScreen> createState() =>
      _DownloadedBooksScreenState();
}

class _DownloadedBooksScreenState extends ConsumerState<DownloadedBooksScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  DownloadedBookSort _sort = DownloadedBookSort.downloadDate;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(downloadedBookLibraryProvider);
    return library.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Loading downloaded library',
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
      data: (entries) => _buildLibrary(context, entries),
    );
  }

  Widget _buildLibrary(
    BuildContext context,
    List<DownloadedBookLibraryEntry> entries,
  ) {
    final visibleEntries = _filterAndSort(entries);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(downloadedBookLibraryProvider);
        await ref.read(downloadedBookLibraryProvider.future);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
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
                  'My downloaded books',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              IconButton(
                tooltip: 'Manage storage',
                onPressed: () => context.push('/learning-center/storage'),
                icon: const Icon(Icons.storage_outlined),
              ),
            ],
          ),
          const SizedBox(height: EdenSpacing.sm),
          Text(
            "Downloaded PDFs are stored in Eden Bible's private app storage, not necessarily in your device's Downloads folder. Your saved library does not depend on the catalogue being online.",
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: EdenSpacing.lg),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _search = value.trim()),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search downloaded books',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _search = '');
                      },
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
          const SizedBox(height: EdenSpacing.md),
          DropdownButtonFormField<DownloadedBookSort>(
            initialValue: _sort,
            decoration: const InputDecoration(labelText: 'Sort by'),
            items: const [
              DropdownMenuItem(
                value: DownloadedBookSort.downloadDate,
                child: Text('Download date (newest)'),
              ),
              DropdownMenuItem(
                value: DownloadedBookSort.title,
                child: Text('Title (A-Z)'),
              ),
              DropdownMenuItem(
                value: DownloadedBookSort.lastOpened,
                child: Text('Last opened (recent)'),
              ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _sort = value);
            },
          ),
          const SizedBox(height: EdenSpacing.xl),
          if (entries.isEmpty)
            const LearningSectionEmpty(
              message: 'No books have been downloaded to this device yet.',
              icon: Icons.download_for_offline_outlined,
            )
          else if (visibleEntries.isEmpty)
            const LearningSectionEmpty(
              message: 'No downloaded books match your search.',
              icon: Icons.search_off,
            )
          else
            ...visibleEntries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: EdenSpacing.md),
                child: _DownloadedBookCard(
                  entry: entry,
                  onDetails: () => context.push(
                    '/learning-center/downloads/${entry.book.id}',
                  ),
                  onOpen: () => _openBook(context, entry),
                  onRemove: () => _confirmAndRemove(context, entry),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<DownloadedBookLibraryEntry> _filterAndSort(
    List<DownloadedBookLibraryEntry> entries,
  ) {
    final query = _search.toLowerCase();
    final filtered = entries.where((entry) {
      if (query.isEmpty) return true;
      final book = entry.book;
      final searchable = [
        book.title,
        book.author,
        book.publisher ?? '',
        book.description,
        book.language ?? '',
        ...book.categories.map((category) => category.name),
        ...book.keywords,
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();

    switch (_sort) {
      case DownloadedBookSort.title:
        filtered.sort((a, b) =>
            a.book.title.toLowerCase().compareTo(b.book.title.toLowerCase()));
      case DownloadedBookSort.downloadDate:
        filtered.sort((a, b) =>
            b.book.downloadCompletedAt.compareTo(a.book.downloadCompletedAt));
      case DownloadedBookSort.lastOpened:
        filtered.sort((a, b) {
          final aOpened = a.book.lastOpenedAt;
          final bOpened = b.book.lastOpenedAt;
          if (aOpened == null) return bOpened == null ? 0 : 1;
          if (bOpened == null) return -1;
          return bOpened.compareTo(aOpened);
        });
    }
    return filtered;
  }

  Future<void> _openBook(
    BuildContext context,
    DownloadedBookLibraryEntry entry,
  ) async {
    try {
      await ref
          .read(downloadedBookLibraryServiceProvider)
          .openBook(entry.book.id);
      ref
        ..invalidate(downloadedBooksProvider)
        ..invalidate(downloadedBookLibraryProvider)
        ..invalidate(learningCenterStorageReportProvider);
    } on LearningBookOpenException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
      if (error.wasLaunched) {
        ref
          ..invalidate(downloadedBooksProvider)
          ..invalidate(downloadedBookLibraryProvider)
          ..invalidate(learningCenterStorageReportProvider);
      }
    }
  }

  Future<void> _confirmAndRemove(
    BuildContext context,
    DownloadedBookLibraryEntry entry,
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
    if (shouldRemove == true && context.mounted) {
      try {
        final controller =
            ref.read(learningBookDownloadControllerProvider.notifier);
        await controller.removeDownload(entry.book.id);
        if (!context.mounted) return;
        final failure =
            ref.read(learningBookDownloadControllerProvider)[entry.book.id];
        if (failure?.status == LearningBookDownloadStatus.failed &&
            context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(failure!.error ?? 'The download could not be removed.'),
            ),
          );
        }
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

class _DownloadedBookCard extends ConsumerWidget {
  const _DownloadedBookCard({
    required this.entry,
    required this.onDetails,
    required this.onOpen,
    required this.onRemove,
  });

  final DownloadedBookLibraryEntry entry;
  final VoidCallback onDetails;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = entry.book;
    final colors = Theme.of(context).colorScheme;
    final fileAvailable = entry.fileStatus == LearningBookFileStatus.available;
    final downloadState =
        ref.watch(learningBookDownloadControllerProvider)[book.id];
    final statusColor = switch (entry.fileStatus) {
      LearningBookFileStatus.available => colors.primary,
      LearningBookFileStatus.missing ||
      LearningBookFileStatus.invalid ||
      LearningBookFileStatus.unsafe =>
        colors.error,
    };
    final statusText = switch (entry.fileStatus) {
      LearningBookFileStatus.available => 'Available offline',
      LearningBookFileStatus.missing => 'PDF missing from this device',
      LearningBookFileStatus.invalid => 'PDF is invalid or incomplete',
      LearningBookFileStatus.unsafe => 'PDF path is unsafe',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EdenSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 82,
              child: LearningBookCover(
                coverUrl: book.coverUrl,
                title: book.title,
                aspectRatio: 0.72,
              ),
            ),
            const SizedBox(width: EdenSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: onDetails,
                    child: Text(
                      book.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  const SizedBox(height: EdenSpacing.xs),
                  Text(
                    book.author,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                  if (book.categories.isNotEmpty) ...[
                    const SizedBox(height: EdenSpacing.xs),
                    Text(
                      book.categories
                          .map((category) => category.name)
                          .join(', '),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                  const SizedBox(height: EdenSpacing.sm),
                  Text(
                    statusText,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: EdenSpacing.xs),
                  Text(
                    [
                      if (entry.actualFileSizeBytes != null)
                        _formatFileSize(entry.actualFileSizeBytes!),
                      'Downloaded ${MaterialLocalizations.of(context).formatMediumDate(book.downloadCompletedAt.toLocal())}',
                      if (book.lastOpenedAt != null)
                        'Last opened ${MaterialLocalizations.of(context).formatMediumDate(book.lastOpenedAt!.toLocal())}',
                      'Opened ${book.openCount} ${book.openCount == 1 ? 'time' : 'times'}',
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                  if (entry.fileStatusMessage != null &&
                      entry.fileStatus != LearningBookFileStatus.available) ...[
                    const SizedBox(height: EdenSpacing.xs),
                    Text(
                      entry.fileStatusMessage!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.error,
                          ),
                    ),
                  ],
                  const SizedBox(height: EdenSpacing.sm),
                  Wrap(
                    spacing: EdenSpacing.sm,
                    runSpacing: EdenSpacing.xs,
                    children: [
                      OutlinedButton.icon(
                        onPressed: fileAvailable ? onOpen : null,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Open PDF'),
                      ),
                      TextButton.icon(
                        onPressed: onDetails,
                        icon: const Icon(Icons.info_outline),
                        label: const Text('Details'),
                      ),
                      IconButton(
                        tooltip: 'Remove ${book.title} download',
                        onPressed:
                            downloadState?.isActive == true ? null : onRemove,
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
