import 'reading_plan_models.dart';

enum ReadingChapterState { notStarted, opened, completed }

class ReadingChapterProgress {
  const ReadingChapterProgress({
    required this.chapter,
    required this.scheduledDate,
    required this.state,
    this.openedAt,
    this.completedAt,
  });

  final ReadingPlanChapter chapter;
  final DateTime scheduledDate;
  final ReadingChapterState state;
  final DateTime? openedAt;
  final DateTime? completedAt;
}

class ReadingDayProgress {
  const ReadingDayProgress({
    required this.assignment,
    required this.chapters,
  });

  final ReadingDayAssignment assignment;
  final List<ReadingChapterProgress> chapters;

  int get totalChapterCount => chapters.length;

  int get completedChapterCount => chapters
      .where((item) => item.state == ReadingChapterState.completed)
      .length;

  int get openedIncompleteChapterCount =>
      chapters.where((item) => item.state == ReadingChapterState.opened).length;

  int get remainingChapterCount => chapters
      .where((item) => item.state == ReadingChapterState.notStarted)
      .length;

  double get completionFraction =>
      totalChapterCount == 0 ? 0 : completedChapterCount / totalChapterCount;

  bool get isComplete =>
      totalChapterCount > 0 && completedChapterCount == totalChapterCount;
}

class ReadingBookProgress {
  const ReadingBookProgress({
    required this.bookOrder,
    required this.bookName,
    required this.chapters,
  });

  final int bookOrder;
  final String bookName;
  final List<ReadingChapterProgress> chapters;

  int get totalChapterCount => chapters.fold(
        0,
        (total, chapter) => chapter.chapter.chapterNumber > total
            ? chapter.chapter.chapterNumber
            : total,
      );

  int get assignedChapterCount => chapters.length;

  int get completedChapterCount => chapters
      .where((item) => item.state == ReadingChapterState.completed)
      .length;

  int get openedIncompleteChapterCount =>
      chapters.where((item) => item.state == ReadingChapterState.opened).length;

  int get remainingChapterCount => chapters
      .where((item) => item.state == ReadingChapterState.notStarted)
      .length;

  double get completionFraction => assignedChapterCount == 0
      ? 0
      : completedChapterCount / assignedChapterCount;
}

class ReadingJourneyProgress {
  ReadingJourneyProgress._({
    required this.journey,
    required this.days,
    required this.books,
  });

  factory ReadingJourneyProgress.fromRecords({
    required ReadingPlanJourney journey,
    required Iterable<ChapterOpeningRecord> openings,
    required Iterable<ChapterCompletionRecord> completions,
  }) {
    final openedAtByChapter = <String, DateTime>{};
    for (final opening in openings) {
      if (opening.journeyId != journey.id) continue;
      final key = _chapterKey(opening.bookOrder, opening.chapterNumber);
      final previous = openedAtByChapter[key];
      if (previous == null || opening.openedAt.isAfter(previous)) {
        openedAtByChapter[key] = opening.openedAt;
      }
    }
    final completedAtByChapter = <String, DateTime>{};
    for (final completion in completions) {
      if (completion.journeyId != journey.id) continue;
      final key = _chapterKey(completion.bookOrder, completion.chapterNumber);
      final previous = completedAtByChapter[key];
      if (previous == null || completion.completedAt.isBefore(previous)) {
        completedAtByChapter[key] = completion.completedAt;
      }
    }

    final assignedChapters = <String>{};
    final dayProgress = <ReadingDayProgress>[];
    final chaptersByBook = <int, List<ReadingChapterProgress>>{};
    final bookNames = <int, String>{};
    for (final assignment in journey.days) {
      final chapters = <ReadingChapterProgress>[];
      for (final chapter in assignment.chapters) {
        final key = _chapterKey(chapter.bookOrder, chapter.chapterNumber);
        if (!assignedChapters.add(key)) {
          throw StateError(
              'A chapter is assigned more than once in this journey.');
        }
        final openedAt = openedAtByChapter[key];
        final completedAt = completedAtByChapter[key];
        final progress = ReadingChapterProgress(
          chapter: chapter,
          scheduledDate: assignment.date,
          state: completedAt != null
              ? ReadingChapterState.completed
              : openedAt != null
                  ? ReadingChapterState.opened
                  : ReadingChapterState.notStarted,
          openedAt: openedAt,
          completedAt: completedAt,
        );
        chapters.add(progress);
        chaptersByBook.putIfAbsent(chapter.bookOrder, () => []).add(progress);
        bookNames[chapter.bookOrder] = chapter.bookName;
      }
      dayProgress.add(ReadingDayProgress(
        assignment: assignment,
        chapters: List.unmodifiable(chapters),
      ));
    }

    final books = chaptersByBook.entries.map((entry) {
      final chapters = entry.value
        ..sort((left, right) =>
            left.chapter.chapterNumber.compareTo(right.chapter.chapterNumber));
      return ReadingBookProgress(
        bookOrder: entry.key,
        bookName: bookNames[entry.key]!,
        chapters: List.unmodifiable(chapters),
      );
    }).toList()
      ..sort((left, right) => left.bookOrder.compareTo(right.bookOrder));

    return ReadingJourneyProgress._(
      journey: journey,
      days: List.unmodifiable(dayProgress),
      books: List.unmodifiable(books),
    );
  }

  final ReadingPlanJourney journey;
  final List<ReadingDayProgress> days;
  final List<ReadingBookProgress> books;

  int get totalAssignedChapterCount =>
      days.fold(0, (total, day) => total + day.totalChapterCount);

  int get completedChapterCount =>
      days.fold(0, (total, day) => total + day.completedChapterCount);

  int get openedIncompleteChapterCount =>
      days.fold(0, (total, day) => total + day.openedIncompleteChapterCount);

  int get remainingChapterCount =>
      days.fold(0, (total, day) => total + day.remainingChapterCount);

  double get completionFraction => totalAssignedChapterCount == 0
      ? 0
      : completedChapterCount / totalAssignedChapterCount;

  ReadingDayProgress? dayForDate(DateTime date) {
    for (final day in days) {
      if (_sameDate(day.assignment.date, date)) return day;
    }
    return null;
  }

  static String _chapterKey(int bookOrder, int chapterNumber) =>
      '$bookOrder:$chapterNumber';

  static bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}
