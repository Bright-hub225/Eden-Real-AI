import 'dart:async';

import 'package:eden_bible/app/providers/database_providers.dart';
import 'package:eden_bible/app/providers/settings_providers.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:eden_bible/features/bible/data/bible_research_repository.dart';
import 'package:eden_bible/features/bible/data/bible_search_repository.dart';
import 'package:eden_bible/features/bible/data/bible_search_history_repository.dart';
import 'package:eden_bible/features/bible/presentation/bible_reader_screen.dart';
import 'package:eden_bible/features/bible/presentation/bible_reference_navigation.dart';
import 'package:eden_bible/features/bible/presentation/bible_search_screen.dart';
import 'package:eden_bible/features/bible/presentation/deep_research_screen.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/home/domain/home_dashboard.dart';
import 'package:eden_bible/features/home/presentation/widgets/home_widgets.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_screen.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeBibleRepository extends BibleRepository {
  _FakeBibleRepository() : super(EdenDatabaseService());

  @override
  Future<List<BibleLocation>> availableLocations() async => const [
        BibleLocation(book: 'John', chapter: 3),
      ];

  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async =>
      const [
        BibleVerse(
            book: 'John',
            chapter: 3,
            verse: 16,
            text:
                'For God so loved the world that he gave his one and only Son.'),
        BibleVerse(
            book: 'John',
            chapter: 3,
            verse: 17,
            text:
                'For God did not send his Son into the world to condemn the world.'),
      ];
}

class _FakeBibleSearchRepository extends BibleSearchRepository {
  _FakeBibleSearchRepository({this.resultVerse, this.resultVerses})
      : super(EdenDatabaseService());

  final BibleVerse? resultVerse;
  final List<BibleSearchResult>? resultVerses;

  @override
  Future<List<BibleSearchResult>> search(
    String query, {
    int limit = 30,
    int offset = 0,
    String? translation,
    BibleSearchMode mode = BibleSearchMode.phrase,
  }) async =>
      resultVerses ??
      [
        BibleSearchResult(
          verse: resultVerse ??
              const BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 16,
                text:
                    'For God so loved the world that he gave his one and only Son.',
              ),
          total: 1,
        ),
      ];
}

class _FakeBibleSearchHistoryDataSource
    implements BibleSearchHistoryDataSource {
  final entries = <BibleSearchHistoryEntry>[];

  @override
  Future<List<BibleSearchHistoryEntry>> load({int limit = 30}) async =>
      entries.take(limit).toList();

  @override
  Future<void> record(String query) async {
    entries.removeWhere(
      (entry) => entry.query.toLowerCase() == query.toLowerCase(),
    );
    entries.insert(
      0,
      BibleSearchHistoryEntry(query: query, searchedAt: DateTime.now()),
    );
  }

  @override
  Future<void> clear() async => entries.clear();
}

class _FakeResearchSearchRepository extends BibleSearchRepository {
  _FakeResearchSearchRepository() : super(EdenDatabaseService());

  @override
  Future<List<BibleSearchResult>> search(
    String query, {
    int limit = 30,
    int offset = 0,
    String? translation,
    BibleSearchMode mode = BibleSearchMode.phrase,
  }) async =>
      [
        BibleSearchResult(
          verse: const BibleVerse(
            book: 'John',
            chapter: 3,
            verse: 16,
            text:
                'For God so loved the world, that he gave his only begotten Son, '
                'that whosoever believeth in him should not perish, but have '
                'everlasting life.',
          ),
          total: 1,
        ),
      ];
}

class _FakeResearchRepository extends BibleResearchRepository {
  _FakeResearchRepository()
      : super(EdenDatabaseService(), _FakeResearchSearchRepository());

  int interlinearLoadCount = 0;
  Completer<List<BibleResearchReference>>? occurrenceSearchCompleter;

  @override
  Future<List<BibleResearchItem>> deepResearch(String query,
          {int limit = 8}) async =>
      const [
        BibleResearchItem(
          title: 'John 3:16',
          description:
              'For God so loved the world, that he gave his only begotten Son, '
              'that whosoever believeth in him should not perish, but have '
              'everlasting life.',
          provenance: 'KJV Scripture',
          references: [
            BibleResearchReference(
              book: 'John',
              chapter: 3,
              verse: 16,
              text:
                  'For God so loved the world, that he gave his only begotten Son, '
                  'that whosoever believeth in him should not perish, but have '
                  'everlasting life.',
            ),
          ],
        ),
      ];

  @override
  Future<List<BibleResearchItem>> search(String category, String query,
          {int limit = 20}) async =>
      [
        BibleResearchItem(
          title: '$category result',
          description: query,
          provenance: 'Verified test result',
        ),
      ];

  @override
  Future<Map<int, BibleInterlinearVerse>> loadInterlinearChapter({
    required String book,
    required int chapter,
    bool includeUnlinkedKjvWords = true,
  }) async {
    interlinearLoadCount++;
    return {
      16: const BibleInterlinearVerse(
        words: [
          BibleInterlinearWord(
            id: 1,
            verseId: 1,
            verseNumber: 16,
            language: 'Greek',
            position: 1,
            surfaceForm: 'λόγος',
            transliteration: 'logos',
            lemma: 'λόγος',
            strongNumbers: ['G3056'],
            originalLanguageGloss: 'having fasted and having prayed',
            morphologyTag: 'N-NSM',
            source: 'Test source',
            sourceVersion: '1',
            sourceLicense: 'Test license',
            alignments: [
              BibleWordAlignmentEvidence(
                method: 'TEST_ALIGNMENT',
                confidence: 0.9,
                source: 'Test alignment source',
                sourceVersion: '1',
                sourceLicense: 'Test license',
                kjvWords: ['make'],
              ),
            ],
          ),
          BibleInterlinearWord(
            id: 2,
            verseId: 1,
            verseNumber: 16,
            language: 'Greek',
            position: 2,
            surfaceForm: 'ἄρθρον',
            transliteration: 'arthron',
            lemma: 'ἄρθρον',
            strongNumbers: [],
            originalLanguageGloss: null,
            morphologyTag: 'T-NSM',
            source: 'Test source',
            sourceVersion: '1',
            sourceLicense: 'Test license',
            alignments: [
              BibleWordAlignmentEvidence(
                method: 'TEST_ALIGNMENT',
                confidence: 0.1,
                source: 'Test alignment source',
                sourceVersion: '1',
                sourceLicense: 'Test license',
                kjvWords: ['unverified phrase'],
              ),
            ],
          ),
          BibleInterlinearWord(
            id: 3,
            verseId: 1,
            verseNumber: 16,
            language: 'Hebrew',
            position: 1,
            surfaceForm: 'שָׁאַב',
            transliteration: 'shaab',
            lemma: 'fallback-lemma',
            strongNumbers: [],
            originalLanguageGloss: 'legacy fallback phrase',
            morphologyTag: 'HC',
            surfaceStatus: 'LEXEME_FALLBACK_NOT_EXACT_TOKEN',
            source: 'Legacy source',
            sourceVersion: '1',
            sourceLicense: 'Test license',
            alignments: [
              BibleWordAlignmentEvidence(
                method: 'TEST_ALIGNMENT',
                confidence: 0.4,
                source: 'Test alignment source',
                sourceVersion: '1',
                sourceLicense: 'Test license',
                kjvWords: ['nearby English word'],
              ),
            ],
          ),
          BibleInterlinearWord(
            id: 4,
            verseId: 1,
            verseNumber: 16,
            language: 'Hebrew',
            position: 2,
            surfaceForm: 'בְּרֵאשִׁית',
            transliteration: 'bereshit',
            lemma: 'exact-lemma',
            strongNumbers: [],
            originalLanguageGloss: null,
            morphologyTag: 'HC',
            surfaceStatus: 'EXACT_OSHB_TOKEN',
            source: 'Exact source',
            sourceVersion: '1',
            sourceLicense: 'Test license',
            alignments: [
              BibleWordAlignmentEvidence(
                method: 'TEST_ALIGNMENT',
                confidence: 0.4,
                source: 'Test alignment source',
                sourceVersion: '1',
                sourceLicense: 'Test license',
                kjvWords: ['neighbouring KJV word'],
              ),
            ],
          ),
          BibleInterlinearWord(
            id: 5,
            verseId: 1,
            verseNumber: 16,
            language: 'Greek',
            position: 3,
            surfaceForm: 'ἄγνωστος',
            transliteration: 'agnostos',
            lemma: 'unknown-lemma',
            strongNumbers: [],
            originalLanguageGloss: 'unknown',
            morphologyTag: 'N-NSM',
            source: 'Test source',
            sourceVersion: '1',
            sourceLicense: 'Test license',
            alignments: [],
          ),
        ],
        unlinkedKjvWords: [
          BibleUnlinkedKjvWord(position: 1, surfaceForm: 'For'),
        ],
        hgibVerseText: 'λόγος בְּרֵאשִׁית',
      ),
    };
  }

