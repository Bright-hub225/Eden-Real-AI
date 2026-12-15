import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../data/downloaded_book_repository.dart';
import '../data/learning_book_download_service.dart';
import '../data/learning_center_storage.dart';
import '../domain/downloaded_book.dart';
import '../domain/learning_book.dart';

enum LearningBookDownloadStatus {
  notDownloaded,
  waiting,
  downloading,
  retrying,
  cancelling,
  saving,
  completed,
  failed,
  cancelled,
  removing,
}

class LearningBookDownloadState {
  const LearningBookDownloadState({
    this.status = LearningBookDownloadStatus.notDownloaded,
    this.receivedBytes = 0,
    this.totalBytes,
    this.error,
    this.alreadyPresent = false,
  });

  final LearningBookDownloadStatus status;
  final int receivedBytes;
  final int? totalBytes;
  final String? error;
  final bool alreadyPresent;

  double? get progress {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0, 1).toDouble();
  }

  bool get isActive =>
      status == LearningBookDownloadStatus.waiting ||
      status == LearningBookDownloadStatus.downloading ||
      status == LearningBookDownloadStatus.retrying ||
      status == LearningBookDownloadStatus.cancelling ||
      status == LearningBookDownloadStatus.saving ||
      status == LearningBookDownloadStatus.removing;
}

