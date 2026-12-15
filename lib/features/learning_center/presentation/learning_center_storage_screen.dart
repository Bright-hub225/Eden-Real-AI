import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sqflite/sqflite.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../application/learning_book_download_controller.dart';
import '../data/downloaded_book_library_service.dart';
import '../data/learning_center_storage.dart';
import 'learning_book_widgets.dart';

class LearningCenterStorageScreen extends ConsumerWidget {
  const LearningCenterStorageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(learningCenterStorageReportProvider);
    return report.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Checking Learning Center storage',
        ),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: LearningSectionEmpty(
            message: 'Storage information could not be loaded: $error',
            icon: Icons.error_outline,
          ),
        ),
      ),
      data: (storageReport) => _StorageContent(report: storageReport),
    );
  }
}

class _StorageContent extends ConsumerWidget {
  const _StorageContent({required this.report});

  final LearningCenterStorageReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(learningCenterStorageReportProvider);
        await ref.read(learningCenterStorageReportProvider.future);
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
                  'Storage management',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh storage information',
                onPressed: () {
                  ref.invalidate(learningCenterStorageReportProvider);
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: EdenSpacing.sm),
          Text(
            "Downloaded PDFs are stored in Eden Bible's private app storage and may not appear in your device's Downloads folder. Removing a book permanently deletes its local PDF copy.",
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: EdenSpacing.xl),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(EdenSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StorageSummaryRow(
                    label: 'Downloaded book records',
                    value: '${report.totalBookCount}',
                  ),
                  const SizedBox(height: EdenSpacing.md),
                  _StorageSummaryRow(
                    label: 'Storage used by saved book files',
                    value: _formatFileSize(report.downloadedBytes),
                  ),
                  if (report.untrackedPdfBytes > 0) ...[
                    const SizedBox(height: EdenSpacing.md),
                    _StorageSummaryRow(
                      label: 'Untracked PDF files',
                      value:
                          '${_formatFileSize(report.untrackedPdfBytes)} · ${report.untrackedFiles.where((file) => !file.isPartial).length}',
                      valueColor: colors.error,
                    ),
                  ],
                  if (report.missingFileCount > 0 ||
                      report.invalidFileCount > 0 ||
                      report.unsafeFileCount > 0) ...[
                    const SizedBox(height: EdenSpacing.md),
                    _StorageSummaryRow(
                      label: 'Missing files',
                      value: '${report.missingFileCount}',
                      valueColor:
                          report.missingFileCount > 0 ? colors.error : null,
                    ),
                    const SizedBox(height: EdenSpacing.sm),
                    _StorageSummaryRow(
                      label: 'Invalid or incomplete files',
                      value:
                          '${report.invalidFileCount + report.unsafeFileCount}',
                      valueColor: colors.error,
                    ),
                  ],
                  if (report.partialFileCount > 0) ...[
                    const SizedBox(height: EdenSpacing.md),
                    _StorageSummaryRow(
                      label: 'Interrupted temporary files',
                      value: '${report.partialFileCount}',
                      valueColor: colors.error,
                    ),
                  ],
                  const SizedBox(height: EdenSpacing.md),
                  Text(
                    'Available device storage is not reported because this app cannot currently measure it reliably.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: EdenSpacing.xl),
          const LearningSectionHeading(title: 'Downloaded book files'),
          const SizedBox(height: EdenSpacing.md),
          if (report.books.isEmpty)
            const LearningSectionEmpty(
              message: 'There are no downloaded books on this device.',
              icon: Icons.storage_outlined,
            )
          else
            ...report.books.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: EdenSpacing.md),
                child: _StorageBookCard(
                  entry: entry,
                  onDetails: () => context.push(
                    '/learning-center/downloads/${entry.book.id}',
                  ),
                  onRemove: () => _confirmAndRemove(context, ref, entry),
                ),
              ),
            ),
          if (report.untrackedFiles.isNotEmpty) ...[
            const SizedBox(height: EdenSpacing.xl),
            const LearningSectionHeading(title: 'Untracked local files'),
            const SizedBox(height: EdenSpacing.xs),
            Text(
              'These files do not have downloaded-book metadata and will not be opened as library books.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: EdenSpacing.sm),
            ...report.untrackedFiles.map(
              (file) => ListTile(
                leading: Icon(
                  file.isPartial
                      ? Icons.hourglass_bottom
                      : Icons.insert_drive_file_outlined,
                  color: colors.error,
                ),
                title: Text(
                  file.isPartial
                      ? 'Interrupted temporary download'
                      : 'Untracked PDF',
                ),
                subtitle: Text(_formatFileSize(file.fileSizeBytes)),
              ),
            ),
          ],
          if (report.totalBookCount > 0) ...[
            const SizedBox(height: EdenSpacing.xxl),
            OutlinedButton.icon(
              onPressed: () => _confirmAndRemoveAll(context, ref),
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Delete all downloaded books'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmAndRemove(
    BuildContext context,
    WidgetRef ref,
    DownloadedBookLibraryEntry entry,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete downloaded book?'),
        content: Text(
          'This permanently removes the local PDF copy of “${entry.book.title}” and its saved details from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep book'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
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
            messenger.mounted) {
          _showMessage(
            messenger,
            failure!.error ?? 'The downloaded book could not be removed.',
          );
        }
      } on StateError catch (error) {
        if (messenger.mounted) _showMessage(messenger, error.message);
      }
    }
  }

  Future<void> _confirmAndRemoveAll(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all downloaded books?'),
        content: const Text(
          'This permanently deletes every downloaded PDF and its saved book details from this device. This cannot be undone. The catalogue and online copies are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (shouldRemove != true || !context.mounted) return;

    try {
      await ref
          .read(learningBookDownloadControllerProvider.notifier)
          .removeAllDownloads();
      if (!context.mounted) return;
    } on DownloadedBooksRemovalException catch (error) {
      if (messenger.mounted) _showMessage(messenger, error.message);
    } on StateError catch (error) {
      if (messenger.mounted) _showMessage(messenger, error.message);
    } on DatabaseException catch (error) {
      if (messenger.mounted) {
        _showMessage(
          messenger,
          'Downloaded book details could not be removed: $error',
        );
      }
    } on FileSystemException catch (error) {
      if (messenger.mounted) {
        _showMessage(
          messenger,
          'Downloaded files could not be removed: ${error.message}',
        );
      }
    } on ArgumentError catch (error) {
      if (messenger.mounted) {
        _showMessage(
            messenger, 'A saved PDF path is invalid: ${error.message}');
      }
    } on FormatException catch (error) {
      if (messenger.mounted) {
        _showMessage(
          messenger,
          'Downloaded book details are malformed: ${error.message}',
        );
      }
    }
  }

  void _showMessage(ScaffoldMessengerState messenger, String message) {
    messenger.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _StorageBookCard extends StatelessWidget {
  const _StorageBookCard({
    required this.entry,
    required this.onDetails,
    required this.onRemove,
  });

  final DownloadedBookLibraryEntry entry;
  final VoidCallback onDetails;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final book = entry.book;
    final colors = Theme.of(context).colorScheme;
    final available = entry.fileStatus == LearningBookFileStatus.available;
    return Card(
      child: ListTile(
        leading: Icon(
          available ? Icons.picture_as_pdf_outlined : Icons.error_outline,
          color: available ? colors.primary : colors.error,
        ),
        title: Text(book.title),
        subtitle: Text(
          '${_fileStatusLabel(entry.fileStatus)} · '
          '${entry.actualFileSizeBytes == null ? 'Size unavailable' : _formatFileSize(entry.actualFileSizeBytes!)}',
        ),
        isThreeLine: entry.fileStatusMessage != null,
        trailing: PopupMenuButton<String>(
          tooltip: 'Manage ${book.title}',
          onSelected: (value) {
            if (value == 'details') onDetails();
            if (value == 'delete') onRemove();
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'details', child: Text('Review details')),
            PopupMenuItem(value: 'delete', child: Text('Delete download')),
          ],
        ),
        onTap: onDetails,
      ),
    );
  }
}

class _StorageSummaryRow extends StatelessWidget {
  const _StorageSummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: valueColor,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      );
}

String _fileStatusLabel(LearningBookFileStatus status) => switch (status) {
      LearningBookFileStatus.available => 'Available offline',
      LearningBookFileStatus.missing => 'File missing',
      LearningBookFileStatus.invalid => 'Invalid or incomplete',
      LearningBookFileStatus.unsafe => 'Unsafe file path',
    };

String _formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
