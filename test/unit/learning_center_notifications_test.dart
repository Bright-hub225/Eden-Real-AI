import 'dart:convert';
import 'dart:io';

import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/learning_center/data/learning_book_notification_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_cache_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_repository.dart';
import 'package:eden_bible/features/settings/data/settings_repository.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late String databasePath;
  late UserDatabaseService databaseService;

  setUp(() async {
    directory =
        await Directory.systemTemp.createTemp('eden_learning_notifications_');
    databasePath = path.join(directory.path, UserDatabaseService.databaseName);
    databaseService =
        UserDatabaseService(databasePathProvider: () async => databasePath);
  });

  tearDown(() async {
    await databaseService.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('new books are detected once and read state persists locally', () async {
    var now = DateTime.utc(2025, 1, 1, 12);
    var books = [_book(1, 'Existing book', '2024-12-01T00:00:00Z')];
    var failRequests = false;
    final notificationRepository =
        LearningBookNotificationRepository(databaseService);
    final catalog = _catalog(
      databaseService: databaseService,
      notificationRepository: notificationRepository,
      clock: () => now,
      books: () => books,
      failRequests: () => failRequests,
    );

    final baseline = await catalog.load(LearningCatalogQuery());
    expect(baseline.source, LearningCatalogueSource.live);
    expect(await notificationRepository.load(), isEmpty);

    now = DateTime.utc(2025, 1, 2, 12);
    books = [
      _book(
        1,
        'Existing book, revised description',
        '2024-12-01T00:00:00Z',
        updatedAt: '2025-01-02T00:00:00Z',
      ),
      _book(2, 'New book', '2025-01-02T00:00:00Z'),
    ];
    await catalog.load(LearningCatalogQuery());
    expect(
        (await notificationRepository.load()).map((item) => item.book.id), [2]);

    books = [
      _book(
        1,
        'Existing book, updated again',
        '2024-12-01T00:00:00Z',
        updatedAt: '2025-01-03T00:00:00Z',
      ),
      _book(
        2,
        'New book, revised description',
        '2025-01-02T00:00:00Z',
        updatedAt: '2025-01-03T00:00:00Z',
      ),
    ];
    now = DateTime.utc(2025, 1, 3, 12);
    await catalog.load(LearningCatalogQuery());
    expect(
        (await notificationRepository.load()).map((item) => item.book.id), [2]);

    failRequests = true;
    final offline = await catalog.load(LearningCatalogQuery());
    expect(offline.source, LearningCatalogueSource.cached);
    expect((await notificationRepository.load()).single.isRead, isFalse);

    await notificationRepository.markRead(2);
    await databaseService.close();
    databaseService =
        UserDatabaseService(databasePathProvider: () async => databasePath);
    final restartedRepository =
        LearningBookNotificationRepository(databaseService);
    expect((await restartedRepository.load()).single.isRead, isTrue);
    expect(await restartedRepository.unreadCount(), 0);

    failRequests = false;
    now = DateTime.utc(2025, 1, 4, 12);
    books = [
      ...books,
      _book(3, 'Another new book', '2025-01-04T00:00:00Z'),
    ];
    await _catalog(
      databaseService: databaseService,
      notificationRepository: restartedRepository,
      clock: () => now,
      books: () => books,
      failRequests: () => failRequests,
    ).load(LearningCatalogQuery());
    await restartedRepository.markAllRead();
    expect(await restartedRepository.unreadCount(), 0);
    expect((await restartedRepository.load()).every((item) => item.isRead),
        isTrue);
  });

  test('new uploads use updated_at when publication date is older', () async {
    var now = DateTime.utc(2025, 2, 1, 12);
    var books = [
      _book(10, 'Existing book', '2025-01-01T00:00:00Z'),
    ];
    final notifications = LearningBookNotificationRepository(databaseService);
    final catalog = _catalog(
      databaseService: databaseService,
      notificationRepository: notifications,
      clock: () => now,
      books: () => books,
      failRequests: () => false,
    );

    await catalog.load(LearningCatalogQuery());
    now = DateTime.utc(2025, 2, 2, 12);
    books = [
      ...books,
      _book(
        11,
        'Newly uploaded book',
        '2024-06-01T00:00:00Z',
        updatedAt: '2025-02-02T00:00:00Z',
      ),
      _book(
        12,
        'Book without a publication date',
        null,
        updatedAt: '2025-02-02T00:00:00Z',
      ),
    ];

    await catalog.load(LearningCatalogQuery());

    final items = await notifications.load();
    expect(items.map((item) => item.book.id).toSet(), {11, 12});
    expect(
      items.map((item) => item.book.title),
      containsAll([
        'Newly uploaded book',
        'Book without a publication date',
      ]),
    );
  });

  test('notification preference is device-wide and disables new alerts',
      () async {
    var now = DateTime.utc(2025, 2, 1, 12);
    var books = [_book(10, 'Baseline book', '2025-01-01T00:00:00Z')];
    final notifications = LearningBookNotificationRepository(databaseService);
    final catalog = _catalog(
      databaseService: databaseService,
      notificationRepository: notifications,
      clock: () => now,
      books: () => books,
      failRequests: () => false,
    );
    await catalog.load(LearningCatalogQuery());

    final firstAccount =
        SettingsRepository(databaseService, accountId: 'account-a');
    await firstAccount.saveLearningCenterNewBookNotifications(false);
    now = DateTime.utc(2025, 2, 2, 12);
    books = [
      ...books,
      _book(11, 'Published while disabled', '2025-02-02T00:00:00Z'),
    ];
    await catalog.load(LearningCatalogQuery());
    expect(await notifications.load(), isEmpty);

    final secondAccount =
        SettingsRepository(databaseService, accountId: 'account-b');
    expect(
      (await secondAccount.loadSettings()).learningCenterNewBookNotifications,
      isFalse,
    );
    await secondAccount.saveLearningCenterNewBookNotifications(true);
    now = DateTime.utc(2025, 2, 3, 12);
    await catalog.load(LearningCatalogQuery());
    expect(await notifications.load(), isEmpty);
  });
}

LearningCatalogRepository _catalog({
  required UserDatabaseService databaseService,
  required LearningBookNotificationRepository notificationRepository,
  required DateTime Function() clock,
  required List<Map<String, Object?>> Function() books,
  required bool Function() failRequests,
}) =>
    LearningCatalogRepository(
      apiClient: LearningCatalogApiClient(
        transport: _FakeTransport((uri) async {
          if (failRequests()) throw const SocketException('offline');
          final payload = uri.path.endsWith('/learning-categories')
              ? {'categories': <Object>[]}
              : {
                  'books': books(),
                  'pagination': {
                    'page': 1,
                    'per_page': 20,
                    'total': books().length,
                    'total_pages': books().isEmpty ? 0 : 1,
                  },
                };
          return LearningCatalogHttpResponse(
            statusCode: HttpStatus.ok,
            body: jsonEncode({
              'success': true,
              'schema_version': '1.0',
              ...payload,
            }),
            finalUri: uri,
          );
        }),
      ),
      cacheRepository: LearningCatalogCacheRepository(databaseService),
      notificationRepository: notificationRepository,
      clock: clock,
    );

Map<String, Object?> _book(
  int id,
  String title,
  String? publicationDate, {
  String? updatedAt,
}) =>
    {
      'id': id,
      'title': title,
      'author': 'Eden Press',
      'description': 'A book for the Learning Center.',
      'featured': false,
      'publication_date': publicationDate,
      'updated_at': updatedAt,
      'categories': <Object>[],
      'keywords': <String>[],
      'cover': null,
      'pdf': {'url': 'https://awakeningchristian.org/book-$id.pdf'},
    };
