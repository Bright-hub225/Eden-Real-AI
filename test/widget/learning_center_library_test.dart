import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/app/providers/learning_center_providers.dart';
import 'package:eden_bible/features/learning_center/data/downloaded_book_library_service.dart';
import 'package:eden_bible/features/learning_center/data/learning_center_storage.dart';
import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_category.dart';
import 'package:eden_bible/features/learning_center/presentation/downloaded_book_details_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/downloaded_books_screen.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_center_storage_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

DownloadedBookLibraryEntry _entry({
  required int id,
  required String title,
  required DateTime downloadedAt,
  DateTime? lastOpenedAt,
  int openCount = 0,
  int fileSizeBytes = 1024,
  LearningBookFileStatus fileStatus = LearningBookFileStatus.available,
  String description = 'An offline description.',
}) =>
    DownloadedBookLibraryEntry(
      book: DownloadedBook(
        id: id,
        title: title,
        author: 'A. Writer',
        description: description,
        categories: const [
          LearningCategory(
            id: 1,
            name: 'Biblical Studies',
            slug: 'biblical-studies',
          ),
        ],
        localPdfPath: 'local/book-$id.pdf',
        fileSizeBytes: fileSizeBytes,
        downloadCompletedAt: downloadedAt,
        lastOpenedAt: lastOpenedAt,
        openCount: openCount,
        localFileAvailable: fileStatus == LearningBookFileStatus.available,
      ),
      fileStatus: fileStatus,
      actualFileSizeBytes:
          fileStatus == LearningBookFileStatus.missing ? null : fileSizeBytes,
      fileStatusMessage: fileStatus == LearningBookFileStatus.available
          ? null
          : 'File status details.',
    );

Widget _app({
  required Widget child,
  List<DownloadedBookLibraryEntry> entries = const [],
  LearningCenterStorageReport? storageReport,
}) =>
    ProviderScope(
      overrides: [
        downloadedBookLibraryProvider.overrideWith((ref) async => entries),
        learningCenterStorageReportProvider.overrideWith(
          (ref) async =>
              storageReport ??
              LearningCenterStorageReport(
                books: entries,
                untrackedFiles: const [],
              ),
        ),
      ],
      child: MaterialApp(
        theme: EdenTheme.light,
        darkTheme: EdenTheme.dark,
        home: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('tapping an available library book opens its PDF reader',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final entry = _entry(
      id: 21,
      title: 'Book that opens',
      downloadedAt: DateTime.utc(2026, 12, 1),
    );
    final router = GoRouter(
      initialLocation: '/library',
      routes: [
        GoRoute(
          path: '/library',
          builder: (_, __) => const Scaffold(
            body: DownloadedBooksScreen(),
          ),
        ),
        GoRoute(
          path: '/learning-center/reader/:id',
          builder: (_, state) => Scaffold(
            body: Text('Reader for ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downloadedBookLibraryProvider.overrideWith((ref) async => [entry]),
          learningCenterStorageReportProvider.overrideWith(
            (ref) async => LearningCenterStorageReport(
              books: [entry],
              untrackedFiles: const [],
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Book that opens'));
    await tester.pumpAndSettle();

    expect(find.text('Reader for 21'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('downloaded library searches and sorts local book records',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final entries = [
      _entry(
        id: 1,
        title: 'Zebra Study',
        downloadedAt: DateTime.utc(2026, 12, 1),
      ),
      _entry(
        id: 2,
        title: 'Alpha Study',
        downloadedAt: DateTime.utc(2026, 12, 2),
      ),
    ];
    await tester.pumpWidget(_app(
      child: const DownloadedBooksScreen(),
      entries: entries,
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Downloaded PDFs stay in Eden'),
        findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Alpha Study').first).dy,
      lessThan(tester.getTopLeft(find.text('Zebra Study').first).dy),
    );
    await tester.enterText(
      find.byType(TextField),
      'zebra',
    );
    await tester.pumpAndSettle();
    expect(find.text('Zebra Study'), findsOneWidget);
    expect(find.text('Alpha Study'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<DownloadedBookSort>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title (A-Z)').last);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Alpha Study').first).dy,
      lessThan(tester.getTopLeft(find.text('Zebra Study').first).dy),
    );
  });

  testWidgets('downloaded book details come from local metadata',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final entry = _entry(
      id: 7,
      title: 'Local study guide',
      downloadedAt: DateTime.utc(2026, 12, 1),
      lastOpenedAt: DateTime.utc(2026, 12, 3),
      openCount: 2,
    );
    await tester.pumpWidget(_app(
      child: const DownloadedBookDetailsScreen(bookId: 7),
      entries: [entry],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Local study guide'), findsOneWidget);
    expect(find.text('An offline description.'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Available offline'), findsOneWidget);
    expect(find.text('Open PDF in reader'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing PDF offers a re-download path', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final missing = _entry(
      id: 11,
      title: 'Missing local book',
      downloadedAt: DateTime.utc(2026, 12, 1),
      fileStatus: LearningBookFileStatus.missing,
    );

    await tester.pumpWidget(_app(
      child: const DownloadedBookDetailsScreen(bookId: 11),
      entries: [missing],
    ));
    await tester.pumpAndSettle();

    expect(find.text('PDF missing'), findsOneWidget);
    expect(find.text('Find book to re-download'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('storage view reports measured totals and missing files',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final available = _entry(
      id: 8,
      title: 'Stored PDF',
      downloadedAt: DateTime.utc(2026, 12, 1),
      fileSizeBytes: 1200,
    );
    final missing = _entry(
      id: 9,
      title: 'Missing PDF',
      downloadedAt: DateTime.utc(2026, 12, 2),
      fileStatus: LearningBookFileStatus.missing,
    );
    final report = LearningCenterStorageReport(
      books: [available, missing],
      untrackedFiles: const [],
    );
    await tester.pumpWidget(_app(
      child: const LearningCenterStorageScreen(),
      entries: [available, missing],
      storageReport: report,
    ));
    await tester.pumpAndSettle();

    expect(find.text('Downloaded book records'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1.2 KB'), findsOneWidget);
    expect(find.text('Missing PDF'), findsOneWidget);
    expect(find.textContaining('File missing'), findsOneWidget);
    expect(find.textContaining('Available device storage is not reported'),
        findsOneWidget);
  });

  testWidgets('delete-all asks for confirmation and explains consequences',
      (tester) async {
    final entry = _entry(
      id: 10,
      title: 'Book to preserve',
      downloadedAt: DateTime.utc(2026, 12, 1),
    );
    await tester.pumpWidget(_app(
      child: const LearningCenterStorageScreen(),
      entries: [entry],
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete all downloaded books'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all downloaded books?'), findsOneWidget);
    expect(find.textContaining('This permanently deletes every downloaded PDF'),
        findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Book to preserve'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
