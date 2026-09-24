import 'package:eden_bible/app/providers/database_providers.dart';
import 'package:eden_bible/app/providers/settings_providers.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:eden_bible/features/bible/data/bible_search_repository.dart';
import 'package:eden_bible/features/bible/presentation/bible_reader_screen.dart';
import 'package:eden_bible/features/bible/presentation/bible_search_screen.dart';
import 'package:eden_bible/features/bible/presentation/deep_research_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBibleRepository extends BibleRepository {
  _FakeBibleRepository() : super(EdenDatabaseService());

  @override
  Future<List<BibleLocation>> availableLocations() async => const [
    BibleLocation(book: 'John', chapter: 3),
  ];

  @override
  Future<List<BibleVerse>> loadChapter({required String book, required int chapter}) async => const [
    BibleVerse(book: 'John', chapter: 3, verse: 16, text: 'For God so loved the world that he gave his one and only Son.'),
    BibleVerse(book: 'John', chapter: 3, verse: 17, text: 'For God did not send his Son into the world to condemn the world, but to save the world.'),
  ];
}

class _FakeBibleSearchRepository extends BibleSearchRepository {
  _FakeBibleSearchRepository() : super(EdenDatabaseService());

  @override
  Future<List<BibleSearchResult>> search(
    String query, {
    int limit = 30,
    int offset = 0,
    String? translation,
  }) async => [
    BibleSearchResult(
      verse: const BibleVerse(book: 'John', chapter: 3, verse: 16, text: 'For God so loved the world that he gave his one and only Son.'),
      total: 1,
    ),
  ];
}

class _FakeResearchBibleRepository extends BibleRepository {
  _FakeResearchBibleRepository() : super(EdenDatabaseService());

  @override
  Future<DatabaseDiagnostics> inspectDatabase() async => const DatabaseDiagnostics(
    fileExists: true,
    path: '/tmp/eden.db',
    sizeBytes: 1024,
    opened: true,
    integrity: 'ok',
    foreignKeyViolations: [],
    userVersion: 1,
    objects: [],
    tables: [],
    categories: {
      'Bible text tables': ['bible_verses'],
      'book tables': ['books'],
      'chapter tables': ['chapters'],
      'verse tables': ['verses'],
      'FTS5 tables': [],
    },
  );

  @override
  Future<List<BibleVerse>> loadChapter({required String book, required int chapter}) async => const [
    BibleVerse(book: 'John', chapter: 3, verse: 14, text: 'And as Moses lifted up the serpent in the wilderness.'),
    BibleVerse(book: 'John', chapter: 3, verse: 15, text: 'Even so must the Son of Man be lifted up.'),
    BibleVerse(book: 'John', chapter: 3, verse: 16, text: 'For God so loved the world that he gave his one and only Son.'),
  ];
}

class _TestSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState();
}

class _FakeStudyRepository extends UserStudyRepository {
  _FakeStudyRepository() : super(UserDatabaseService());

  @override
  Future<ReadingProgress?> latestProgress() async => null;
}

void main() {
  testWidgets('Bible reader renders chapter location and Scripture text with clear hierarchy', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider.overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('John'), findsWidgets);
    expect(find.text('Chapter 3'), findsOneWidget);

    final verseText = tester.widgetList<RichText>(find.byType(RichText)).map((text) => text.text.toPlainText()).join('\n');
    expect(verseText, contains('For God so loved the world that he gave his one and only Son.'));
  });

  testWidgets('Bible reader uses a stable location header for chapter navigation', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider.overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );

    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('bible_reader_header')), findsOneWidget);
    expect(find.text('Chapter 3'), findsOneWidget);
  });

  testWidgets('Bible search shows references and result text', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleSearchRepositoryProvider.overrideWith((ref) => _FakeBibleSearchRepository()),
          userStudyRepositoryProvider.overrideWith((ref) => _FakeStudyRepository()),
        ],
        child: const MaterialApp(home: BibleSearchScreen()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'God');
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('bible_search_results')), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);

    final richText = tester.widgetList<RichText>(find.byType(RichText)).map((text) => text.text.toPlainText()).join('\n');
    expect(richText, contains('For God so loved the world that he gave his one and only Son.'));
  });

  testWidgets('Deep Research shows the trust and domain hierarchy without waiting for a settle loop', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeResearchBibleRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DeepResearchScreen(),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Trust model'), findsOneWidget);
    expect(find.textContaining('Verified domains'), findsOneWidget);
  });
}
