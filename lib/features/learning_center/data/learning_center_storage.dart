import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/downloaded_book.dart';

enum LearningBookFileStatus { available, missing, invalid, unsafe }

class LearningBookFileInspection {
  const LearningBookFileInspection({
    required this.status,
    this.fileSizeBytes,
    this.message,
    this.canonicalPath,
  });

  final LearningBookFileStatus status;
  final int? fileSizeBytes;
  final String? message;
  final String? canonicalPath;
}

class LearningCenterUntrackedFile {
  const LearningCenterUntrackedFile({
    required this.path,
    required this.fileSizeBytes,
    required this.isPartial,
  });

  final String path;
  final int fileSizeBytes;
  final bool isPartial;
}

class LearningCenterStorage {
  LearningCenterStorage({
    Future<Directory> Function()? documentsDirectoryProvider,
  }) : _documentsDirectoryProvider =
            documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _documentsDirectoryProvider;
  Future<Directory>? _directoryFuture;

  Future<Directory> directory() =>
      _directoryFuture ??= _createCanonicalDirectory();

  Future<Directory> _createCanonicalDirectory() async {
    final documents = await _documentsDirectoryProvider();
    final directory = Directory(path.join(
      documents.path,
      'eden_learning_center',
      'books',
    ));
    await directory.create(recursive: true);
    return Directory(
      path.normalize(path.absolute(await directory.resolveSymbolicLinks())),
    );
  }

  Future<String> resolveBookPath({
    required int bookId,
    required String suggestedFilename,
  }) async {
    if (bookId <= 0) throw ArgumentError.value(bookId, 'bookId');
    final filename = safePdfFilename(suggestedFilename);
    return path.join((await directory()).path, '${bookId}_$filename');
  }

  Future<String> resolveTemporaryBookPath(String finalPath) async {
    final root = (await directory()).path;
    _requireManagedPath(root, finalPath);
    if (!finalPath.toLowerCase().endsWith('.pdf')) {
      throw ArgumentError.value(finalPath, 'finalPath', 'Must be a PDF path.');
    }
    return '$finalPath.part';
  }

