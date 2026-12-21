import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/learning_center/application/learning_book_download_controller.dart';
import 'package:eden_bible/features/learning_center/data/downloaded_book_library_service.dart';
import 'package:eden_bible/features/learning_center/data/downloaded_book_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_book_download_service.dart';
import 'package:eden_bible/features/learning_center/data/learning_center_storage.dart';
import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _validPdf = utf8.encode('%PDF-1.7\ncontrolled fixture\n%%EOF\n');

class _FakePdfOpener implements LearningPdfOpener {
  LearningPdfOpenResult result = LearningPdfOpenResult.opened;
  final openedPaths = <String>[];

  @override
  Future<LearningPdfOpenResult> open(String filePath) async {
    openedPaths.add(filePath);
    return result;
  }
}

class _FakePdfDeviceExporter implements LearningPdfDeviceExporter {
  bool result = true;
  final savedPaths = <String>[];
  final savedNames = <String>[];

  @override
  Future<bool> save({
    required String filePath,
    required String fileName,
  }) async {
    savedPaths.add(filePath);
    savedNames.add(fileName);
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late LearningCenterStorage storage;
  late UserDatabaseService database;
  late DownloadedBookRepository repository;
  late _FakePdfOpener opener;
  late _FakePdfDeviceExporter exporter;
  late DownloadedBookLibraryService library;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('eden_library_');
    storage = LearningCenterStorage(
      documentsDirectoryProvider: () async => directory,
    );
    database = UserDatabaseService(
      databasePathProvider: () async =>
          path.join(directory.path, UserDatabaseService.databaseName),
    );
    repository = DownloadedBookRepository(database);
    opener = _FakePdfOpener();
    exporter = _FakePdfDeviceExporter();
    library = DownloadedBookLibraryService(
      repository: repository,
      storage: storage,
      opener: opener,
      exporter: exporter,
      clock: () => DateTime.utc(2026, 12, 12),
    );
  });

  tearDown(() async {
    await database.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('keeps one canonical storage root for the storage lifetime', () async {
    var providerCalls = 0;
    final stableStorage = LearningCenterStorage(
      documentsDirectoryProvider: () async =>
          Directory(path.join(directory.path, 'documents_${++providerCalls}')),
    );

    final firstPath = await stableStorage.resolveBookPath(
      bookId: 1,
      suggestedFilename: 'learning_book',
    );
    final secondPath = await stableStorage.resolveBookPath(
      bookId: 2,
      suggestedFilename: 'learning_book',
    );

    expect(path.dirname(firstPath), path.dirname(secondPath));
    expect(providerCalls, 1);
  });

  Future<DownloadedBook> saveBook({
    int id = 1,
    String title = 'Offline book',
    List<int>? bytes,
    String? localPath,
    bool writeFile = true,
    DateTime? downloadedAt,
    DateTime? lastOpenedAt,
    int openCount = 0,
  }) async {
    final actualBytes = bytes ?? _validPdf;
    final pdfPath = localPath ??
        await storage.resolveBookPath(
          bookId: id,
          suggestedFilename: 'learning_book',
        );
    if (writeFile) {
      await File(pdfPath).writeAsBytes(actualBytes);
    }
    final book = DownloadedBook(
      id: id,
      title: title,
      author: 'A. Writer',
      description: 'Stored locally.',
      localPdfPath: pdfPath,
      fileSizeBytes: actualBytes.length,
      sha256: localPath == null ? sha256.convert(actualBytes).toString() : null,
      downloadCompletedAt: downloadedAt ?? DateTime.utc(2026, 12, 1),
      lastOpenedAt: lastOpenedAt,
      openCount: openCount,
    );
    await repository.save(book);
    return book;
  }

  test('loads the offline library and identifies missing and invalid files',
      () async {
    final available = await saveBook(id: 1, title: 'Available');
    await saveBook(
      id: 2,
      title: 'Missing',
      localPath: await storage.resolveBookPath(
        bookId: 2,
        suggestedFilename: 'learning_book',
      ),
      writeFile: false,
    );
    await saveBook(
      id: 3,
      title: 'Invalid',
      bytes: utf8.encode('not a pdf'),
    );

    final entries = await library.loadLibrary();

    expect(entries.map((entry) => entry.book.title),
        ['Available', 'Missing', 'Invalid']);
    expect(entries[0].fileStatus, LearningBookFileStatus.available);
    expect(entries[0].book.localFileAvailable, isTrue);
    expect(entries[1].fileStatus, LearningBookFileStatus.missing);
    expect(entries[1].book.localFileAvailable, isFalse);
    expect(entries[2].fileStatus, LearningBookFileStatus.invalid);
    expect(entries[2].book.localFileAvailable, isFalse);
    expect(available.localFileAvailable, isTrue);
  });

  test('opens a verified local PDF and records repeated successful opens',
      () async {
    final saved = await saveBook(id: 8, title: 'Read offline');

    final first = await library.openBook(saved.id);
    final second = await library.openBook(saved.id);

    expect(opener.openedPaths, [saved.localPdfPath, saved.localPdfPath]);
    expect(first.lastOpenedAt, DateTime.utc(2026, 12, 12));
    expect(first.openCount, 1);
    expect(second.openCount, 2);
    expect(second.downloadCompletedAt, saved.downloadCompletedAt);
  });

  test('prepares verified PDFs for the in-app reader and records reading',
      () async {
    final saved = await saveBook(id: 25, title: 'Read inside Eden');

    final prepared = await library.prepareBookForReading(saved.id);

    expect(prepared.localPdfPath, saved.localPdfPath);
    expect(prepared.openCount, 1);
    expect(prepared.lastOpenedAt, DateTime.utc(2026, 12, 12));
    expect(opener.openedPaths, isEmpty);
  });

  test('exports only verified PDFs through the device save picker', () async {
    final saved = await saveBook(id: 26, title: 'Device Copy');

    final exported = await library.exportBookToDevice(saved.id);

    expect(exported, isTrue);
    expect(exporter.savedPaths, [saved.localPdfPath]);
    expect(exporter.savedNames, ['Device Copy.pdf']);
    expect(opener.openedPaths, isEmpty);
    expect((await repository.find(saved.id))?.openCount, 0);

    final invalid = await saveBook(
      id: 27,
      bytes: utf8.encode('not a pdf'),
    );
    await expectLater(
      library.exportBookToDevice(invalid.id),
      throwsA(isA<LearningBookOpenException>()),
    );
    expect(exporter.savedPaths, hasLength(1));
  });

  test('normalizes a verified stale path into the canonical root', () async {
    final root = await storage.directory();
    final canonicalPath = path.join(root.path, '22_legacy.pdf');
    await File(canonicalPath).writeAsBytes(_validPdf);
    final stalePath =
        '${root.path}${path.separator}.${path.separator}22_legacy.pdf';
    await saveBook(
      id: 22,
      localPath: stalePath,
      writeFile: false,
    );

    final entries = await library.loadLibrary();
    final migrated = await repository.find(22);

    expect(entries.single.fileStatus, LearningBookFileStatus.available);
    expect(migrated?.localPdfPath, canonicalPath);
    expect(await File(canonicalPath).readAsBytes(), _validPdf);
    expect(opener.openedPaths, isEmpty);
  });

  test('failed launch, invalid file, and missing file do not record activity',
      () async {
    final saved = await saveBook(id: 9);
    opener.result = LearningPdfOpenResult.noReader;
    await expectLater(
      library.openBook(saved.id),
      throwsA(
        isA<LearningBookOpenException>().having(
          (error) => error.type,
          'type',
          LearningBookOpenFailure.noReader,
        ),
      ),
    );
    expect((await repository.find(saved.id))?.openCount, 0);

    final invalid = await saveBook(
      id: 10,
      bytes: utf8.encode('not a pdf'),
    );
    await expectLater(
      library.openBook(invalid.id),
      throwsA(
        isA<LearningBookOpenException>().having(
          (error) => error.type,
          'type',
          LearningBookOpenFailure.invalid,
        ),
      ),
    );

    final missing = await saveBook(
      id: 11,
      localPath: await storage.resolveBookPath(
        bookId: 11,
        suggestedFilename: 'learning_book',
      ),
      writeFile: false,
    );
    await expectLater(
      library.openBook(missing.id),
      throwsA(
        isA<LearningBookOpenException>().having(
          (error) => error.type,
          'type',
          LearningBookOpenFailure.missing,
        ),
      ),
    );
    expect((await repository.find(invalid.id))?.openCount, 0);
    expect((await repository.find(missing.id))?.openCount, 0);
  });

  test('storage report uses actual file sizes and reports untracked files',
      () async {
    await saveBook(id: 12);
    await saveBook(
      id: 13,
      bytes: utf8.encode('broken PDF'),
    );
    await saveBook(
      id: 14,
      localPath: await storage.resolveBookPath(
        bookId: 14,
        suggestedFilename: 'learning_book',
      ),
      writeFile: false,
    );
    final root = await storage.directory();
    final orphanPath = path.join(root.path, 'orphan.pdf');
    final partialPath = path.join(root.path, '15_partial.pdf.part');
    await File(orphanPath).writeAsBytes(_validPdf);
    await File(partialPath).writeAsBytes([1, 2, 3]);

    final report = await library.inspectStorage();

    expect(report.totalBookCount, 3);
    expect(report.downloadedBytes, _validPdf.length + 'broken PDF'.length);
    expect(report.missingFileCount, 1);
    expect(report.invalidFileCount, 1);
    expect(report.untrackedPdfBytes, _validPdf.length);
    expect(report.partialFileCount, 1);
    expect(report.untrackedFiles.map((file) => file.isPartial), [false, true]);
  });

  test('rejects a database path that points outside app-owned storage',
      () async {
    final outsideDirectory =
        await Directory.systemTemp.createTemp('eden_outside_pdf_');
    final outsideFile = File(path.join(outsideDirectory.path, 'outside.pdf'));
    await outsideFile.writeAsBytes(_validPdf);
    addTearDown(() async {
      if (await outsideDirectory.exists()) {
        await outsideDirectory.delete(recursive: true);
      }
    });
    final book = await saveBook(
      id: 21,
      localPath: outsideFile.path,
    );

    await expectLater(
      library.openBook(book.id),
      throwsA(
        isA<LearningBookOpenException>().having(
          (error) => error.type,
          'type',
          LearningBookOpenFailure.unsafe,
        ),
      ),
    );
    expect(opener.openedPaths, isEmpty);
    expect((await repository.find(book.id))?.openCount, 0);
    expect((await repository.find(book.id))?.localPdfPath, outsideFile.path);
    expect(await outsideFile.exists(), isTrue);
  });

  test('rejects path traversal even when its destination is a valid PDF',
      () async {
    final outsideDirectory =
        Directory(path.join(directory.path, 'outside_books'));
    await outsideDirectory.create();
    final outsideFile = File(path.join(outsideDirectory.path, '23_escape.pdf'));
    await outsideFile.writeAsBytes(_validPdf);
    final root = await storage.directory();
    final traversingPath =
        path.join(root.path, '..', '..', 'outside_books', '23_escape.pdf');
    final book = await saveBook(
      id: 23,
      localPath: traversingPath,
      writeFile: false,
    );

    final entries = await library.loadLibrary();

    expect(entries.single.fileStatus, LearningBookFileStatus.unsafe);
    await expectLater(
      library.openBook(book.id),
      throwsA(
        isA<LearningBookOpenException>().having(
          (error) => error.type,
          'type',
          LearningBookOpenFailure.unsafe,
        ),
      ),
    );
    expect(opener.openedPaths, isEmpty);
    expect(await outsideFile.exists(), isTrue);
  });

  test('rejects a symlink that escapes Learning Center storage', () async {
    final outsideDirectory =
        await Directory.systemTemp.createTemp('eden_symlink_pdf_');
    final outsideFile = File(path.join(outsideDirectory.path, 'valid.pdf'));
    await outsideFile.writeAsBytes(_validPdf);
    final root = await storage.directory();
    final link = Link(path.join(root.path, '24_link.pdf'));
    try {
      await link.create(outsideFile.path);
    } on FileSystemException {
      await outsideDirectory.delete(recursive: true);
      markTestSkipped('File symlinks are not available on this platform.');
      return;
    }
    addTearDown(() async {
      if (await outsideDirectory.exists()) {
        await outsideDirectory.delete(recursive: true);
      }
    });
    final book = await saveBook(
      id: 24,
      localPath: link.path,
      writeFile: false,
    );

    final entries = await library.loadLibrary();

    expect(entries.single.fileStatus, LearningBookFileStatus.unsafe);
    await expectLater(
      library.openBook(book.id),
      throwsA(
        isA<LearningBookOpenException>().having(
          (error) => error.type,
          'type',
          LearningBookOpenFailure.unsafe,
        ),
      ),
    );
    expect(opener.openedPaths, isEmpty);
    expect(await outsideFile.exists(), isTrue);
  });

  test('delete all removes local PDFs and metadata while preserving errors',
      () async {
    final first = await saveBook(id: 31);
    final second = await saveBook(id: 32);
    var invalidations = 0;
    final controller = LearningBookDownloadController(
      downloadService: LearningBookDownloadService(storage: storage),
      downloadedBookRepository: repository,
      storage: storage,
      onLibraryChanged: () => invalidations++,
    );
    addTearDown(controller.dispose);

    await controller.removeAllDownloads();

    expect(await repository.all(), isEmpty);
    expect(await File(first.localPdfPath).exists(), isFalse);
    expect(await File(second.localPdfPath).exists(), isFalse);
    expect(invalidations, 2);
  });
}
