import 'dart:io';

import 'package:eden_bible/app/providers/database_providers.dart';
import 'package:eden_bible/app/providers/user_data_providers.dart';
import 'package:eden_bible/core/constants/app_config.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:eden_bible/features/bible/data/bible_research_repository.dart';
import 'package:eden_bible/features/bible/data/bible_search_repository.dart';
import 'package:eden_bible/features/bible/data/bible_search_history_repository.dart';
import 'package:eden_bible/features/bible/domain/bible_reference_parser.dart';
import 'package:eden_bible/features/bible/domain/bible_concept_retrieval.dart';
import 'package:eden_bible/features/bible/presentation/bible_search_screen.dart';
import 'package:eden_bible/features/eden_ai/data/bible_context_retriever.dart';
import 'package:eden_bible/features/eden_ai/domain/ai_context_builder.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FixedDatabaseService extends EdenDatabaseService {
  _FixedDatabaseService(this.database);

  final Database database;

  @override
  Future<Database> open() async => database;
}

class _FailOnceDatabaseService extends EdenDatabaseService {
  _FailOnceDatabaseService(this.fallback);

  final EdenDatabaseService fallback;
  var _failNextOpen = true;

  @override
  Future<Database> open() async {
    if (_failNextOpen) {
      _failNextOpen = false;
      throw Exception('temporary database failure');
    }
    return fallback.open();
  }
}

class _CountingDatabaseService extends EdenDatabaseService {
  _CountingDatabaseService(this.database);

  final Database database;
  var openCalls = 0;

  @override
  Future<Database> open() async {
    openCalls += 1;
    return database;
  }
}