  Future<void> cleanupPartialFiles() async {
    final storageDirectory = await directory();
    await for (final entity in storageDirectory.list(followLinks: false)) {
      if (entity is! File ||
          !path.basename(entity.path).toLowerCase().endsWith('.pdf.part')) {
        continue;
      }
      if (await FileSystemEntity.type(entity.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await entity.delete();
      }
    }
  }

  Future<void> deleteFileIfExists(String filePath) async {
    final root = (await directory()).path;
    final canonicalPath = await _resolveManagedPath(root, filePath);
    final type = await FileSystemEntity.type(canonicalPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) return;
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'The Learning Center path is not a regular file.',
        canonicalPath,
      );
    }
    await File(canonicalPath).delete();
  }

  Future<void> finalizeTemporaryFile(
    String temporaryPath,
    String finalPath, {
    bool replaceExisting = false,
  }) async {
    final root = (await directory()).path;
    _requireManagedPath(root, temporaryPath);
    _requireManagedPath(root, finalPath);
    if (path.dirname(temporaryPath) != path.dirname(finalPath) ||
        !temporaryPath.toLowerCase().endsWith('.pdf.part') ||
        !finalPath.toLowerCase().endsWith('.pdf')) {
      throw ArgumentError('The temporary and final PDF paths are invalid.');
    }
    final temporaryType =
        await FileSystemEntity.type(temporaryPath, followLinks: false);
    if (temporaryType != FileSystemEntityType.file) {
      throw FileSystemException(
        'The validated temporary PDF is missing.',
        temporaryPath,
      );
    }
    final finalType =
        await FileSystemEntity.type(finalPath, followLinks: false);
    if (finalType != FileSystemEntityType.notFound) {
      if (!replaceExisting || finalType != FileSystemEntityType.file) {
        throw FileSystemException(
          'The destination PDF already exists.',
          finalPath,
        );
      }
      await File(finalPath).delete();
    }
    await File(temporaryPath).rename(finalPath);
  }

  String safePdfFilename(String suggestedFilename) {
    final basename = path.basename(suggestedFilename.trim());
    final withoutExtension =
        basename.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
    final safe = withoutExtension
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^\.+'), '')
        .replaceAll(RegExp(r'_+'), '_');
    final normalized = safe.isEmpty ? 'book' : safe;
    return '${normalized.substring(0, normalized.length > 100 ? 100 : normalized.length)}.pdf';
  }

  Future<bool> fileExists(String filePath) => File(filePath).exists();

  Future<LearningBookFileInspection> inspectBookFile(
    DownloadedBook book,
  ) async {
    final root = (await directory()).path;
    final normalizedBookPath = path.normalize(path.absolute(book.localPdfPath));
    final filename = path.basename(normalizedBookPath);
    if (!RegExp(
      '^${book.id}_[A-Za-z0-9._-]+\\.pdf\$',
      caseSensitive: false,
    ).hasMatch(filename)) {
      return const LearningBookFileInspection(
        status: LearningBookFileStatus.unsafe,
        message: 'The saved PDF filename is invalid.',
      );
    }

    late final String canonicalPath;
    try {
      canonicalPath = await _resolveManagedPath(root, book.localPdfPath);
    } on ArgumentError {
      return const LearningBookFileInspection(
        status: LearningBookFileStatus.unsafe,
        message: 'The saved PDF path is outside Learning Center storage.',
      );
    }

    final type = await FileSystemEntity.type(
      canonicalPath,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) {
      return const LearningBookFileInspection(
        status: LearningBookFileStatus.missing,
        message: 'The saved PDF is missing from this device.',
      );
    }
    if (type != FileSystemEntityType.file) {
      return const LearningBookFileInspection(
        status: LearningBookFileStatus.unsafe,
        message: 'The saved PDF is not a regular local file.',
      );
    }

    final resolvedFile = path.normalize(
      path.absolute(await File(canonicalPath).resolveSymbolicLinks()),
    );
    if (!path.isWithin(root, resolvedFile) ||
        path.dirname(resolvedFile) != root ||
        resolvedFile != canonicalPath) {
      return const LearningBookFileInspection(
        status: LearningBookFileStatus.unsafe,
        message: 'The saved PDF resolves outside Learning Center storage.',
      );
    }

    final file = File(canonicalPath);
    final actualSize = await file.length();
    if (actualSize == 0 ||
        (book.fileSizeBytes != null && actualSize != book.fileSizeBytes)) {
      return LearningBookFileInspection(
        status: LearningBookFileStatus.invalid,
        fileSizeBytes: actualSize,
        message: 'The saved PDF is incomplete or has changed.',
      );
    }
    if (!await _hasPdfSignature(file)) {
      return LearningBookFileInspection(
        status: LearningBookFileStatus.invalid,
        fileSizeBytes: actualSize,
        message: 'The saved file is not a valid PDF.',
      );
    }
    if (book.sha256 != null &&
        (await sha256Hash(file)).toLowerCase() != book.sha256!.toLowerCase()) {
      return LearningBookFileInspection(
        status: LearningBookFileStatus.invalid,
        fileSizeBytes: actualSize,
        message: 'The saved PDF failed its integrity check.',
      );
    }
    return LearningBookFileInspection(
      status: LearningBookFileStatus.available,
      fileSizeBytes: actualSize,
      canonicalPath: canonicalPath,
    );
  }

  Future<List<LearningCenterUntrackedFile>> untrackedFiles(
    Set<String> trackedPaths,
  ) async {
    final storageDirectory = await directory();
    final tracked = trackedPaths
        .map((filePath) => path.normalize(path.absolute(filePath)))
        .toSet();
    final untracked = <LearningCenterUntrackedFile>[];
    await for (final entity in storageDirectory.list(followLinks: false)) {
      if (entity is! File ||
          await FileSystemEntity.type(entity.path, followLinks: false) !=
              FileSystemEntityType.file) {
        continue;
      }
      final filename = path.basename(entity.path).toLowerCase();
      final isPartial = filename.endsWith('.pdf.part');
      if (!isPartial && !filename.endsWith('.pdf')) continue;
      if (!isPartial &&
          tracked.contains(path.normalize(path.absolute(entity.path)))) {
        continue;
      }
      untracked.add(
        LearningCenterUntrackedFile(
          path: entity.path,
          fileSizeBytes: await entity.length(),
          isPartial: isPartial,
        ),
      );
    }
    untracked.sort((a, b) {
      if (a.isPartial != b.isPartial) return a.isPartial ? 1 : -1;
      return a.path.compareTo(b.path);
    });
    return List.unmodifiable(untracked);
  }

  Future<int> fileSize(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException(
          'Learning Center file does not exist.', filePath);
    }
    return file.length();
  }

  Future<String> sha256(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException(
          'Learning Center file does not exist.', filePath);
    }
    return (await sha256Hash(file)).toLowerCase();
  }

  Future<int?> availableStorageBytes() async {
    return null;
  }

  void _requireManagedPath(String root, String filePath) {
    final normalizedRoot = path.normalize(path.absolute(root));
    final normalizedFile = path.normalize(path.absolute(filePath));
    if (!path.isAbsolute(filePath) ||
        path.split(filePath).contains('..') ||
        !path.isWithin(normalizedRoot, normalizedFile) ||
        path.dirname(normalizedFile) != normalizedRoot) {
      throw ArgumentError.value(
        filePath,
        'filePath',
        'Must be a direct child of Learning Center storage.',
      );
    }
  }

  Future<String> _resolveManagedPath(String root, String filePath) async {
    final normalizedRoot = path.normalize(path.absolute(root));
    if (!path.isAbsolute(filePath) || path.split(filePath).contains('..')) {
      throw ArgumentError.value(
        filePath,
        'filePath',
        'Must be a direct child of Learning Center storage.',
      );
    }

    final normalizedFile = path.normalize(path.absolute(filePath));
    final parentPath = path.dirname(normalizedFile);
    late final String resolvedParent;
    try {
      resolvedParent = path.normalize(
        path.absolute(await Directory(parentPath).resolveSymbolicLinks()),
      );
    } on FileSystemException {
      throw ArgumentError.value(
        filePath,
        'filePath',
        'Must resolve inside Learning Center storage.',
      );
    }
    if (resolvedParent != normalizedRoot) {
      throw ArgumentError.value(
        filePath,
        'filePath',
        'Must resolve inside Learning Center storage.',
      );
    }
    return path.join(resolvedParent, path.basename(normalizedFile));
  }

  Future<bool> _hasPdfSignature(File file) async {
    final bytes = await file.openRead(0, 1024).fold<List<int>>(
      <int>[],
      (previous, chunk) => previous..addAll(chunk),
    );
    return bytes.length >= 5 && String.fromCharCodes(bytes.take(5)) == '%PDF-';
  }

  Future<String> sha256Hash(File file) async =>
      (await crypto.sha256.bind(file.openRead()).first).toString();
}
