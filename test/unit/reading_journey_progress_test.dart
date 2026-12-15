import 'package:eden_bible/features/reading_plans/domain/reading_journey_progress.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('journey progress deduplicates history and counts reading ahead once',
      () {
    final journey = _journey();
    final progress = ReadingJourneyProgress.fromRecords(
      journey: journey,
      openings: [
        _opening(journey, 2, DateTime(2025, 1, 1, 8)),
        _opening(journey, 2, DateTime(2025, 1, 1, 9)),
        _opening(_journey(id: 'another-journey'), 1, DateTime(2025, 1, 1)),
      ],
      completions: [
        _completion(journey, 1, DateTime(2025, 1, 1, 10)),
        _completion(journey, 1, DateTime(2025, 1, 1, 11)),
        _completion(journey, 3, DateTime(2025, 1, 1, 12)),
        _completion(journey, 9, DateTime(2025, 1, 1, 13)),
        _completion(_journey(id: 'another-journey'), 2, DateTime(2025, 1, 1)),
      ],
    );

    expect(progress.days, hasLength(2));
    expect(progress.days.first.totalChapterCount, 2);
    expect(progress.days.first.completedChapterCount, 1);
    expect(progress.days.first.openedIncompleteChapterCount, 1);
    expect(progress.days.first.remainingChapterCount, 0);
    expect(progress.days.last.completedChapterCount, 1);
    expect(progress.totalAssignedChapterCount, 3);
    expect(progress.completedChapterCount, 2);
    expect(progress.openedIncompleteChapterCount, 1);
    expect(progress.remainingChapterCount, 0);
    expect(progress.completionFraction, closeTo(2 / 3, 0.0001));

    final genesis = progress.books.single;
    expect(genesis.totalChapterCount, 3);
    expect(genesis.assignedChapterCount, 3);
    expect(genesis.completedChapterCount, 2);
    expect(genesis.openedIncompleteChapterCount, 1);
    expect(genesis.remainingChapterCount, 0);
  });

  test('date lookup uses the scheduled calendar date', () {
    final journey = _journey();
    final progress = ReadingJourneyProgress.fromRecords(
      journey: journey,
      openings: const [],
      completions: const [],
    );

    expect(progress.dayForDate(DateTime(2025, 1, 1, 23)), progress.days.first);
    expect(progress.dayForDate(DateTime(2024, 12, 31)), isNull);
  });
}

ReadingPlanJourney _journey({String id = 'journey'}) {
  const chapters = [
    ReadingPlanChapter(
      bookId: 'GEN',
      bookOrder: 1,
      bookName: 'Genesis',
      chapterNumber: 1,
      verseCount: 31,
    ),
    ReadingPlanChapter(
      bookId: 'GEN',
      bookOrder: 1,
      bookName: 'Genesis',
      chapterNumber: 2,
      verseCount: 25,
    ),
    ReadingPlanChapter(
      bookId: 'GEN',
      bookOrder: 1,
      bookName: 'Genesis',
      chapterNumber: 3,
      verseCount: 24,
    ),
  ];
  final firstDate = DateTime(2025, 1, 1);
  return ReadingPlanJourney(
    id: id,
    userId: 'user',
    duration: ReadingPlanDuration.twoMonths,
    arrangement: ReadingArrangement.canonical,
    startDate: firstDate,
    expectedCompletionDate: DateTime(2025, 3, 1),
    status: ReadingJourneyStatus.active,
    preferences: const ReadingPlanPreferences(readingAheadEnabled: true),
    days: [
      ReadingDayAssignment(
        dayNumber: 1,
        date: firstDate,
        chapters: chapters.take(2).toList(),
        estimatedVerses: 56,
      ),
      ReadingDayAssignment(
        dayNumber: 2,
        date: firstDate.add(const Duration(days: 1)),
        chapters: chapters.skip(2).toList(),
        estimatedVerses: 24,
      ),
    ],
    completedChapterCount: 0,
    totalChapters: 3,
  );
}

ChapterOpeningRecord _opening(
  ReadingPlanJourney journey,
  int chapter,
  DateTime openedAt,
) =>
    ChapterOpeningRecord(
      journeyId: journey.id,
      bookOrder: 1,
      chapterNumber: chapter,
      openedAt: openedAt,
    );

ChapterCompletionRecord _completion(
  ReadingPlanJourney journey,
  int chapter,
  DateTime completedAt,
) =>
    ChapterCompletionRecord(
      journeyId: journey.id,
      bookOrder: 1,
      chapterNumber: chapter,
      completedAt: completedAt,
    );
