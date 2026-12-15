import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/app/providers/learning_center_providers.dart';
import 'package:eden_bible/features/learning_center/data/downloaded_book_library_service.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_repository.dart';
import 'package:eden_bible/features/learning_center/data/learning_center_storage.dart';
import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_category.dart';
import 'package:eden_bible/features/learning_center/presentation/downloaded_books_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/downloaded_book_details_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_center_storage_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_book_catalogue_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_book_details_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_book_search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/learning_center_fixtures.dart';

class _MemoryCatalogRepository implements LearningCatalogRepository {
  _MemoryCatalogRepository(this.loadPage);

  final Future<LearningCatalogueResult> Function(LearningCatalogQuery query)
      loadPage;

  @override
  Future<LearningCatalogueResult> load(
    LearningCatalogQuery query, {
    bool refresh = true,
  }) =>
      loadPage(query);

  @override
  Future<LearningBookDetailsResult> bookDetails(int id) {
    throw StateError('No details fixture was provided.');
  }
}

GoRouter _router(String initialLocation) => GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/learning-center',
          builder: (_, __) => const Scaffold(body: Text('Learning home')),
        ),
        GoRoute(
          path: '/learning-center/catalogue',
          builder: (_, __) => const Scaffold(
            body: LearningBookCatalogueScreen(),
          ),
        ),
        GoRoute(
          path: '/learning-center/search',
          builder: (_, __) => const Scaffold(
            body: LearningBookSearchScreen(),
          ),
        ),
        GoRoute(
          path: '/learning-center/books/:id',
          builder: (_, state) => Scaffold(
            body: LearningBookDetailsScreen(
              bookId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ),
        GoRoute(
          path: '/learning-center/downloads',
          builder: (_, __) => const Scaffold(
            body: DownloadedBooksScreen(),
          ),
        ),
        GoRoute(
          path: '/learning-center/downloads/:id',
          builder: (_, state) => Scaffold(
            body: DownloadedBookDetailsScreen(
              bookId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ),
        GoRoute(
          path: '/learning-center/storage',
          builder: (_, __) => const Scaffold(
            body: LearningCenterStorageScreen(),
          ),
        ),
      ],
    );

ProviderContainer _container({
  LearningCatalogQuery? query,
  required Future<LearningCatalogueResult> Function(LearningCatalogQuery)
      loadCatalogue,
  required Future<LearningCatalogueResult> Function() loadFeatured,
  required Future<LearningBookDetailsResult> Function(int id) loadDetails,
  Future<LearningCatalogueResult> Function(LearningCatalogQuery query)?
      repositoryLoader,
  List<DownloadedBook> downloadedBooks = const [],
  List<LearningCatalogQuery>? requestedQueries,
}) {
  final libraryEntries = downloadedBooks
      .map(
        (book) => DownloadedBookLibraryEntry(
          book: book,
          fileStatus: book.localFileAvailable
              ? LearningBookFileStatus.available
              : LearningBookFileStatus.missing,
          actualFileSizeBytes: book.fileSizeBytes,
        ),
      )
      .toList(growable: false);
  return ProviderContainer(
    overrides: [
      learningCatalogQueryProvider.overrideWith(
        (ref) => query ?? LearningCatalogQuery(),
      ),
      learningCatalogueProvider.overrideWith((ref, query) async {
        requestedQueries?.add(query);
        return loadCatalogue(query);
      }),
      learningFeaturedCatalogueProvider.overrideWith((ref) => loadFeatured()),
      learningBookDetailsProvider.overrideWith((ref, id) => loadDetails(id)),
      learningCatalogRepositoryProvider.overrideWith(
        (ref) => _MemoryCatalogRepository((query) {
          final resolve = repositoryLoader;
          if (resolve == null) {
            return Future.error(
              StateError('No repository page fixture was provided.'),
            );
          }
          return resolve(query);
        }),
      ),
      downloadedBooksProvider.overrideWith((ref) async => downloadedBooks),
      downloadedBookLibraryProvider.overrideWith(
        (ref) async => libraryEntries,
      ),
      learningCenterStorageReportProvider.overrideWith(
        (ref) async => LearningCenterStorageReport(
          books: libraryEntries,
          untrackedFiles: const [],
        ),
      ),
    ],
  );
}

LearningBookDetailsResult _detailsResult(
  LearningBook book, {
  LearningCatalogueSource source = LearningCatalogueSource.live,
  bool stale = false,
}) =>
    LearningBookDetailsResult(
      book: book,
      source: source,
      refreshedAt: DateTime.utc(2026, 12, 1),
      isStale: stale,
    );

void main() {
  testWidgets('search debounces requests and clears its query', (tester) async {
    final requested = <LearningCatalogQuery>[];
    final container = _container(
      loadCatalogue: (query) async => learningCatalogueFixture(),
      loadFeatured: () async => learningCatalogueFixture(),
      loadDetails: (id) async => throw StateError('unused'),
      requestedQueries: requested,
    );
    final router = _router('/learning-center/search');
    addTearDown(container.dispose);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: EdenTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hebrew');
    await tester.pump(const Duration(milliseconds: 349));
    expect(container.read(learningCatalogQueryProvider).search, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    expect(container.read(learningCatalogQueryProvider).search, 'hebrew');
    expect(requested.any((query) => query.search == 'hebrew'), isTrue);
    expect(find.text('No books matched that search.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(container.read(learningCatalogQueryProvider).search, isEmpty);
    expect(
      find.text('Enter a title or phrase to search the catalogue.'),
      findsOneWidget,
    );
  });

  testWidgets('catalogue category and sorting controls update API queries',
      (tester) async {
    final category = const LearningCategory(
      id: 2,
      name: 'Hebrew Studies',
      slug: 'hebrew-studies',
    );
    final queries = <LearningCatalogQuery>[];
    final container = _container(
      loadCatalogue: (query) async => learningCatalogueFixture(
        categories: [category],
        books: [
          learningBookFixture(categories: [category])
        ],
      ),
      loadFeatured: () async => learningCatalogueFixture(),
      loadDetails: (id) async => throw StateError('unused'),
      requestedQueries: queries,
    );
    final router = _router('/learning-center/catalogue');
    addTearDown(container.dispose);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: EdenTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Hebrew Studies'));
    await tester.pumpAndSettle();
    expect(container.read(learningCatalogQueryProvider).category,
        'hebrew-studies');
    expect(queries.any((query) => query.category == 'hebrew-studies'), isTrue);

    await tester.tap(find.byType(DropdownButton<LearningCatalogSort>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title').last);
    await tester.pumpAndSettle();
    expect(container.read(learningCatalogQueryProvider).sort,
        LearningCatalogSort.title);
    expect(queries.any((query) => query.sort == LearningCatalogSort.title),
        isTrue);
  });

  testWidgets('catalogue pagination loads more and prevents duplicate books',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final firstBook = learningBookFixture(id: 1, title: 'First book');
    final secondBook = learningBookFixture(id: 2, title: 'Second book');
    final requestedRepositoryPages = <LearningCatalogQuery>[];
    final repo = _MemoryCatalogRepository((query) async {
      if (query.page == 2) {
        return learningCatalogueFixture(
          page: 2,
          total: 3,
          totalPages: 2,
          books: [
            learningBookFixture(id: 1, title: 'Duplicate page record'),
            secondBook,
          ],
        );
      }
      return learningCatalogueFixture(
        books: [firstBook],
        total: 3,
        totalPages: 2,
      );
    });
    final container = _container(
      loadCatalogue: (query) async => learningCatalogueFixture(
        books: [firstBook],
        total: 3,
        totalPages: 2,
      ),
      loadFeatured: () async => learningCatalogueFixture(),
      loadDetails: (id) async => throw StateError('unused'),
      repositoryLoader: (query) {
        requestedRepositoryPages.add(query);
        return repo.loadPage(query);
      },
    );
    final router = _router('/learning-center/catalogue');
    addTearDown(container.dispose);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: EdenTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('First book'), findsOneWidget);
    await tester.tap(find.text('Load more books'));
    await tester.pumpAndSettle();

    expect(
      requestedRepositoryPages.map((query) => query.page),
      [2],
    );
    expect(find.text('Second book'), findsOneWidget);
    expect(find.text('First book'), findsOneWidget);
    expect(find.text('Duplicate page record'), findsNothing);
  });

  testWidgets('book card opens details and back returns to catalogue',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final book = learningBookFixture(
      id: 17,
      title: 'Offline detail test',
      publisher: null,
      language: null,
      pageCount: null,
      edition: null,
      version: null,
      isbn: null,
      shortDescription: null,
      publicationDate: null,
      pdfFileSizeBytes: null,
      coverUrl: null,
    );
    final container = _container(
      loadCatalogue: (query) async => learningCatalogueFixture(books: [book]),
      loadFeatured: () async => learningCatalogueFixture(),
      loadDetails: (id) async => _detailsResult(
        book,
        source: LearningCatalogueSource.cached,
        stale: true,
      ),
    );
    final router = _router('/learning-center/catalogue');
    addTearDown(container.dispose);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: EdenTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .ancestor(
            of: find.text('Offline detail test').first,
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Book details'), findsOneWidget);

    expect(find.text('Book details'), findsOneWidget);
    expect(find.text('A practical resource for studying Scripture.'),
        findsOneWidget);
    expect(find.textContaining('Stale'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('File format'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Download PDF'),
          )
          .onPressed,
      isNotNull,
    );
    expect(find.bySemanticsLabel('No cover available for Offline detail test'),
        findsOneWidget);
    expect(find.text('Publisher'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Available books'), findsOneWidget);
  });

  testWidgets('downloaded library renders local metadata without catalogue',
      (tester) async {
    final localBook =
        downloadedBookFixture(id: 5, title: 'Offline library record');
    final container = _container(
      loadCatalogue: (query) async => throw StateError('catalogue not needed'),
      loadFeatured: () async => throw StateError('catalogue not needed'),
      loadDetails: (id) async => throw StateError('catalogue not needed'),
      downloadedBooks: [localBook],
    );
    final router = _router('/learning-center/downloads');
    addTearDown(container.dispose);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: EdenTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offline library record'), findsOneWidget);
    expect(find.text('Available offline'), findsOneWidget);
  });
}
