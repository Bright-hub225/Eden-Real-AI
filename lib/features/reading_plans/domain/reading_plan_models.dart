enum ReadingPlanDuration {
  twoMonths(
    months: 2,
    title: '2 Months',
    intensity: 'A very focused, intensive journey.',
  ),
  threeMonths(
    months: 3,
    title: '3 Months',
    intensity: 'A focused pace for a steady daily commitment.',
  ),
  sixMonths(
    months: 6,
    title: '6 Months',
    intensity: 'A measured pace with regular daily reading.',
  ),
  eightMonths(
    months: 8,
    title: '8 Months',
    intensity: 'A balanced pace with room for reflection.',
  ),
  oneYear(
    months: 12,
    title: '1 Year',
    intensity: 'A gradual journey across the year.',
  );

  const ReadingPlanDuration({
    required this.months,
    required this.title,
    required this.intensity,
  });

  final int months;
  final String title;
  final String intensity;

  static ReadingPlanDuration fromMonths(int months) =>
      values.firstWhere((duration) => duration.months == months);
}

enum ReadingArrangement {
  canonical(
    title: 'Canonical',
    description: 'Read from Genesis through Revelation in Bible order.',
    approach: 'One continuous canonical sequence.',
  ),
  oldAndNewTogether(
    title: 'Old and New Testament Together',
    description: 'Move through both Testaments throughout the journey.',
    approach: 'Interleaves both Testaments while preserving each order.',
  ),
  chronological(
    title: 'Chronological',
    description:
        'A historical sequence based on documented biblical chronology.',
    approach:
        'No schedule is offered without a verified chapter-order dataset.',
  ),
  balanced(
    title: 'Balanced',
    description: 'Move among the Bible’s major literary groupings.',
    approach: 'Rotates short, canonical-order sections across genres.',
  );

  const ReadingArrangement({
    required this.title,
    required this.description,
    required this.approach,
  });

  final String title;
  final String description;
  final String approach;
}

enum ReadingJourneyStatus { active, completed, paused, cancelled }

class ReadingPlanChapter {
  const ReadingPlanChapter({
    required this.bookId,
    required this.bookOrder,
    required this.bookName,
    required this.chapterNumber,
    required this.verseCount,
  });

  final String bookId;
  final int bookOrder;
  final String bookName;
  final int chapterNumber;
  final int verseCount;

  String get uniqueKey => '$bookId:$chapterNumber';
}

class ReadingDayAssignment {
  const ReadingDayAssignment({
    required this.dayNumber,
    required this.date,
    required this.chapters,
    required this.estimatedVerses,
  });

  final int dayNumber;
  final DateTime date;
  final List<ReadingPlanChapter> chapters;
  final int estimatedVerses;
}

class ReadingPlanSchedule {
  const ReadingPlanSchedule({
    required this.duration,
    required this.arrangement,
    required this.startDate,
    required this.expectedCompletionDate,
    required this.days,
    required this.totalChapters,
    required this.totalVerses,
  });

  final ReadingPlanDuration duration;
  final ReadingArrangement arrangement;
  final DateTime startDate;
  final DateTime expectedCompletionDate;
  final List<ReadingDayAssignment> days;
  final int totalChapters;
  final int totalVerses;

  List<ReadingDayAssignment> get firstSevenDays => days.take(7).toList();

  double get estimatedVersesPerDay =>
      days.isEmpty ? 0 : totalVerses / days.length;
}

class ReadingPlanPreferences {
  const ReadingPlanPreferences({
    this.dailyReminderEnabled = false,
    this.reminderHour = 8,
    this.reminderMinute = 0,
    this.adaptiveSchedulingEnabled = false,
    this.readingAheadEnabled = false,
  });

  final bool dailyReminderEnabled;
  final int reminderHour;
  final int reminderMinute;
  final bool adaptiveSchedulingEnabled;
  final bool readingAheadEnabled;

  ReadingPlanPreferences copyWith({
    bool? dailyReminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    bool? adaptiveSchedulingEnabled,
    bool? readingAheadEnabled,
  }) =>
      ReadingPlanPreferences(
        dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
        adaptiveSchedulingEnabled:
            adaptiveSchedulingEnabled ?? this.adaptiveSchedulingEnabled,
        readingAheadEnabled: readingAheadEnabled ?? this.readingAheadEnabled,
      );
}

class ReadingPlanConfiguration {
  const ReadingPlanConfiguration({
    required this.startDate,
    this.preferences = const ReadingPlanPreferences(),
  });

  final DateTime startDate;
  final ReadingPlanPreferences preferences;
}

class ReadingPlanJourney {
  const ReadingPlanJourney({
    required this.id,
    required this.userId,
    required this.duration,
    required this.arrangement,
    required this.startDate,
    required this.expectedCompletionDate,
    required this.status,
    required this.preferences,
    required this.days,
    required this.completedChapterCount,
    required this.totalChapters,
    this.completedAt,
    this.pausedAt,
    this.scheduleVersion = 1,
  });

  final String id;
  final String? userId;
  final ReadingPlanDuration duration;
  final ReadingArrangement arrangement;
  final DateTime startDate;
  final DateTime expectedCompletionDate;
  final ReadingJourneyStatus status;
  final ReadingPlanPreferences preferences;
  final List<ReadingDayAssignment> days;
  final int completedChapterCount;
  final int totalChapters;
  final DateTime? completedAt;
  final DateTime? pausedAt;
  final int scheduleVersion;

  double get completionFraction =>
      totalChapters == 0 ? 0 : completedChapterCount / totalChapters;

  int journeyDayAt(DateTime date) {
    final today = DateTime.utc(date.year, date.month, date.day);
    final start = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final daysSinceStart = today.difference(start).inDays;
    return (daysSinceStart + 1).clamp(1, days.length);
  }

  ReadingPlanJourney copyWithPreferences(
    ReadingPlanPreferences preferences,
  ) =>
      ReadingPlanJourney(
        id: id,
        userId: userId,
        duration: duration,
        arrangement: arrangement,
        startDate: startDate,
        expectedCompletionDate: expectedCompletionDate,
        status: status,
        preferences: preferences,
        days: days,
        completedChapterCount: completedChapterCount,
        totalChapters: totalChapters,
        completedAt: completedAt,
        pausedAt: pausedAt,
        scheduleVersion: scheduleVersion,
      );
}

class ChapterOpeningRecord {
  const ChapterOpeningRecord({
    required this.journeyId,
    required this.bookOrder,
    required this.chapterNumber,
    required this.openedAt,
  });

  final String journeyId;
  final int bookOrder;
  final int chapterNumber;
  final DateTime openedAt;
}

class ChapterCompletionRecord {
  const ChapterCompletionRecord({
    required this.journeyId,
    required this.bookOrder,
    required this.chapterNumber,
    required this.completedAt,
  });

  final String journeyId;
  final int bookOrder;
  final int chapterNumber;
  final DateTime completedAt;
}

abstract interface class ReadingPlanProgressStore {
  Future<void> recordChapterOpened(ChapterOpeningRecord record);

  Future<void> confirmChapterCompleted(ChapterCompletionRecord record);
}