  @override
  Future<BibleWordStudyDetails> loadWordStudyDetails(
    BibleInterlinearWord word, {
    String? selectedStrongIdentifier,
  }) async {
    if (word.id == 3 || word.id == 4) {
      return BibleWordStudyDetails(
        morphology: const [],
        lexiconEntries: [
          BibleWordLexiconDetail(
            lemma:
                word.id == 3 ? 'fallback dictionary lemma' : 'exact lemma one',
            transliteration: 'test',
            category: '',
            gloss: 'dictionary brief gloss',
            definition: 'dictionary definition',
            derivation: '',
            source: 'Test lexicon',
            sourceVersion: 'test edition',
            license: 'Test license',
            databaseStatus: 'stored',
            language: 'Hebrew',
          ),
          if (word.id == 4)
            const BibleWordLexiconDetail(
              lemma: 'exact lemma two',
              transliteration: 'test two',
              category: '',
              gloss: 'second dictionary gloss',
              definition: 'second dictionary definition',
              derivation: '',
              source: 'Second test lexicon',
              sourceVersion: 'test edition 2',
              license: 'Test license',
              databaseStatus: 'stored',
              language: 'Hebrew',
            ),
        ],
        strongEntries: const [],
      );
    }
    return const BibleWordStudyDetails(
      morphology: [],
      lexiconEntries: [],
      strongEntries: [
        BibleStrongWordDetail(
          number: 'G3056',
          language: 'Greek',
          lemma: 'λόγος',
          transliteration: 'logos',
          definition: 'Hidden Strong dictionary definition',
          derivation: 'Hidden Strong derivation',
          databaseStatus: 'stored',
          source: 'Hidden Strong source',
          license: 'Test license',
          requestedIdentifier: 'G3056',
          sourceVersion: 'Test edition',
        ),
      ],
    );
  }

  @override
  Future<List<BibleResearchReference>> findWordOccurrences(
    BibleInterlinearWord word, {
    int limit = 100,
    bool excludeCurrentVerse = true,
    String? strongIdentifier,
  }) =>
      occurrenceSearchCompleter?.future ??
      Future<List<BibleResearchReference>>.value(const []);
}

class _PlaceResultResearchRepository extends _FakeResearchRepository {
  @override
  Future<List<BibleResearchItem>> search(String category, String query,
          {int limit = 20}) async =>
      const [
        BibleResearchItem(
          title: 'Place with stored precision',
          description: 'Stored approximate coordinate.',
          provenance: 'Production field projection',
          fields: {
            'Coordinate precision': '500 m',
            'Coordinate status': 'APPROXIMATE',
          },
        ),
        BibleResearchItem(
          title: 'Place without stored precision',
          description: 'Precision is not supplied.',
          provenance: 'Production field projection',
          fields: {
            'Coordinate precision': 'Unavailable in this database record',
            'Coordinate status': 'UNCERTAIN',
          },
        ),
      ];
}

class _HighlightResearchRepository extends _FakeResearchRepository {
  @override
  Future<List<BibleResearchItem>> search(String category, String query,
          {int limit = 20}) async =>
      const [
        BibleResearchItem(
          title: 'G25 · λογος',
          description: 'λογος is the stored lexical form.',
          provenance: 'Test result',
          fields: {
            'Strong identifier': 'G25',
            'Lemma': 'λογος',
          },
          references: [
            BibleResearchReference(
              book: 'John',
              chapter: 3,
              verse: 16,
              text: 'For God so loved the world.',
              highlightText: 'loved',
            ),
          ],
        ),
      ];
}

class _HebrewHighlightResearchRepository extends _FakeResearchRepository {
  @override
  Future<List<BibleResearchItem>> search(String category, String query,
          {int limit = 20}) async =>
      const [
        BibleResearchItem(
          title: 'H430 · אלהים',
          description: 'Hebrew lexical entry',
          provenance: 'Test result',
          fields: {'Lemma': 'אלהים'},
        ),
      ];
}

class _NavigableFakeBibleRepository extends _FakeBibleRepository {
  @override
  Future<List<BibleLocation>> availableLocations() async => const [
        BibleLocation(book: 'Genesis', chapter: 1),
        BibleLocation(book: 'John', chapter: 3),
      ];

  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async =>
      book == 'John'
          ? const [
              BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 16,
                text:
                    'For God so loved the world, that he gave his only begotten Son, '
                    'that whosoever believeth in him should not perish, but have '
                    'everlasting life.',
              ),
              BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 17,
                text:
                    'For God sent not his Son into the world to condemn the world.',
              ),
            ]
          : const [
              BibleVerse(
                book: 'Genesis',
                chapter: 1,
                verse: 1,
                text: 'In the beginning God created the heaven and the earth.',
              ),
            ];
}

class _LongNavigableFakeBibleRepository extends _NavigableFakeBibleRepository {
  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async {
    if (book != 'John' || chapter != 3) {
      return super.loadChapter(
        book: book,
        chapter: chapter,
        translation: translation,
      );
    }
    return List.generate(
      80,
      (index) => BibleVerse(
        book: book,
        chapter: chapter,
        verse: index + 1,
        text: 'Verse text ${index + 1}.',
      ),
    );
  }
}

class _BookChapterFakeBibleRepository extends _FakeBibleRepository {
  @override
  Future<List<BibleLocation>> availableLocations() async => const [
        BibleLocation(book: 'Genesis', chapter: 1),
        BibleLocation(book: 'Genesis', chapter: 2),
        BibleLocation(book: 'Exodus', chapter: 1),
        BibleLocation(book: 'Exodus', chapter: 2),
        BibleLocation(book: 'John', chapter: 3),
      ];

  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async =>
      [
        BibleVerse(
          book: book,
          chapter: chapter,
          verse: 1,
          text: '$book chapter $chapter test text.',
        ),
      ];
}

class _SwipeFakeBibleRepository extends _FakeBibleRepository {
  final Map<int, int> chapterLoadCounts = <int, int>{};

  @override
  Future<List<BibleLocation>> availableLocations() async => const [
        BibleLocation(book: 'John', chapter: 1),
        BibleLocation(book: 'John', chapter: 2),
        BibleLocation(book: 'John', chapter: 3),
      ];

  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async {
    chapterLoadCounts.update(
      chapter,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    return [
      BibleVerse(
        book: book,
        chapter: chapter,
        verse: 1,
        text: 'Chapter $chapter test text.',
      ),
    ];
  }
}

class _TestSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState();
}