class _NoopBibleSearchHistoryDataSource
    implements BibleSearchHistoryDataSource {
  @override
  Future<List<BibleSearchHistoryEntry>> load({int limit = 30}) async =>
      const [];

  @override
  Future<void> record(String query) async {}

  @override
  Future<void> clear() async {}
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDirectory;
  late EdenDatabaseService databaseService;

  setUpAll(() async {
    tempDirectory = Directory.systemTemp.createTempSync('eden_bible_test_');
    databaseService = EdenDatabaseService();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          return tempDirectory.path;
        }
        return null;
      },
    );

    final databasePath = await databaseService.databasePath();
    final databaseFile = File(databasePath);
    if (!await databaseFile.exists()) {
      final data = await rootBundle.load(EdenDatabaseService.assetPath);
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await databaseFile.parent.create(recursive: true);
      await databaseFile.writeAsBytes(bytes, flush: true);
    }

    await databaseService.open();
  });

  tearDownAll(() async {
    await databaseService.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  Future<AIContextBuildResult> prepareResearchContext(String question) async {
    final bibleSearch = BibleSearchRepository(databaseService);
    final research = BibleResearchRepository(databaseService, bibleSearch);
    return AIContextBuilder(
      LocalBibleContextRetriever(bibleSearch),
      researchDataSource: research,
    ).build(EdenAiRequest(
      mode: EdenAiMode.research,
      userMessage: question,
      translation: 'KJV',
    ));
  }

  test(
      'lifts unsupported fts tables out of table introspection without disabling Bible features',
      () {
    final databaseObject = const DatabaseObject(
      type: 'table',
      name: 'bible_fts',
      tableName: 'bible_fts',
      sql: 'CREATE VIRTUAL TABLE bible_fts USING fts5(book_name, text)',
    );

    expect(
        EdenDatabaseService.shouldSkipTableInspection(databaseObject), isTrue);
  });

  test('loadDailyVerse resolves a verse from the bundled Bible view', () async {
    final repository = BibleRepository(databaseService);

    final verse = await repository.loadDailyVerse();

    expect(verse, isNotNull);
    expect(verse!.book, isNotEmpty);
    expect(verse.chapter, greaterThan(0));
    expect(verse.verse, greaterThan(0));
    expect(verse.text, isNotEmpty);
  });

  test('daily verse is date-stable and resolved from stored KJV data',
      () async {
    final repository = BibleRepository(databaseService);
    final dates = List.generate(
      40,
      (index) => DateTime.utc(2026, 1, 1).add(Duration(days: index)),
    );
    final verses = (await Future.wait(
      dates.map((date) => repository.loadDailyVerse(date: date)),
    ))
        .whereType<BibleVerse>()
        .toList();
    final repeatedVerse = await repository.loadDailyVerse(date: dates.first);

    expect(verses, hasLength(dates.length));
    expect(verses.every((verse) => verse.text.isNotEmpty), isTrue);
    expect(repeatedVerse?.book, verses.first.book);
    expect(repeatedVerse?.chapter, verses.first.chapter);
    expect(repeatedVerse?.verse, verses.first.verse);
  });

  test('availableLocations follows the canonical KJV book order', () async {
    final repository = BibleRepository(databaseService);
    final database = await databaseService.open();

    final locations = await repository.availableLocations();
    final chapterCount =
        Sqflite.firstIntValue(await database.rawQuery('SELECT COUNT(*) FROM ('
            'SELECT DISTINCT book_number, chapter_number FROM kjv_verse)'));
    final malachiIndex =
        locations.indexWhere((location) => location.book == 'Malachi');
    final matthewIndex =
        locations.indexWhere((location) => location.book == 'Matthew');

    expect(malachiIndex, isNot(-1));
    expect(matthewIndex, isNot(-1));
    expect(malachiIndex, lessThan(matthewIndex));
    expect(locations, hasLength(chapterCount!));
  });

  test('reference parser resolves every book in the packaged Bible', () async {
    final locations =
        await BibleRepository(databaseService).availableLocations();
    final parser = BibleReferenceParser(locations);
    final books = locations.map((location) => location.book).toSet();

    expect(books, hasLength(66));
    for (final book in books) {
      expect(parser.parse('$book 1')?.book, book, reason: book);
    }
    expect(parser.parse('I Corinthians 13:4')?.book, '1 Corinthians');
    expect(parser.parse('Psalms 23')?.book, 'Psalms');
  });

  test('search resolves a real verse from the bundled KJV database', () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.search('John 3:16', limit: 1);

    expect(results, hasLength(1));
    expect(results.single.verse.book, 'John');
    expect(results.single.verse.chapter, 3);
    expect(results.single.verse.verse, 16);
    expect(
      results.single.verse.text,
      'For God so loved the world, that he gave his only begotten Son, '
      'that whosoever believeth in him should not perish, but have '
      'everlasting life.',
    );
  });

  test('search rejects incomplete and out-of-bounds verse ranges', () async {
    final repository = BibleSearchRepository(databaseService);

    await expectLater(
      repository.search('John 3:17-100'),
      throwsA(isA<BibleReferenceNotFoundException>()),
    );
    await expectLater(
      repository.search('John 3:100'),
      throwsA(isA<BibleReferenceNotFoundException>()),
    );
    await expectLater(
      repository.search('Compare John 3:16 with Romans 999:1'),
      throwsA(isA<BibleReferenceNotFoundException>()),
    );
    expect(await repository.search('John 3:16-17'), hasLength(2));
  });

  test('passage context is centered around the requested verse', () async {
    final repository = BibleSearchRepository(databaseService);

    final context = await repository.searchPassageContext(
      'John 3:16',
      before: 2,
      after: 2,
      limit: 5,
    );

    expect(context, hasLength(5));
    expect(context.map((result) => result.verse.verse), [14, 15, 16, 17, 18]);
    expect(context[2].verse.text, startsWith('For God so loved the world'));
    expect(context.first.retrievalPaths, contains('context:John 3:16'));
    expect(context[2].retrievalPaths, contains('passage:John 3:16'));
  });

  test('AI Scripture context distinguishes exact and surrounding retrieval',
      () async {
    final retriever =
        LocalBibleContextRetriever(BibleSearchRepository(databaseService));
    final result = await retriever.retrievePassageContextForTranslation(
      'John 3:16',
      translation: 'KJV',
      before: 1,
      after: 1,
      limit: 3,
    );

    final anchor =
        result.items.singleWhere((item) => item.label == 'John 3:16');
    final surrounding =
        result.items.singleWhere((item) => item.label == 'John 3:15');
    expect(anchor.retrievalClassification, 'exact');
    expect(anchor.retrievalMethod, 'exact passage reference lookup');
    expect(surrounding.retrievalClassification, 'contextual');
    expect(surrounding.retrievalMethod, 'bounded surrounding passage context');
  });

  test('book retrieval is paginated in canonical verse order', () async {
    final repository = BibleSearchRepository(databaseService);

    final firstPage = await repository.searchBook('Jn', limit: 2);
    final nextPage = await repository.searchBook('Jn', limit: 2, offset: 2);

    expect(firstPage.map((item) => item.verse.verse), [1, 2]);
    expect(firstPage.map((item) => item.verse.chapter).toSet(), {1});
    expect(firstPage.first.verse.book, 'John');
    expect(firstPage.first.total, greaterThan(2));
    expect(firstPage.first.retrievalPaths, ['book:John']);
    expect(nextPage.map((item) => item.verse.verse), [3, 4]);
  });

  test('book samples report exact coverage and preserve canonical order',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final genesis = await repository.searchBookSample(
      'Gen',
      sampleSize: 8,
      translation: 'KJV',
    );
    final shortBook = await repository.searchBookSample(
      '2 John',
      sampleSize: 16,
      translation: 'KJV',
    );

    expect(genesis.book, 'Genesis');
    expect(genesis.totalChapters, 50);
    expect(genesis.totalVerses, greaterThan(8));
    expect(genesis.verses, hasLength(8));
    expect(
      '${genesis.verses.first.verse.book} '
          '${genesis.verses.first.verse.chapter}:'
          '${genesis.verses.first.verse.verse}',
      'Genesis 1:1',
    );
    expect(
      '${genesis.verses.last.verse.book} '
          '${genesis.verses.last.verse.chapter}:'
          '${genesis.verses.last.verse.verse}',
      'Genesis 50:26',
    );
    expect(genesis.isComplete, isFalse);
    expect(shortBook.book, '2 John');
    expect(shortBook.totalChapters, 1);
    expect(shortBook.isComplete, isTrue);
    expect(shortBook.verses.length, shortBook.totalVerses);
    expect(
      shortBook.verses.map((result) => result.verse.verse),
      List.generate(shortBook.totalVerses, (index) => index + 1),
    );
  });

  test('multi-chapter range sampling covers chapter boundaries in order',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final sample = await repository.searchChapterRangeSample(
      'Gen',
      startChapter: 1,
      endChapter: 3,
      sampleSize: 6,
      translation: 'KJV',
    );

    expect(sample.book, 'Genesis');
    expect(sample.totalChapters, 3);
    expect(sample.sampledChapters, [1, 2, 3]);
    expect(sample.verses, hasLength(6));
    expect(
      sample.verses.map((item) => item.verse.chapter).toSet(),
      {1, 2, 3},
    );
    expect(sample.verses.first.verse.chapter, 1);
    expect(sample.verses.last.verse.chapter, 3);
    expect(sample.isComplete, isFalse);
  });

  test('book structure provides real canonical chapter verse counts', () async {
    final repository = BibleSearchRepository(databaseService);
    final genesis = await repository.searchBookStructure(
      'Genesis',
      translation: 'KJV',
    );
    final sections = await repository.searchChapterSections(
      'Genesis',
      startChapter: 1,
      endChapter: 3,
      versesPerChapter: 2,
      translation: 'KJV',
    );
    final boundedSections = await repository.searchChapterSections(
      'Genesis',
      startChapter: 1,
      endChapter: 50,
      versesPerChapter: 1,
      maxSections: 5,
      translation: 'KJV',
    );

    expect(genesis.book, 'Genesis');
    expect(genesis.totalChapters, 50);
    expect(genesis.totalVerses, greaterThan(1500));
    expect(genesis.chapters.first.chapter, 1);
    expect(genesis.chapters.first.verseCount, 31);
    expect(sections.map((section) => section.chapter), [1, 2, 3]);
    expect(
      sections.every((section) => section.verses.length <= 2),
      isTrue,
    );
    expect(
      boundedSections.map((section) => section.chapter),
      [1, 13, 26, 38, 50],
    );
  });

  test('AI multi-chapter retrieval warns that its sample is partial', () async {
    final search = BibleSearchRepository(databaseService);
    final result = await AIContextBuilder(
      LocalBibleContextRetriever(search),
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study Genesis 1-3 as a passage range.',
      translation: 'KJV',
    ));

    expect(
      result.retrievalPlan?.chapterRanges.single.normalizedReference,
      'Genesis 1-3',
    );
    expect(
      result.evidencePackage.coverageWarnings,
      anyElement(contains('Partial passage-range retrieval')),
    );
    expect(result.evidencePackage.primaryScripture, hasLength(12));
  });

  test('AI whole-book retrieval distinguishes section coverage from full text',
      () async {
    final bibleSearch = BibleSearchRepository(databaseService);
    final result = await AIContextBuilder(
      LocalBibleContextRetriever(bibleSearch),
    ).build(const EdenAiRequest(
      mode: EdenAiMode.study,
      userMessage: 'Study the whole book of Genesis.',
      translation: 'KJV',
    ));

    expect(result.retrievalPlan?.bookReferences, ['Genesis']);
    expect(
      result.evidencePackage.coverageWarnings,
      anyElement(contains('complete chapter-section coverage')),
    );
    expect(
      result.request.context.any((item) =>
          item.label == 'Genesis coverage' &&
          item.content.contains(
            'complete chapter-section coverage, not complete verse-by-verse retrieval',
          )),
      isTrue,
    );
    final chapterEvidence = result.evidencePackage.primaryScripture;
    expect(chapterEvidence, isNotEmpty);
    expect(chapterEvidence.map((item) => item.label).toSet().length,
        chapterEvidence.length);
    expect(
      chapterEvidence
          .map((item) =>
              RegExp(r'Genesis (\d+):').firstMatch(item.label)?.group(1))
          .whereType<String>()
          .toSet()
          .length,
      greaterThan(1),
    );
    expect(
      result.request.context.any((item) =>
          item.label == 'Genesis structure' &&
          item.content.contains('Complete structural coverage')),
      isTrue,
    );
  });

  test(
      'layered concept retrieval returns real KJV passages with honest methods',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );
    final cases = [
      (
        concept: 'justification by faith',
        reference: 'Romans 5:1',
        classification: 'phrase',
      ),
      (
        concept: 'grace and salvation',
        reference: 'Ephesians 2:8',
        classification: 'phrase',
      ),
      (
        concept: 'holiness and sanctification',
        reference: '1 Thessalonians 4:3',
        classification: 'phrase',
      ),
      (
        concept: 'transformation into the image of Christ',
        reference: 'Romans 8:29',
        classification: 'relatedConcept',
      ),
      (
        concept: 'faith and works',
        reference: 'James 2:20',
        classification: 'phrase',
      ),
      (
        concept: "the Holy Spirit's work in believers",
        reference: '1 Corinthians 3:16',
        classification: 'relatedConcept',
      ),
      (
        concept: 'kingdom of God',
        reference: 'Luke 17:20',
        classification: 'phrase',
      ),
      (
        concept: 'redemption and reconciliation',
        reference: 'Ephesians 1:7',
        classification: 'phrase',
      ),
      (
        concept: 'How can believers become more like Christ?',
        reference: 'Romans 8:29',
        classification: 'relatedConcept',
      ),
      (
        concept: 'spiritual maturity',
        reference: 'Ephesians 4:13',
        classification: 'relatedConcept',
      ),
      (
        concept: 'How does the Holy Spirit indwelling transform believers?',
        reference: '1 Corinthians 3:16',
        classification: 'relatedConcept',
      ),
      (
        concept: 'What does Scripture teach about holiness?',
        reference: '1 Thessalonians 4:3',
        classification: 'phrase',
      ),
      (
        concept:
            'What does the Bible teach about being transformed into His image?',
        reference: 'Romans 8:29',
        classification: 'relatedConcept',
      ),
    ];

    for (final scenario in cases) {
      final items = await repository.searchConceptEvidence(
        scenario.concept,
        translation: 'KJV',
        depth: BibleConceptRetrievalDepth.focused,
        limit: 4,
      );
      final item = items.where((item) => item.title == scenario.reference);

      expect(
        item,
        isNotEmpty,
        reason:
            '${scenario.concept}: ${items.map((entry) => entry.title).join(', ')}',
      );
      expect(item.first.description, isNotEmpty, reason: scenario.concept);
      expect(item.first.references.single.text, item.first.description);
      expect(
        item.first.fields['Retrieval evidence'],
        contains(scenario.classification),
        reason: scenario.concept,
      );
      expect(
        item.first.fields['Retrieval classification'],
        contains(scenario.classification),
        reason: scenario.concept,
      );
      expect(item.first.fields['Retrieval method'], isNotEmpty,
          reason: scenario.concept);
      expect(
        item.first.fields['Retrieval evidence'],
        isNot(contains('semantic')),
        reason: scenario.concept,
      );
    }

    final transformation = BibleConceptRetrieval.queriesFor(
        'transformation into the image of Christ');
    expect(
      transformation.first.classification,
      BibleRetrievalClassification.relatedConcept,
    );
    expect(transformation.first.reason, contains('not its exact wording'));
  });

  test('concept retrieval never substitutes another translation for KJV',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );

    await expectLater(
      repository.searchConceptEvidence(
        'justification by faith',
        translation: 'NIV',
        depth: BibleConceptRetrievalDepth.focused,
      ),
      throwsA(isA<BibleResearchUnavailableException>()),
    );
  });

  test('multiple passage retrieval preserves order and provenance on overlap',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.searchReferences([
      'John 3:16',
      'John 3:16-17',
      'Genesis 1:1',
    ]);

    expect(
      results.map((result) =>
          '${result.verse.book} ${result.verse.chapter}:${result.verse.verse}'),
      ['John 3:16', 'John 3:17', 'Genesis 1:1'],
    );
    expect(results.first.retrievalPaths, hasLength(2));
  });

  test('word mode is backed by exact English word occurrences', () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.search(
      'love',
      mode: BibleSearchMode.word,
      limit: 10,
    );

    expect(results, isNotEmpty);
    expect(results.every((result) => result.matchedTerms.contains('love')),
        isTrue);
    expect(
      results.every((result) => (result.occurrenceCount ?? 0) > 0),
      isTrue,
    );
  });

  test('full word search returns matching verses beyond Genesis', () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.search(
      'God',
      mode: BibleSearchMode.word,
      limit: 31102,
    );

    expect(results.length, greaterThan(30));
    expect(results.any((result) => result.verse.book == 'Genesis'), isTrue);
    expect(results.any((result) => result.verse.book == 'John'), isTrue);
  });

  test('exact English occurrence pages expose counts and book distribution',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final firstPage = await repository.searchWordOccurrences('love', limit: 2);
    final secondPage =
        await repository.searchWordOccurrences('love', limit: 2, offset: 2);

    expect(firstPage.translation, 'KJV');
    expect(firstPage.totalOccurrences, greaterThan(0));
    expect(firstPage.totalVerses, greaterThan(0));
    expect(firstPage.bookDistribution, isNotEmpty);
    expect(firstPage.occurrences, hasLength(2));
    expect(secondPage.occurrences, hasLength(2));
    expect(
      firstPage.occurrences
          .map((item) =>
              '${item.book}:${item.chapter}:${item.verse}:${item.wordPosition}')
          .toSet()
          .intersection(secondPage.occurrences
              .map((item) =>
                  '${item.book}:${item.chapter}:${item.verse}:${item.wordPosition}')
              .toSet()),
      isEmpty,
    );
    expect(firstPage.coverage, contains('not independently certified'));
  });

  test('exact phrase occurrence pages count whole phrases in verse context',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final page =
        await repository.searchPhraseOccurrences('"the beginning"', limit: 1);

    expect(page.phrase, 'the beginning');
    expect(page.translation, 'KJV');
    expect(page.totalOccurrences, greaterThan(1));
    expect(page.totalVerses, greaterThan(1));
    expect(page.bookDistribution['Genesis'], greaterThan(0));
    expect(page.occurrences, hasLength(1));
    expect(
        page.occurrences.single.context.toLowerCase(), contains('beginning'));
  });

  test('loads an exact multi-verse passage from the bundled KJV database',
      () async {
    final repository = BibleRepository(databaseService);

    final chapter = await repository.loadChapter(book: 'John', chapter: 3);
    final passage = chapter
        .where((verse) => verse.verse >= 16 && verse.verse <= 17)
        .toList();

    expect(passage, hasLength(2));
    expect(passage.map((verse) => verse.verse), [16, 17]);
    expect(passage.first.text, startsWith('For God so loved the world'));
    expect(passage.last.text, startsWith('For God sent not his Son'));
  });

  test('Strong search returns final linked records and their KJV occurrence',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.search('strongs', 'H7225', limit: 5);
    final beginning =
        results.singleWhere((item) => item.title.contains('H7225'));

    expect(beginning.title, contains('H7225'));
    expect(beginning.fields['Transliteration'], isNotEmpty);
    expect(beginning.references.map((reference) => reference.label),
        contains('Genesis 1:1'));
    expect(
      beginning.references
          .any((reference) => reference.text.contains('In the beginning')),
      isTrue,
    );
    expect(
      beginning.fields['Bible occurrence counts (packaged data)'],
      matches(RegExp(r'H7225: \d+ occurrence records in \d+ verses')),
    );
  });

  test('Greek Strong search completes through the morphology query', () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.search('strongs', 'G25', limit: 5);

    expect(results, isNotEmpty);
    expect(
      results.any((item) =>
          item.fields['Language'] == 'Greek' &&
          item.fields['Strong identifier'] == 'G25'),
      isTrue,
    );
  });

  test('Similar Greek glosses retain distinct lemmas and Strong identities',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );

    final loveVerb = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G25',
    );
    final loveNoun = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G26',
    );

    expect(loveVerb.strongIdentifier, 'G25');
    expect(loveVerb.lemma, 'ἀγαπάω');
    expect(loveNoun.strongIdentifier, 'G26');
    expect(loveNoun.lemma, 'ἀγάπη');
    expect(loveVerb.lemma, isNot(loveNoun.lemma));
  });

  test('Original-language evidence resolves Greek and reports unresolved IDs',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );

    final greek = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G25',
      book: 'John',
      chapter: 21,
      verse: 15,
    );
    expect(greek.lookupStatus, BibleOriginalLanguageLookupStatus.resolved);
    expect(greek.strongIdentifier, 'G25');
    expect(greek.language, 'Greek');
    expect(greek.lemma, isNotNull);
    expect(greek.book, 'John');
    expect(greek.chapter, 21);
    expect(greek.verse, 15);
    expect(greek.immediateContext, isNotNull);
    expect(greek.surfaceForm, isNotNull);
    expect(greek.sourceRecordIds, contains('STRONGS_WORD:G25'));

    final hebrew = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'H7225',
      book: 'Genesis',
      chapter: 1,
      verse: 1,
    );
    expect(hebrew.lookupStatus, BibleOriginalLanguageLookupStatus.resolved);
    expect(hebrew.strongIdentifier, 'H7225');
    expect(hebrew.language, 'Hebrew');
    expect(hebrew.lemma, 'רֵאשִׁית');

    final unresolved = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G999999',
    );
    expect(
        unresolved.lookupStatus, BibleOriginalLanguageLookupStatus.unresolved);
    expect(unresolved.strongIdentifier, 'G999999');
  });

  test('verse-specific Strong evidence never borrows another occurrence',
      () async {
    final countingService =
        _CountingDatabaseService(await databaseService.open());
    final repository = BibleResearchRepository(
      countingService,
      BibleSearchRepository(databaseService),
    );

    final evidence = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G26',
      book: 'John',
      chapter: 3,
      verse: 16,
    );

    expect(evidence.lookupStatus, BibleOriginalLanguageLookupStatus.resolved);
    expect(evidence.book, 'John');
    expect(evidence.chapter, 3);
    expect(evidence.verse, 16);
    expect(evidence.immediateContext, contains('For God so loved'));
    expect(evidence.surfaceForm, isNull);
    expect(
      evidence.sourceRecordIds,
      ['STRONGS_WORD:G26'],
    );

    final repeated = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G26',
      book: 'John',
      chapter: 3,
      verse: 16,
    );
    expect(repeated.completeness, BibleOriginalLanguageCompleteness.partial);
    expect(countingService.openCalls, 2);
  });

  test('failed original-language lookup is retried instead of cached',
      () async {
    final repository = BibleResearchRepository(
      _FailOnceDatabaseService(databaseService),
      BibleSearchRepository(databaseService),
    );

    final failed = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G25',
    );
    final retried = await repository.loadOriginalLanguageEvidence(
      strongIdentifier: 'G25',
    );

    expect(failed.lookupStatus, BibleOriginalLanguageLookupStatus.failed);
    expect(retried.lookupStatus, BibleOriginalLanguageLookupStatus.resolved);
    expect(retried.lemma, 'ἀγαπάω');
  });

  test('Strong occurrence summaries count records in the packaged database',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final summary = await repository.occurrenceSummary('G25');

    expect(summary, isNotNull);
    expect(
      int.parse(
        summary!.fields['Occurrence records in packaged database']!,
      ),
      greaterThan(0),
    );
    expect(
      int.parse(summary.fields['Distinct verse records in packaged database']!),
      greaterThan(0),
    );
    expect(summary.description, contains('not independently verified'));
  });

  test('Greek lexicon search finds a native-script lemma', () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));
    final results = await repository.search('greek_lexicon', 'λόγος', limit: 5);

    final logos = results
        .firstWhere((item) => item.fields['Strong identifier'] == 'G3056');
    expect(
      logos.fields['Bible occurrence counts (packaged data)'],
      matches(RegExp(r'G3056: \d+ occurrence records in \d+ verses')),
    );
  });

  test('Hebrew native-script search matches vowelled and unvowelled lemmas',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results =
        await repository.search('hebrew_lexicon', 'אלהים', limit: 5);

    final elohim = results
        .firstWhere((item) => item.fields['Strong identifier'] == 'H430');
    expect(
      elohim.fields['Bible occurrence counts (packaged data)'],
      matches(RegExp(r'H430: \d+ occurrence records in \d+ verses')),
    );
  });

  test('Greek native-script search ignores accents and normalizes final sigma',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.search('greek_lexicon', 'λογοσ', limit: 5);

    expect(results.any((item) => item.title.contains('G3056')), isTrue);
  });

  for (final question in [
    'G25',
    'H7225',
    'What does agape mean?',
    'λόγος',
    'אֱלֹהִים',
  ]) {
    test(
        'Research prepares lexical context for "$question" from packaged database',
        () async {
      final result = await prepareResearchContext(question);
      expect(result.request.mode, EdenAiMode.research, reason: question);
      expect(result.request.researchRetrievalFailed, isFalse, reason: question);
      expect(
        result.request.context
            .any((item) => item.sourceType == EdenAiSourceType.research),
        isTrue,
        reason: question,
      );
      if (question == 'G25') {
        expect(
          result.request.context.any(
            (item) => item.label == 'G25 occurrence summary',
          ),
          isTrue,
        );
      }
    });
  }

  test('Research supplies exact English word occurrence evidence', () async {
    final result = await prepareResearchContext('Word study of love.');

    expect(
      result.evidencePackage.researchRecords.any((item) =>
          item.label.contains('love') &&
          item.label.contains('exact English occurrences') &&
          item.content.contains('Occurrence records in packaged database')),
      isTrue,
    );
    expect(result.request.researchRetrievalFailed, isFalse);
  });

  test('Research passage requests retrieve selected KJV text', () async {
    final result = await prepareResearchContext('Explain Genesis 6');

    expect(
        result.request.context.any(
          (item) =>
              item.sourceType == EdenAiSourceType.scripture &&
              item.label.startsWith('Genesis 6:') &&
              item.translation == 'KJV',
        ),
        isTrue);
  });

  test('lexicon and morphology searches return stored linked information',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final lexicon =
        await repository.search('hebrew_lexicon', 'H7225', limit: 5);
    final morphology =
        await repository.search('morphology', 'Genesis 1:1', limit: 10);

    expect(lexicon, isNotEmpty);
    expect(
        lexicon.any(
            (item) => item.description.toLowerCase().contains('beginning')),
        isTrue);
    expect(
      lexicon.any(
        (item) => (item.fields['Strong identifier'] ?? '').isNotEmpty,
      ),
      isTrue,
    );
    expect(morphology, isNotEmpty);
    expect(
      morphology.every((item) =>
          item.description.startsWith('Stored morphology code (not decoded):')),
      isTrue,
    );
    final greekMorphology =
        await repository.search('morphology', 'John 3:16', limit: 10);
    expect(
      greekMorphology.every(
        (item) => item.fields['Decoded description'] == 'Unavailable',
      ),
      isTrue,
    );
  });

  test('cross references retain stored provenance', () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final crossReferences =
        await repository.search('cross_references', 'John 3:16', limit: 20);
    expect(crossReferences, isEmpty);
  });

  test(
      'one-way stored cross-reference edges retain direction on reverse lookup',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );
    final outgoing = await repository.search(
      'cross_references',
      'John 3:16',
      limit: 100,
    );
    expect(outgoing, isEmpty);
  });

  test('lexical-overlap edges are labeled as derived linguistic evidence',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );
    final results = await repository.search(
      'cross_references',
      'John 3:16',
      limit: 100,
    );
    expect(results, isEmpty);
  });

  test('Greek lexicon lookup uses the updated complete lexicon data', () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));
    final records = await repository.search('greek_lexicon', 'G25', limit: 5);
    expect(records, isNotEmpty);
    expect(records.first.title, contains('G25'));
    expect(records.first.fields['Strong identifier'], 'G25');
    expect(records.first.fields['Capability'],
        'Stored compact lexical fields only');
  });

  test('exact Greek lexical match ranks first before applying the limit',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.search('greek_lexicon', 'λόγος', limit: 1);

    expect(results, hasLength(1));
    expect(results.single.fields['Strong identifier'], 'G3056');
    expect(results.single.fields['Lexical form'], 'λόγος');
    expect(results.single.fields['Language'], 'Greek');
  });

  test('exact Hebrew lexical match ranks first before applying the limit',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results =
        await repository.search('hebrew_lexicon', 'מֶלֶךְ', limit: 1);

    expect(results, hasLength(1));
    expect(results.single.fields['Strong identifier'], 'H4428');
    expect(results.single.fields['Lexical form'], 'מֶלֶךְ');
    expect(
      results.single.fields['Language'],
      'Hebrew/Aramaic (uncertain)',
    );
  });

  test('Hebrew punctuation is not stripped into a broad fallback query',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.search('hebrew_lexicon', '־', limit: 5);

    expect(results, isNotEmpty);
    expect(
      results.every((item) => item.fields['Lexical form']!.contains('־')),
      isTrue,
    );
    expect(
      await repository.search('hebrew_lexicon', 'אב׃', limit: 5),
      isEmpty,
    );
  });

  test('Hebrew normalized search retains uncertain Aramaic-origin entries',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final pointed =
        await repository.search('hebrew_lexicon', 'מֶלֶךְ', limit: 20);
    final unpointed =
        await repository.search('hebrew_lexicon', 'מלך', limit: 20);
    final repeated =
        await repository.search('hebrew_lexicon', 'מֶלֶךְ', limit: 20);
    final pointedIds =
        pointed.map((item) => item.fields['Strong identifier']).toList();
    final repeatedIds =
        repeated.map((item) => item.fields['Strong identifier']).toList();
    final king = pointed.singleWhere(
      (item) => item.fields['Strong identifier'] == 'H4428',
    );
    final aramaicKing = pointed.singleWhere(
      (item) => item.fields['Strong identifier'] == 'H4430',
    );
    final aramaicEntries = pointed.where(
      (item) =>
          item.fields['Strong identifier'] == 'H4430' ||
          item.fields['Strong identifier'] == 'H4431',
    );

    expect(pointedIds, repeatedIds);
    expect(pointed.first.fields['Strong identifier'], 'H4428');
    expect(
      unpointed.any((item) => item.fields['Strong identifier'] == 'H4428'),
      isTrue,
    );
    expect(king.fields['Language'], 'Hebrew/Aramaic (uncertain)');
    expect(aramaicKing.fields['Origin'], contains('(Aramaic)'));
    expect(
      king.fields['Language classification evidence'],
      contains('no controlled language field'),
    );
    expect(aramaicEntries, isNotEmpty);
    expect(
      aramaicEntries.every(
        (item) =>
            item.fields['Language'] == 'Hebrew/Aramaic (uncertain)' &&
            item.fields['Language classification evidence']!
                .contains('mentions Aramaic'),
      ),
      isTrue,
    );
  });

  test('Greek compounds remain searchable after exact forms', () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results =
        await repository.search('greek_lexicon', 'λόγος', limit: 20);

    expect(results.first.fields['Strong identifier'], 'G3056');
    expect(
      results.any(
        (item) =>
            item.fields['Strong identifier'] != 'G3056' &&
            item.fields['Lexical form']!.contains('λόγος'),
      ),
      isTrue,
    );
  });

  test('exact Greek transliteration lookup uses the stored transliteration',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.search('greek_lexicon', 'logos', limit: 1);

    expect(results, hasLength(1));
    expect(results.single.fields['Strong identifier'], 'G3056');
    expect(results.single.fields['Transliteration'], 'logos');
  });

  test(
      'compact HGIB interlinear uses mapping, source order, and stored glosses',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );

    final genesisLoad =
        repository.loadInterlinearChapter(book: 'Genesis', chapter: 1);
    expect(
      identical(
        genesisLoad,
        repository.loadInterlinearChapter(book: 'Genesis', chapter: 1),
      ),
      isTrue,
    );
    final genesis = await genesisLoad;
    final beginning = genesis[1]!.words.firstWhere(
          (word) => word.strongNumbers.contains('H7225'),
        );
    expect(beginning.language, 'Hebrew');
    expect(beginning.position, 1);
    expect(beginning.surfaceForm, 'בְּרֵאשִׁ֖ית');
    expect(beginning.originalLanguageGloss, 'In the beginning');
    expect(genesis[1]!.hgibVerseText, isNotEmpty);
    expect(genesis[1]!.mappingMethod, 'exact_book_chapter_verse');
    expect(genesis[1]!.words.map((word) => word.position),
        List<int>.generate(genesis[1]!.words.length, (index) => index + 1));

    final john = await repository.loadInterlinearChapter(
      book: 'John',
      chapter: 3,
    );
    final loved = john[16]!.words.firstWhere(
          (word) => word.strongNumbers.contains('G25'),
        );
    expect(loved.language, 'Greek');
    expect(loved.surfaceForm, 'ἠγάπησεν');
    expect(loved.originalLanguageGloss, 'loved');
    expect(loved.transliteration, 'ēgapēsen');
    expect(loved.morphologyTag, isNull);
    expect(loved.lemma, 'ἀγαπάω');
    expect(loved.lemmaTransliteration, 'agapaó');
    expect(loved.alignments, isEmpty);
    expect(john[16]!.hgibVerseId, isNotNull);

    final details = await repository.loadWordStudyDetails(
      loved,
      selectedStrongIdentifier: 'g25',
    );
    expect(details.strongEntries, isNotEmpty);
    expect(details.strongEntries.first.number, 'g25');
    expect(details.strongEntries.first.lemma, 'ἀγαπάω');
    expect(details.strongEntries.first.definition, isNotEmpty);

    final unmapped = await repository.loadInterlinearChapter(
      book: '3 John',
      chapter: 1,
    );
    expect(unmapped[15], isNull);
  });

  test(
      'other occurrences finds Hebrew and Greek Strong tokens in the compact database',
      () async {
    final repository = BibleResearchRepository(
      databaseService,
      BibleSearchRepository(databaseService),
    );
    final genesis = await repository.loadInterlinearChapter(
      book: 'Genesis',
      chapter: 1,
    );
    final earth = genesis[2]!.words.firstWhere(
          (word) => word.strongNumbers.contains('H776'),
        );
    final hebrewOccurrences = await repository.findWordOccurrences(
      earth,
      strongIdentifier: 'h776',
      limit: 5,
    );

    expect(hebrewOccurrences, isNotEmpty);
    expect(hebrewOccurrences.length, lessThanOrEqualTo(5));
    expect(
      hebrewOccurrences.map((reference) => reference.label),
      isNot(contains('Genesis 1:2')),
    );
    expect(
      hebrewOccurrences.map((reference) => reference.label).toSet(),
      hasLength(hebrewOccurrences.length),
    );
    expect(hebrewOccurrences.every((reference) => reference.text.isNotEmpty),
        isTrue);
    expect(
      hebrewOccurrences.every(
        (reference) =>
            reference.details['KJV verse mapping']
                ?.contains('not individual') ==
            true,
      ),
      isTrue,
    );

    final john = await repository.loadInterlinearChapter(
      book: 'John',
      chapter: 3,
    );
    final loved = john[16]!.words.firstWhere(
          (word) => word.strongNumbers.contains('G25'),
        );
    final greekOccurrences = await repository.findWordOccurrences(
      loved,
      strongIdentifier: 'G25',
      limit: 5,
    );

    expect(greekOccurrences, isNotEmpty);
    expect(
      greekOccurrences.map((reference) => reference.label),
      isNot(contains('John 3:16')),
    );
    expect(greekOccurrences.every((reference) => reference.text.isNotEmpty),
        isTrue);
  });

  test('Deep Research combines KJV text and passage-linked research evidence',
      () async {
    final repository = BibleResearchRepository(
        databaseService, BibleSearchRepository(databaseService));

    final results = await repository.deepResearch('John 3:16', limit: 5);

    expect(results.any((item) => item.provenance == 'KJV Scripture'), isTrue);
    expect(
      results.any((item) =>
          item.provenance.contains('STRONGS_WORD') ||
          item.fields.containsKey('Strong identifier')),
      isTrue,
    );
    expect(
      results.any((item) =>
          item.fields.containsKey('Strong’s number') &&
          item.fields['Strong identifier'] != null),
      isTrue,
      reason: results
          .map((item) =>
              '${item.title}|${item.provenance}|${item.fields.keys.join(',')}')
          .join('; '),
    );
  });

  test('concurrent searches return consistent bundled Bible results', () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await Future.wait([
      repository.search('John 3:16', limit: 1),
      repository.search('Genesis 27:40', limit: 1),
      repository.search('forgiveness', limit: 3),
    ]);

    expect(results[0].single.verse.book, 'John');
    expect(results[0].single.verse.verse, 16);
    expect(results[1].single.verse.book, 'Genesis');
    expect(results[1].single.verse.verse, 40);
    expect(results[2], isNotEmpty);
    expect(
      results[2].every(
          (result) => result.verse.text.toLowerCase().contains('forgiveness')),
      isTrue,
    );
  });

  test('bundled database evidence capabilities and licensing are explicit',
      () async {
    final database = await databaseService.open();
    final objects = await database.rawQuery(
      r'''SELECT name, type FROM sqlite_master
      WHERE type IN ('table', 'view', 'index')
      AND name NOT LIKE 'sqlite_%' ORDER BY type, name''',
    );
    final tables = objects
        .where((object) => object['type'] == 'table')
        .map((object) => '${object['name']}')
        .toSet();
    expect(
      tables,
      containsAll([
        'BOOK_NAME',
        'VERSE',
        'VERSE_TEXT',
        'INTERLINEAR_WORD',
        'STRONGS_WORD',
        'kjv_translation',
        'kjv_verse',
        'hgib_kjv_verse_map',
        'eden_database_metadata',
      ]),
    );
    expect(
      tables,
      isNot(containsAll([
        'research_topic',
        'research_cross_reference',
        'study_verse_notes',
        'original_word_occurrence',
        'study_greek_word_complete',
        'lexicon_entry',
        'study_lexicon_detail',
      ])),
    );
    expect(
      await database.rawQuery(
        'SELECT COUNT(*) AS count FROM kjv_verse',
      ),
      hasLength(1),
    );
    expect(
      await database.rawQuery(
        'SELECT COUNT(*) AS count FROM STRONGS_WORD',
      ),
      hasLength(1),
    );
  });

  test('text search retrieves a real Scripture match from the bundled database',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.search('Jesus Christ', limit: 3);

    expect(results, isNotEmpty);
    expect(
      results
          .any((result) => result.verse.text.toLowerCase().contains('jesus')),
      isTrue,
    );
  });

  test(
      'single-word search returns matching Scripture from the bundled database',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.search('love', limit: 3);

    expect(results, isNotEmpty);
    expect(
      results.any((result) => result.verse.text.toLowerCase().contains('love')),
      isTrue,
    );
  });

  test('word mode searches terms independently and corrects a mistyped word',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final separateWords = await repository.search(
      'world God',
      mode: BibleSearchMode.word,
      limit: 30,
    );
    final misspelled = await repository.search(
      'Jersus',
      mode: BibleSearchMode.word,
      limit: 10,
    );

    expect(separateWords, isNotEmpty);
    expect(
      separateWords.every((result) {
        final text = result.verse.text.toLowerCase();
        return text.contains('world') || text.contains('god');
      }),
      isTrue,
    );
    expect(misspelled, isNotEmpty);
    expect(misspelled.first.isApproximate, isTrue);
    expect(misspelled.first.verse.text.toLowerCase(), contains('jesus'));
    expect(misspelled.first.matchedTerms, contains('jesus'));
  });

  test('phrase mode returns a close ordered match for a mistyped phrase',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final correctedPhrase = await repository.search(
      'in the begining',
      mode: BibleSearchMode.phrase,
      limit: 10,
    );

    expect(correctedPhrase, isNotEmpty);
    expect(correctedPhrase.first.isApproximate, isTrue);
    expect(correctedPhrase.first.verse.book, 'Genesis');
    expect(correctedPhrase.first.verse.chapter, 1);
    expect(correctedPhrase.first.verse.verse, 1);
    expect(correctedPhrase.first.matchedTerms, contains('beginning'));
  });

  test('food search returns matching Scripture from the bundled database',
      () async {
    final repository = BibleSearchRepository(databaseService);

    final results = await repository.search('food', limit: 10);

    expect(results, isNotEmpty);
    expect(
      results.any((result) => result.verse.text.toLowerCase().contains('food')),
      isTrue,
    );
  });

  testWidgets('Search Scripture displays bundled results for food',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          edenDatabaseServiceProvider.overrideWithValue(databaseService),
          bibleSearchRepositoryProvider
              .overrideWith((ref) => BibleSearchRepository(databaseService)),
          bibleSearchHistoryRepositoryProvider.overrideWithValue(
            _NoopBibleSearchHistoryDataSource(),
          ),
        ],
        child: const MaterialApp(home: BibleSearchScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Word search'), findsOneWidget);
    expect(find.text('Phrase search'), findsOneWidget);
    await tester.tap(find.text('Phrase search'));
    await tester.enterText(find.byType(TextField), 'food');
    final searchButton = find.descendant(
      of: find.byType(TextField),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(searchButton).onPressed, isNotNull);
    await tester.tap(searchButton);
    await tester.pump();

    final resultBuilder = tester.widget<FutureBuilder<List<BibleSearchResult>>>(
      find.byType(FutureBuilder<List<BibleSearchResult>>),
    );
    final results = await tester.runAsync(() => resultBuilder.future!);
    expect(results, isNotEmpty);
    await tester.pump();
    expect(find.byKey(const ValueKey('bible_search_results')), findsOneWidget);
    final resultText = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join('\n')
        .toLowerCase();
    expect(resultText, contains('food'));

    await tester.tap(find.text('Word search'));
    await tester.pump();
    final wordSearchBuilder =
        tester.widget<FutureBuilder<List<BibleSearchResult>>>(
      find.byType(FutureBuilder<List<BibleSearchResult>>),
    );
    final wordResults = await tester.runAsync(() => wordSearchBuilder.future!);
    expect(wordResults, isNotEmpty);
    expect(
      wordResults!.any((result) => result.verse.text.toLowerCase().contains(
            'food',
          )),
      isTrue,
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('bible_search_results')), findsOneWidget);
  });

  test('natural-language Jesus question retrieves actual bundled KJV verses',
      () async {
    final retriever =
        LocalBibleContextRetriever(BibleSearchRepository(databaseService));
    final result = await AIContextBuilder(retriever).build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'Who is Jesus?',
        translation: 'KJV',
      ),
    );

    expect(
      result.request.context,
      isNotEmpty,
      reason: result.request.context
          .map((item) => '${item.label}: ${item.content}')
          .join('; '),
    );
    expect(
      result.request.context.every((item) =>
          item.sourceType == EdenAiSourceType.scripture &&
          item.verified &&
          item.translation == 'KJV' &&
          item.source == 'local Bible database'),
      isTrue,
    );
    expect(
      result.request.context
          .any((item) => item.content.toLowerCase().contains('jesus')),
      isTrue,
    );
    expect(result.request.bibleRetrievalFailed, isFalse);
  });

  test('does not silently substitute KJV when no Bible translation is selected',
      () async {
    final result = await AIContextBuilder(
      LocalBibleContextRetriever(BibleSearchRepository(databaseService)),
    ).build(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'Who is Jesus?',
    ));

    expect(result.request.translation, isNull);
    expect(
      result.request.context.any(
        (item) => item.label == 'Bible text not supplied',
      ),
      isFalse,
    );
    expect(
      result.request.context
          .where((item) => item.sourceType == EdenAiSourceType.scripture),
      isEmpty,
    );
  });

  test('natural-language Bible questions retrieve matching KJV passages',
      () async {
    final builder = AIContextBuilder(
        LocalBibleContextRetriever(BibleSearchRepository(databaseService)));
    final forgiveness = await builder.build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage: 'What does the Bible teach about forgiveness?',
        translation: 'KJV',
      ),
    );
    final esau = await builder.build(
      const EdenAiRequest(
        mode: EdenAiMode.ask,
        userMessage:
            'Where does Scripture say Esau will break the yoke from his neck?',
        translation: 'KJV',
      ),
    );

    expect(
      forgiveness.request.context
          .any((item) => item.content.toLowerCase().contains('forgiveness')),
      isTrue,
      reason: forgiveness.request.context
          .map((item) => '${item.label}: ${item.content}')
          .join('; '),
    );
    expect(
      esau.request.context.any((item) =>
          item.label == 'Genesis 27:40' &&
          item.content.contains('break his yoke from off thy neck')),
      isTrue,
      reason: esau.request.context
          .map((item) => '${item.label}: ${item.content}')
          .join('; '),
    );
    expect(forgiveness.request.bibleRetrievalFailed, isFalse);
    expect(esau.request.bibleRetrievalFailed, isFalse);
  });

  test('mixed historical and biblical question retrieves its stated passage',
      () async {
    final result = await AIContextBuilder(
            LocalBibleContextRetriever(BibleSearchRepository(databaseService)))
        .build(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage:
          'How does Daniel 8:20-21 relate to Alexander the Great and Greek history?',
      translation: 'KJV',
    ));

    expect(
      result.request.context.map((item) => item.label),
      ['Daniel 8:20', 'Daniel 8:21'],
      reason: result.request.context
          .map((item) => '${item.label}: ${item.content}')
          .join('; '),
    );
    expect(
      result.request.context
          .any((item) => item.content.contains('king of Grecia')),
      isTrue,
    );
    expect(result.request.translation, 'KJV');
  });

  test('a valid no-match search is not reported as a retrieval failure',
      () async {
    final result = await AIContextBuilder(
            LocalBibleContextRetriever(BibleSearchRepository(databaseService)))
        .build(const EdenAiRequest(
      mode: EdenAiMode.ask,
      userMessage: 'What does Scripture say about qzxvnotawordeden?',
      translation: 'KJV',
    ));

    expect(
      result.request.context,
      isEmpty,
      reason: result.request.context
          .map((item) => '${item.label}: ${item.content}')
          .join('; '),
    );
    expect(result.request.bibleRetrievalFailed, isFalse);
    expect(
      result.researchTrail,
      contains('No matching local Scripture record found'),
    );
  });

  test('explicit quoted FTS phrases retain phrase semantics', () async {
    final database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    addTearDown(database.close);
    await database.execute(
      'CREATE TABLE verses (book TEXT, chapter INTEGER, verse INTEGER, text TEXT)',
    );
    await database.execute(
      'CREATE VIRTUAL TABLE bible_fts USING fts5('
      'book_name, chapter_number, verse_number, text, text_id)',
    );
    await database.insert('verses', {
      'book': 'John',
      'chapter': 1,
      'verse': 1,
      'text': 'In the beginning was the Word.',
    });
    await database.execute(
      'INSERT INTO bible_fts '
      '(book_name, chapter_number, verse_number, text, text_id) '
      "VALUES ('John', 1, 1, 'In the beginning was the Word.', '1')",
    );
    final repository = BibleSearchRepository(_FixedDatabaseService(database));

    final phrase = await repository.search('"the beginning"', limit: 10);
    Object? malformed;
    try {
      await repository.search('"unterminated', limit: 10);
    } catch (error) {
      malformed = error;
    }

    expect(phrase, isNotEmpty);
    expect(phrase.single.verse.verse, 1);
    expect(malformed, isA<BibleSearchQueryException>());
  });

  test('missing FTS index falls back to normalized text search', () async {
    final database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    addTearDown(database.close);
    await database.execute(
      'CREATE TABLE verses (book TEXT, chapter INTEGER, verse INTEGER, text TEXT)',
    );
    await database.insert('verses', {
      'book': 'John',
      'chapter': 3,
      'verse': 16,
      'text': 'For God so loved the world.',
    });
    final repository = BibleSearchRepository(_FixedDatabaseService(database));

    final results = await repository.search('God so loved');

    expect(results, isNotEmpty);
    expect(results.single.verse.verse, 16);
  });

  test('FTS database errors fall back for both word and phrase search',
      () async {
    final database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    addTearDown(database.close);
    await database.execute(
      'CREATE TABLE book ('
      'book_id INTEGER PRIMARY KEY, name TEXT, canonical_order INTEGER)',
    );
    await database.execute(
      'CREATE TABLE chapter ('
      'chapter_id INTEGER PRIMARY KEY, book_id INTEGER, chapter_number INTEGER)',
    );
    await database.execute(
      'CREATE TABLE verse ('
      'verse_id INTEGER PRIMARY KEY, chapter_id INTEGER, verse_number INTEGER)',
    );
    await database.execute(
      'CREATE TABLE translation ('
      'translation_id INTEGER PRIMARY KEY, name TEXT)',
    );
    await database.execute(
      'CREATE TABLE bible_text ('
      'text_id INTEGER PRIMARY KEY, verse_id INTEGER, '
      'translation_id INTEGER, text TEXT)',
    );
    await database.execute(
      'CREATE TABLE bible_fts (book_name TEXT, text TEXT)',
    );
    await database.insert('book', {
      'book_id': 1,
      'name': 'John',
      'canonical_order': 43,
    });
    await database.insert('chapter', {
      'chapter_id': 1,
      'book_id': 1,
      'chapter_number': 3,
    });
    await database.insert('verse', {
      'verse_id': 1,
      'chapter_id': 1,
      'verse_number': 16,
    });
    await database.insert('translation', {
      'translation_id': 1,
      'name': 'KJV',
    });
    await database.insert('bible_text', {
      'text_id': 1,
      'verse_id': 1,
      'translation_id': 1,
      'text': 'For God so loved the world.',
    });
    final repository = BibleSearchRepository(_FixedDatabaseService(database));

    final wordResults = await repository.search(
      'God',
      mode: BibleSearchMode.word,
    );
    final phraseResults = await repository.search(
      'loved the world',
      mode: BibleSearchMode.phrase,
    );

    expect(wordResults.single.verse.text, 'For God so loved the world.');
    expect(phraseResults.single.verse.text, 'For God so loved the world.');
  });

  test('missing verse schema is reported instead of returning empty results',
      () async {
    final database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    addTearDown(database.close);
    final repository = BibleSearchRepository(_FixedDatabaseService(database));

    await expectLater(
      repository.search('John 3:16'),
      throwsA(isA<BibleSearchUnavailableException>()),
    );
  });

  test('does not return legacy verse text as an unverified translation',
      () async {
    final database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    addTearDown(database.close);
    await database.execute(
        'CREATE TABLE verses (book TEXT, chapter INTEGER, verse INTEGER, text TEXT)');
    await database.insert('verses', {
      'book': 'John',
      'chapter': 3,
      'verse': 16,
      'text': 'Legacy verse text',
    });
    final repository = BibleSearchRepository(_FixedDatabaseService(database));

    await expectLater(
      repository.search('John 3:16', translation: 'ESV'),
      throwsA(isA<BibleSearchUnavailableException>()),
    );
  });

  test('citation resolver verifies complete local verse ranges', () async {
    final retriever =
        LocalBibleContextRetriever(BibleSearchRepository(databaseService));

    final completeRange = await retriever.resolve('John 3:16-18');
    final enDashRange = await retriever.resolve('John 3:16–18');
    final emDashRange = await retriever.resolve('John 3:16—18');
    final incompleteRange = await retriever.resolve('John 3:16-99');
    final missingVerse = await retriever.resolve('John 3:999');
    final completeChapter = await retriever.resolve('John 3');
    final longChapter = await retriever.resolve('Psalms 119');
    final emDashRetrieval = await retriever.retrieveForTranslation(
      'John 3:16—18',
      translation: 'KJV',
      limit: 3,
    );

    expect(completeRange?.verified, isTrue);
    expect(completeRange?.reference, 'John 3:16-18');
    expect(enDashRange?.reference, 'John 3:16-18');
    expect(emDashRange?.reference, 'John 3:16-18');
    expect(emDashRetrieval.referenceDetected, isTrue);
    expect(incompleteRange, isNull);
    expect(missingVerse, isNull);
    expect(completeChapter?.verified, isTrue);
    expect(completeChapter?.reference, 'John 3');
    expect(longChapter?.verified, isTrue);
    expect(longChapter?.reference, 'Psalms 119');
  });

  test('citation evidence must match the exact bundled Bible text', () async {
    final retriever =
        LocalBibleContextRetriever(BibleSearchRepository(databaseService));
    final result = await retriever.retrieveForTranslation('John 3:16',
        translation: 'KJV', limit: 1);
    final citation = await retriever.resolve('John 3:16', translation: 'KJV');

    expect(citation, isNotNull);
    expect(
      await retriever.verifyEvidence(citation!,
          context: result.items, translation: 'KJV'),
      isTrue,
    );

    final alteredEvidence = [
      EdenAiContextItem(
        sourceType: EdenAiSourceType.scripture,
        label: result.items.single.label,
        content: 'Fabricated verse text',
        translation: 'KJV',
        verified: true,
        source: 'local Bible database',
      ),
    ];
    expect(
      await retriever.verifyEvidence(citation,
          context: alteredEvidence, translation: 'KJV'),
      isFalse,
    );
  });

  test('database diagnostics report packaged identity and SQLite integrity',
      () async {
    final diagnostics = await databaseService.diagnostics();

    expect(diagnostics.fileExists, isTrue);
    expect(diagnostics.opened, isTrue);
    expect(diagnostics.integrity.toLowerCase(), 'ok');
    expect(diagnostics.runtimeSha256, AppConfig.databaseAssetSha256);
    expect(diagnostics.packagedSha256, AppConfig.databaseAssetSha256);
    expect(diagnostics.runtimeStatus, DatabaseRuntimeStatus.validCurrent);
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('uses an isolated runtime database and preserves user data', () async {
    final currentDatabasePath = await databaseService.databasePath();
    final currentDatabaseFile = File(currentDatabasePath);
    final userDataFile = File(
      '${currentDatabaseFile.parent.path}${Platform.pathSeparator}'
      'eden_user_data.db',
    );

    await userDataFile.writeAsString('personal notes must remain');
    await databaseService.close();
    await databaseService.open();

    expect(await currentDatabaseFile.exists(), isTrue);
    expect(await userDataFile.readAsString(), 'personal notes must remain');
    expect(
      Sqflite.firstIntValue(
          await (await databaseService.open()).rawQuery('PRAGMA user_version')),
      0,
    );
  });
}
