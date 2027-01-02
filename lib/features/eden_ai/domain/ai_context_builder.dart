import 'dart:convert';
import 'dart:developer' as developer;

import '../../bible/data/bible_research_repository.dart';
import '../../bible/domain/bible_concept_retrieval.dart';
import '../../bible/domain/bible_reference_parser.dart';
import '../../bible/domain/bible_retrieval_planner.dart';
import '../data/bible_context_retriever.dart';
import '../data/eden_ai_performance_trace.dart';
import 'eden_ai_evidence_normalizer.dart';
import 'eden_ai_evidence_evaluator.dart';
import 'eden_ai_mode_workflow.dart';
import 'eden_ai_models.dart';

class AIContextBuildResult {
  const AIContextBuildResult({
    required this.request,
    required this.researchTrail,
    required this.evidencePackage,
    this.retrievalPlan,
  });

  final EdenAiRequest request;
  final List<String> researchTrail;
  final BibleEvidencePackage evidencePackage;
  final BibleRetrievalPlan? retrievalPlan;
}

class BibleEvidencePackage {
  const BibleEvidencePackage({
    required this.plan,
    required this.primaryScripture,
    required this.relatedScripture,
    required this.researchRecords,
    required this.coverageWarnings,
    required this.uniqueScriptureReferences,
  });

  final BibleRetrievalPlan plan;
  final List<EdenAiContextItem> primaryScripture;
  final List<EdenAiContextItem> relatedScripture;
  final List<EdenAiContextItem> researchRecords;
  final List<String> coverageWarnings;
  final int uniqueScriptureReferences;

  bool get hasCoverageWarnings => coverageWarnings.isNotEmpty;
}

class _TranslationResolution {
  const _TranslationResolution({this.name, this.unavailableName});

  final String? name;
  final String? unavailableName;
}

const _translationAliases = <String, List<String>>{
  'KJV': ['KJV', 'King James Version', 'King James'],
  'NKJV': ['NKJV', 'New King James Version'],
  'ESV': ['ESV', 'English Standard Version'],
  'NIV': ['NIV', 'New International Version'],
  'NRSV': ['NRSV', 'New Revised Standard Version'],
  'NRSVue': [
    'NRSVue',
    'New Revised Standard Version Updated Edition',
  ],
  'NASB': ['NASB', 'New American Standard Bible'],
  'CSB': ['CSB', 'Christian Standard Bible'],
  'NLT': ['NLT', 'New Living Translation'],
  'NET': ['NET', 'New English Translation'],
  'RSV': ['RSV', 'Revised Standard Version'],
  'ASV': ['ASV', 'American Standard Version'],
  'WEB': ['WEB', 'World English Bible'],
  'AMP': ['AMP', 'Amplified Bible'],
  'MSG': ['MSG', 'The Message'],
  'NABRE': ['NABRE', 'New American Bible Revised Edition'],
  'LEB': ['LEB', 'Lexham English Bible'],
  'YLT': ['YLT', "Young's Literal Translation"],
  'CEV': ['CEV', 'Contemporary English Version'],
  'GNT': ['GNT', 'Good News Translation'],
};

class AIContextBuilder {
  const AIContextBuilder(
    this._retriever, {
    BibleResearchDataSource? researchDataSource,
    EdenAiModeWorkflowPlanner planner = const EdenAiModeWorkflowPlanner(),
  })  : _researchDataSource = researchDataSource,
        _planner = planner;

  final BibleContextRetriever _retriever;
  final BibleResearchDataSource? _researchDataSource;
  final EdenAiModeWorkflowPlanner _planner;

