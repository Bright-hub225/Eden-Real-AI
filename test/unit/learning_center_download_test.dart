import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/learning_center/application/learning_book_download_controller.dart';
import 'package:eden_bible/features/learning_center/data/downloaded_book_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_book_download_service.dart';
import 'package:eden_bible/features/learning_center/data/learning_center_storage.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _pdf = utf8.encode('%PDF-1.7\nEden test PDF\n%%EOF\n');

class _FakePdfTransport implements LearningPdfTransport {
  _FakePdfTransport(this.respond);

  final Future<LearningPdfDownloadResponse> Function(
    Uri uri,
    LearningDownloadCancellation cancellation,
  ) respond;
  final requestedUris = <Uri>[];
  var closed = false;

  @override
  Future<LearningPdfDownloadResponse> get(
    Uri uri, {
    required Duration timeout,
    required LearningDownloadCancellation cancellation,
  }) {
    requestedUris.add(uri);
    return respond(uri, cancellation);
  }

  @override
  void close() {
    closed = true;
  }
}

class _NoSpaceStorage extends LearningCenterStorage {
  _NoSpaceStorage(Directory directory)
      : super(documentsDirectoryProvider: () async => directory);

  @override
  Future<String> resolveBookPath({
    required int bookId,
    required String suggestedFilename,
  }) {
    throw FileSystemException(
      'No space left on device',
      null,
      const OSError('disk full', 28),
    );
  }
}

LearningBook _book({
  Uri? url,
  int? size,
  String? sha256Value,
  int id = 42,
}) =>
    LearningBook(
      id: id,
      title: 'Eden Test Book',
      author: 'A. Writer',
      description: 'A test book.',
      featured: false,
      pdfUrl: url ?? Uri.parse('https://awakeningchristian.org/book.pdf'),
      pdfFileSizeBytes: size,
      pdfSha256: sha256Value,
    );

