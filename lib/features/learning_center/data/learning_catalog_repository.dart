import 'learning_catalog_api_client.dart';
import 'learning_catalog_cache_repository.dart';
import 'learning_book_notification_repository.dart';
import '../domain/learning_book.dart';
import '../domain/learning_category.dart';

enum LearningCatalogueSource { live, cached }

class LearningBookDetailsResult {
  const LearningBookDetailsResult({
    required this.book,
    required this.source,
    required this.refreshedAt,
    required this.isStale,
    this.refreshError,
  });

  final LearningBook book;
  final LearningCatalogueSource source;
  final DateTime refreshedAt;
  final bool isStale;
  final LearningCatalogException? refreshError;
}

class LearningCatalogueResult {
  LearningCatalogueResult({
    required this.books,
    required this.categories,
    required this.pagination,
    required this.schemaVersion,
    required this.refreshedAt,
    required this.source,
    required this.isStale,
    this.refreshError,
  });

  final List<LearningBook> books;
  final List<LearningCategory> categories;
  final LearningPagination pagination;
  final String schemaVersion;
  final DateTime refreshedAt;
  final LearningCatalogueSource source;
  final bool isStale;
  final LearningCatalogException? refreshError;

  bool get isCached => source == LearningCatalogueSource.cached;
}

class LearningCatalogRepository {
  LearningCatalogRepository({
    required LearningCatalogApiClient apiClient,
    required LearningCatalogCacheRepository cacheRepository,
    LearningBookNotificationRepository? notificationRepository,
    void Function()? onNotificationsChanged,
    DateTime Function()? clock,
  })  : _apiClient = apiClient,
        _cacheRepository = cacheRepository,
        _notificationRepository = notificationRepository,
        _onNotificationsChanged = onNotificationsChanged,
        _clock = clock ?? DateTime.now;

  final LearningCatalogApiClient _apiClient;
  final LearningCatalogCacheRepository _cacheRepository;
  final LearningBookNotificationRepository? _notificationRepository;
  final void Function()? _onNotificationsChanged;
  final DateTime Function() _clock;

  Future<LearningCatalogueResult> load(
    LearningCatalogQuery query, {
    bool refresh = true,
  }) async {
    final previous = await _cacheRepository.read(query);
    if (!refresh && previous != null) return _fromCache(previous);

    try {
      final page = await _apiClient.fetchBooks(query);
      final categories = await _apiClient.fetchCategories();
      final refreshedAt = _clock().toUtc();
      await _cacheRepository.save(
        query: query,
        page: page,
        categories: categories,
        refreshedAt: refreshedAt,
      );
      final notificationsCreated =
          await _notificationRepository?.observeFreshBooks(
        page.books,
        observedAt: refreshedAt,
      );
      if (notificationsCreated == true) _onNotificationsChanged?.call();
      return LearningCatalogueResult(
        books: page.books,
        categories: categories,
        pagination: page.pagination,
        schemaVersion: page.schemaVersion,
        refreshedAt: refreshedAt,
        source: LearningCatalogueSource.live,
        isStale: false,
      );
    } on LearningCatalogException catch (error) {
      if (previous != null) {
        return LearningCatalogueResult(
          books: previous.books,
          categories: previous.categories,
          pagination: previous.pagination,
          schemaVersion: previous.schemaVersion,
          refreshedAt: previous.refreshedAt,
          source: LearningCatalogueSource.cached,
          isStale: previous.stale,
          refreshError: error,
        );
      }
      rethrow;
    }
  }

  Future<LearningBookDetailsResult> bookDetails(int id) async {
    try {
      return LearningBookDetailsResult(
        book: await _apiClient.fetchBook(id),
        source: LearningCatalogueSource.live,
        refreshedAt: _clock().toUtc(),
        isStale: false,
      );
    } on LearningCatalogException catch (error) {
      if (error.type == LearningCatalogErrorType.badRequest) rethrow;
      final cached = await _cacheRepository.findBook(id);
      if (cached != null) {
        return LearningBookDetailsResult(
          book: cached.book,
          source: LearningCatalogueSource.cached,
          refreshedAt: cached.refreshedAt,
          isStale: cached.stale,
          refreshError: error,
        );
      }
      final notificationBook =
          await _notificationRepository?.findBookSnapshot(id);
      if (notificationBook != null) {
        return LearningBookDetailsResult(
          book: notificationBook,
          source: LearningCatalogueSource.cached,
          refreshedAt: _clock().toUtc(),
          isStale: true,
          refreshError: error,
        );
      }
      rethrow;
    }
  }

  LearningCatalogueResult _fromCache(CachedLearningCatalogue cached) =>
      LearningCatalogueResult(
        books: cached.books,
        categories: cached.categories,
        pagination: cached.pagination,
        schemaVersion: cached.schemaVersion,
        refreshedAt: cached.refreshedAt,
        source: LearningCatalogueSource.cached,
        isStale: cached.stale,
      );
}