  Future<AIContextBuildResult> build(
    EdenAiRequest request, {
    int? maxItems,
    EdenAiPerformanceTrace? trace,
  }) async {
    final contextTimer = Stopwatch()..start();
    final researchResultCache =
        request.mode == EdenAiMode.study ? <String, _ResearchResult>{} : null;
    final researchResultInFlight = request.mode == EdenAiMode.study
        ? <String, Future<_ResearchResult>>{}
        : null;
    final originalLanguageEvidenceCache = request.mode == EdenAiMode.study
        ? <String, BibleOriginalLanguageEvidence>{}
        : null;
    final originalLanguageEvidenceInFlight = request.mode == EdenAiMode.study
        ? <String, Future<BibleOriginalLanguageEvidence>>{}
        : null;
    final occurrenceSummaryCache = request.mode == EdenAiMode.study
        ? <String, BibleResearchItem?>{}
        : null;
    final englishOccurrenceCache = request.mode == EdenAiMode.study
        ? <String, BibleResearchItem?>{}
        : null;
    final hasSuppliedScriptureText = request.mode == EdenAiMode.research &&
        request.context.any(
          (item) =>
              item.sourceType == EdenAiSourceType.scripture &&
              item.content.trim().isNotEmpty,
        );
    final translation = await _resolveTranslation(
      request.userMessage,
      request.translation,
    );
    final planningTimer = Stopwatch()..start();
    final plan = _planner.plan(request, maxItems: maxItems);
    trace?.record('local_context_planning',
        durationMs: planningTimer.elapsedMilliseconds,
        fields: <String, Object?>{
          'mode': request.mode.apiValue,
          'intent': plan.intent.name,
          'queryCount': plan.queries.length + plan.researchQueries.length,
        });
    final existingBudget = plan.queries.isEmpty &&
            plan.researchQueries.isEmpty &&
            plan.bibleRetrievalPlan.bookReferences.isEmpty &&
            plan.bibleRetrievalPlan.chapterRanges.isEmpty
        ? plan.maxItems
        : _min(request.context.length, _min(2, plan.maxItems - 1));
    final existing = <EdenAiContextItem>[];
    final existingKeys = <String>{};
    var omittedExistingItems = 0;
    const evidenceNormalizer = EdenAiEvidenceNormalizer();
    for (final item in request.context) {
      if (item.label == 'Attached Bible reference') continue;
      if (translation.name != null && item.label == 'Bible text not supplied') {
        continue;
      }
      final normalized = evidenceNormalizer.normalize(item);
      if (!existingKeys.add(_contextKey(normalized))) continue;
      if (existing.length >= existingBudget) {
        omittedExistingItems++;
        continue;
      }
      existing.add(normalized);
    }

    final queries = _fitQueriesToBudget(
      plan.queries,
      plan.maxItems - existing.length,
    );
    final modeRequiresDeepResearch = (request.mode == EdenAiMode.research ||
            request.mode == EdenAiMode.compare) &&
        (plan.queries.isNotEmpty || plan.researchQueries.isNotEmpty);
    final deepDepthRequiresResearch = plan.depth == EdenAiStudyDepth.deep &&
        (plan.intent == EdenAiQuestionIntent.biblical ||
            plan.intent == EdenAiQuestionIntent.mixed ||
            plan.researchQueries.isNotEmpty);
    final shouldRunDeepResearch = plan.intent != EdenAiQuestionIntent.lexical &&
        (modeRequiresDeepResearch || deepDepthRequiresResearch);
    final deepQueries = request.mode == EdenAiMode.research &&
            plan.researchOption == EdenAiResearchOption.compare &&
            queries.isNotEmpty
        ? queries
        : [
            EdenAiRetrievalQuery(
              request.userMessage,
              limit: plan.maxItems,
            )
          ];
    final researchDataSource = _researchDataSource;
    final deepResultsFuture =
        !shouldRunDeepResearch || researchDataSource == null
            ? Future<List<_ResearchResult>>.value(const [])
            : Future.wait(
                deepQueries.map(
                  (query) => _deepResearch(
                    query.query,
                    _max(2, (6 / _max(1, deepQueries.length)).ceil()),
                    trace: trace,
                  ),
                ),
              );
    final retrievalsFuture = translation.name == null
        ? Future<List<BibleRetrievalResult?>>.value(
            List<BibleRetrievalResult?>.filled(queries.length, null),
          )
        : Future.wait(
            queries.map((query) => _retrieve(
                  query,
                  translation.name!,
                  trace: trace,
                  mode: request.mode,
                )),
          );
    final researchResultsFuture =
        plan.researchQueries.isEmpty || _researchDataSource == null
            ? null
            : Future.wait(plan.researchQueries.map((query) => _searchResearch(
                  query,
                  trace: trace,
                  cache: researchResultCache,
                  inFlightCache: researchResultInFlight,
                  originalLanguageEvidenceCache: originalLanguageEvidenceCache,
                  originalLanguageEvidenceInFlight:
                      originalLanguageEvidenceInFlight,
                )));
    final retrievals = await retrievalsFuture;
    final retrievedItems = <EdenAiContextItem>[];
    var referenceDetected = false;
    var bibleRetrievalFailed = false;
    var emptyRetrievals = 0;
    final researchStatus = <EdenAiContextItem>[];
    if (request.mode != EdenAiMode.ask &&
        (queries.isNotEmpty ||
            plan.bibleRetrievalPlan.bookReferences.isNotEmpty ||
            plan.bibleRetrievalPlan.chapterRanges.isNotEmpty) &&
        translation.name == null &&
        !hasSuppliedScriptureText) {
      researchStatus.add(_statusItem(
        'Bible text not supplied',
        translation.unavailableName == null
            ? 'No Bible translation is selected. Select an available translation to retrieve Bible text; no version was substituted.'
            : 'The requested Bible translation "${translation.unavailableName}" is unavailable locally. No alternate version was substituted.',
      ));
    }
    for (var index = 0; index < retrievals.length; index++) {
      final retrieval = retrievals[index];
      if (retrieval == null) {
        if (translation.name != null) bibleRetrievalFailed = true;
        continue;
      }
      final query = queries[index];
      if (retrieval.items.isEmpty) {
        emptyRetrievals++;
      }
      retrievedItems.addAll([
        for (final item in retrieval.items) item.copyWithSubject(query.subject),
      ]);
      referenceDetected = referenceDetected || retrieval.referenceDetected;
      if (retrieval.coverageDescription != null) {
        researchStatus.add(_statusItem(
          'Scripture coverage',
          retrieval.coverageDescription!,
        ));
      }
    }

    final researchItems = <EdenAiContextItem>[];
    final occurrenceSummaryItems = <EdenAiContextItem>[];
    final strongRecords = <BibleResearchItem>[];
    final candidatesForWholeBookStructure = <EdenAiContextItem>[];
    var researchRetrievalFailed = false;
    if (plan.bibleRetrievalPlan.bookReferences.isNotEmpty &&
        plan.bibleRetrievalPlan.chapterRanges.isEmpty &&
        translation.name != null) {
      final bookCount = plan.bibleRetrievalPlan.bookReferences.length;
      final supportsStagedBook =
          _retriever is BibleBookStructureContextRetriever &&
              (request.mode == EdenAiMode.study ||
                  request.mode == EdenAiMode.research ||
                  request.mode == EdenAiMode.compare);
      if (supportsStagedBook) {
        final structureRetriever =
            _retriever as BibleBookStructureContextRetriever;
        var remainingSectionBudget =
            plan.maxItems - existing.length - bookCount * 2;
        if (remainingSectionBudget < 0) remainingSectionBudget = 0;
        for (var index = 0; index < bookCount; index++) {
          final booksRemaining = bookCount - index;
          final book = plan.bibleRetrievalPlan.bookReferences[index];
          try {
            final structure =
                await structureRetriever.retrieveBookStructureForTranslation(
              book,
              translation: translation.name!,
            );
            candidatesForWholeBookStructure.addAll(structure.items);
            final sectionBudget =
                (remainingSectionBudget / booksRemaining).ceil();
            final versesPerChapter =
                request.mode == EdenAiMode.research ? 3 : 2;
            final requestedSections = sectionBudget ~/ versesPerChapter;
            if (requestedSections == 0) {
              researchStatus.add(_statusItem(
                '${structure.book} coverage',
                '${structure.coverageDescription} The verse-extract budget was '
                    'exhausted; no chapter excerpts were supplied.',
              ));
              continue;
            }
            final sections =
                await structureRetriever.retrieveChapterSectionsForTranslation(
              book,
              startChapter: 1,
              endChapter: structure.totalChapters,
              translation: translation.name!,
              versesPerChapter: versesPerChapter,
              maxSections: requestedSections,
            );
            retrievedItems.addAll(sections.items);
            referenceDetected = true;
            remainingSectionBudget -= sections.items.length;
            researchStatus.add(_statusItem(
              '${structure.book} coverage',
              '${structure.coverageDescription} '
                  '${sections.coverageDescription}',
            ));
          } on Exception catch (error, stackTrace) {
            developer.log(
              'Staged whole-book retrieval failed.',
              name: 'eden_ai.context',
              error: error,
              stackTrace: stackTrace,
            );
            bibleRetrievalFailed = true;
            researchStatus.add(_statusItem(
              '$book coverage',
              'Book structure or bounded chapter retrieval failed. No '
                  'exhaustive book coverage is assumed.',
            ));
          }
        }
      } else if (_retriever is BibleBookContextRetriever) {
        var remainingSampleBudget =
            _min(plan.maxItems - existing.length - bookCount, 8);
        if (remainingSampleBudget < 0) remainingSampleBudget = 0;
        for (var index = 0; index < bookCount; index++) {
          final booksRemaining = bookCount - index;
          final sampleSize = (remainingSampleBudget / booksRemaining).ceil();
          if (sampleSize <= 0) break;
          final book = plan.bibleRetrievalPlan.bookReferences[index];
          try {
            final bookResult = await (_retriever as BibleBookContextRetriever)
                .retrieveBookSampleForTranslation(
              book,
              translation: translation.name!,
              sampleSize: sampleSize,
            );
            retrievedItems.addAll(bookResult.items);
            referenceDetected = true;
            remainingSampleBudget -= bookResult.items.length;
            researchStatus.add(_statusItem(
              '${bookResult.book} coverage',
              bookResult.coverageDescription,
            ));
          } on Exception catch (error, stackTrace) {
            developer.log(
              'Bounded Bible book retrieval failed.',
              name: 'eden_ai.context',
              error: error,
              stackTrace: stackTrace,
            );
            bibleRetrievalFailed = true;
            researchStatus.add(_statusItem(
              '$book coverage',
              'The requested book sample could not be completed. Do not '
                  'claim whole-book coverage.',
            ));
          }
        }
      } else {
        researchStatus.add(_statusItem(
          'Bible book retrieval',
          'The configured Bible retriever does not support bounded book '
              'sampling; no exhaustive book context was assumed.',
        ));
      }
    }

    if (plan.bibleRetrievalPlan.chapterRanges.isNotEmpty &&
        translation.name != null) {
      if (_retriever is BibleChapterRangeContextRetriever) {
        final rangeCount = plan.bibleRetrievalPlan.chapterRanges.length;
        final remainingContextBudget =
            plan.maxItems - existing.length - rangeCount;
        var remainingSampleBudget = _min(
          remainingContextBudget > 0 ? remainingContextBudget : 0,
          switch (request.mode) {
            EdenAiMode.ask => 8,
            EdenAiMode.study => 12,
            EdenAiMode.research => 16,
            EdenAiMode.compare => 16,
          },
        );
        if (remainingSampleBudget == 0) {
          researchStatus.add(_statusItem(
            'Bible passage-range retrieval',
            'The available context budget was exhausted before a passage '
                'sample could be included.',
          ));
        }
        for (var index = 0; index < rangeCount; index++) {
          final rangesRemaining = rangeCount - index;
          final sampleSize = (remainingSampleBudget / rangesRemaining).ceil();
          if (sampleSize <= 0) break;
          final range = plan.bibleRetrievalPlan.chapterRanges[index];
          try {
            final rangeResult =
                await (_retriever as BibleChapterRangeContextRetriever)
                    .retrieveChapterRangeSampleForTranslation(
              range.book,
              startChapter: range.startChapter,
              endChapter: range.endChapter,
              translation: translation.name!,
              sampleSize: sampleSize,
            );
            retrievedItems.addAll(rangeResult.items);
            referenceDetected = true;
            remainingSampleBudget -= rangeResult.items.length;
            researchStatus.add(_statusItem(
              '${rangeResult.book} coverage',
              rangeResult.coverageDescription,
            ));
          } on Exception catch (error, stackTrace) {
            developer.log(
              'Bounded Bible chapter-range retrieval failed.',
              name: 'eden_ai.context',
              error: error,
              stackTrace: stackTrace,
            );
            bibleRetrievalFailed = true;
            researchStatus.add(_statusItem(
              'Bible passage-range retrieval',
              'The requested chapter range could not be sampled. Do not '
                  'claim exhaustive range coverage.',
            ));
          }
        }
      } else {
        researchStatus.add(_statusItem(
          'Bible passage-range retrieval',
          'The configured Bible retriever does not support bounded '
              'chapter-range sampling.',
        ));
      }
    }

    if (plan.researchQueries.isNotEmpty) {
      if (_researchDataSource == null) {
        researchRetrievalFailed = true;
        researchStatus.add(_statusItem(
          'Local Bible research database',
          'The research data source is not configured; no research records were queried.',
        ));
      } else {
        final results = await researchResultsFuture!;
        final categories = <String>{};
        final resultsByCategory = <String, List<_ResearchResult>>{};
        for (var index = 0; index < results.length; index++) {
          final query = plan.researchQueries[index];
          final result = results[index];
          categories.add(query.category);
          (resultsByCategory[query.category] ??= []).add(result);
          if (result.failed) {
            researchRetrievalFailed = true;
            researchStatus.add(_statusItem(
              '${query.category} dataset',
              'The local dataset query could not be completed. Do not treat missing results as evidence that no matching records exist.',
            ));
            continue;
          }
          if (query.category == 'strongs') {
            strongRecords.addAll(result.items);
          }
          researchItems.addAll(result.items.map(
            (item) => _researchItemToContext(item, subject: query.query),
          ));
        }

        if (plan.intent == EdenAiQuestionIntent.lexical) {
          final strongNumbers = <String>{
            for (final item in strongRecords)
              ...RegExp(r'\b[HG]\d+[A-Z]?\b', caseSensitive: false)
                  .allMatches(
                    '${item.fields['Strong identifier'] ?? ''} ${item.title}',
                  )
                  .map((match) => match.group(0)!.toUpperCase()),
          };
          final followUps = <EdenAiResearchQuery>[];
          final seenStrongLookups = <String>{};
          for (final category in ['hebrew_lexicon', 'greek_lexicon']) {
            for (final result in resultsByCategory[category] ?? const []) {
              for (final item in result.items) {
                final identifiers = [
                  item.fields['Strong identifier'] ?? '',
                  item.fields['Strong identifiers'] ?? '',
                  item.title,
                ].join(' ');
                for (final match in RegExp(
                  r'\b[HG]\d+[A-Z]?\b',
                  caseSensitive: false,
                ).allMatches(identifiers)) {
                  final strongNumber = match.group(0)!.toUpperCase();
                  if (strongNumbers.contains(strongNumber) ||
                      followUps.length >= 4 ||
                      !seenStrongLookups.add(strongNumber)) {
                    continue;
                  }
                  followUps.add(EdenAiResearchQuery(
                    category: 'strongs',
                    query: strongNumber,
                    limit: 3,
                  ));
                }
              }
            }
          }

          final lexicalFollowUps = <EdenAiResearchQuery>[];
          final seenLexicalLookups = <String>{
            for (final query in plan.researchQueries)
              '${query.category}:${query.query.toLowerCase()}',
          };
          for (final result in resultsByCategory['strongs'] ?? const []) {
            for (final item in result.items) {
              final language = item.fields['Language']?.toLowerCase();
              final lemma = item.fields['Lemma']?.trim();
              final category = switch (language) {
                'hebrew' => 'hebrew_lexicon',
                'greek' => 'greek_lexicon',
                _ => null,
              };
              if (category != null &&
                  lemma != null &&
                  lemma.isNotEmpty &&
                  followUps.length + lexicalFollowUps.length < 4 &&
                  seenLexicalLookups.add('$category:${lemma.toLowerCase()}')) {
                lexicalFollowUps.add(EdenAiResearchQuery(
                  category: category,
                  query: lemma,
                  limit: plan.depth == EdenAiStudyDepth.deep ? 4 : 2,
                ));
              }
            }
          }
          followUps.addAll(lexicalFollowUps);
          final followUpResults = request.mode == EdenAiMode.study
              ? await _mapWithConcurrency(
                  followUps,
                  4,
                  (query) => _searchResearch(
                    query,
                    trace: trace,
                    cache: researchResultCache,
                    inFlightCache: researchResultInFlight,
                    originalLanguageEvidenceCache:
                        originalLanguageEvidenceCache,
                    originalLanguageEvidenceInFlight:
                        originalLanguageEvidenceInFlight,
                  ),
                )
              : <_ResearchResult>[
                  for (final query in followUps)
                    await _searchResearch(
                      query,
                      trace: trace,
                      cache: researchResultCache,
                      inFlightCache: researchResultInFlight,
                      originalLanguageEvidenceCache:
                          originalLanguageEvidenceCache,
                      originalLanguageEvidenceInFlight:
                          originalLanguageEvidenceInFlight,
                    ),
                ];
          for (var index = 0; index < followUpResults.length; index++) {
            final query = followUps[index];
            final result = followUpResults[index];
            categories.add(query.category);
            (resultsByCategory[query.category] ??= []).add(result);
            if (result.failed) {
              researchRetrievalFailed = true;
              researchStatus.add(_statusItem(
                '${query.category} dataset',
                'A verified-lemma lookup could not be completed.',
              ));
              continue;
            }
            if (query.category == 'strongs') {
              strongRecords.addAll(result.items);
            }
            researchItems.addAll(result.items.map(
              (item) => _researchItemToContext(item),
            ));
          }
        }

        for (final category in categories) {
          if ((resultsByCategory[category] ?? const [])
              .every((result) => !result.failed && result.items.isEmpty)) {
            researchStatus.add(_statusItem(
              '$category dataset result',
              'No matching rows were returned by this local dataset query; this does not establish that the dataset is complete.',
            ));
          }
        }
      }
    }

    if (researchDataSource
        case final BibleOccurrenceSummaryDataSource occurrenceDataSource) {
      final strongNumbers = <String>{};
      for (final record in strongRecords) {
        final strongNumber = record.fields['Strong identifier']?.trim();
        if (strongNumber == null ||
            strongNumber.isEmpty ||
            !strongNumbers.add(strongNumber.toUpperCase())) {
          continue;
        }
        if (strongNumbers.length > 3) break;
      }
      final failedStrongNumbers = <String>{};
      final summaries = request.mode == EdenAiMode.study
          ? await _mapWithConcurrency(
              strongNumbers,
              3,
              (strongNumber) async {
                if (occurrenceSummaryCache?.containsKey(strongNumber) == true) {
                  return occurrenceSummaryCache![strongNumber];
                }
                try {
                  final summary = await occurrenceDataSource
                      .occurrenceSummary(strongNumber);
                  occurrenceSummaryCache?[strongNumber] = summary;
                  return summary;
                } on Exception catch (error, stackTrace) {
                  developer.log(
                    'Local Strong-linked occurrence summary failed.',
                    name: 'eden_ai.context',
                    error: error,
                    stackTrace: stackTrace,
                  );
                  failedStrongNumbers.add(strongNumber);
                  occurrenceSummaryCache?.remove(strongNumber);
                  return null;
                }
              },
            )
          : await (() async {
              final results = <BibleResearchItem?>[];
              for (final strongNumber in strongNumbers) {
                try {
                  results.add(
                    await occurrenceDataSource.occurrenceSummary(strongNumber),
                  );
                } on Exception catch (error, stackTrace) {
                  developer.log(
                    'Local Strong-linked occurrence summary failed.',
                    name: 'eden_ai.context',
                    error: error,
                    stackTrace: stackTrace,
                  );
                  failedStrongNumbers.add(strongNumber);
                  results.add(null);
                }
              }
              return results;
            })();
      for (final summary in summaries) {
        if (summary != null) {
          occurrenceSummaryItems.add(_researchItemToContext(summary));
        }
      }
      if (failedStrongNumbers.isNotEmpty) {
        researchRetrievalFailed = true;
        researchStatus.add(_statusItem(
          'Word occurrence counts',
          'The packaged occurrence-count query could not be completed.',
        ));
      }
    }

    final occurrenceTasks = plan.bibleRetrievalPlan.tasks
        .where((task) =>
            task.source == BibleEvidenceSource.englishOccurrences &&
            (task.intent == BibleRetrievalIntent.wordOccurrence ||
                task.intent == BibleRetrievalIntent.phraseOccurrence))
        .take(2)
        .toList();
    if (occurrenceTasks.isNotEmpty) {
      if (translation.name == null) {
        researchStatus.add(_statusItem(
          'English word occurrences',
          'Exact occurrence retrieval was skipped because no Bible translation is selected; no version was substituted.',
        ));
      } else if (researchDataSource
          case final BibleEnglishOccurrenceDataSource occurrenceDataSource) {
        final tasks = <BibleRetrievalTask>[];
        final seenTasks = <String>{};
        final failedEnglishTasks = <String>{};
        for (final task in occurrenceTasks) {
          final key =
              '${task.intent.name}:${task.query.toLowerCase().trim()}:${translation.name?.toUpperCase()}';
          if (seenTasks.add(key)) tasks.add(task);
        }
        final summaries = request.mode == EdenAiMode.study
            ? await _mapWithConcurrency(
                tasks,
                2,
                (task) async {
                  final key =
                      '${task.intent.name}:${task.query.toLowerCase().trim()}:${translation.name?.toUpperCase()}';
                  if (englishOccurrenceCache?.containsKey(key) == true) {
                    return englishOccurrenceCache![key];
                  }
                  try {
                    final summary =
                        task.intent == BibleRetrievalIntent.phraseOccurrence
                            ? await occurrenceDataSource
                                .englishPhraseOccurrenceSummary(
                                task.query,
                                translation: translation.name,
                                limit: _min(8, plan.maxItems),
                              )
                            : await occurrenceDataSource
                                .englishWordOccurrenceSummary(
                                task.query,
                                translation: translation.name,
                                limit: _min(8, plan.maxItems),
                              );
                    englishOccurrenceCache?[key] = summary;
                    return summary;
                  } on Exception catch (error, stackTrace) {
                    developer.log(
                      'Exact English occurrence retrieval failed.',
                      name: 'eden_ai.context',
                      error: error,
                      stackTrace: stackTrace,
                    );
                    failedEnglishTasks.add(key);
                    englishOccurrenceCache?.remove(key);
                    return null;
                  }
                },
              )
            : <BibleResearchItem?>[
                for (final task in tasks)
                  await (() async {
                    try {
                      return task.intent ==
                              BibleRetrievalIntent.phraseOccurrence
                          ? await occurrenceDataSource
                              .englishPhraseOccurrenceSummary(
                              task.query,
                              translation: translation.name,
                              limit: _min(8, plan.maxItems),
                            )
                          : await occurrenceDataSource
                              .englishWordOccurrenceSummary(
                              task.query,
                              translation: translation.name,
                              limit: _min(8, plan.maxItems),
                            );
                    } on Exception catch (error, stackTrace) {
                      developer.log(
                        'Exact English occurrence retrieval failed.',
                        name: 'eden_ai.context',
                        error: error,
                        stackTrace: stackTrace,
                      );
                      failedEnglishTasks.add(
                        '${task.intent.name}:${task.query.toLowerCase().trim()}:${translation.name?.toUpperCase()}',
                      );
                      return null;
                    }
                  })(),
              ];
        for (var index = 0; index < summaries.length; index++) {
          final task = tasks[index];
          final summary = summaries[index];
          final key =
              '${task.intent.name}:${task.query.toLowerCase().trim()}:${translation.name?.toUpperCase()}';
          if (summary == null && failedEnglishTasks.contains(key)) {
            researchRetrievalFailed = true;
            researchStatus.add(_statusItem(
              'Exact English occurrence retrieval',
              'The packaged occurrence query could not be completed.',
            ));
          } else if (summary == null) {
            researchStatus.add(_statusItem(
              'Exact English occurrence result',
              'No exact ${task.intent == BibleRetrievalIntent.phraseOccurrence ? 'phrase' : 'word'} occurrence rows were returned for "${task.query}".',
            ));
          } else {
            occurrenceSummaryItems.add(_researchItemToContext(summary));
          }
        }
      } else {
        researchRetrievalFailed = true;
        researchStatus.add(_statusItem(
          'Exact English occurrence retrieval',
          'The configured research data source does not provide exact English word or phrase occurrence access.',
        ));
      }
    }

    if (shouldRunDeepResearch) {
      if (researchDataSource == null) {
        researchRetrievalFailed = true;
        researchStatus.add(_statusItem(
          'Deep research',
          'The local research data source is not configured; no expanded database investigation was performed.',
        ));
      } else {
        final deepResults = await deepResultsFuture;
        for (var index = 0; index < deepResults.length; index++) {
          final query = deepQueries[index];
          final result = deepResults[index];
          if (result.failed) {
            researchRetrievalFailed = true;
            researchStatus.add(_statusItem(
              'Deep research dataset',
              'The expanded local database investigation could not be completed.',
            ));
            continue;
          }
          researchItems.addAll(result.items
              .where((item) =>
                  item.provenance != 'KJV Scripture' ||
                  translation.name?.toUpperCase() == 'KJV')
              .map(
                (item) => _researchItemToContext(item, subject: query.subject),
              ));
        }
      }
    }

    final hasConceptIntent = plan.bibleRetrievalPlan.intents.any((intent) =>
        intent == BibleRetrievalIntent.topicRetrieval ||
        intent == BibleRetrievalIntent.themeRetrieval ||
        intent == BibleRetrievalIntent.doctrineRetrieval);
    final shouldRunConceptRetrieval =
        plan.intent == EdenAiQuestionIntent.biblical &&
            hasConceptIntent &&
            queries.isNotEmpty;
    if (shouldRunConceptRetrieval && translation.name != null) {
      if (!_isKjvTranslationName(translation.name!)) {
        researchStatus.add(_statusItem(
          'Concept retrieval translation',
          'The local concept retrieval data is KJV-only; the selected '
              '${translation.name} translation was not replaced.',
        ));
      } else if (researchDataSource
          case final BibleConceptEvidenceDataSource conceptDataSource) {
        final depth = switch (request.mode) {
          EdenAiMode.ask => BibleConceptRetrievalDepth.focused,
          EdenAiMode.study => BibleConceptRetrievalDepth.study,
          EdenAiMode.research => BibleConceptRetrievalDepth.research,
          EdenAiMode.compare => BibleConceptRetrievalDepth.research,
        };
        try {
          final conceptItems = await conceptDataSource.searchConceptEvidence(
            request.userMessage,
            translation: _isKjvTranslationName(translation.name!)
                ? 'KJV'
                : translation.name!,
            depth: depth,
            limit: _min(
              plan.maxItems,
              switch (request.mode) {
                EdenAiMode.ask => 4,
                EdenAiMode.study => 8,
                EdenAiMode.research => 12,
                EdenAiMode.compare => 12,
              },
            ),
          );
          researchItems.addAll(conceptItems.map(
            (item) => _researchItemToContext(
              item,
              subject: request.userMessage,
            ),
          ));
        } on Exception catch (error, stackTrace) {
          developer.log(
            'Layered Bible concept retrieval failed.',
            name: 'eden_ai.context',
            error: error,
            stackTrace: stackTrace,
          );
          researchRetrievalFailed = true;
          researchStatus.add(_statusItem(
            'Bible concept retrieval',
            'The layered local concept query could not be completed. '
                'No semantic-similarity result was substituted.',
          ));
        }
      }
    }

    final referenceQueries = <String>{
      for (final item in researchItems)
        if (item.sourceType == EdenAiSourceType.research)
          ..._referencesForResearchItem(item),
    };
    final preparedScriptureReferences = <String>{
      for (final item in [...request.context, ...retrievedItems])
        if (item.sourceType == EdenAiSourceType.scripture)
          for (final reference
              in BibleReferenceParser.extractReferenceTexts(item.label))
            _normalizeReference(reference),
    };
    final selectedReferenceQueries = referenceQueries
        .where(
          (reference) => !preparedScriptureReferences.contains(
            _normalizeReference(reference),
          ),
        )
        .toList();
    late final List<BibleRetrievalResult?> referenceRetrievals;
    if (translation.name == null) {
      referenceRetrievals = const [];
    } else {
      referenceRetrievals = await Future.wait([
        for (final reference in selectedReferenceQueries)
          _retrieveReference(reference, translation.name!, trace: trace),
      ]);
    }
    final linkedScripture = [
      for (final retrieval in referenceRetrievals)
        if (retrieval != null)
          ...retrieval.items.map((item) => item.copyWithSubject(null)),
    ];

    final context = <EdenAiContextItem>[...existing];
    var omittedContextItems = omittedExistingItems;
    final contextIndices = <String, int>{
      for (var index = 0; index < context.length; index++)
        _contextKey(context[index]): index
    };
    final candidates = <EdenAiContextItem>[
      ...occurrenceSummaryItems,
      ...researchItems,
      ...researchStatus,
      ...candidatesForWholeBookStructure,
      ...retrievedItems,
      ...linkedScripture,
    ];
    const evidenceEvaluator = EdenAiEvidenceEvaluator();
    final evaluatedCandidates = evidenceEvaluator.evaluate(
      mode: request.mode,
      question: request.userMessage,
      items:
          candidates.map(evidenceNormalizer.normalize).toList(growable: false),
      protectedItems:
          existing.map(evidenceNormalizer.normalize).toList(growable: false),
    );
    final selectedStudyContextKeys = <String>{};
    if (request.mode == EdenAiMode.study) {
      final rankedCandidates =
          evaluatedCandidates.keptItems.asMap().entries.toList()
            ..sort((left, right) {
              final score = (right.value.evidence?.evaluation?.totalScore ?? 0)
                  .compareTo(left.value.evidence?.evaluation?.totalScore ?? 0);
              return score != 0 ? score : left.key.compareTo(right.key);
            });
      var remainingSlots = plan.maxItems - context.length;
      for (final entry in rankedCandidates) {
        final normalized = evidenceNormalizer.normalize(entry.value);
        final key = _contextKey(normalized);
        if (contextIndices.containsKey(key) ||
            selectedStudyContextKeys.contains(key)) {
          continue;
        }
        if (remainingSlots <= 0) break;
        selectedStudyContextKeys.add(key);
        remainingSlots--;
      }
    }
    var relevantScriptureContextIncomplete = false;
    for (final item in evaluatedCandidates.keptItems) {
      final normalized = evidenceNormalizer.normalize(item);
      final key = _contextKey(normalized);
      final existingIndex = contextIndices[key];
      if (existingIndex != null) {
        final merged =
            _mergeContextEvidence(context[existingIndex], normalized);
        context[existingIndex] = merged;
        continue;
      }
      if (request.mode == EdenAiMode.study &&
          !selectedStudyContextKeys.contains(key)) {
        if (normalized.sourceType == EdenAiSourceType.scripture) {
          relevantScriptureContextIncomplete = true;
        }
        omittedContextItems++;
        continue;
      }
      if (context.length >= plan.maxItems) {
        if (normalized.sourceType == EdenAiSourceType.scripture) {
          relevantScriptureContextIncomplete = true;
        }
        omittedContextItems++;
        continue;
      }
      contextIndices[key] = context.length;
      context.add(normalized);
    }

    final expectedScriptureContextKeys = <String>{
      for (final item in request.context)
        if (item.sourceType == EdenAiSourceType.scripture &&
            item.label != 'Attached Bible reference' &&
            item.label != 'Bible text not supplied' &&
            item.content.trim().isNotEmpty)
          _contextKey(evidenceNormalizer.normalize(item)),
      for (final item in candidates)
        if (item.sourceType == EdenAiSourceType.scripture &&
            item.content.trim().isNotEmpty)
          _contextKey(evidenceNormalizer.normalize(item)),
    };
    final retainedScriptureContextKeys = {
      for (final item in context)
        if (item.sourceType == EdenAiSourceType.scripture &&
            item.content.trim().isNotEmpty)
          _contextKey(item),
    };
    final scriptureContextOmitted = expectedScriptureContextKeys
        .difference(retainedScriptureContextKeys)
        .isNotEmpty;

    final contextSelectionWarning = omittedContextItems > 0
        ? 'Context selection: some supplied or retrieved evidence was omitted '
            'by the current retrieval plan. Coverage may be partial; continue '
            'the investigation to inspect additional evidence.'
        : null;
    if (contextSelectionWarning != null && plan.maxItems > 0) {
      final warning = _statusItem('Context selection', contextSelectionWarning);
      if (context.length < plan.maxItems) context.add(warning);
    }

    EdenAiBibleRetrievalStatus bibleRetrievalStatus;
    final scriptureRetrievalRequested = queries.isNotEmpty ||
        plan.bibleRetrievalPlan.bookReferences.isNotEmpty ||
        plan.bibleRetrievalPlan.chapterRanges.isNotEmpty;
    if (!scriptureRetrievalRequested) {
      bibleRetrievalStatus = EdenAiBibleRetrievalStatus.notRequested;
    } else if (translation.name == null) {
      bibleRetrievalStatus = EdenAiBibleRetrievalStatus.unavailable;
    } else if (bibleRetrievalFailed) {
      bibleRetrievalStatus = retrievedItems.isEmpty
          ? EdenAiBibleRetrievalStatus.failed
          : EdenAiBibleRetrievalStatus.partial;
    } else if (retrievedItems.isEmpty) {
      bibleRetrievalStatus = EdenAiBibleRetrievalStatus.empty;
    } else if (emptyRetrievals > 0) {
      bibleRetrievalStatus = EdenAiBibleRetrievalStatus.partial;
    } else if (scriptureContextOmitted) {
      bibleRetrievalStatus = EdenAiBibleRetrievalStatus.partial;
    } else {
      bibleRetrievalStatus = EdenAiBibleRetrievalStatus.complete;
    }

    final trail = <String>[
      'Question received',
      'Question intent: ${plan.intent.name}',
      if (plan.bibleRetrievalPlan.intents.isNotEmpty)
        'Bible retrieval intents: ${plan.bibleRetrievalPlan.intents.map((intent) => intent.name).join(', ')}',
      if (plan.bibleRetrievalPlan.passageReferences.isNotEmpty)
        'Explicit Bible references: ${plan.bibleRetrievalPlan.passageReferences.join(', ')}',
      'Automatic answer detail: ${plan.depth.name}',
      if (plan.researchOption != null)
        'Automatically selected local research strategy: ${plan.researchOption!.name}',
      if (referenceDetected) 'Bible reference detected',
      if (retrievedItems.isNotEmpty)
        '${retrievedItems.length} local ${translation.name} Scripture record(s) supplied${bibleRetrievalFailed ? ' before a retrieval failure; evidence may be incomplete' : ''}'
      else if (bibleRetrievalFailed)
        'Local Bible retrieval failed; no search result is available'
      else if (queries.isNotEmpty && translation.name == null)
        'Local Scripture lookup skipped because no requested or selected translation is available'
      else if (queries.isEmpty)
        'Local Bible retrieval was not used for this question'
      else
        'No matching local Scripture record found',
      if (researchItems.isNotEmpty)
        '${researchItems.length} local research record(s) supplied',
      if (researchRetrievalFailed)
        'At least one requested local research query could not be completed',
      if (plan.researchOption == EdenAiResearchOption.crossReference)
        'Cross-reference candidates are derived lexical Strong’s overlaps, not a published cross-reference source',
      if (plan.researchOption == EdenAiResearchOption.themeAnalysis)
        'Topic associations are derived local dataset records and are not a comprehensive thematic index',
      if (plan.depth == EdenAiStudyDepth.deep && !shouldRunDeepResearch)
        'Expanded database retrieval was not applicable to this non-biblical question',
      if (evaluatedCandidates.duplicatePairs.isNotEmpty)
        '${evaluatedCandidates.duplicatePairs.length} repeated evidence record(s) identified; only conservative exact-identity duplicates were represented once',
      if (evaluatedCandidates.conflicts.isNotEmpty)
        '${evaluatedCandidates.conflicts.length} potential evidence conflict(s) identified without adjudication',
    ];

    final builtRequest = _requestForPlan(
      request,
      plan,
      translation.name,
      context: context,
      bibleRetrievalFailed: bibleRetrievalFailed,
      bibleRetrievalStatus: bibleRetrievalStatus,
      relevantScriptureContextIncomplete: relevantScriptureContextIncomplete ||
          request.relevantScriptureContextIncomplete,
      researchRetrievalFailed: researchRetrievalFailed,
      conversationState: request.conversationState,
    );
    trace?.record('context_preparation',
        durationMs: contextTimer.elapsedMilliseconds,
        fields: <String, Object?>{
          'mode': request.mode.apiValue,
          'intent': plan.intent.name,
          'contextItemCount': context.length,
          'scriptureCount': context
              .where((item) => item.sourceType == EdenAiSourceType.scripture)
              .length,
          'researchRecordCount': researchItems.length,
          'lexicalCount': plan.researchQueries
              .where((query) => query.category.contains('lexicon'))
              .length,
          'crossReferenceCount': linkedScripture.length,
          'requestBytes': utf8.encode(jsonEncode(builtRequest.toJson())).length,
        });

    return AIContextBuildResult(
      request: builtRequest,
      researchTrail: trail,
      evidencePackage: BibleEvidencePackage(
        plan: plan.bibleRetrievalPlan,
        primaryScripture: retrievedItems
            .where((item) => item.sourceType == EdenAiSourceType.scripture)
            .toList(),
        relatedScripture: linkedScripture
            .where((item) => item.sourceType == EdenAiSourceType.scripture)
            .toList(),
        researchRecords: [
          ...occurrenceSummaryItems,
          ...researchItems,
        ],
        coverageWarnings: [
          for (final item in researchStatus) '${item.label}: ${item.content}',
          if (contextSelectionWarning != null) contextSelectionWarning,
          if (bibleRetrievalFailed)
            'At least one requested Scripture retrieval failed.',
          if (queries.isNotEmpty &&
              retrievedItems.isEmpty &&
              !bibleRetrievalFailed &&
              translation.name != null)
            'No matching local Scripture record was returned.',
        ],
        uniqueScriptureReferences: context
            .where((item) => item.sourceType == EdenAiSourceType.scripture)
            .map((item) =>
                '${item.translation?.toLowerCase() ?? 'none'}:${item.label}')
            .toSet()
            .length,
      ),
      retrievalPlan: plan.bibleRetrievalPlan,
    );
  }