class _StyledTestSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState(
        readerLineSpacing: ReaderLineSpacing.relaxed,
        scriptureFontStyle: ScriptureFontStyle.serif,
        readerBackground: ReaderBackground.sepia,
      );
}

class _InterlinearTypographySettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async => const SettingsState(
        readerFontSize: 24,
        readerLineSpacing: ReaderLineSpacing.relaxed,
        scriptureFontStyle: ScriptureFontStyle.serif,
      );
}

class _BackgroundTestSettingsController extends SettingsController {
  _BackgroundTestSettingsController(this.background);

  final ReaderBackground background;

  @override
  Future<SettingsState> build() async =>
      SettingsState(readerBackground: background);
}

class _NoResumeTestSettingsController extends SettingsController {
  @override
  Future<SettingsState> build() async =>
      const SettingsState(rememberLastPosition: false);
}

class _FakeStudyRepository extends UserStudyRepository {
  _FakeStudyRepository() : super(UserDatabaseService());

  @override
  Future<ReadingProgress?> latestProgress() async => null;

  @override
  Future<List<UserHighlight>> highlights({
    required String book,
    required int chapter,
  }) async =>
      const [];
}

class _RecordingStudyRepository extends _FakeStudyRepository {
  BibleVerse? savedVerse;
  String? savedBody;
  String? savedHighlightColor;
  final List<UserHighlight> savedHighlights = [];

  @override
  Future<List<UserHighlight>> highlights({
    required String book,
    required int chapter,
  }) async =>
      savedHighlights
          .where(
            (highlight) =>
                highlight.book == book && highlight.chapter == chapter,
          )
          .toList();

  @override
  Future<int> saveNote(
      {required BibleVerse verse, required String body}) async {
    savedVerse = verse;
    savedBody = body;
    return 1;
  }

  @override
  Future<int> saveHighlight({
    required BibleVerse verse,
    String color = 'blue',
  }) async {
    savedVerse = verse;
    savedHighlightColor = color;
    savedHighlights.removeWhere(
      (highlight) =>
          highlight.book == verse.book &&
          highlight.chapter == verse.chapter &&
          highlight.verse == verse.verse,
    );
    final now = DateTime.now();
    savedHighlights.add(
      UserHighlight(
        id: 1,
        book: verse.book,
        chapter: verse.chapter,
        verse: verse.verse,
        color: color,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return 1;
  }

  @override
  Future<bool> removeHighlight({required BibleVerse verse}) async {
    final oldLength = savedHighlights.length;
    savedHighlights.removeWhere(
      (highlight) =>
          highlight.book == verse.book &&
          highlight.chapter == verse.chapter &&
          highlight.verse == verse.verse,
    );
    return savedHighlights.length < oldLength;
  }
}

void main() {
  testWidgets(
      'Eden AI local-match disclosure does not claim scholarly verification',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EdenAiContextStrip(
            items: [
              EdenAiContextItem(
                sourceType: EdenAiSourceType.scripture,
                label: 'John 3:16',
                content: 'For God so loved the world.',
                translation: 'KJV',
                verified: true,
                source: 'local Bible database',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sources (1)'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('does not independently verify'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Matches the Scripture text stored'),
      findsWidgets,
    );
  });

  testWidgets(
      'Bible reader renders chapter location and Scripture text with clear hierarchy',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('John'), findsWidgets);
    expect(find.text('Chapter 3'), findsOneWidget);

    final verseText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n');
    expect(
        verseText,
        contains(
            'For God so loved the world that he gave his one and only Son.'));
  });