LearningPdfDownloadResponse _response(
  Uri uri,
  List<int> bytes, {
  int statusCode = HttpStatus.ok,
  String? location,
  int? contentLength,
}) =>
    LearningPdfDownloadResponse(
      statusCode: statusCode,
      finalUri: uri,
      body: Stream<List<int>>.value(bytes),
      contentLength: contentLength ?? bytes.length,
      location: location,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late LearningCenterStorage storage;
  UserDatabaseService? openedDatabase;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('eden_pdf_download_');
    storage = LearningCenterStorage(
      documentsDirectoryProvider: () async => directory,
    );
  });

  tearDown(() async {
    await openedDatabase?.close();
    openedDatabase = null;
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('downloads, verifies, and atomically saves a valid PDF', () async {
    final checksum = sha256.convert(_pdf).toString();
    final transport = _FakePdfTransport(
      (uri, _) async => LearningPdfDownloadResponse(
        statusCode: HttpStatus.ok,
        finalUri: uri,
        body: Stream<List<int>>.fromIterable([
          _pdf.take(8).toList(),
          _pdf.skip(8).toList(),
        ]),
        contentLength: _pdf.length,
      ),
    );
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );
    final progress = <LearningPdfDownloadProgress>[];

    final result = await service.download(
      _book(size: _pdf.length, sha256Value: checksum),
      onProgress: progress.add,
    );

    expect(await File(result.localPath).readAsBytes(), _pdf);
    expect(path.dirname(result.localPath), (await storage.directory()).path);
    expect(path.basename(result.localPath), '42_learning_book.pdf');
    expect(result.fileSizeBytes, _pdf.length);
    expect(result.sha256, checksum);
    expect(result.alreadyPresent, isFalse);
    expect(progress.any((item) => item.receivedBytes == 8), isTrue);
    expect(progress.last.fraction, 1);
    expect(transport.closed, isTrue);
    expect(await File('${result.localPath}.part').exists(), isFalse);
  });

  test('rejects invalid PDF content and removes the partial file', () async {
    final transport = _FakePdfTransport(
      (uri, _) async => _response(uri, utf8.encode('<html>not a PDF</html>')),
    );
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );

    await expectLater(
      service.download(_book()),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.invalidPdf,
        ),
      ),
    );
    final finalPath = await storage.resolveBookPath(
      bookId: 42,
      suggestedFilename: 'learning_book',
    );
    expect(await File(finalPath).exists(), isFalse);
    expect(await File('$finalPath.part').exists(), isFalse);
  });

  test('a failed replacement keeps the previous valid PDF intact', () async {
    final oldPdf = [..._pdf];
    oldPdf[9] = 0x4f;
    final destination = await storage.resolveBookPath(
      bookId: 42,
      suggestedFilename: 'learning_book',
    );
    await File(destination).writeAsBytes(oldPdf);
    final transport = _FakePdfTransport(
      (uri, _) async => _response(uri, utf8.encode('not a PDF')),
    );
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );

    await expectLater(
      service.download(
        _book(size: _pdf.length, sha256Value: sha256.convert(_pdf).toString()),
      ),
      throwsA(isA<LearningPdfDownloadException>()),
    );

    expect(await File(destination).readAsBytes(), oldPdf);
    expect(await File('$destination.part').exists(), isFalse);
  });

  test('rejects incorrect checksums and expected sizes', () async {
    final checksumTransport = _FakePdfTransport(
      (uri, _) async => _response(uri, _pdf),
    );
    final checksumService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => checksumTransport,
    );
    await expectLater(
      checksumService.download(_book(sha256Value: '0' * 64)),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.checksumMismatch,
        ),
      ),
    );

    final sizeTransport = _FakePdfTransport(
      (uri, _) async => _response(uri, _pdf),
    );
    final sizeService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => sizeTransport,
    );
    await expectLater(
      sizeService.download(_book(size: _pdf.length + 1)),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.sizeMismatch,
        ),
      ),
    );

    final expectedPath = await storage.resolveBookPath(
      bookId: 42,
      suggestedFilename: 'learning_book',
    );
    expect(await File(expectedPath).exists(), isFalse);
    expect(await File('$expectedPath.part').exists(), isFalse);
  });

  test('follows approved redirects and rejects unapproved destinations',
      () async {
    final redirectedTransport = _FakePdfTransport((uri, _) async {
      if (uri.path == '/book.pdf') {
        return _response(uri, const [],
            statusCode: HttpStatus.found,
            location: 'https://www.awakeningchristian.org/final.pdf');
      }
      return _response(uri, _pdf);
    });
    final redirectedService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => redirectedTransport,
    );
    final result = await redirectedService.download(_book());
    expect(redirectedTransport.requestedUris, hasLength(2));
    expect(result.fileSizeBytes, _pdf.length);

    final unsafeTransport = _FakePdfTransport((uri, _) async => _response(
          uri,
          const [],
          statusCode: HttpStatus.found,
          location: 'https://attacker.invalid/steal.pdf',
        ));
    final unsafeService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => unsafeTransport,
    );
    await expectLater(
      unsafeService.download(_book(id: 43)),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.unsafeRedirect,
        ),
      ),
    );
  });

  test('rejects unapproved source URLs and files above the configured limit',
      () async {
    final transport = _FakePdfTransport((uri, _) async => _response(uri, _pdf));
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
      maximumFileSizeBytes: _pdf.length - 1,
    );
    await expectLater(
      service.download(_book()),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.tooLarge,
        ),
      ),
    );
    expect(transport.requestedUris, hasLength(1));

    final unsafeService = LearningBookDownloadService(storage: storage);
    await expectLater(
      unsafeService.download(
        _book(url: Uri.parse('https://unapproved.invalid/file.pdf')),
      ),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.invalidUrl,
        ),
      ),
    );
  });

  test('handles HTTP errors and detectable insufficient storage', () async {
    final httpService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => _FakePdfTransport(
        (uri, _) async => _response(
          uri,
          const [],
          statusCode: HttpStatus.notFound,
        ),
      ),
    );
    await expectLater(
      httpService.download(_book()),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.http,
        ),
      ),
    );

    final networkService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => _FakePdfTransport(
        (_, __) async => throw const SocketException('network down'),
      ),
    );
    await expectLater(
      networkService.download(_book(id: 43)),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.network,
        ),
      ),
    );

    final noSpaceService = LearningBookDownloadService(
      storage: _NoSpaceStorage(directory),
    );
    await expectLater(
      noSpaceService.download(_book(id: 44)),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.insufficientStorage,
        ),
      ),
    );
  });

  test('times out when the PDF stream stops making progress', () async {
    final stream = StreamController<List<int>>();
    final service = LearningBookDownloadService(
      storage: storage,
      inactivityTimeout: const Duration(milliseconds: 15),
      overallTimeout: const Duration(seconds: 1),
      transportFactory: () => _FakePdfTransport(
        (uri, _) async => LearningPdfDownloadResponse(
          statusCode: HttpStatus.ok,
          finalUri: uri,
          body: stream.stream,
        ),
      ),
    );

    await expectLater(
      service.download(_book()),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.timeout,
        ),
      ),
    );
    await stream.close();
  });

  test('cancellation cleans partial data and a later retry can succeed',
      () async {
    final stream = StreamController<List<int>>();
    final requestReceived = Completer<void>();
    var requests = 0;
    final transport = _FakePdfTransport((uri, cancellation) async {
      requests++;
      if (requests == 1) {
        cancellation.onCancel(() => unawaited(stream.close()));
        requestReceived.complete();
        return LearningPdfDownloadResponse(
          statusCode: HttpStatus.ok,
          finalUri: uri,
          body: stream.stream,
          contentLength: _pdf.length,
        );
      }
      return _response(uri, _pdf);
    });
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );
    final pending = service.download(_book());
    await requestReceived.future;
    stream.add(_pdf.take(8).toList());
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(service.cancel(42), isTrue);

    await expectLater(
      pending,
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.cancelled,
        ),
      ),
    );
    final destination = await storage.resolveBookPath(
      bookId: 42,
      suggestedFilename: 'learning_book',
    );
    expect(await File('$destination.part').exists(), isFalse);

    final retried = await service.download(_book());
    expect(retried.fileSizeBytes, _pdf.length);
    expect(requests, 2);
  });

  test('retry after a validation failure starts a clean request', () async {
    var requests = 0;
    final transport = _FakePdfTransport((uri, _) async {
      requests++;
      return _response(
        uri,
        requests == 1 ? utf8.encode('invalid') : _pdf,
      );
    });
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );

    await expectLater(
      service.download(_book()),
      throwsA(isA<LearningPdfDownloadException>()),
    );
    final result = await service.download(_book());

    expect(result.fileSizeBytes, _pdf.length);
    expect(requests, 2);
  });

  test('prevents duplicate downloads and reuses a verified existing PDF',
      () async {
    final responseStream = StreamController<List<int>>();
    final requestReceived = Completer<void>();
    final transport = _FakePdfTransport((uri, cancellation) async {
      requestReceived.complete();
      cancellation.onCancel(() => unawaited(responseStream.close()));
      return LearningPdfDownloadResponse(
        statusCode: HttpStatus.ok,
        finalUri: uri,
        body: responseStream.stream,
      );
    });
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );
    final first = service.download(_book());
    await requestReceived.future;
    await expectLater(
      service.download(_book()),
      throwsA(
        isA<LearningPdfDownloadException>().having(
          (error) => error.type,
          'type',
          LearningPdfDownloadErrorType.duplicate,
        ),
      ),
    );
    service.cancel(42);
    await expectLater(first, throwsA(isA<LearningPdfDownloadException>()));

    final completedTransport = _FakePdfTransport(
      (uri, _) async => _response(uri, _pdf),
    );
    final completedService = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => completedTransport,
    );
    await completedService.download(_book());
    final existing = await completedService.download(_book());
    expect(existing.alreadyPresent, isTrue);
    expect(completedTransport.requestedUris, hasLength(1));
  });

  test('cleans abandoned partial files on startup', () async {
    final finalPath = await storage.resolveBookPath(
      bookId: 54,
      suggestedFilename: 'Abandoned',
    );
    final partialPath = '$finalPath.part';
    await File(partialPath).writeAsBytes(_pdf);
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => _FakePdfTransport(
        (uri, _) async => _response(uri, _pdf),
      ),
    );

    await service.download(_book(id: 55));

    expect(await File(partialPath).exists(), isFalse);
  });

  test(
      'retries a failed download, persists metadata, and removes both together',
      () async {
    final databasePath = path.join(directory.path, 'eden_user_data.db');
    var databaseService = UserDatabaseService(
      databasePathProvider: () async => databasePath,
    );
    openedDatabase = databaseService;
    final repository = DownloadedBookRepository(databaseService);
    var requests = 0;
    final transport = _FakePdfTransport((uri, _) async {
      requests++;
      return requests == 1
          ? _response(uri, const [], statusCode: HttpStatus.internalServerError)
          : _response(uri, _pdf);
    });
    final service = LearningBookDownloadService(
      storage: storage,
      transportFactory: () => transport,
    );
    var invalidations = 0;
    final controller = LearningBookDownloadController(
      downloadService: service,
      downloadedBookRepository: repository,
      storage: storage,
      onLibraryChanged: () => invalidations++,
    );

    await controller.download(_book());
    expect(
      controller.state[42]?.status,
      LearningBookDownloadStatus.failed,
    );
    await controller.retry(42);

    expect(
      controller.state[42]?.status,
      LearningBookDownloadStatus.completed,
    );
    final saved = await repository.find(42);
    expect(saved?.localFileAvailable, isTrue);
    expect(saved?.fileSizeBytes, _pdf.length);
    expect(saved?.sha256, sha256.convert(_pdf).toString());
    expect(invalidations, 1);
    expect(requests, 2);

    await databaseService.close();
    databaseService = UserDatabaseService(
      databasePathProvider: () async => databasePath,
    );
    openedDatabase = databaseService;
    final persistedRepository = DownloadedBookRepository(databaseService);
    expect((await persistedRepository.find(42))?.localFileAvailable, isTrue);

    controller.dispose();
    final persistedController = LearningBookDownloadController(
      downloadService: LearningBookDownloadService(storage: storage),
      downloadedBookRepository: persistedRepository,
      storage: storage,
      onLibraryChanged: () => invalidations++,
    );
    await persistedController.removeDownload(42);
    expect(await persistedRepository.find(42), isNull);
    expect(await File(saved!.localPdfPath).exists(), isFalse);
    expect(persistedController.state.containsKey(42), isFalse);

    persistedController.dispose();
  });
}