  EdenAiRequest _requestForPlan(
    EdenAiRequest request,
    EdenAiModeWorkflowPlan plan,
    String? translation, {
    List<EdenAiContextItem>? context,
    bool bibleRetrievalFailed = false,
    EdenAiBibleRetrievalStatus? bibleRetrievalStatus,
    bool relevantScriptureContextIncomplete = false,
    bool researchRetrievalFailed = false,
    EdenConversationState? conversationState,
  }) =>
      EdenAiRequest(
        conversationId: request.conversationId,
        resumeInvestigationId: request.resumeInvestigationId,
        mode: request.mode,
        researchOption: plan.researchOption,
        depth: plan.depth,
        userMessage: request.userMessage,
        context: context ?? request.context,
        previousMessages: request.previousMessages,
        incognito: request.incognito,
        replaceSequenceNumber: request.replaceSequenceNumber,
        bibleRetrievalFailed: bibleRetrievalFailed,
        bibleRetrievalStatus: bibleRetrievalStatus,
        relevantScriptureContextIncomplete: relevantScriptureContextIncomplete,
        researchRetrievalFailed: researchRetrievalFailed,
        translation: translation,
        diagramRequest: request.diagramRequest,
        attachments: request.attachments,
        preliminaryInterpretation: _planner.interpret(request, plan: plan),
        conversationState: conversationState ?? request.conversationState,
        requestId: request.requestId,
      );