class DownloadedBooksRemovalException implements Exception {
  const DownloadedBooksRemovalException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LearningBookDownloadController
    extends StateNotifier<Map<int, LearningBookDownloadState>> {
  LearningBookDownloadController({
    required LearningBookDownloadService downloadService,
    required DownloadedBookRepository downloadedBookRepository,
    required LearningCenterStorage storage,
    required void Function() onLibraryChanged,
    DateTime Function()? clock,
  })  : _downloadService = downloadService,
        _downloadedBookRepository = downloadedBookRepository,
        _storage = storage,
        _onLibraryChanged = onLibraryChanged,
        _clock = clock ?? DateTime.now,
        super(const {});

  final LearningBookDownloadService _downloadService;
  final DownloadedBookRepository _downloadedBookRepository;
  final LearningCenterStorage _storage;
  final void Function() _onLibraryChanged;
  final DateTime Function() _clock;
  final Map<int, LearningBook> _books = {};
  bool _disposed = false;

  Future<void> download(LearningBook book) async {
    final current = state[book.id];
    if (current?.isActive == true) return;
    _books[book.id] = book;
    final isRetry = current?.status == LearningBookDownloadStatus.failed ||
        current?.status == LearningBookDownloadStatus.cancelled;
    _set(
      book.id,
      LearningBookDownloadState(
        status: isRetry
            ? LearningBookDownloadStatus.retrying
            : LearningBookDownloadStatus.waiting,
      ),
    );

    try {
      var lastProgressUpdate = DateTime.fromMillisecondsSinceEpoch(0);
      final result = await _downloadService.download(
        book,
        onProgress: (progress) {
          final now = DateTime.now();
          if (progress.totalBytes == null ||
              progress.receivedBytes < progress.totalBytes!) {
            if (now.difference(lastProgressUpdate) <
                const Duration(milliseconds: 100)) {
              return;
            }
          }
          lastProgressUpdate = now;
          _set(
            book.id,
            LearningBookDownloadState(
              status: LearningBookDownloadStatus.downloading,
              receivedBytes: progress.receivedBytes,
              totalBytes: progress.totalBytes,
            ),
          );
        },
      );
      _set(
        book.id,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.saving,
          receivedBytes: result.fileSizeBytes,
          totalBytes: result.fileSizeBytes,
        ),
      );

      try {
        final previous = await _downloadedBookRepository.find(book.id);
        final completedAt =
            result.alreadyPresent && previous?.localPdfPath == result.localPath
                ? previous!.downloadCompletedAt
                : _clock().toUtc();
        final downloadedBook = _withExistingHistory(
          DownloadedBook.fromLearningBook(
            book: book,
            localPdfPath: result.localPath,
            downloadCompletedAt: completedAt,
            fileSizeBytes: result.fileSizeBytes,
            sha256: result.sha256,
          ),
          previous,
        );
        await _downloadedBookRepository.save(downloadedBook);
      } on DatabaseException catch (error) {
        await _showMetadataFailure(book.id, result, error.toString());
        return;
      } on FileSystemException catch (error) {
        await _showMetadataFailure(book.id, result, error.message);
        return;
      } on FormatException catch (error) {
        await _showMetadataFailure(book.id, result, error.message);
        return;
      }

      _notifyLibraryChanged();
      _set(
        book.id,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.completed,
          receivedBytes: result.fileSizeBytes,
          totalBytes: result.fileSizeBytes,
          alreadyPresent: result.alreadyPresent,
        ),
      );
    } on LearningPdfDownloadException catch (error) {
      final status = error.type == LearningPdfDownloadErrorType.cancelled
          ? LearningBookDownloadStatus.cancelled
          : LearningBookDownloadStatus.failed;
      _set(
        book.id,
        LearningBookDownloadState(
          status: status,
          error: error.message,
        ),
      );
    } on FileSystemException catch (error) {
      _set(
        book.id,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.failed,
          error: 'The downloaded PDF could not be added to your library: '
              '${error.message}',
        ),
      );
      _notifyLibraryChanged();
    } on DatabaseException catch (error) {
      _set(
        book.id,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.failed,
          error: 'The downloaded PDF could not be added to your library: '
              '${error.toString()}',
        ),
      );
      _notifyLibraryChanged();
    }
  }

  Future<void> retry(int bookId) async {
    final book = _books[bookId];
    if (book == null) {
      throw StateError('Book $bookId is not available for retry.');
    }
    return download(book);
  }

  bool cancel(int bookId) {
    final current = state[bookId];
    if (current?.isActive != true || !_downloadService.cancel(bookId)) {
      return false;
    }
    _set(
      bookId,
      LearningBookDownloadState(
        status: LearningBookDownloadStatus.cancelling,
        receivedBytes: current!.receivedBytes,
        totalBytes: current.totalBytes,
      ),
    );
    return true;
  }

  Future<void> removeDownload(int bookId) async {
    final current = state[bookId];
    if (current?.isActive == true) {
      throw StateError('Cancel the active download before removing it.');
    }
    _set(
      bookId,
      const LearningBookDownloadState(
        status: LearningBookDownloadStatus.removing,
      ),
    );
    try {
      final book = await _downloadedBookRepository.find(bookId);
      if (book != null) {
        await _storage.deleteFileIfExists(book.localPdfPath);
        await _downloadedBookRepository.delete(bookId);
      }
      _notifyLibraryChanged();
      if (!_disposed) state = Map.unmodifiable({...state}..remove(bookId));
    } on FileSystemException catch (error) {
      _set(
        bookId,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.failed,
          error: 'The saved PDF could not be removed: ${error.message}',
        ),
      );
      _notifyLibraryChanged();
    } on DatabaseException catch (error) {
      _set(
        bookId,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.failed,
          error: 'The saved book details could not be removed: '
              '${error.toString()}',
        ),
      );
      _notifyLibraryChanged();
    } on ArgumentError catch (error) {
      _set(
        bookId,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.failed,
          error: 'The saved PDF path is invalid: ${error.message}',
        ),
      );
      _notifyLibraryChanged();
    } on FormatException catch (error) {
      _set(
        bookId,
        LearningBookDownloadState(
          status: LearningBookDownloadStatus.failed,
          error: 'The saved book details are malformed: ${error.message}',
        ),
      );
      _notifyLibraryChanged();
    }
  }

  Future<void> removeAllDownloads() async {
    if (state.values.any((downloadState) => downloadState.isActive)) {
      throw StateError(
        'Wait for active downloads to finish before deleting the library.',
      );
    }

    final books = await _downloadedBookRepository.all();
    final failures = <String>[];
    for (final book in books) {
      await removeDownload(book.id);
      final result = state[book.id];
      if (result?.status == LearningBookDownloadStatus.failed) {
        failures.add('${book.title}: ${result!.error ?? 'Removal failed.'}');
      }
    }
    if (failures.isNotEmpty) {
      throw DownloadedBooksRemovalException(failures.join('\n'));
    }
  }

  void _set(int bookId, LearningBookDownloadState downloadState) {
    if (_disposed) return;
    state = Map.unmodifiable({...state, bookId: downloadState});
  }

  void _notifyLibraryChanged() {
    if (!_disposed) _onLibraryChanged();
  }

  DownloadedBook _withExistingHistory(
    DownloadedBook downloaded,
    DownloadedBook? previous,
  ) {
    if (previous == null) return downloaded;
    return DownloadedBook(
      id: downloaded.id,
      title: downloaded.title,
      author: downloaded.author,
      publisher: downloaded.publisher,
      description: downloaded.description,
      shortDescription: downloaded.shortDescription,
      language: downloaded.language,
      pageCount: downloaded.pageCount,
      edition: downloaded.edition,
      version: downloaded.version,
      isbn: downloaded.isbn,
      categories: downloaded.categories,
      keywords: downloaded.keywords,
      coverUrl: downloaded.coverUrl,
      localPdfPath: downloaded.localPdfPath,
      fileSizeBytes: downloaded.fileSizeBytes,
      sha256: downloaded.sha256,
      downloadCompletedAt: downloaded.downloadCompletedAt,
      lastOpenedAt: previous.lastOpenedAt,
      openCount: previous.openCount,
      publicationDate: downloaded.publicationDate,
      updatedAt: downloaded.updatedAt,
      localFileAvailable: true,
    );
  }

  Future<void> _cleanupUntrackedFile(
    LearningPdfDownloadResult result,
  ) async {
    if (!result.alreadyPresent) {
      await _storage.deleteFileIfExists(result.localPath);
    }
  }

  Future<void> _showMetadataFailure(
    int bookId,
    LearningPdfDownloadResult result,
    String detail,
  ) async {
    var cleanupWarning = '';
    try {
      await _cleanupUntrackedFile(result);
    } on FileSystemException catch (cleanupError) {
      cleanupWarning =
          ' The PDF file could not be cleaned up: ${cleanupError.message}';
    }
    _set(
      bookId,
      LearningBookDownloadState(
        status: LearningBookDownloadStatus.failed,
        error: 'The PDF was downloaded, but its library details could not be '
            'saved: $detail$cleanupWarning',
      ),
    );
    _notifyLibraryChanged();
  }

  @override
  void dispose() {
    _disposed = true;
    _downloadService.cancelAll();
    super.dispose();
  }
}
