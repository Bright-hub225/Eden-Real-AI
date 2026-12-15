import 'dart:io';

import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/downloaded_book.dart';
import 'downloaded_book_repository.dart';
import 'learning_center_storage.dart';

enum LearningPdfOpenResult {
  opened,
  noReader,
  missingFile,
  permissionDenied,
  failed,
}

abstract interface class LearningPdfOpener {
  Future<LearningPdfOpenResult> open(String filePath);
}

class OpenFilexLearningPdfOpener implements LearningPdfOpener {
  @override
  Future<LearningPdfOpenResult> open(String filePath) async {
    final result = await OpenFilex.open(
      filePath,
      type: 'application/pdf',
      uti: 'com.adobe.pdf',
    );
    return switch (result.type) {
      ResultType.done => LearningPdfOpenResult.opened,
      ResultType.noAppToOpen => LearningPdfOpenResult.noReader,
      ResultType.fileNotFound => LearningPdfOpenResult.missingFile,
      ResultType.permissionDenied => LearningPdfOpenResult.permissionDenied,
      ResultType.error => LearningPdfOpenResult.failed,
    };
  }
}

enum LearningBookOpenFailure {
  notFound,
  missing,
  invalid,
  unsafe,
  noReader,
  permissionDenied,
  launchFailed,
  activityTracking,
}

class LearningBookOpenException implements Exception {
  const LearningBookOpenException(this.type, this.message,
      {this.wasLaunched = false});

  final LearningBookOpenFailure type;
  final String message;
  final bool wasLaunched;

  @override
  String toString() => message;
}

class DownloadedBookLibraryEntry {
  const DownloadedBookLibraryEntry({
    required this.book,
    required this.fileStatus,
    this.actualFileSizeBytes,
    this.fileStatusMessage,
  });

  final DownloadedBook book;
  final LearningBookFileStatus fileStatus;
  final int? actualFileSizeBytes;
  final String? fileStatusMessage;
}

class LearningCenterStorageReport {
  const LearningCenterStorageReport({
    required this.books,
    required this.untrackedFiles,
  });

  final List<DownloadedBookLibraryEntry> books;
  final List<LearningCenterUntrackedFile> untrackedFiles;

  int get totalBookCount => books.length;
  int get missingFileCount => books
      .where((entry) => entry.fileStatus == LearningBookFileStatus.missing)
      .length;
  int get invalidFileCount => books
      .where((entry) => entry.fileStatus == LearningBookFileStatus.invalid)
      .length;
  int get unsafeFileCount => books
      .where((entry) => entry.fileStatus == LearningBookFileStatus.unsafe)
      .length;
  int get downloadedBytes => books.fold(
        0,
        (total, entry) => total + (entry.actualFileSizeBytes ?? 0),
      );
  int get untrackedPdfBytes => untrackedFiles
      .where((file) => !file.isPartial)
      .fold(0, (total, file) => total + file.fileSizeBytes);
  int get partialFileCount =>
      untrackedFiles.where((file) => file.isPartial).length;
}

class DownloadedBookLibraryService {
  DownloadedBookLibraryService({
    required DownloadedBookRepository repository,
    required LearningCenterStorage storage,
    LearningPdfOpener? opener,
    DateTime Function()? clock,
  })  : _repository = repository,
        _storage = storage,
        _opener = opener ?? OpenFilexLearningPdfOpener(),
        _clock = clock ?? DateTime.now;

  final DownloadedBookRepository _repository;
  final LearningCenterStorage _storage;
  final LearningPdfOpener _opener;
  final DateTime Function() _clock;