  testWidgets('long-press Ask Eden AI opens direct theme analysis',
      (tester) async {
    Map<String, String>? aiQueryParameters;
    final router = GoRouter(
      initialLocation: '/reader',
      routes: [
        GoRoute(
          path: '/reader',
          builder: (_, __) => const BibleReaderScreen(
            initialBook: 'John',
            initialChapter: 3,
            initialTranslation: 'KJV',
          ),
        ),
        GoRoute(
          path: '/bible/explorer',
          builder: (_, __) => const Scaffold(body: Text('Scripture Explorer')),
        ),
        GoRoute(
          path: '/eden-ai',
          builder: (_, state) {
            aiQueryParameters = state.uri.queryParameters;
            return const Scaffold(body: Text('Eden AI chat'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final verse = find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().contains('For God so loved the world'),
    );
    await tester.longPress(verse);
    await tester.pumpAndSettle();

    expect(find.text('Ask Eden AI'), findsOneWidget);
    expect(find.text('Research this verse'), findsNothing);
    await tester.tap(find.text('Ask Eden AI'));
    await tester.pumpAndSettle();

    expect(find.text('Eden AI chat'), findsOneWidget);
    expect(find.text('Scripture Explorer'), findsNothing);
    expect(aiQueryParameters?['context'], 'John 3:16');
    expect(
      aiQueryParameters?['passageContext'],
      'John 3:16 [selected verse]: For God so loved the world, that he gave '
      'his only begotten Son, that whosoever believeth in him should not '
      'perish, but have everlasting life.\n'
      'John 3:17: For God sent not his Son into the world to condemn the world.',
    );
    expect(aiQueryParameters?['passageTranslation'], 'KJV');
    expect(aiQueryParameters?['autoThemeAnalysis'], 'true');
  });

  testWidgets('saving a verse note closes the dialogs and persists its text',
      (tester) async {
    final studyRepository = _RecordingStudyRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider.overrideWith((ref) => studyRepository),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final verse = find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().contains(
              'For God so loved the world that he gave his one and only Son.'),
    );
    await tester.longPress(verse);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'A saved study note');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(studyRepository.savedVerse?.book, 'John');
    expect(studyRepository.savedVerse?.chapter, 3);
    expect(studyRepository.savedVerse?.verse, 16);
    expect(studyRepository.savedBody, 'A saved study note');
    expect(find.text('Add note'), findsNothing);
    expect(find.text('Note on John 3:16'), findsNothing);
  });

  testWidgets('a verse highlight can be colored, saved, and shown in place',
      (tester) async {
    final studyRepository = _RecordingStudyRepository();
    var dashboardLoads = 0;
    final container = ProviderContainer(
      overrides: [
        bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
        userStudyRepositoryProvider.overrideWith((ref) => studyRepository),
        settingsProvider.overrideWith(_TestSettingsController.new),
        homeDashboardProvider.overrideWith((ref) async {
          dashboardLoads++;
          return HomeDashboardData(
            dailyVerse: null,
            studySummary: UserStudySummary(
              progress: null,
              bookmarkCount: 0,
              highlightCount: dashboardLoads - 1,
              noteCount: 0,
            ),
            isOffline: true,
          );
        }),
      ],
    );
    addTearDown(container.dispose);
    await container.read(homeDashboardProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final verse = find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().contains(
              'For God so loved the world that he gave his one and only Son.'),
    );
    await tester.longPress(verse);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Highlight'));
    await tester.pumpAndSettle();

    expect(find.text('Choose highlight color'), findsOneWidget);
    expect(find.byKey(const ValueKey('highlight_color_pink')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('highlight_color_pink')));
    await tester.pumpAndSettle();

    expect(studyRepository.savedVerse?.verse, 16);
    expect(studyRepository.savedHighlightColor, 'pink');
    final savedHighlight = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('bibleVerseSavedHighlight-16')),
    );
    expect(
      (savedHighlight.decoration as BoxDecoration).color,
      const Color(0xFFF48FB1).withValues(alpha: 0.38),
    );
    expect(dashboardLoads, 1);
    final updatedDashboard = await container.read(homeDashboardProvider.future);
    expect(dashboardLoads, 2);
    expect(updatedDashboard.studySummary.highlightCount, 1);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider.overrideWith((ref) => studyRepository),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(
          home: BibleReaderScreen(key: ValueKey('reopened-reader')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('bibleVerseSavedHighlight-16')),
      findsOneWidget,
    );
  });

  testWidgets(
      'a highlighted verse offers Remove highlight and removes the saved color',
      (tester) async {
    final studyRepository = _RecordingStudyRepository();
    await studyRepository.saveHighlight(
      verse: const BibleVerse(
        book: 'John',
        chapter: 3,
        verse: 16,
        text: 'For God so loved the world that he gave his one and only Son.',
      ),
      color: 'pink',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider.overrideWith((ref) => studyRepository),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final verse = find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().contains(
              'For God so loved the world that he gave his one and only Son.'),
    );
    await tester.longPress(verse);
    await tester.pumpAndSettle();

    expect(find.text('Highlight'), findsNothing);
    expect(find.text('Remove highlight'), findsOneWidget);
    await tester.tap(find.text('Remove highlight'));
    await tester.pumpAndSettle();

    expect(studyRepository.savedHighlights, isEmpty);
    expect(
      find.byKey(const ValueKey('bibleVerseSavedHighlight-16')),
      findsNothing,
    );
    expect(find.textContaining('Highlight removed from John 3:16'),
        findsOneWidget);
  });

  testWidgets(
      'Bible reader uses a stable location header for chapter navigation',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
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

  testWidgets('Bible reader compacts its toolbar on small screens',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const ValueKey('bible_reader_header'))).height,
      lessThan(180),
    );
    expect(find.text('John 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('bible-book-selector')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('bible-chapter-selector')), findsOneWidget);
    expect(find.text('Study Mode'), findsOneWidget);
    expect(find.byKey(const ValueKey('bible-interlinear-study-mode')),
        findsOneWidget);
    for (final tooltip in [
      'Previous chapter',
      'Next chapter',
      'Decrease text size',
      'Increase text size',
      'Open study tools',
    ]) {
      expect(find.byTooltip(tooltip), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bible reader selects books and their chapters separately',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider
              .overrideWith((ref) => _BookChapterFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('bible-book-selector')));
    await tester.pumpAndSettle();
    expect(find.text('Genesis 1'), findsNothing);
    expect(find.text('Genesis 2'), findsNothing);
    expect(find.text('Exodus'), findsWidgets);

    await tester.tap(find.text('Exodus').last);
    await tester.pumpAndSettle();
    expect(find.text('Exodus'), findsWidgets);
    expect(find.text('Chapter 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bible-chapter-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();

    expect(find.text('Chapter 2'), findsOneWidget);
    final scriptureText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n');
    expect(scriptureText, contains('Exodus chapter 2 test text.'));
  });

  testWidgets(
      'horizontal swipes navigate chapters without hijacking vertical scroll',
      (tester) async {
    const readingArea = ValueKey('scriptureReaderBackground');
    final bibleRepository = _SwipeFakeBibleRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => bibleRepository),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_NoResumeTestSettingsController.new),
        ],
        child: const MaterialApp(
          home: BibleReaderScreen(initialBook: 'John', initialChapter: 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(bibleRepository.chapterLoadCounts, {2: 1, 1: 1, 3: 1});
    expect(find.text('Chapter 2'), findsOneWidget);
    await tester.drag(find.byKey(readingArea), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(find.text('Chapter 2'), findsOneWidget);

    await tester.fling(find.byKey(readingArea), const Offset(-300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Chapter 3'), findsOneWidget);

    await tester.fling(find.byKey(readingArea), const Offset(300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Chapter 2'), findsOneWidget);

    await tester.fling(find.byKey(readingArea), const Offset(300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(bibleRepository.chapterLoadCounts[2], 1);
    expect(bibleRepository.chapterLoadCounts[3], 1);
    expect(bibleRepository.chapterLoadCounts[1], 2);

    await tester.fling(find.byKey(readingArea), const Offset(300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Chapter 1'), findsOneWidget);
  });

  testWidgets('Bible reader applies saved typography and background',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_StyledTestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final background = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('scriptureReaderBackground')),
    );
    expect(background.color, const Color(0xFFF4ECD8));

    final scripture = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere(
            (text) => text.text.toPlainText().contains('For God so loved'));
    final verseSpans =
        (scripture.text as TextSpan).children!.whereType<TextSpan>().toList();
    expect(verseSpans.last.style?.height, ReaderLineSpacing.relaxed.height);
    expect(verseSpans.last.style?.fontFamily, 'serif');
    expect(verseSpans.last.style?.color, const Color(0xFF3B3024));
  });

  testWidgets('reader background palettes maintain readable text contrast',
      (tester) async {
    const palettes = [
      (
        ReaderBackground.light,
        Color(0xFFFFFFFF),
        Color(0xFF1F1F1F),
      ),
      (
        ReaderBackground.sepia,
        Color(0xFFF4ECD8),
        Color(0xFF3B3024),
      ),
      (
        ReaderBackground.dark,
        Color(0xFF161616),
        Color(0xFFF1EEE8),
      ),
    ];

    for (final (background, expectedBackground, expectedText) in palettes) {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(background),
          overrides: [
            bibleRepositoryProvider
                .overrideWith((ref) => _FakeBibleRepository()),
            userStudyRepositoryProvider
                .overrideWith((ref) => _FakeStudyRepository()),
            settingsProvider.overrideWith(
              () => _BackgroundTestSettingsController(background),
            ),
          ],
          child: const MaterialApp(home: BibleReaderScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final readerBackground = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('scriptureReaderBackground')),
      );
      expect(readerBackground.color, expectedBackground);

      final scripture = tester
          .widgetList<RichText>(find.byType(RichText))
          .firstWhere(
              (text) => text.text.toPlainText().contains('For God so loved'));
      final spans =
          (scripture.text as TextSpan).children!.whereType<TextSpan>().toList();
      expect(spans.last.style?.color, expectedText);
      expect(
        _contrastRatio(readerBackground.color, expectedText),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('Bible search shows references and result text', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleSearchRepositoryProvider
              .overrideWith((ref) => _FakeBibleSearchRepository()),
          bibleSearchHistoryRepositoryProvider.overrideWithValue(
            _FakeBibleSearchHistoryDataSource(),
          ),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
        ],
        child: const MaterialApp(home: BibleSearchScreen()),
      ),
    );

    expect(find.text('Search the Bible'), findsOneWidget);
    expect(find.text('Search the local Bible database'), findsNothing);

    await tester.enterText(find.byType(TextField), 'God');
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('bible_search_results')), findsOneWidget);
    expect(find.text('John 3:16'), findsOneWidget);
    expect(
      find.text('1 occurrence in 1 matching verse across the Bible'),
      findsOneWidget,
    );
    expect(find.text('1 occurrence in this verse'), findsOneWidget);

    final richText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n');
    expect(
        richText,
        contains(
            'For God so loved the world that he gave his one and only Son.'));
  });

  testWidgets('Bible phrase search counts exact occurrences in results',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleSearchRepositoryProvider.overrideWith(
            (ref) => _FakeBibleSearchRepository(
              resultVerses: const [
                BibleSearchResult(
                  verse: BibleVerse(
                    book: 'John',
                    chapter: 3,
                    verse: 16,
                    text: 'Love love; beloved love.',
                  ),
                  total: 1,
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: BibleSearchScreen()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'love');
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();

    expect(
      find.text('3 occurrences in 1 matching verse across the Bible'),
      findsOneWidget,
    );
    expect(find.text('3 occurrences in this verse'), findsOneWidget);
  });

  testWidgets('Bible search filters all books and manages search history',
      (tester) async {
    final history = _FakeBibleSearchHistoryDataSource();
    final results = [
      for (var verse = 1; verse <= 31; verse++)
        BibleSearchResult(
          verse: BibleVerse(
            book: 'Genesis',
            chapter: 1,
            verse: verse,
            text: 'Love appears in this Genesis verse.',
          ),
          total: 32,
        ),
      const BibleSearchResult(
        verse: BibleVerse(
          book: 'John',
          chapter: 3,
          verse: 16,
          text: 'Love appears in this John verse.',
        ),
        total: 32,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleSearchRepositoryProvider.overrideWith(
            (ref) => _FakeBibleSearchRepository(resultVerses: results),
          ),
          bibleSearchHistoryRepositoryProvider.overrideWithValue(history),
        ],
        child: const MaterialApp(home: BibleSearchScreen()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'love');
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();

    expect(find.text('All (32)'), findsOneWidget);
    expect(find.text('Old Testament (31)'), findsOneWidget);
    expect(find.text('New Testament (1)'), findsOneWidget);
    expect(find.text('Show all'), findsOneWidget);

    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('Show fewer'), findsOneWidget);

    await tester.tap(find.text('New Testament (1)'));
    await tester.pumpAndSettle();
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('Genesis 1:1'), findsNothing);
    final scopes = find.ancestor(
      of: find.text('John (1)'),
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(scopes, const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('John (1)'));
    await tester.pumpAndSettle();
    expect(find.text('John 3:16'), findsOneWidget);

    await tester.tap(find.byTooltip('Search history'));
    await tester.pumpAndSettle();
    final historyList = find.byKey(const ValueKey('bible_search_history'));
    expect(historyList, findsOneWidget);
    expect(
      find.descendant(of: historyList, matching: find.text('love')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Clear search history'));
    await tester.pumpAndSettle();
    expect(history.entries, isEmpty);
    expect(find.text('No search history yet'), findsOneWidget);
  });

  testWidgets('Scripture Search scrolls to and highlights distant results',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/search',
      routes: [
        GoRoute(
          path: '/search',
          builder: (_, __) => const BibleSearchScreen(),
        ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => BibleReaderScreen(
            initialBook: state.uri.queryParameters['book'],
            initialChapter:
                int.tryParse(state.uri.queryParameters['chapter'] ?? ''),
            initialVerse:
                int.tryParse(state.uri.queryParameters['verse'] ?? ''),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleSearchRepositoryProvider.overrideWith(
            (ref) => _FakeBibleSearchRepository(
              resultVerse: const BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 80,
                text: 'Search result source text.',
              ),
            ),
          ),
          bibleSearchHistoryRepositoryProvider.overrideWithValue(
            _FakeBibleSearchHistoryDataSource(),
          ),
          bibleRepositoryProvider
              .overrideWith((ref) => _LongNavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.enterText(find.byType(TextField), 'John 3:17');
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('bible_search_result_John_3_80')));
    await tester.pumpAndSettle();

    expect(find.text('Chapter 3'), findsOneWidget);
    final targetVerse = find.byKey(const ValueKey('bibleVerseHighlight-80'));
    expect(
      targetVerse,
      findsOneWidget,
    );
    expect(_renderedRichText(tester), contains('80 Verse text 80.'));
    final targetRect = tester.getRect(targetVerse);
    expect(targetRect.top, greaterThan(0));
    expect(
      targetRect.bottom,
      lessThan(tester.getSize(find.byType(Scaffold).last).height),
    );
  });

  testWidgets('Scripture Search reports an unavailable result safely',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleSearchRepositoryProvider.overrideWith(
            (ref) => _FakeBibleSearchRepository(
              resultVerse: const BibleVerse(
                book: 'John',
                chapter: 3,
                verse: 99,
                text: 'Unavailable test result.',
              ),
            ),
          ),
          bibleSearchHistoryRepositoryProvider.overrideWithValue(
            _FakeBibleSearchHistoryDataSource(),
          ),
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
        ],
        child: const MaterialApp(home: BibleSearchScreen()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'John 3:99');
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('bible_search_result_John_3_99')));
    await tester.pumpAndSettle();

    expect(find.text('This passage is not available in the KJV database.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('bible_reader_header')), findsNothing);
  });

  testWidgets('Study tools open a clickable research category', (tester) async {
    final router = GoRouter(
      initialLocation: '/reader',
      routes: [
        GoRoute(
          path: '/reader',
          builder: (_, __) => const BibleReaderScreen(),
        ),
        GoRoute(
          path: '/bible/research/tool',
          builder: (_, state) => DeepResearchScreen(
            category: state.uri.queryParameters['category'],
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _FakeResearchRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open study tools'));
    await tester.pumpAndSettle();

    expect(find.text('Search Scripture'), findsNothing);
    expect(find.text('Research Scripture'), findsNothing);
    expect(find.textContaining('Long-press any verse'), findsNothing);
    expect(find.text('Morphology'), findsNothing);
    expect(find.text('Cross references'), findsNothing);
    expect(find.text('Hebrew lexicon'), findsOneWidget);
    expect(find.text('Greek lexicon'), findsOneWidget);
    final strongsCategory = find.text('Strong numbers');
    await tester.ensureVisible(strongsCategory);
    await tester.tap(strongsCategory);
    await tester.pumpAndSettle();
    expect(find.text('Strong numbers'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'H7225');
    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deep_research_results')), findsOneWidget);
    expect(find.text('strongs result'), findsOneWidget);
  });

  testWidgets('Study Mode reuses loaded chapter data when toggled repeatedly',
      (tester) async {
    final researchRepository = _FakeResearchRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => researchRepository),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final studyModeSwitch =
        find.byKey(const ValueKey('bible-interlinear-study-mode'));
    await tester.tap(studyModeSwitch);
    await tester.pumpAndSettle();
    expect(researchRepository.interlinearLoadCount, 1);

    await tester.tap(studyModeSwitch);
    await tester.pumpAndSettle();
    await tester.tap(studyModeSwitch);
    await tester.pumpAndSettle();

    expect(researchRepository.interlinearLoadCount, 1);
  });

  testWidgets('Study Mode compacts aligned word details on small screens',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<double> cardHeightAt(double width) async {
      tester.view.physicalSize = Size(width, width < 400 ? 800 : 1200);
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(width),
          overrides: [
            bibleRepositoryProvider
                .overrideWith((ref) => _FakeBibleRepository()),
            bibleResearchRepositoryProvider
                .overrideWith((ref) => _FakeResearchRepository()),
            userStudyRepositoryProvider
                .overrideWith((ref) => _FakeStudyRepository()),
            settingsProvider
                .overrideWith(_InterlinearTypographySettingsController.new),
          ],
          child: MaterialApp(
            key: ValueKey(width),
            home: const BibleReaderScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey('bible-interlinear-study-mode')));
      await tester.pumpAndSettle();

      expect(find.text('having fasted and having prayed'), findsOneWidget);
      expect(find.text('λόγος'), findsWidgets);
      return tester
          .getSize(find.byKey(const ValueKey('interlinear-verse-16')))
          .height;
    }

    final phoneCardHeight = await cardHeightAt(360);
    final tabletCardHeight = await cardHeightAt(800);

    expect(phoneCardHeight, lessThan(tabletCardHeight));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Study Mode keeps the KJV visible and opens word study details',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _FakeResearchRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider
              .overrideWith(_InterlinearTypographySettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(const ValueKey('bible-interlinear-study-mode')));
    await tester.pumpAndSettle();

    final scriptureText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n');
    expect(
      scriptureText,
      contains(
        'For God so loved the world that he gave his one and only Son.',
      ),
    );
    expect(find.text('λόγος'), findsNWidgets(2));
    expect(find.text('having fasted and having prayed'), findsOneWidget);
    final scripture =
        tester.widgetList<RichText>(find.byType(RichText)).firstWhere(
              (text) => text.text.toPlainText().contains(
                    'For God so loved the world that he gave his one and only Son.',
                  ),
            );
    final verseTextStyle = (scripture.text as TextSpan)
        .children!
        .whereType<TextSpan>()
        .firstWhere((span) => span.text?.startsWith('For God') == true)
        .style;
    final interlinearCard = find.byKey(const ValueKey('interlinear-verse-16'));
    for (final interlinearText in tester.widgetList<Text>(
      find.descendant(
        of: interlinearCard,
        matching: find.byType(Text),
      ),
    )) {
      if (interlinearText.style != null) {
        expect(
          interlinearText.style?.fontSize,
          verseTextStyle?.fontSize,
          reason: interlinearText.data,
        );
      }
    }
    for (final strongButton in tester.widgetList<TextButton>(
      find.descendant(
        of: interlinearCard,
        matching: find.byType(TextButton),
      ),
    )) {
      expect(
        strongButton.style?.textStyle?.resolve({})?.fontSize,
        verseTextStyle?.fontSize,
      );
    }
    final hgibVerseText = tester.widget<Text>(
      find.text('λόγος בְּרֵאשִׁית'),
    );
    expect(hgibVerseText.style?.fontSize, verseTextStyle?.fontSize);
    expect(hgibVerseText.style?.fontFamily, verseTextStyle?.fontFamily);
    expect(hgibVerseText.style?.height, verseTextStyle?.height);
    expect(hgibVerseText.style?.letterSpacing, verseTextStyle?.letterSpacing);
    final glossFinder = find.text('having fasted and having prayed');
    final glossText = tester.widget<Text>(glossFinder);
    expect(glossText.maxLines, isNull);
    expect(glossText.overflow, isNull);
    final glossRect = tester.getRect(glossFinder);
    expect(glossRect.height, greaterThan(40));
    final originalWordRect = tester.getRect(find.text('λόγος').first);
    expect(originalWordRect.top - glossRect.bottom, inInclusiveRange(0, 12));
    expect(
      tester.getCenter(find.text('logos')).dy,
      tester.getCenter(find.text('arthron')).dy,
    );
    expect(
      tester.getCenter(find.text('shaab')).dx -
          tester.getCenter(find.text('logos')).dx,
      112,
    );
    expect(
      tester.getCenter(find.text('N-NSM').first).dy,
      tester.getCenter(find.text('T-NSM')).dy,
    );
    expect(
      tester.getCenter(find.text('λόγος').at(1)).dy,
      tester.getCenter(find.text('ἄρθρον').at(1)).dy,
    );
    expect(
      find.descendant(
        of: interlinearCard,
        matching: find.byType(SingleChildScrollView),
      ),
      findsWidgets,
    );
    for (final word in ['λόγος', 'בְּרֵאשִׁית']) {
      final wordFinder = find.text(word).first;
      final wordText = tester.widget<Text>(wordFinder);
      expect(wordText.style?.fontSize, verseTextStyle?.fontSize);
      expect(wordText.style?.fontFamily, verseTextStyle?.fontFamily);
      expect(wordText.style?.height, verseTextStyle?.height);
      expect(wordText.style?.letterSpacing, verseTextStyle?.letterSpacing);
      expect(tester.getSize(wordFinder).height, greaterThan(40));
      final directionFinder = find.ancestor(
        of: wordFinder,
        matching: find.byType(Directionality),
      );
      expect(directionFinder, findsWidgets);
      final direction = tester
          .widgetList<Directionality>(directionFinder)
          .first
          .textDirection;
      expect(
        direction,
        word == 'בְּרֵאשִׁית' ? TextDirection.rtl : TextDirection.ltr,
      );
    }
    expect(find.text('Strong’s dictionary records'), findsNothing);
    expect(find.text('Source and alignment provenance'), findsNothing);
    expect(find.text('Requested identifier'), findsNothing);
    expect(find.text('Hidden Strong dictionary definition'), findsNothing);
    expect(find.text('Alignment method'), findsNothing);
    expect(find.text('Word source: Test source'), findsNothing);
    expect(find.text('Alignment method: TEST_ALIGNMENT'), findsNothing);
    expect(find.text('make'), findsOneWidget);
    expect(find.text('-'), findsNothing);
    expect(find.text('unverified phrase'), findsOneWidget);
    expect(find.text('KJV link:'), findsNothing);
    expect(
        find.text('KJV words with no direct source-word link:'), findsNothing);
    expect(find.widgetWithText(Chip, 'For'), findsNothing);

    await tester.ensureVisible(find.text('λόγος').first);
    await tester.tap(find.text('λόγος').first);
    await tester.pumpAndSettle();
    expect(find.text('Greek word study'), findsOneWidget);
    expect(find.text('Strong’s number: G3056'), findsOneWidget);
    expect(
      _renderedRichText(tester),
      isNot(contains('Contextual source gloss')),
    );
  });

  testWidgets('occurrence search errors do not expose raw database SQL',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final researchRepository = _FakeResearchRepository()
      ..occurrenceSearchCompleter = Completer<List<BibleResearchReference>>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => researchRepository),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider
              .overrideWith(_InterlinearTypographySettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('bible-interlinear-study-mode')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('G3056'));
    await tester.tap(find.text('G3056'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Search other occurrences'));
    await tester.tap(find.text('Search other occurrences'));
    await tester.pump();
    researchRepository.occurrenceSearchCompleter!.completeError(
      StateError('SELECT * FROM original_word_occurrence'),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Other occurrences could not be loaded. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('SELECT'), findsNothing);
    expect(find.textContaining('original_word_occurrence'), findsNothing);
  });

  testWidgets('Strong occurrence results highlight aligned English words only',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final researchRepository = _FakeResearchRepository()
      ..occurrenceSearchCompleter = Completer<List<BibleResearchReference>>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => researchRepository),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider
              .overrideWith(_InterlinearTypographySettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('bible-interlinear-study-mode')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('G3056'));
    await tester.tap(find.text('G3056'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Search other occurrences'));
    await tester.tap(find.text('Search other occurrences'));
    await tester.pump();
    researchRepository.occurrenceSearchCompleter!.complete(const [
      BibleResearchReference(
        book: 'John',
        chapter: 3,
        verse: 17,
        text: 'For God so loved the world; Godliness is not the same word.',
        highlightWords: ['God', 'loved'],
        details: {
          'Occurrence match basis': 'Strong identifier',
          'Matching tokens': '2',
          'KJV verse mapping': 'Verse-level only',
          'Result set': 'More than 100 matching verses',
        },
      ),
      BibleResearchReference(
        book: 'John',
        chapter: 3,
        verse: 18,
        text: 'For God sent not his Son into the world.',
        highlightWords: ['God', 'sent'],
      ),
    ]);
    await tester.pumpAndSettle();

    final verseText = tester.widget<Text>(
      find.byKey(const ValueKey('bible-occurrence-John 3:17')),
    );
    final spans =
        (verseText.textSpan as TextSpan).children!.whereType<TextSpan>();
    final highlighted = spans
        .where((span) => span.style?.backgroundColor != null)
        .map((span) => span.text)
        .toList();
    expect(highlighted, ['God', 'loved']);
    expect(find.textContaining('Godliness'), findsOneWidget);
    expect(find.textContaining('Occurrence match basis'), findsNothing);
    expect(find.textContaining('KJV verse mapping'), findsNothing);
    expect(find.textContaining('More than 100 matching verses'), findsNothing);
    expect(find.text('Matching tokens: 2'), findsOneWidget);
  });

  testWidgets('Study Mode hides fallback and unavailable research metadata',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _FakeResearchRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('bible-interlinear-study-mode')));
    await tester.pumpAndSettle();

    expect(find.text('Legacy lexeme fallback · not exact-token text'),
        findsNothing);
    expect(find.text('Source value; interpretation unresolved'), findsNothing);
    expect(find.text('legacy fallback phrase'), findsNothing);

    await tester.ensureVisible(find.text('שָׁאַב'));
    await tester.tap(find.text('שָׁאַב'));
    await tester.pumpAndSettle();

    final detailText = _renderedRichText(tester);
    expect(detailText, isNot(contains('Contextual source gloss')));
    expect(detailText, isNot(contains('unavailable')));
    expect(detailText, isNot(contains('Legacy lexeme fallback')));
    expect(detailText, isNot(contains('legacy fallback phrase')));
  });

  testWidgets(
      'Study Mode shows useful Hebrew dictionary and alignment details only',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith((ref) => _FakeBibleRepository()),
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _FakeResearchRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(home: BibleReaderScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('bible-interlinear-study-mode')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('בְּרֵאשִׁית'));
    await tester.tap(find.text('בְּרֵאשִׁית'));
    await tester.pumpAndSettle();

    final detailText = _renderedRichText(tester);
    expect(detailText, isNot(contains('Contextual source gloss')));
    expect(
        detailText, contains('Dictionary brief gloss: dictionary brief gloss'));
    expect(detailText, contains('exact lemma one'));
    expect(detailText, contains('exact lemma two'));
    expect(detailText, contains('Lexicon language: Hebrew'));
    expect(detailText, contains('KJV aligned word(s): neighbouring KJV word'));
    for (final hiddenDetail in [
      'unavailable',
      'Source/version',
      'License',
      'Derivation',
      'Lexicon source',
      'Alignment method',
      'Alignment source',
      'Alignment confidence',
      'Stored record status',
    ]) {
      expect(detailText, isNot(contains(hiddenDetail)));
    }
  });

  testWidgets('research results omit provenance and unavailable details',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _PlaceResultResearchRepository()),
        ],
        child: const MaterialApp(
          home: DeepResearchScreen(category: 'morphology'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'place');
    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();

    final renderedText = _renderedRichText(tester);
    expect(renderedText, contains('Coordinate precision: 500 m'));
    expect(renderedText, isNot(contains('Unavailable')));
    expect(renderedText, isNot(contains('not supplied')));
    expect(renderedText, isNot(contains('Production field projection')));
    expect(renderedText, isNot(contains('Coordinate status')));
  });

  testWidgets('research verse results highlight the matched word',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _HighlightResearchRepository()),
        ],
        child: const MaterialApp(
          home: DeepResearchScreen(category: 'strongs'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'G25');
    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();

    final verseText = tester.widget<Text>(
      find.byKey(const ValueKey('bible-research-reference-John 3:16')),
    );
    final spans =
        (verseText.textSpan! as TextSpan).children!.whereType<TextSpan>();
    expect(
      spans.any(
        (span) => span.text == 'loved' && span.style?.backgroundColor != null,
      ),
      isTrue,
    );
    final title = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text && widget.textSpan?.toPlainText() == 'G25 · λογος',
      ),
    );
    expect(_containsHighlightedText(title, 'G25'), isTrue);
    final strongIdentifier = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.textSpan?.toPlainText() == 'Strong identifier: G25',
      ),
    );
    expect(_containsHighlightedText(strongIdentifier, 'G25'), isTrue);

    await tester.enterText(find.byType(TextField), 'λόγος');
    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();
    final greekTitle = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text && widget.textSpan?.toPlainText() == 'G25 · λογος',
      ),
    );
    expect(_containsHighlightedText(greekTitle, 'λογος'), isTrue);
    final greekDescription = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.textSpan?.toPlainText() ==
                'λογος is the stored lexical form.',
      ),
    );
    expect(_containsHighlightedText(greekDescription, 'λογος'), isTrue);
  });

  testWidgets('Hebrew search highlights normalized lexicon results',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _HebrewHighlightResearchRepository()),
        ],
        child: const MaterialApp(
          home: DeepResearchScreen(category: 'hebrew_lexicon'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'אֱלֹהִים');
    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text && widget.textSpan?.toPlainText() == 'H430 · אלהים',
      ),
    );
    expect(_containsHighlightedText(title, 'אלהים'), isTrue);
  });

  testWidgets('Every research category opens a working search interface',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/bible/research',
      routes: [
        GoRoute(
          path: '/bible/research',
          builder: (_, __) => const DeepResearchScreen(),
        ),
        GoRoute(
          path: '/bible/research/tool',
          builder: (_, state) => DeepResearchScreen(
            category: state.uri.queryParameters['category'],
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _FakeResearchRepository()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    const categories = [
      (id: 'strongs', title: 'Strong numbers'),
      (id: 'hebrew_lexicon', title: 'Hebrew lexicon'),
      (id: 'greek_lexicon', title: 'Greek lexicon'),
      (id: 'morphology', title: 'Morphology'),
      (id: 'cross_references', title: 'Cross references'),
    ];

    for (final category in categories) {
      final categoryTitle = find.text(category.title);
      await tester.ensureVisible(categoryTitle);
      await tester.tap(categoryTitle);
      await tester.pumpAndSettle();

      expect(find.text(category.title), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'sample');
      await tester.tap(find.byTooltip('Search Scripture'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('deep_research_results')),
        findsOneWidget,
        reason: category.id,
      );
      expect(find.text('${category.id} result'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Hebrew and Greek keyboards edit and submit lexicon searches',
      (tester) async {
    final repository = _FakeResearchRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider.overrideWith((ref) => repository),
        ],
        child: const MaterialApp(
          home: DeepResearchScreen(category: 'hebrew_lexicon'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField);
    await tester.tap(find.byTooltip('Open Hebrew keyboard'));
    await tester.pumpAndSettle();
    expect(find.text('Hebrew keyboard'), findsOneWidget);
    expect(find.text('ש'), findsOneWidget);
    expect(find.text('ך'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).textDirection,
      TextDirection.rtl,
    );
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.text('א'));
    await tester.pump();
    final controller = tester.widget<TextField>(searchField).controller!;
    controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.tap(find.byTooltip('Dismiss keyboard'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(searchField).controller!.text, 'א');

    await tester.tap(find.byTooltip('Open Hebrew keyboard'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(searchField).controller!.text, 'א');
    expect(controller.selection.extentOffset, 0);
    await tester.tap(find.text('ב'));
    expect(controller.text, 'בא');
    expect(controller.selection.extentOffset, 1);
    await tester.tap(find.byTooltip('Backspace'));
    expect(controller.text, 'א');
    controller.selection = const TextSelection.collapsed(offset: 1);
    await tester.tap(find.byTooltip('Backspace'));
    await tester.tap(find.text('ך'));
    await tester.tap(find.byTooltip('Search from keyboard'));
    await tester.pumpAndSettle();
    expect(find.text('hebrew_lexicon result'), findsOneWidget);
    expect(tester.widget<TextField>(searchField).controller!.text, 'ך');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider.overrideWith((ref) => repository),
        ],
        child: const MaterialApp(
          home: DeepResearchScreen(
            key: ValueKey('greek_lexicon'),
            category: 'greek_lexicon',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open Greek keyboard'));
    await tester.pumpAndSettle();
    expect(find.text('Greek keyboard'), findsOneWidget);
    expect(find.text('Σ'), findsOneWidget);
    expect(find.text('ς'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).textDirection,
      TextDirection.ltr,
    );
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.text('Σ'));
    await tester.tap(find.text('ς'));
    await tester.tap(find.byTooltip('Backspace'));
    await tester.tap(find.byTooltip('Search from keyboard'));
    await tester.pumpAndSettle();
    expect(find.text('greek_lexicon result'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Σ',
    );
  });

  testWidgets('Bible reader opens the requested research verse',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(
          home: BibleReaderScreen(
            initialBook: 'John',
            initialChapter: 3,
            initialVerse: 16,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('John'), findsWidgets);
    expect(find.text('Chapter 3'), findsOneWidget);
    final verseText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n');
    expect(verseText, contains('For God so loved the world'));
    expect(verseText, isNot(contains('In the beginning God created')));
  });

  testWidgets('Daily Verse Read opens its chapter at the highlighted verse',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, __) => Scaffold(
            body: DailyVerseCard(
              snapshot: const AsyncSnapshot.withData(
                ConnectionState.done,
                BibleVerse(
                  book: 'John',
                  chapter: 3,
                  verse: 16,
                  text: 'For God so loved the world.',
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => BibleReaderScreen(
            initialBook: state.uri.queryParameters['book'],
            initialChapter:
                int.tryParse(state.uri.queryParameters['chapter'] ?? ''),
            initialVerse:
                int.tryParse(state.uri.queryParameters['verse'] ?? ''),
            initialTranslation: state.uri.queryParameters['translation'],
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Read'));
    await tester.pumpAndSettle();

    expect(find.text('Chapter 3'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('bibleVerseHighlight-16')),
      findsOneWidget,
    );
    expect(_renderedRichText(tester), contains('16 For God so loved'));
  });

  testWidgets('a Scripture route opens the exact chapter and flashes a range',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/source',
      routes: [
        GoRoute(
          path: '/source',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => openBibleReference(
                context,
                book: 'John',
                chapter: 3,
                verse: 16,
                endVerse: 17,
              ),
              child: const Text('Open passage'),
            ),
          ),
        ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => BibleReaderScreen(
            initialBook: state.uri.queryParameters['book'],
            initialChapter:
                int.tryParse(state.uri.queryParameters['chapter'] ?? ''),
            initialVerse:
                int.tryParse(state.uri.queryParameters['verse'] ?? ''),
            initialEndVerse:
                int.tryParse(state.uri.queryParameters['endVerse'] ?? ''),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.tap(find.text('Open passage'));
    var completedPulses = 0;
    var highlightWasVisible = false;
    var sawRangeHighlights = false;

    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
      final firstHighlight =
          find.byKey(const ValueKey('bibleVerseHighlight-16'));
      final secondHighlight =
          find.byKey(const ValueKey('bibleVerseHighlight-17'));
      if (firstHighlight.evaluate().isEmpty ||
          secondHighlight.evaluate().isEmpty) {
        continue;
      }
      sawRangeHighlights = true;
      final color = (tester.widget<DecoratedBox>(firstHighlight).decoration
              as BoxDecoration)
          .color;
      final isVisible = (color?.a ?? 0) > 0;
      if (isVisible) {
        highlightWasVisible = true;
      } else if (highlightWasVisible) {
        completedPulses++;
        highlightWasVisible = false;
      }
      if (completedPulses == 3 && !isVisible) break;
    }

    expect(find.text('Chapter 3'), findsOneWidget);
    expect(sawRangeHighlights, isTrue);
    expect(completedPulses, 3);
    final endingDecoration = tester
        .widget<DecoratedBox>(
            find.byKey(const ValueKey('bibleVerseHighlight-17')))
        .decoration as BoxDecoration;
    expect(endingDecoration.color?.a, 0.0);
  });

  testWidgets('a newer verse target supersedes an active highlight',
      (tester) async {
    Widget buildReader(int verse) => ProviderScope(
          overrides: [
            bibleRepositoryProvider
                .overrideWith((ref) => _NavigableFakeBibleRepository()),
            userStudyRepositoryProvider
                .overrideWith((ref) => _FakeStudyRepository()),
            settingsProvider.overrideWith(_TestSettingsController.new),
          ],
          child: MaterialApp(
            home: BibleReaderScreen(
              initialBook: 'John',
              initialChapter: 3,
              initialVerse: verse,
            ),
          ),
        );

    await tester.pumpWidget(buildReader(16));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(buildReader(17));
    await tester.pump();

    expect(find.byKey(const ValueKey('bibleVerseHighlight-16')), findsNothing);
    expect(
        find.byKey(const ValueKey('bibleVerseHighlight-17')), findsOneWidget);

    await tester.pumpAndSettle();
    final finalHighlight = tester
        .widget<DecoratedBox>(
            find.byKey(const ValueKey('bibleVerseHighlight-17')))
        .decoration as BoxDecoration;
    expect(finalHighlight.color?.a, 0.0);
  });

  testWidgets('a missing destination verse reports an unavailable passage',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: const MaterialApp(
          home: BibleReaderScreen(
            initialBook: 'John',
            initialChapter: 3,
            initialVerse: 99,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('The selected passage is not available in this Bible.'),
      findsOneWidget,
    );
    expect(find.text('Chapter 3'), findsOneWidget);
  });

  testWidgets('Deep Research searches Scripture and opens a result in context',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/research',
      routes: [
        GoRoute(
          path: '/research',
          builder: (_, __) => const DeepResearchScreen(),
        ),
        GoRoute(
          path: '/bible',
          builder: (_, state) => BibleReaderScreen(
            initialBook: state.uri.queryParameters['book'],
            initialChapter:
                int.tryParse(state.uri.queryParameters['chapter'] ?? ''),
            initialVerse:
                int.tryParse(state.uri.queryParameters['verse'] ?? ''),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleResearchRepositoryProvider
              .overrideWith((ref) => _FakeResearchRepository()),
          bibleRepositoryProvider
              .overrideWith((ref) => _NavigableFakeBibleRepository()),
          userStudyRepositoryProvider
              .overrideWith((ref) => _FakeStudyRepository()),
          settingsProvider.overrideWith(_TestSettingsController.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Local database evidence'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'John 3:16');
    await tester.tap(find.byTooltip('Search Scripture'));
    await tester.pumpAndSettle();
    final results = find.byKey(const ValueKey('deep_research_results'));
    expect(results, findsOneWidget);
    expect(find.text('John 3:16'), findsNWidgets(2));

    final resultReference = find.descendant(
      of: results,
      matching: find.text('John 3:16'),
    );
    expect(resultReference, findsOneWidget);
    final referenceAction = find.descendant(
      of: results,
      matching: find.byType(ListTile),
    );
    expect(referenceAction, findsOneWidget);
    await tester.drag(results, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(referenceAction);
    await tester.pumpAndSettle();

    expect(find.text('Chapter 3'), findsOneWidget);
    final verseText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n');
    expect(
      verseText,
      contains(
        '16 For God so loved the world, that he gave his only begotten Son, '
        'that whosoever believeth in him should not perish, but have '
        'everlasting life.',
      ),
    );
  });
}

bool _containsHighlightedText(Text text, String value) {
  final span = text.textSpan;
  return span != null &&
      _textSpans(span).any(
        (candidate) =>
            candidate.text == value && candidate.style?.backgroundColor != null,
      );
}

Iterable<TextSpan> _textSpans(InlineSpan span) sync* {
  if (span is TextSpan) {
    yield span;
    for (final child in span.children ?? const <InlineSpan>[]) {
      yield* _textSpans(child);
    }
  }
}

String _renderedRichText(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((text) => text.text.toPlainText())
    .join('\n');

double _contrastRatio(Color first, Color second) {
  final firstLuminance = first.computeLuminance();
  final secondLuminance = second.computeLuminance();
  final lighter =
      firstLuminance > secondLuminance ? firstLuminance : secondLuminance;
  final darker =
      firstLuminance < secondLuminance ? firstLuminance : secondLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}
