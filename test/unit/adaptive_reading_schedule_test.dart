import 'package:eden_bible/features/reading_plans/domain/adaptive_reading_schedule.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_journey_progress.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('proposes a workload adjustment after missed reading days', () {
    final journey = _journey();
    final progress = ReadingJourneyProgress.fromRecords(
      journey: journey,
      openings: const [],
      completions: const [],
    );
    final proposal = const AdaptiveReadingScheduler().propose(
      progress: progress,
      now: DateTime(2025, 1, 3),
    );

    expect(proposal, isNotNull);
    expect(proposal!.remainingChapters, 3);
    expect(proposal.remainingReadingDays, 3);
    expect(proposal.missedReadingDays, 2);
  });

  test('does not propose after all readings are completed', () {
    final journey = _journey();
    final progress = ReadingJourneyProgress.fromRecords(
      journey: journey,
      openings: const [],
      completions: [
        for (final chapter in journey.days.expand((day) => day.chapters))
          ChapterCompletionRecord(
            journeyId: journey.id,
            bookOrder: chapter.bookOrder,
            chapterNumber: chapter.chapterNumber,
            completedAt: DateTime(2025, 1, 1),
          ),
      ],
    );
    final proposal = const AdaptiveReadingScheduler().propose(
      progress: progress,
      now: DateTime(2025, 1, 3),
    );

    expect(proposal, isNull);
  });
}

ReadingPlanJourney _journey() {
  final start = DateTime(2025, 1, 1);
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
  return ReadingPlanJourney(
    id: 'journey',
    userId: 'user',
    duration: ReadingPlanDuration.twoMonths,
    arrangement: ReadingArrangement.canonical,
    startDate: start,
    expectedCompletionDate: start.add(const Duration(days: 4)),
    status: ReadingJourneyStatus.active,
    preferences: const ReadingPlanPreferences(
      adaptiveSchedulingEnabled: true,
    ),
    days: [
      for (var index = 0; index < 5; index++)
        ReadingDayAssignment(
          dayNumber: index + 1,
          date: start.add(Duration(days: index)),
          chapters: index < 3 ? [chapters[index]] : const [],
          estimatedVerses: index < 3 ? chapters[index].verseCount : 1,
        ),
    ],
    completedChapterCount: 0,
    totalChapters: 3,
  );
}