  Future<List<DownloadedBookLibraryEntry>> loadLibrary() async {
    final books = await _repository.all();
    final entries = <DownloadedBookLibraryEntry>[];
    for (final book in books) {
      final inspection = await _storage.inspectBookFile(book);
      final canonicalBook =
          inspection.status == LearningBookFileStatus.available &&
                  inspection.canonicalPath != null &&
                  inspection.canonicalPath != book.localPdfPath
              ? book.copyWith(localPdfPath: inspection.canonicalPath)
              : book;
      if (!identical(canonicalBook, book)) {
        await _repository.save(canonicalBook);
      }
      entries.add(
        DownloadedBookLibraryEntry(
          book: canonicalBook.copyWith(
            localFileAvailable:
                inspection.status == LearningBookFileStatus.available,
          ),
          fileStatus: inspection.status,
          actualFileSizeBytes: inspection.fileSizeBytes,
          fileStatusMessage: inspection.message,
        ),
      );
    }
    return List.unmodifiable(entries);
  }

  Future<LearningCenterStorageReport> inspectStorage() async {
    final entries = await loadLibrary();
    final trackedPaths =
        entries.map((entry) => entry.book.localPdfPath).toSet();
    final untracked = await _storage.untrackedFiles(trackedPaths);
    return LearningCenterStorageReport(
      books: entries,
      untrackedFiles: untracked,
    );
  }

  Future<DownloadedBook> openBook(int bookId) async {
    final book = await _repository.find(bookId);
    if (book == null) {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.notFound,
        'This book is no longer in the downloaded library.',
      );
    }

    final inspection = await _storage.inspectBookFile(book);
    switch (inspection.status) {
      case LearningBookFileStatus.available:
        break;
      case LearningBookFileStatus.missing:
        throw const LearningBookOpenException(
          LearningBookOpenFailure.missing,
          'The downloaded PDF is missing from this device.',
        );
      case LearningBookFileStatus.invalid:
        throw LearningBookOpenException(
          LearningBookOpenFailure.invalid,
          inspection.message ?? 'The downloaded PDF is invalid.',
        );
      case LearningBookFileStatus.unsafe:
        throw LearningBookOpenException(
          LearningBookOpenFailure.unsafe,
          inspection.message ?? 'The downloaded PDF path is unsafe.',
        );
    }

    late final LearningPdfOpenResult result;
    try {
      result = await _opener.open(book.localPdfPath);
    } on PlatformException {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.launchFailed,
        'The PDF reader could not be opened.',
      );
    } on MissingPluginException {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.launchFailed,
        'PDF opening is not available on this device.',
      );
    } on UnsupportedError {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.launchFailed,
        'PDF opening is not supported on this device.',
      );
    } on FileSystemException {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.missing,
        'The downloaded PDF is no longer available on this device.',
      );
    }

    switch (result) {
      case LearningPdfOpenResult.opened:
        break;
      case LearningPdfOpenResult.noReader:
        throw const LearningBookOpenException(
          LearningBookOpenFailure.noReader,
          'No PDF reader is installed on this device.',
        );
      case LearningPdfOpenResult.missingFile:
        throw const LearningBookOpenException(
          LearningBookOpenFailure.missing,
          'The downloaded PDF is no longer available on this device.',
        );
      case LearningPdfOpenResult.permissionDenied:
        throw const LearningBookOpenException(
          LearningBookOpenFailure.permissionDenied,
          'The PDF reader could not access the downloaded file.',
        );
      case LearningPdfOpenResult.failed:
        throw const LearningBookOpenException(
          LearningBookOpenFailure.launchFailed,
          'The PDF reader could not be opened.',
        );
    }

    try {
      return await _repository.recordOpened(
        bookId,
        clock: _clock,
        localPdfPath: inspection.canonicalPath,
      );
    } on DatabaseException {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.activityTracking,
        'The PDF was opened, but its activity could not be saved.',
        wasLaunched: true,
      );
    } on FileSystemException {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.activityTracking,
        'The PDF was opened, but its activity could not be saved.',
        wasLaunched: true,
      );
    } on StateError {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.activityTracking,
        'The PDF was opened, but its activity could not be saved.',
        wasLaunched: true,
      );
    } on FormatException {
      throw const LearningBookOpenException(
        LearningBookOpenFailure.activityTracking,
        'The PDF was opened, but its activity could not be saved.',
        wasLaunched: true,
      );
    }
  }
}
