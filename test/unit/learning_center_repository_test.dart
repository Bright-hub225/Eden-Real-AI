import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/learning_center/data/downloaded_book_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_cache_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_center_storage.dart';
import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeTransport implements LearningCatalogTransport {
  _FakeTransport(this.responder);

  final Future<LearningCatalogHttpResponse> Function(Uri uri) responder;

  @override
  Future<LearningCatalogHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxRedirects,
  }) =>
      responder(uri);

  @override
  void close() {}
}

const _bookJson = {
  'id': 42,
  'title': 'Bible Study',
  'author': 'A. Writer',
  'description': 'A full description.',
  'featured': false,
  'categories': [],
  'keywords': [],
  'cover': null,
  'pdf': {'url': 'https://awakeningchristian.org/book.pdf'},
};

String _response(Map<String, Object?> payload) => jsonEncode({
      'success': true,
      'schema_version': '1.0',
      ...payload,
    });

LearningCatalogHttpResponse _httpResponse(String body) =>
    LearningCatalogHttpResponse(
      statusCode: HttpStatus.ok,
      body: body,
      finalUri: Uri.parse(LearningCatalogApiClient.defaultBaseUrl),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late String databasePath;
  late UserDatabaseService databaseService;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('eden_learning_center_');
    databasePath = path.join(directory.path, UserDatabaseService.databaseName);
    databaseService =
        UserDatabaseService(databasePathProvider: () async => databasePath);
  });

  tearDown(() async {
    await databaseService.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('catalogue is cached and a failed refresh preserves the last snapshot',
      () async {
    final query = LearningCatalogQuery();
    final cache = LearningCatalogCacheRepository(databaseService);
    final initialPage = LearningCatalogPage(
      books: [LearningBook.fromJson(_bookJson)],
      pagination: const LearningPagination(
        page: 1,
        perPage: 20,
        total: 1,
        totalPages: 1,
      ),
      schemaVersion: '1.0',
    );
    await cache.save(
      query: query,
      page: initialPage,
      categories: const [],
      refreshedAt: DateTime.utc(2025, 1, 1),
    );

    final api = LearningCatalogApiClient(
      transport:
          _FakeTransport((_) async => throw const SocketException('offline')),
    );
    final repository = LearningCatalogRepository(
      apiClient: api,
      cacheRepository: cache,
      clock: () => DateTime.utc(2025, 2, 1),
    );
    final result = await repository.load(query);

    expect(result.source, LearningCatalogueSource.cached);
    expect(result.books.single.id, 42);
    expect(result.refreshedAt, DateTime.utc(2025, 1, 1));
    expect(result.refreshError?.type, LearningCatalogErrorType.offline);

    await databaseService.close();
    databaseService =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final persisted =
        await LearningCatalogCacheRepository(databaseService).read(query);
    expect(persisted?.books.single.title, 'Bible Study');
  });

  test('successful catalogue fetch stores live records and pagination',
      () async {
    final transport = _FakeTransport((uri) async {
      if (uri.path.endsWith('/learning-categories')) {
        return _httpResponse(_response({'categories': []}));
      }
      return _httpResponse(
        _response({
          'books': [_bookJson],
          'pagination': {
            'page': 1,
            'per_page': 20,
            'total': 1,
            'total_pages': 1,
          },
        }),
      );
    });
    final query = LearningCatalogQuery();
    final cache = LearningCatalogCacheRepository(databaseService);
    final repository = LearningCatalogRepository(
      apiClient: LearningCatalogApiClient(transport: transport),
      cacheRepository: cache,
      clock: () => DateTime.utc(2025, 3, 1),
    );

    final result = await repository.load(query);

    expect(result.source, LearningCatalogueSource.live);
    expect(result.books.single.id, 42);
    expect((await cache.read(query))?.pagination.total, 1);
  });

  test('category refresh failure does not replace a successful cached snapshot',
      () async {
    final query = LearningCatalogQuery();
    final cache = LearningCatalogCacheRepository(databaseService);
    final originalPage = LearningCatalogPage(
      books: [LearningBook.fromJson(_bookJson)],
      pagination: const LearningPagination(
        page: 1,
        perPage: 20,
        total: 1,
        totalPages: 1,
      ),
      schemaVersion: '1.0',
    );
    await cache.save(
      query: query,
      page: originalPage,
      categories: const [],
      refreshedAt: DateTime.utc(2025, 1, 1),
    );
    final changedBook = {..._bookJson, 'title': 'Uncached title'};
    final api = LearningCatalogApiClient(
      transport: _FakeTransport((uri) async {
        if (uri.path.endsWith('/learning-categories')) {
          throw const SocketException('offline');
        }
        return _httpResponse(
          _response({
            'books': [changedBook],
            'pagination': {
              'page': 1,
              'per_page': 20,
              'total': 1,
              'total_pages': 1,
            },
          }),
        );
      }),
    );

    final result = await LearningCatalogRepository(
      apiClient: api,
      cacheRepository: cache,
    ).load(query);

    expect(result.source, LearningCatalogueSource.cached);
    expect(result.books.single.title, 'Bible Study');
    expect((await cache.read(query))?.books.single.title, 'Bible Study');
  });

  test('book detail request falls back to the freshest cached copy offline',
      () async {
    final query = LearningCatalogQuery();
    final cache = LearningCatalogCacheRepository(
      databaseService,
      clock: () => DateTime.utc(2026, 12, 1),
    );
    await cache.save(
      query: query,
      page: LearningCatalogPage(
        books: [LearningBook.fromJson(_bookJson)],
        pagination: const LearningPagination(
          page: 1,
          perPage: 20,
          total: 1,
          totalPages: 1,
        ),
        schemaVersion: '1.0',
      ),
      categories: const [],
      refreshedAt: DateTime.utc(2026, 12, 1),
    );
    final repository = LearningCatalogRepository(
      apiClient: LearningCatalogApiClient(
        transport: _FakeTransport(
          (_) async => throw const SocketException('offline'),
        ),
      ),
      cacheRepository: cache,
      clock: () => DateTime.utc(2026, 12, 1),
    );

    final details = await repository.bookDetails(42);

    expect(details.book.id, 42);
    expect(details.source, LearningCatalogueSource.cached);
    expect(details.isStale, false);
    expect(details.refreshError?.type, LearningCatalogErrorType.offline);
  });

  test('download metadata survives restart and does not depend on login',
      () async {
    final pdf = File(path.join(directory.path, 'offline.pdf'));
    await pdf.writeAsString('not used as a real PDF in this metadata test');
    final repository = DownloadedBookRepository(databaseService);
    await repository.save(
      DownloadedBook(
        id: 42,
        title: 'Bible Study',
        author: 'A. Writer',
        description: '',
        localPdfPath: pdf.path,
        downloadCompletedAt: DateTime.utc(2025, 1, 1),
      ),
    );

    await databaseService.close();
    databaseService =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final loaded = await DownloadedBookRepository(databaseService).all();

    expect(loaded.single.id, 42);
    expect(loaded.single.localFileAvailable, isTrue);
    final recorded =
        await DownloadedBookRepository(databaseService).recordOpened(
      42,
      clock: () => DateTime.utc(2025, 2, 1),
    );
    expect(recorded.openCount, 1);
  });

  test('missing local PDF remains visible as unavailable metadata', () async {
    await DownloadedBookRepository(databaseService).save(
      DownloadedBook(
        id: 19,
        title: 'Missing file',
        author: 'Writer',
        description: '',
        localPdfPath: path.join(directory.path, 'missing.pdf'),
        downloadCompletedAt: DateTime.utc(2025, 1, 1),
      ),
    );

    final loaded = await DownloadedBookRepository(databaseService).all();
    expect(loaded.single.localFileAvailable, isFalse);
    await expectLater(
      DownloadedBookRepository(databaseService).recordOpened(19),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('storage uses app documents directory and sanitizes PDF filenames',
      () async {
    const contents = 'hash me';
    final file = File(path.join(directory.path, 'hash-me.pdf'));
    await file.writeAsString(contents);
    final storage = LearningCenterStorage(
      documentsDirectoryProvider: () async => directory,
    );
    final resolved = await storage.resolveBookPath(
      bookId: 7,
      suggestedFilename: r'..\unsafe name.pdf',
    );

    expect(resolved,
        startsWith(path.join(directory.path, 'eden_learning_center')));
    expect(path.basename(resolved), '7_unsafe_name.pdf');
    expect(await storage.fileExists(file.path), isTrue);
    expect(await storage.fileSize(file.path), contents.length);
    expect(
      await storage.sha256(file.path),
      sha256.convert(utf8.encode(contents)).toString(),
    );
    expect(await storage.availableStorageBytes(), isNull);
  });
}
