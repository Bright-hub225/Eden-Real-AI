import 'dart:async';

import 'package:eden_bible/app/app_theme.dart';
import 'package:eden_bible/app/providers/learning_center_providers.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_repository.dart';
import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_category.dart';
import 'package:eden_bible/features/learning_center/presentation/learning_center_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/learning_center_fixtures.dart';

Widget _learningCenterApp({
  required Future<LearningCatalogueResult> Function(LearningCatalogQuery)
      loadCatalogue,
  List<LearningBook> featuredBooks = const [],
  List<LearningCategory> categories = const [],
  List<DownloadedBook> downloadedBooks = const [],
  ThemeMode themeMode = ThemeMode.light,
}) =>
    ProviderScope(
      overrides: [
        learningCatalogueProvider.overrideWith(
          (ref, query) => loadCatalogue(query),
        ),
        learningFeaturedCatalogueProvider.overrideWith(
          (ref) async => learningCatalogueFixture(
            books: featuredBooks,
            categories: categories,
          ),
        ),
        downloadedBooksProvider.overrideWith((ref) async => downloadedBooks),
      ],
      child: MaterialApp(
        theme: EdenTheme.light,
        darkTheme: EdenTheme.dark,
        themeMode: themeMode,
        home: const Scaffold(body: EdenLearningCenterScreen()),
      ),
    );

void main() {
  testWidgets(
      'home presents real featured, dated releases, categories and library',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final category = const LearningCategory(
      id: 8,
      name: 'Biblical Languages',
      slug: 'biblical-languages',
    );
    final featured = learningBookFixture(
      id: 8,
      title: 'Featured language guide',
      featured: true,
      categories: [category],
      publicationDate: DateTime.utc(2026, 12, 1),
      coverUrl: null,
    );
    final undated = learningBookFixture(
      id: 9,
      title: 'Book without publication date',
      publicationDate: null,
      featured: false,
    );
    await tester.pumpWidget(
      _learningCenterApp(
        loadCatalogue: (_) async => learningCatalogueFixture(
          books: [featured, undated],
          categories: [category],
        ),
        featuredBooks: [featured],
        categories: [category],
        downloadedBooks: [downloadedBookFixture(id: 8, title: featured.title)],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Eden Learning Center'), findsOneWidget);
    expect(find.text('Featured books'), findsOneWidget);
    expect(find.text('Featured language guide'), findsWidgets);
    expect(find.text('New releases'), findsOneWidget);
    expect(find.text('Browse categories'), findsOneWidget);
    expect(find.text('Biblical Languages'), findsWidgets);
    expect(find.text('Available books'), findsOneWidget);
    expect(find.text('My downloaded books'), findsOneWidget);
    expect(find.text('Book without publication date'), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_outlined), findsWidgets);
    expect(tester.takeException(), isNull);
    expect(find.text('My downloaded books'), findsOneWidget);
  });

  testWidgets('featured section is omitted when the catalogue has none',
      (tester) async {
    await tester.pumpWidget(
      _learningCenterApp(
        loadCatalogue: (_) async => learningCatalogueFixture(
          books: [learningBookFixture()],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Featured books'), findsNothing);
  });

  testWidgets('honest empty and cached states are identifiable',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _learningCenterApp(
        loadCatalogue: (_) async => learningCatalogueFixture(
          source: LearningCatalogueSource.cached,
          isStale: true,
          refreshedAt: DateTime.utc(2026, 11, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved catalogue'), findsOneWidget);
    expect(find.textContaining('Stale'), findsOneWidget);
    expect(find.text('No books are currently available in the catalogue.'),
        findsOneWidget);
    expect(find.textContaining('Publication dates are not available yet'),
        findsOneWidget);
    expect(find.text('Books saved on this device will appear here.'),
        findsOneWidget);
  });

  testWidgets('loading and error states do not invent catalogue records',
      (tester) async {
    final pending = Completer<LearningCatalogueResult>();
    await tester.pumpWidget(
      _learningCenterApp(
        loadCatalogue: (_) => pending.future,
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Loading educational book catalogue'),
        findsOneWidget);
    pending.completeError(
      const LearningCatalogException(
        LearningCatalogErrorType.offline,
        'The catalogue is offline.',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('The catalogue is offline.'), findsOneWidget);
    expect(find.text('Featured books'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learning Center supports the dark theme', (tester) async {
    await tester.pumpWidget(
      _learningCenterApp(
        loadCatalogue: (_) async => learningCatalogueFixture(),
        themeMode: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Eden Learning Center'), findsOneWidget);
    expect(
        Theme.of(tester.element(find.text('Eden Learning Center'))).brightness,
        Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