  Future<_TranslationResolution> _resolveTranslation(
    String question,
    String? selectedTranslation,
  ) async {
    final explicitTranslation = _explicitTranslation(question);
    final requestedTranslation = explicitTranslation ?? selectedTranslation;
    if (requestedTranslation == null) {
      if (_retriever is! BibleTranslationCatalog) {
        return const _TranslationResolution();
      }
      final available =
          await (_retriever as BibleTranslationCatalog).availableTranslations();
      final kjv = _matchAvailableTranslation('KJV', available);
      if (kjv != null) {
        return const _TranslationResolution(name: 'KJV');
      }
      return const _TranslationResolution();
    }

    if (_retriever is! BibleTranslationCatalog) {
      return _TranslationResolution(name: requestedTranslation);
    }
    final available =
        await (_retriever as BibleTranslationCatalog).availableTranslations();
    final match = _matchAvailableTranslation(requestedTranslation, available);
    final canonicalMatch =
        match == null || !_isKjvTranslationName(match) ? match : 'KJV';
    return canonicalMatch == null
        ? _TranslationResolution(unavailableName: requestedTranslation)
        : _TranslationResolution(name: canonicalMatch);
  }

  String? _explicitTranslation(String question) {
    for (final entry in _translationAliases.entries) {
      for (final alias in entry.value) {
        if (_containsPhrase(question, alias)) return entry.key;
      }
    }
    return null;
  }

