import 'reading_journey_progress.dart';

class AdaptiveReadingProposal {
  const AdaptiveReadingProposal({
    required this.remainingChapters,
    required this.remainingReadingDays,
    required this.originalWorkloadPerDay,
    required this.adjustedWorkloadPerDay,
    required this.missedReadingDays,
    required this.expectedCompletionChanges,
  });

  final int remainingChapters;
  final int remainingReadingDays;
  final int originalWorkloadPerDay;
  final int adjustedWorkloadPerDay;
  final int missedReadingDays;
  final bool expectedCompletionChanges;

  bool get isAdjustmentNeeded =>
      missedReadingDays > 0 && remainingReadingDays > 0;
}

class AdaptiveReadingScheduler {
  const AdaptiveReadingScheduler();

  AdaptiveReadingProposal? propose({
    required ReadingJourneyProgress progress,
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final missedReadingDays = progress.days.where((day) {
      final date = day.assignment.date;
      return date.isBefore(today) &&
          day.completedChapterCount < day.totalChapterCount;
    }).length;
    if (missedReadingDays == 0) return null;

    final remainingDays = progress.days
        .where((day) => !_before(day.assignment.date, today))
        .length;
    if (remainingDays == 0) return null;

    final remainingChapters = progress.remainingChapterCount;
    final futureDays = progress.days
        .where((day) => !_before(day.assignment.date, today))
        .toList();
    final originalFutureRemaining = futureDays.fold<int>(
      0,
      (total, day) =>
          total +
          day.chapters
              .where(
                  (chapter) => chapter.state != ReadingChapterState.completed)
              .length,
    );
    final missedIncomplete = progress.days
        .where((day) => day.assignment.date.isBefore(today))
        .fold<int>(
          0,
          (total, day) =>
              total +
              day.chapters
                  .where((chapter) =>
                      chapter.state != ReadingChapterState.completed)
                  .length,
        );
    final originalWorkload = remainingDays == 0
        ? 0
        : (originalFutureRemaining / remainingDays).ceil();
    final adjustedWorkload = remainingDays == 0
        ? 0
        : ((originalFutureRemaining + missedIncomplete) / remainingDays).ceil();

    return AdaptiveReadingProposal(
      remainingChapters: remainingChapters,
      remainingReadingDays: remainingDays,
      originalWorkloadPerDay: originalWorkload,
      adjustedWorkloadPerDay: adjustedWorkload,
      missedReadingDays: missedReadingDays,
      expectedCompletionChanges: adjustedWorkload > originalWorkload,
    );
  }

  static bool _before(DateTime left, DateTime right) =>
      left.isBefore(DateTime(right.year, right.month, right.day));
}
