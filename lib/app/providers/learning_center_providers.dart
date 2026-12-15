import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/learning_center/application/learning_book_download_controller.dart';
import '../../features/learning_center/data/learning_book_download_service.dart';
import '../../features/learning_center/data/learning_book_notification_repository.dart';
import '../../features/learning_center/data/downloaded_book_repository.dart';
import '../../features/learning_center/data/downloaded_book_library_service.dart';
import '../../features/learning_center/data/learning_catalog_api_client.dart';
import '../../features/learning_center/data/learning_catalog_cache_repository.dart';
import '../../features/learning_center/data/learning_catalog_repository.dart';
import '../../features/learning_center/data/learning_center_storage.dart';
import '../../features/learning_center/domain/downloaded_book.dart';
import '../../features/learning_center/domain/learning_book.dart';
import '../../features/learning_center/domain/learning_book_notification.dart';
import '../../features/learning_center/domain/learning_category.dart';
import '../../features/settings/application/settings_controller.dart';
import 'user_data_providers.dart';

final learningCatalogApiClientProvider =
    Provider<LearningCatalogApiClient>((ref) {
  final client = LearningCatalogApiClient();
  ref.onDispose(client.close);
  return client;
});

final learningCatalogCacheRepositoryProvider =
    Provider<LearningCatalogCacheRepository>(
  (ref) => LearningCatalogCacheRepository(
    ref.watch(userDatabaseServiceProvider),
  ),
);

final learningBookNotificationRepositoryProvider =
    Provider<LearningBookNotificationRepository>(
  (ref) => LearningBookNotificationRepository(
    ref.watch(userDatabaseServiceProvider),
  ),
);

final learningBookNotificationsProvider = AsyncNotifierProvider<
    LearningBookNotificationsController, List<LearningBookNotification>>(
  LearningBookNotificationsController.new,
);

final learningBookNotificationUnreadCountProvider = Provider<int>((ref) {
  final enabled = ref
          .watch(settingsProvider)
          .valueOrNull
          ?.learningCenterNewBookNotifications ??
      true;
  if (!enabled) return 0;
  return ref
          .watch(learningBookNotificationsProvider)
          .valueOrNull
          ?.where((notification) => !notification.isRead)
          .length ??
      0;
});

class LearningBookNotificationsController
    extends AsyncNotifier<List<LearningBookNotification>> {
  LearningBookNotificationRepository get _repository =>
      ref.read(learningBookNotificationRepositoryProvider);

  @override
  Future<List<LearningBookNotification>> build() => _repository.load();

  Future<void> markRead(int bookId) async {
    await _repository.markRead(bookId);
    state = AsyncData([
      for (final notification
          in state.valueOrNull ?? const <LearningBookNotification>[])
        LearningBookNotification(
          book: notification.book,
          createdAt: notification.createdAt,
          isRead: notification.isRead || notification.book.id == bookId,
        ),
    ]);
  }

  Future<void> markAllRead() async {
    await _repository.markAllRead();
    state = AsyncData([
      for (final notification
          in state.valueOrNull ?? const <LearningBookNotification>[])
        LearningBookNotification(
          book: notification.book,
          createdAt: notification.createdAt,
          isRead: true,
        ),
    ]);
  }
}

final learningCatalogRepositoryProvider = Provider<LearningCatalogRepository>(
  (ref) => LearningCatalogRepository(
    apiClient: ref.watch(learningCatalogApiClientProvider),
    cacheRepository: ref.watch(learningCatalogCacheRepositoryProvider),
    notificationRepository:
        ref.watch(learningBookNotificationRepositoryProvider),
    onNotificationsChanged: () =>
        ref.invalidate(learningBookNotificationsProvider),
  ),
);

final downloadedBookRepositoryProvider = Provider<DownloadedBookRepository>(
  (ref) => DownloadedBookRepository(ref.watch(userDatabaseServiceProvider)),
);

final downloadedBookLibraryServiceProvider =
    Provider<DownloadedBookLibraryService>(
  (ref) => DownloadedBookLibraryService(
    repository: ref.watch(downloadedBookRepositoryProvider),
    storage: ref.watch(learningCenterStorageProvider),
  ),
);

final learningCenterStorageProvider =
    Provider<LearningCenterStorage>((ref) => LearningCenterStorage());

final learningBookDownloadServiceProvider =
    Provider<LearningBookDownloadService>(
  (ref) => LearningBookDownloadService(
    storage: ref.watch(learningCenterStorageProvider),
  ),
);

final learningBookDownloadControllerProvider = StateNotifierProvider<
    LearningBookDownloadController, Map<int, LearningBookDownloadState>>(
  (ref) => LearningBookDownloadController(
    downloadService: ref.watch(learningBookDownloadServiceProvider),
    downloadedBookRepository: ref.watch(downloadedBookRepositoryProvider),
    storage: ref.watch(learningCenterStorageProvider),
    onLibraryChanged: () {
      ref
        ..invalidate(downloadedBooksProvider)
        ..invalidate(downloadedBookLibraryProvider)
        ..invalidate(learningCenterStorageReportProvider);
    },
  ),
);

final learningCatalogQueryProvider =
    StateProvider<LearningCatalogQuery>((ref) => LearningCatalogQuery());

final learningCatalogHomeQueryProvider = Provider<LearningCatalogQuery>(
  (ref) => LearningCatalogQuery(perPage: 20),
);

final learningCatalogueProvider = FutureProvider.autoDispose
    .family<LearningCatalogueResult, LearningCatalogQuery>(
  (ref, query) => ref.watch(learningCatalogRepositoryProvider).load(query),
);

final learningFeaturedCatalogueProvider =
    FutureProvider.autoDispose<LearningCatalogueResult>(
  (ref) => ref.watch(learningCatalogRepositoryProvider).load(
        LearningCatalogQuery(
          perPage: 5,
          featured: true,
        ),
      ),
);

final learningBookDetailsProvider =
    FutureProvider.autoDispose.family<LearningBookDetailsResult, int>(
  (ref, id) => ref.watch(learningCatalogRepositoryProvider).bookDetails(id),
);

final learningCatalogueBooksProvider =
    Provider<AsyncValue<List<LearningBook>>>((ref) {
  return ref
      .watch(learningCatalogueProvider(ref.watch(learningCatalogQueryProvider)))
      .whenData((result) => result.books);
});

final learningCatalogueCategoriesProvider =
    Provider<AsyncValue<List<LearningCategory>>>((ref) {
  return ref
      .watch(learningCatalogueProvider(ref.watch(learningCatalogQueryProvider)))
      .whenData((result) => result.categories);
});

final downloadedBooksProvider = FutureProvider<List<DownloadedBook>>(
  (ref) => ref.watch(downloadedBookRepositoryProvider).all(),
);

final downloadedBookLibraryProvider =
    FutureProvider<List<DownloadedBookLibraryEntry>>(
  (ref) => ref.watch(downloadedBookLibraryServiceProvider).loadLibrary(),
);

final learningCenterStorageReportProvider =
    FutureProvider<LearningCenterStorageReport>(
  (ref) => ref.watch(downloadedBookLibraryServiceProvider).inspectStorage(),
);