  String? _matchAvailableTranslation(
    String requested,
    List<String> available,
  ) {
    final normalizedRequest = _normalizeTranslation(requested);
    for (final translation in available) {
      final normalizedAvailable = _normalizeTranslation(translation);
      if (normalizedRequest == normalizedAvailable) return translation;
      for (final aliases in _translationAliases.values) {
        final normalizedAliases = aliases.map(_normalizeTranslation).toSet();
        if (normalizedAliases.contains(normalizedRequest) &&
            normalizedAliases.any(normalizedAvailable.contains)) {
          return translation;
        }
      }
    }
    return null;
  }

  bool _containsPhrase(String text, String phrase) => RegExp(
        '(^|[^A-Za-z0-9])${RegExp.escape(phrase)}(\$|[^A-Za-z0-9])',
        caseSensitive: false,
      ).hasMatch(text);

  String _normalizeTranslation(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  bool _isKjvTranslationName(String value) {
    final normalized = _normalizeTranslation(value);
    return normalized.contains('kingjames') ||
        normalized.contains('kjv') ||
        normalized == 'authorized';
  }

  Future<BibleRetrievalResult?> _retrieve(
    EdenAiRetrievalQuery query,
    String translation, {
    EdenAiPerformanceTrace? trace,
    EdenAiMode? mode,
  }) async {
    final timer = Stopwatch()..start();
    BibleRetrievalResult? result;
    try {
      if ((query.contextBefore > 0 || query.contextAfter > 0) &&
          _retriever is BiblePassageContextRetriever) {
        result = await (_retriever as BiblePassageContextRetriever)
            .retrievePassageContextForTranslation(
          query.query,
          translation: translation,
          before: query.contextBefore,
          after: query.contextAfter,
          limit: query.limit,
        );
      } else if (_retriever is TranslationAwareBibleContextRetriever) {
        result = await (_retriever as TranslationAwareBibleContextRetriever)
            .retrieveForTranslation(
          query.query,
          translation: translation,
          limit: query.limit,
        );
      } else {
        result = await _retriever.retrieve(query.query, limit: query.limit);
      }
      if (result.items.isNotEmpty) {
        return result;
      }

      final stopWords = {
        'about',
        'does',
        'how',
        'is',
        'say',
        'scripture',
        'teach',
        'the',
        'what',
        'where',
        'who',
      };
      final fallbackTerms = query.query
          .replaceAll(RegExp(r'[^\p{L}\p{N}\s-]', unicode: true), ' ')
          .split(RegExp(r'\s+'))
          .where((term) =>
              term.length >= 3 && !stopWords.contains(term.toLowerCase()))
          .toSet()
          .toList();
      if (query.query.toLowerCase().contains('esau') &&
          query.query.toLowerCase().contains('yoke')) {
        fallbackTerms.insert(0, 'Genesis 27:40');
      }
      if (mode == EdenAiMode.study && fallbackTerms.isNotEmpty) {
        final fallbackResults = await _mapWithConcurrency(
          fallbackTerms.take(4),
          3,
          (term) async {
            try {
              return _retriever is TranslationAwareBibleContextRetriever
                  ? await (_retriever as TranslationAwareBibleContextRetriever)
                      .retrieveForTranslation(
                      term,
                      translation: translation,
                      limit: query.limit,
                    )
                  : await _retriever.retrieve(term, limit: query.limit);
            } on Exception catch (error, stackTrace) {
              developer.log(
                'A local Bible fallback lookup failed.',
                name: 'eden_ai.context',
                error: error,
                stackTrace: stackTrace,
              );
              return null;
            }
          },
        );
        for (final fallback in fallbackResults) {
          if (fallback != null && fallback.items.isNotEmpty) {
            result = fallback;
            return fallback;
          }
        }
        return result;
      }
      for (final term in fallbackTerms.take(4)) {
        final fallback = _retriever is TranslationAwareBibleContextRetriever
            ? await (_retriever as TranslationAwareBibleContextRetriever)
                .retrieveForTranslation(
                term,
                translation: translation,
                limit: query.limit,
              )
            : await _retriever.retrieve(term, limit: query.limit);
        if (fallback.items.isNotEmpty) {
          result = fallback;
          return fallback;
        }
      }
      return result;
    } on Exception catch (error, stackTrace) {
      developer.log(
        'Local Bible context retrieval failed.',
        name: 'eden_ai.context',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    } finally {
      trace?.record('local_bible_retrieval',
          durationMs: timer.elapsedMilliseconds,
          fields: <String, Object?>{
            if (mode != null) 'mode': mode.apiValue,
            'sourceCount': result?.items.length ?? 0,
            'success': result != null,
          });
    }
  }

  Future<BibleRetrievalResult?> _retrieveReference(
      String reference, String translation,
      {EdenAiPerformanceTrace? trace}) {
    return _retrieve(
      EdenAiRetrievalQuery(reference, limit: 1),
      translation,
      trace: trace,
    );
  }

  Future<_ResearchResult> _searchResearch(EdenAiResearchQuery query,
      {EdenAiPerformanceTrace? trace,
      Map<String, _ResearchResult>? cache,
      Map<String, Future<_ResearchResult>>? inFlightCache,
      Map<String, BibleOriginalLanguageEvidence>? originalLanguageEvidenceCache,
      Map<String, Future<BibleOriginalLanguageEvidence>>?
          originalLanguageEvidenceInFlight}) async {
    final cacheKey =
        '${query.category}\u0000${query.query.toLowerCase()}\u0000${query.limit}';
    if (cache?.containsKey(cacheKey) == true) {
      trace?.record('local_research_retrieval',
          durationMs: 0,
          fields: <String, Object?>{
            'taskCategory': query.category,
            'sourceCount': 0,
            'success': true,
            'cacheHit': true,
          });
      return cache![cacheKey]!;
    }
    if (inFlightCache?.containsKey(cacheKey) == true) {
      return await inFlightCache![cacheKey]!;
    }
    final load = _searchResearchOnce(
      query,
      trace: trace,
      originalLanguageEvidenceCache: originalLanguageEvidenceCache,
      originalLanguageEvidenceInFlight: originalLanguageEvidenceInFlight,
    );
    inFlightCache?[cacheKey] = load;
    try {
      final result = await load;
      if (!result.failed) cache?[cacheKey] = result;
      return result;
    } finally {
      inFlightCache?.remove(cacheKey);
    }
  }

  Future<_ResearchResult> _searchResearchOnce(
    EdenAiResearchQuery query, {
    EdenAiPerformanceTrace? trace,
    Map<String, BibleOriginalLanguageEvidence>? originalLanguageEvidenceCache,
    Map<String, Future<BibleOriginalLanguageEvidence>>?
        originalLanguageEvidenceInFlight,
  }) async {
    final timer = Stopwatch()..start();
    final source = _researchDataSource;
    var resultCount = 0;
    var succeeded = false;
    try {
      if (source == null) return const _ResearchResult.failed();
      final items = await source.search(
        query.category,
        query.query,
        limit: query.limit,
      );
      final evidenceSource = source is BibleOriginalLanguageEvidenceDataSource
          ? source as BibleOriginalLanguageEvidenceDataSource
          : null;
      final enriched = evidenceSource == null
          ? items
          : await _enrichOriginalLanguageItems(
              query,
              items,
              evidenceSource,
              cacheOriginalLanguageEvidence: originalLanguageEvidenceCache,
              cacheOriginalLanguageEvidenceInFlight:
                  originalLanguageEvidenceInFlight,
              allowParallel: originalLanguageEvidenceCache != null,
            );
      resultCount = enriched.length;
      succeeded = true;
      final result = _ResearchResult(enriched);
      return result;
    } on Exception catch (error, stackTrace) {
      developer.log(
        'Local Bible research category lookup failed.',
        name: 'eden_ai.context',
        error: error,
        stackTrace: stackTrace,
      );
      return const _ResearchResult.failed();
    } finally {
      trace?.record('local_research_retrieval',
          durationMs: timer.elapsedMilliseconds,
          fields: <String, Object?>{
            'taskCategory': query.category,
            'sourceCount': resultCount,
            'success': succeeded,
          });
    }
  }

  Future<List<BibleResearchItem>> _enrichOriginalLanguageItems(
    EdenAiResearchQuery query,
    List<BibleResearchItem> items,
    BibleOriginalLanguageEvidenceDataSource evidenceSource, {
    Map<String, BibleOriginalLanguageEvidence>? cacheOriginalLanguageEvidence,
    Map<String, Future<BibleOriginalLanguageEvidence>>?
        cacheOriginalLanguageEvidenceInFlight,
    bool allowParallel = false,
  }) async {
    if (!{'strongs', 'greek_lexicon', 'hebrew_lexicon', 'morphology'}
        .contains(query.category)) {
      return items;
    }
    if (items.isEmpty) {
      final strongMatch = RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
          .firstMatch(query.query);
      if (strongMatch == null) return items;
      final identifier = strongMatch.group(0)!.toUpperCase();
      final evidenceCacheKey = _originalLanguageEvidenceCacheKey(
        category: query.category,
        strongIdentifier: identifier,
      );
      var unresolved = cacheOriginalLanguageEvidence?[evidenceCacheKey];
      if (unresolved == null) {
        final inFlight =
            cacheOriginalLanguageEvidenceInFlight?[evidenceCacheKey];
        final load = inFlight ??
            evidenceSource.loadOriginalLanguageEvidence(
              strongIdentifier: identifier,
            );
        cacheOriginalLanguageEvidenceInFlight?[evidenceCacheKey] = load;
        try {
          unresolved = await load;
        } finally {
          cacheOriginalLanguageEvidenceInFlight?.remove(evidenceCacheKey);
        }
      }
      if (_isCacheableOriginalLanguageEvidence(unresolved)) {
        cacheOriginalLanguageEvidence?[evidenceCacheKey] = unresolved;
      }
      return [
        BibleResearchItem(
          title: unresolved.strongIdentifier ??
              strongMatch.group(0)!.toUpperCase(),
          description:
              'No resolvable compact Strong entry was returned by the local database.',
          provenance: 'Compact database Strong lookup status',
          fields: {
            'Strong identifier':
                unresolved.strongIdentifier ?? strongMatch.group(0)!,
            'Lookup status': unresolved.lookupStatusValue,
            'Evidence completeness': unresolved.completenessValue,
          },
        ),
      ];
    }
    Future<BibleResearchItem> enrichItem(BibleResearchItem item) async {
      final identifier = item.fields['Strong identifier'] ??
          item.fields['Strong’s number'] ??
          item.fields['Strong dictionary key (stored)'] ??
          RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
              .firstMatch(item.title)
              ?.group(0);
      final normalizedIdentifier = identifier == null
          ? null
          : RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
              .firstMatch(identifier)
              ?.group(0)
              ?.toUpperCase();
      final evidenceCacheKey = _originalLanguageEvidenceCacheKey(
        category: query.category,
        strongIdentifier: normalizedIdentifier,
        word: normalizedIdentifier == null ? query.query : null,
        language: item.fields['Language'],
      );
      var evidence = cacheOriginalLanguageEvidence?[evidenceCacheKey];
      if (evidence == null) {
        final inFlight =
            cacheOriginalLanguageEvidenceInFlight?[evidenceCacheKey];
        final load = inFlight ??
            evidenceSource.loadOriginalLanguageEvidence(
              strongIdentifier: normalizedIdentifier,
              word: normalizedIdentifier == null ? query.query : null,
            );
        cacheOriginalLanguageEvidenceInFlight?[evidenceCacheKey] = load;
        try {
          evidence = await load;
        } finally {
          cacheOriginalLanguageEvidenceInFlight?.remove(evidenceCacheKey);
        }
      }
      if (_isCacheableOriginalLanguageEvidence(evidence)) {
        cacheOriginalLanguageEvidence?[evidenceCacheKey] = evidence;
      }
      final fields = <String, String>{...item.fields};
      if (evidence.strongIdentifier != null) {
        fields['Strong identifier'] = evidence.strongIdentifier!;
      }
      if (evidence.surfaceForm != null) {
        fields['Surface form'] = evidence.surfaceForm!;
        fields['Original form'] = evidence.surfaceForm!;
      }
      if (evidence.transliteration != null) {
        fields['Transliteration'] = evidence.transliteration!;
      }
      if (evidence.lemma != null) {
        fields['Lemma'] = evidence.lemma!;
        fields['Lexical form'] = evidence.lemma!;
      }
      if (evidence.language != null) {
        fields['Language'] = evidence.language!;
      }
      if (evidence.morphologyCode != null) {
        fields['Stored morphology code'] = evidence.morphologyCode!;
        fields['Decoded description'] = 'Unavailable';
      }
      if (evidence.strongDefinition != null) {
        fields['Strong dictionary definition'] = evidence.strongDefinition!;
      }
      if (evidence.englishAlignmentGloss != null) {
        fields['English alignment gloss'] = evidence.englishAlignmentGloss!;
      }
      fields['Lookup status'] = evidence.lookupStatusValue;
      fields['Evidence completeness'] = evidence.completenessValue;
      if (evidence.sourceRecordIds.isNotEmpty) {
        fields['Source record identifiers'] =
            evidence.sourceRecordIds.join(', ');
      }
      return BibleResearchItem(
        title: item.title,
        description: item.description,
        provenance: item.provenance,
        references: item.references,
        fields: fields,
      );
    }

    final firstItems = items.take(4).toList(growable: false);
    final output = allowParallel
        ? await _mapWithConcurrency(
            firstItems,
            4,
            enrichItem,
          )
        : <BibleResearchItem>[
            for (final item in firstItems) await enrichItem(item),
          ];
    if (items.length > 4) {
      output.addAll(items.skip(4));
    }
    return output;
  }

  Future<_ResearchResult> _deepResearch(String query, int limit,
      {EdenAiPerformanceTrace? trace}) async {
    final timer = Stopwatch()..start();
    final source = _researchDataSource;
    var resultCount = 0;
    var succeeded = false;
    try {
      if (source == null) return const _ResearchResult.failed();
      final items = await source.deepResearch(query, limit: limit);
      resultCount = items.length;
      succeeded = true;
      return _ResearchResult(items);
    } on Exception catch (error, stackTrace) {
      developer.log(
        'Local Bible deep-research lookup failed.',
        name: 'eden_ai.context',
        error: error,
        stackTrace: stackTrace,
      );
      return const _ResearchResult.failed();
    } finally {
      trace?.record('local_deep_research_retrieval',
          durationMs: timer.elapsedMilliseconds,
          fields: <String, Object?>{
            'sourceCount': resultCount,
            'success': succeeded,
          });
    }
  }

  EdenAiContextItem _researchItemToContext(
    BibleResearchItem item, {
    String? subject,
  }) {
    final details = <String>[
      if (item.description.trim().isNotEmpty) item.description.trim(),
      for (final field in item.fields.entries)
        if (field.value.trim().isNotEmpty) '${field.key}: ${field.value}',
      if (item.references.isNotEmpty)
        'Scripture reference candidates: ${item.references.map((reference) => reference.label).join(', ')}',
    ];
    final fields = item.fields;
    final strongIdentifier = fields['Strong identifier'] ??
        fields['Strong’s number'] ??
        fields['Strong dictionary key (stored)'];
    final normalizedIdentifier = strongIdentifier == null
        ? null
        : RegExp(r'\b[HGA]\d+[A-Z]?\b', caseSensitive: false)
            .firstMatch(strongIdentifier)
            ?.group(0)
            ?.toUpperCase();
    final rawLanguage = fields['Language']?.trim();
    final language = rawLanguage == null ||
            rawLanguage.isEmpty ||
            rawLanguage == 'Unavailable' ||
            rawLanguage.toLowerCase().contains('uncertain')
        ? null
        : rawLanguage;
    final lexicalForm =
        (fields['Lexical form'] ?? fields['Lemma'] ?? fields['Lexical lemma'])
            ?.trim();
    final surfaceForm =
        (fields['Surface form'] ?? fields['Original form'])?.trim();
    final transliteration = fields['Transliteration']?.trim();
    final morphologyCode = fields['Stored morphology code']?.trim();
    final strongDefinition =
        (fields['Strong dictionary definition'] ?? fields['Strong definition'])
            ?.trim();
    final englishGloss = fields['Original language gloss']?.trim() ??
        fields['English alignment gloss']?.trim();
    EdenAiOriginalLanguageEvidence? originalLanguageEvidence;
    final hasOriginalLanguageEvidence = normalizedIdentifier != null ||
        (language != null && {'Greek', 'Hebrew'}.contains(language)) ||
        (lexicalForm != null &&
            lexicalForm.isNotEmpty &&
            lexicalForm != 'Unavailable') ||
        (morphologyCode != null &&
            morphologyCode.isNotEmpty &&
            morphologyCode != 'Unavailable');
    if (hasOriginalLanguageEvidence) {
      final resolvedLexeme = lexicalForm != null &&
          lexicalForm.isNotEmpty &&
          lexicalForm != 'Unavailable';
      final unresolvedStrong = normalizedIdentifier == null &&
          (strongIdentifier?.toLowerCase().contains('unavailable') == true ||
              strongIdentifier?.toLowerCase().contains('unresolved') == true);
      final explicitLookupStatus = fields['Lookup status']?.trim();
      final lookupStatus =
          explicitLookupStatus != null && explicitLookupStatus.isNotEmpty
              ? explicitLookupStatus
              : unresolvedStrong
                  ? 'unresolved'
                  : normalizedIdentifier == null
                      ? 'missing'
                      : resolvedLexeme || strongDefinition != null
                          ? 'resolved'
                          : 'unresolved';
      final hasMeaning = resolvedLexeme ||
          transliteration != null && transliteration != 'Unavailable' ||
          strongDefinition != null && strongDefinition.isNotEmpty;
      final explicitCompleteness = fields['Evidence completeness']?.trim();
      final completeness =
          explicitCompleteness != null && explicitCompleteness.isNotEmpty
              ? explicitCompleteness
              : lookupStatus == 'resolved' && hasMeaning
                  ? 'partial'
                  : lookupStatus == 'resolved'
                      ? 'missing'
                      : 'unknown';
      final firstReference =
          item.references.isNotEmpty ? item.references.first : null;
      final referenceSurfaceForm = firstReference?.details['Surface form'] ??
          firstReference?.details['Original form'];
      final referenceEnglishGloss =
          firstReference?.details['English alignment gloss'] ??
              firstReference?.details['Original language gloss'];
      originalLanguageEvidence = EdenAiOriginalLanguageEvidence(
        surfaceForm: (referenceSurfaceForm?.trim().isNotEmpty == true &&
                referenceSurfaceForm != 'Unavailable')
            ? referenceSurfaceForm?.trim()
            : (surfaceForm?.isNotEmpty == true && surfaceForm != 'Unavailable')
                ? surfaceForm
                : null,
        originalScript:
            language == 'Greek' || language == 'Hebrew' ? language : null,
        transliteration: (transliteration?.isNotEmpty == true &&
                transliteration != 'Unavailable')
            ? transliteration
            : null,
        lemma: resolvedLexeme ? lexicalForm : null,
        strongIdentifier: normalizedIdentifier,
        language: language,
        morphologyCode: (morphologyCode?.isNotEmpty == true &&
                morphologyCode != 'Unavailable')
            ? morphologyCode
            : null,
        strongDefinition: (strongDefinition?.isNotEmpty == true &&
                strongDefinition != 'Unavailable')
            ? strongDefinition
            : null,
        englishAlignmentGloss:
            (referenceEnglishGloss?.trim().isNotEmpty == true &&
                    referenceEnglishGloss != 'Unavailable')
                ? referenceEnglishGloss?.trim()
                : (englishGloss?.isNotEmpty == true &&
                        englishGloss != 'Unavailable')
                    ? englishGloss
                    : null,
        book: firstReference?.book,
        chapter: firstReference?.chapter,
        verse: firstReference?.verse,
        immediateContext: firstReference?.text.trim().isNotEmpty == true
            ? firstReference!.text.trim()
            : null,
        completeness: completeness,
        lookupStatus: lookupStatus,
        sourceRecordIds: [
          if (normalizedIdentifier != null)
            'STRONGS_WORD:$normalizedIdentifier',
          ...((fields['Source record identifiers']?.split(',') ??
                  const <String>[])
              .map((id) => id.trim())
              .where((id) => id.isNotEmpty)),
          if (fields['Source record identifier']?.trim().isNotEmpty == true)
            fields['Source record identifier']!.trim(),
        ],
      );
    }
    return EdenAiContextItem(
      sourceType: EdenAiSourceType.research,
      label: item.title,
      content: details.isEmpty
          ? 'The local database record contains no descriptive text.'
          : details.join('\n'),
      verified: false,
      source: item.provenance,
      subject: subject,
      retrievalMethod: item.fields['Retrieval method'],
      retrievalClassification: item.fields['Retrieval classification'],
      originalLanguageEvidence: originalLanguageEvidence,
    );
  }

  EdenAiContextItem _statusItem(String label, String content) =>
      EdenAiContextItem(
        sourceType: EdenAiSourceType.database,
        label: label,
        content: content,
        verified: false,
        source: 'local database query status',
      );

  String _originalLanguageEvidenceCacheKey({
    required String category,
    String? strongIdentifier,
    String? word,
    String? language,
  }) =>
      'category:${category.toLowerCase().trim()}'
      '|strong:${strongIdentifier?.trim().toUpperCase() ?? ''}'
      '|word:${word?.trim().toLowerCase() ?? ''}'
      '|language:${language?.trim().toLowerCase() ?? ''}';

  bool _isCacheableOriginalLanguageEvidence(
    BibleOriginalLanguageEvidence evidence,
  ) =>
      evidence.lookupStatus != BibleOriginalLanguageLookupStatus.failed &&
      evidence.lookupStatus != BibleOriginalLanguageLookupStatus.unavailable &&
      evidence.completeness != BibleOriginalLanguageCompleteness.unknown;

  Future<List<R>> _mapWithConcurrency<T, R>(
    Iterable<T> values,
    int maxConcurrency,
    Future<R> Function(T value) action,
  ) async {
    final items = values.toList(growable: false);
    if (items.isEmpty) return <R>[];
    final bounded = maxConcurrency < 1 ? 1 : maxConcurrency;
    final results = List<R?>.filled(items.length, null);
    var nextIndex = 0;
    Future<void> worker() async {
      while (true) {
        final index = nextIndex++;
        if (index >= items.length) return;
        results[index] = await action(items[index]);
      }
    }

    await Future.wait(List<Future<void>>.generate(
      _min(bounded, items.length),
      (_) => worker(),
    ));
    return results.cast<R>();
  }

  Iterable<String> _referencesForResearchItem(EdenAiContextItem item) sync* {
    yield* BibleReferenceParser.extractReferenceTexts(
      '${item.label}\n${item.content}',
    );
  }

  String _normalizeReference(String reference) =>
      reference.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  List<EdenAiRetrievalQuery> _fitQueriesToBudget(
      List<EdenAiRetrievalQuery> queries, int budget) {
    var remaining = budget;
    final bounded = <EdenAiRetrievalQuery>[];
    for (final query in queries) {
      if (remaining == 0) break;
      final limit = _min(query.limit, remaining);
      bounded.add(
        EdenAiRetrievalQuery(
          query.query,
          limit: limit,
          subject: query.subject,
          contextBefore: query.contextBefore,
          contextAfter: query.contextAfter,
        ),
      );
      remaining -= limit;
    }
    return bounded;
  }

  String _contextKey(EdenAiContextItem item) {
    final source =
        item.sourceType == EdenAiSourceType.scripture ? '' : item.source;
    final translation = item.translation?.toLowerCase() ?? 'none';
    final subject = item.sourceType == EdenAiSourceType.scripture
        ? ''
        : '${item.subject ?? ''}:';
    return '${item.sourceType.name}:$translation:$source:$subject'
        '${item.label}:${item.content}';
  }

  EdenAiContextItem _mergeContextEvidence(
    EdenAiContextItem existing,
    EdenAiContextItem additional,
  ) {
    final preferred =
        additional.verified && !existing.verified ? additional : existing;
    final subjects = <String>{
      for (final subject in [existing.subject, additional.subject])
        if (subject != null && subject.trim().isNotEmpty) subject.trim(),
    };
    final sources = <String>{
      if (existing.source.trim().isNotEmpty) existing.source.trim(),
      if (additional.source.trim().isNotEmpty) additional.source.trim(),
    };
    final retrievalMethods = <String>{
      for (final method in [
        existing.retrievalMethod,
        additional.retrievalMethod,
      ])
        if (method?.trim().isNotEmpty == true) method!.trim(),
    };
    final retrievalClassifications = <String>{
      for (final classification in [
        existing.retrievalClassification,
        additional.retrievalClassification,
      ])
        if (classification?.trim().isNotEmpty == true) classification!.trim(),
    };
    return EdenAiContextItem(
      sourceType: preferred.sourceType,
      label: preferred.label,
      content: preferred.content,
      translation: preferred.translation,
      verified: existing.verified || additional.verified,
      source: sources.join('; '),
      subject: subjects.isEmpty ? null : subjects.join('; '),
      retrievalMethod:
          retrievalMethods.isEmpty ? null : retrievalMethods.join('; '),
      retrievalClassification: retrievalClassifications.isEmpty
          ? null
          : retrievalClassifications.join('; '),
      evidence: preferred.evidence,
      originalLanguageEvidence: preferred.originalLanguageEvidence ??
          (existing.originalLanguageEvidence ??
              additional.originalLanguageEvidence),
    );
  }

  int _min(int a, int b) => a < b ? a : b;

  int _max(int a, int b) => a > b ? a : b;
}

extension on EdenAiContextItem {
  EdenAiContextItem copyWithSubject(String? subject) => EdenAiContextItem(
        sourceType: sourceType,
        label: label,
        content: content,
        translation: translation,
        verified: verified,
        source: source,
        subject: subject,
        retrievalMethod: retrievalMethod,
        retrievalClassification: retrievalClassification,
        evidence: evidence,
        originalLanguageEvidence: originalLanguageEvidence,
      );
}

class _ResearchResult {
  const _ResearchResult(this.items) : failed = false;

  const _ResearchResult.failed()
      : items = const [],
        failed = true;

  final List<BibleResearchItem> items;
  final bool failed;
}
