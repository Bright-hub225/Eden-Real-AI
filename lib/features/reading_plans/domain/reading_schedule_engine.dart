import 'dart:math' as math;

import 'reading_plan_models.dart';

class ChronologicalDatasetUnavailableException implements Exception {
  const ChronologicalDatasetUnavailableException();

  @override
  String toString() =>
      'A verified chronological chapter-order dataset is not available. '
      'No chronological schedule was generated.';
}

class InvalidReadingScheduleException implements Exception {
  const InvalidReadingScheduleException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ReadingScheduleEngine {
  const ReadingScheduleEngine();

  static const expectedBookCount = 66;
  static const expectedChapterCount = 1189;
  static const _balancedChapterBatchSize = 4;

  ReadingPlanSchedule generate({
    required ReadingPlanDuration duration,
    required ReadingArrangement arrangement,
    required DateTime startDate,
    required List<ReadingPlanChapter> canonicalChapters,
  }) {
    final chapters = List<ReadingPlanChapter>.unmodifiable(canonicalChapters);
    _validateCanonicalCatalog(chapters);
    if (arrangement == ReadingArrangement.chronological) {
      throw const ChronologicalDatasetUnavailableException();
    }

    final orderedChapters = switch (arrangement) {
      ReadingArrangement.canonical => chapters,
      ReadingArrangement.oldAndNewTogether => _interleaveTestaments(chapters),
      ReadingArrangement.balanced => _balanceGenres(chapters),
      ReadingArrangement.chronological =>
        throw const ChronologicalDatasetUnavailableException(),
    };

    final normalizedStart =
        DateTime(startDate.year, startDate.month, startDate.day);
    final expectedEnd = addCalendarMonths(normalizedStart, duration.months);
    final dayCount = _calendarDayDistance(normalizedStart, expectedEnd) + 1;
    final days = _distributeAcrossDays(
      orderedChapters,
      startDate: normalizedStart,
      dayCount: dayCount,
    );
    final schedule = ReadingPlanSchedule(
      duration: duration,
      arrangement: arrangement,
      startDate: normalizedStart,
      expectedCompletionDate: expectedEnd,
      days: List.unmodifiable(days),
      totalChapters: chapters.length,
      totalVerses:
          chapters.fold<int>(0, (total, chapter) => total + chapter.verseCount),
    );
    validate(schedule, chapters);
    return schedule;
  }

  static DateTime addCalendarMonths(DateTime date, int months) {
    final monthIndex = date.year * 12 + date.month - 1 + months;
    final targetYear = monthIndex ~/ 12;
    final targetMonth = monthIndex % 12 + 1;
    final lastDay = DateTime(targetYear, targetMonth + 1, 0).day;
    return DateTime(
      targetYear,
      targetMonth,
      math.min(date.day, lastDay),
    );
  }

  void validate(
    ReadingPlanSchedule schedule,
    List<ReadingPlanChapter> canonicalChapters,
  ) {
    _validateCanonicalCatalog(canonicalChapters);
    if (schedule.arrangement == ReadingArrangement.chronological) {
      throw const ChronologicalDatasetUnavailableException();
    }
    if (schedule.totalChapters != expectedChapterCount ||
        schedule.totalChapters != canonicalChapters.length) {
      throw const InvalidReadingScheduleException(
        'The schedule does not contain the complete Bible chapter count.',
      );
    }
    if (schedule.days.isEmpty ||
        !_sameDate(schedule.days.first.date, schedule.startDate) ||
        !_sameDate(schedule.days.last.date, schedule.expectedCompletionDate)) {
      throw const InvalidReadingScheduleException(
        'The schedule dates do not match its selected duration.',
      );
    }

    final expectedEnd =
        addCalendarMonths(schedule.startDate, schedule.duration.months);
    if (!_sameDate(expectedEnd, schedule.expectedCompletionDate) ||
        schedule.days.length !=
            _calendarDayDistance(schedule.startDate, expectedEnd) + 1) {
      throw const InvalidReadingScheduleException(
        'The schedule does not cover its calendar-based duration.',
      );
    }

    final scheduledChapters = <ReadingPlanChapter>[];
    for (var index = 0; index < schedule.days.length; index++) {
      final day = schedule.days[index];
      final expectedDate = DateTime(schedule.startDate.year,
          schedule.startDate.month, schedule.startDate.day + index);
      if (day.dayNumber != index + 1 ||
          !_sameDate(day.date, expectedDate) ||
          day.chapters.isEmpty ||
          day.estimatedVerses <= 0 ||
          day.estimatedVerses !=
              day.chapters.fold<int>(
                0,
                (total, chapter) => total + chapter.verseCount,
              )) {
        throw const InvalidReadingScheduleException(
          'A daily assignment is empty, malformed, or has an invalid date.',
        );
      }
      scheduledChapters.addAll(day.chapters);
    }

    if (scheduledChapters.length != expectedChapterCount) {
      throw const InvalidReadingScheduleException(
        'The schedule omits or duplicates Bible chapters.',
      );
    }
    final expectedByKey = {
      for (final chapter in canonicalChapters) chapter.uniqueKey: chapter,
    };
    final seen = <String>{};
    for (final chapter in scheduledChapters) {
      final expected = expectedByKey[chapter.uniqueKey];
      if (expected == null ||
          expected.bookOrder != chapter.bookOrder ||
          expected.bookName != chapter.bookName ||
          expected.verseCount != chapter.verseCount ||
          !seen.add(chapter.uniqueKey)) {
        throw const InvalidReadingScheduleException(
          'The schedule contains an invalid or duplicate Bible chapter.',
        );
      }
    }
    if (seen.length != expectedChapterCount) {
      throw const InvalidReadingScheduleException(
        'The schedule omits one or more Bible chapters.',
      );
    }
    if (schedule.totalVerses !=
        scheduledChapters.fold<int>(
          0,
          (total, chapter) => total + chapter.verseCount,
        )) {
      throw const InvalidReadingScheduleException(
        'The schedule total workload does not match its chapter assignments.',
      );
    }

    _validateArrangementOrder(
        schedule.arrangement, scheduledChapters, canonicalChapters);
  }

  void _validateCanonicalCatalog(List<ReadingPlanChapter> chapters) {
    if (chapters.length != expectedChapterCount) {
      throw const InvalidReadingScheduleException(
        'The Bible catalog must contain exactly 1,189 chapters.',
      );
    }
    final bookNames = <int, String>{};
    final bookIds = <int, String>{};
    final expectedChapterByBook = <int, int>{};
    final keys = <String>{};
    var lastBookOrder = 0;
    for (final chapter in chapters) {
      if (chapter.bookOrder < 1 ||
          chapter.bookOrder > expectedBookCount ||
          chapter.bookId.isEmpty ||
          chapter.bookName.isEmpty ||
          chapter.chapterNumber < 1 ||
          chapter.verseCount < 1) {
        throw const InvalidReadingScheduleException(
          'The Bible catalog contains an invalid book or chapter reference.',
        );
      }
      if (chapter.chapterNumber !=
          (expectedChapterByBook[chapter.bookOrder] ?? 0) + 1) {
        throw const InvalidReadingScheduleException(
          'The Bible catalog has missing or unordered chapters.',
        );
      }
      if (bookNames[chapter.bookOrder] case final name?
          when name != chapter.bookName) {
        throw const InvalidReadingScheduleException(
          'A Bible book has inconsistent names in the catalog.',
        );
      }
      if (bookIds[chapter.bookOrder] case final id? when id != chapter.bookId) {
        throw const InvalidReadingScheduleException(
          'A Bible book has inconsistent identifiers in the catalog.',
        );
      }
      if (!keys.add(chapter.uniqueKey)) {
        throw const InvalidReadingScheduleException(
          'The Bible catalog contains a duplicate chapter reference.',
        );
      }
      if (!bookNames.containsKey(chapter.bookOrder)) {
        if (chapter.bookOrder != lastBookOrder + 1) {
          throw const InvalidReadingScheduleException(
            'The Bible catalog is not in canonical book order.',
          );
        }
        if (chapter.bookOrder != bookNames.length + 1) {
          throw const InvalidReadingScheduleException(
            'The Bible catalog is missing one or more books.',
          );
        }
        bookNames[chapter.bookOrder] = chapter.bookName;
        bookIds[chapter.bookOrder] = chapter.bookId;
        lastBookOrder = chapter.bookOrder;
      } else if (chapter.bookOrder != lastBookOrder) {
        throw const InvalidReadingScheduleException(
          'The Bible catalog is not in canonical book order.',
        );
      }
      expectedChapterByBook[chapter.bookOrder] = chapter.chapterNumber;
    }
    if (bookNames.length != expectedBookCount) {
      throw const InvalidReadingScheduleException(
        'The Bible catalog must contain all 66 books.',
      );
    }
  }

  List<ReadingPlanChapter> _interleaveTestaments(
    List<ReadingPlanChapter> chapters,
  ) {
    final oldTestament =
        chapters.where((item) => item.bookOrder <= 39).toList();
    final newTestament = chapters.where((item) => item.bookOrder > 39).toList();
    final result = <ReadingPlanChapter>[];
    var oldIndex = 0;
    var newIndex = 0;
    while (oldIndex < oldTestament.length || newIndex < newTestament.length) {
      final oldProgress =
          oldTestament.isEmpty ? 1.0 : oldIndex / oldTestament.length;
      final newProgress =
          newTestament.isEmpty ? 1.0 : newIndex / newTestament.length;
      if (oldIndex < oldTestament.length &&
          (newIndex >= newTestament.length || oldProgress <= newProgress)) {
        result.add(oldTestament[oldIndex++]);
      } else {
        result.add(newTestament[newIndex++]);
      }
    }
    return result;
  }

  List<ReadingPlanChapter> _balanceGenres(
    List<ReadingPlanChapter> chapters,
  ) {
    final categories = <int, List<ReadingPlanChapter>>{};
    for (final chapter in chapters) {
      final category = _genreCategory(chapter.bookOrder);
      categories.putIfAbsent(category, () => []).add(chapter);
    }
    final queues = categories.entries
        .map((entry) => _GenreQueue(
              chapters: entry.value,
              totalCount: entry.value.length,
            ))
        .toList()
      ..sort((left, right) => left.chapters.first.bookOrder
          .compareTo(right.chapters.first.bookOrder));
    final result = <ReadingPlanChapter>[];
    while (queues.any((queue) => !queue.isComplete)) {
      final available = queues.where((queue) => !queue.isComplete).toList()
        ..sort((left, right) {
          final leftProgress = left.readCount / left.totalCount;
          final rightProgress = right.readCount / right.totalCount;
          final byProgress = leftProgress.compareTo(rightProgress);
          if (byProgress != 0) return byProgress;
          return left.chapters.first.bookOrder
              .compareTo(right.chapters.first.bookOrder);
        });
      final queue = available.first;
      final currentBook = queue.chapters[queue.index].bookOrder;
      var taken = 0;
      while (!queue.isComplete &&
          queue.chapters[queue.index].bookOrder == currentBook &&
          taken < _balancedChapterBatchSize) {
        result.add(queue.chapters[queue.index++]);
        queue.readCount++;
        taken++;
      }
    }
    return result;
  }

  int _genreCategory(int bookOrder) {
    if (bookOrder <= 17) return 0;
    if (bookOrder <= 22) return 1;
    if (bookOrder <= 39) return 2;
    if (bookOrder <= 43) return 3;
    if (bookOrder == 44) return 4;
    if (bookOrder <= 57) return 5;
    if (bookOrder <= 65) return 6;
    return 7;
  }

  List<ReadingDayAssignment> _distributeAcrossDays(
    List<ReadingPlanChapter> chapters, {
    required DateTime startDate,
    required int dayCount,
  }) {
    if (dayCount < 1 || dayCount > chapters.length) {
      throw const InvalidReadingScheduleException(
        'The selected duration cannot produce a non-empty daily assignment.',
      );
    }
    final weights = chapters.map((chapter) => chapter.verseCount).toList();
    final totalWeight = weights.fold<int>(0, (total, value) => total + value);
    final days = <ReadingDayAssignment>[];
    var chapterIndex = 0;
    var cumulativeWeight = 0;
    for (var dayIndex = 0; dayIndex < dayCount; dayIndex++) {
      final remainingDays = dayCount - dayIndex - 1;
      final latestExclusiveIndex = chapters.length - remainingDays;
      final targetWeight = totalWeight * (dayIndex + 1) / dayCount;
      final startIndex = chapterIndex;
      while (chapterIndex < latestExclusiveIndex &&
          (chapterIndex == startIndex || cumulativeWeight < targetWeight)) {
        cumulativeWeight += weights[chapterIndex];
        chapterIndex++;
      }
      final assigned = chapters.sublist(startIndex, chapterIndex);
      final dayDate = DateTime(
        startDate.year,
        startDate.month,
        startDate.day + dayIndex,
      );
      days.add(ReadingDayAssignment(
        dayNumber: dayIndex + 1,
        date: dayDate,
        chapters: List.unmodifiable(assigned),
        estimatedVerses: assigned.fold<int>(
            0, (total, chapter) => total + chapter.verseCount),
      ));
    }
    return days;
  }

  void _validateArrangementOrder(
    ReadingArrangement arrangement,
    List<ReadingPlanChapter> scheduled,
    List<ReadingPlanChapter> canonical,
  ) {
    if (arrangement == ReadingArrangement.canonical) {
      for (var index = 0; index < canonical.length; index++) {
        if (scheduled[index].uniqueKey != canonical[index].uniqueKey) {
          throw const InvalidReadingScheduleException(
            'Canonical reading must preserve Bible order.',
          );
        }
      }
    }
    if (arrangement == ReadingArrangement.oldAndNewTogether) {
      final oldTestament =
          canonical.where((chapter) => chapter.bookOrder <= 39).toList();
      final newTestament =
          canonical.where((chapter) => chapter.bookOrder > 39).toList();
      var oldIndex = 0;
      var newIndex = 0;
      for (final chapter in scheduled) {
        final chooseOldTestament = newIndex >= newTestament.length ||
            (oldIndex < oldTestament.length &&
                oldIndex * newTestament.length <=
                    newIndex * oldTestament.length);
        final expected = chooseOldTestament
            ? oldTestament[oldIndex++]
            : newTestament[newIndex++];
        if (chapter.uniqueKey != expected.uniqueKey) {
          throw const InvalidReadingScheduleException(
            'Old and New Testament readings must follow the intended '
            'interleaving sequence.',
          );
        }
      }
    }
    if (arrangement == ReadingArrangement.balanced) {
      _validateBalancedOrder(scheduled, canonical);
    }
  }

  void _validateBalancedOrder(
    List<ReadingPlanChapter> scheduled,
    List<ReadingPlanChapter> canonical,
  ) {
    final categoryTotals = <int, int>{};
    for (final chapter in canonical) {
      final category = _genreCategory(chapter.bookOrder);
      categoryTotals.update(category, (count) => count + 1, ifAbsent: () => 1);
    }
    final smallestCategory = categoryTotals.values.reduce(
      (left, right) => left < right ? left : right,
    );
    final maximumProgressSkew = _balancedChapterBatchSize / smallestCategory;
    final categoryReadCounts = <int, int>{};
    final lastChapterByBook = <int, int>{};

    for (final chapter in scheduled) {
      final previous = lastChapterByBook[chapter.bookOrder] ?? 0;
      if (chapter.chapterNumber != previous + 1) {
        throw const InvalidReadingScheduleException(
          'Balanced reading must preserve order within each book.',
        );
      }
      lastChapterByBook[chapter.bookOrder] = chapter.chapterNumber;

      final category = _genreCategory(chapter.bookOrder);
      categoryReadCounts.update(category, (count) => count + 1,
          ifAbsent: () => 1);
      final activeProgress = categoryTotals.entries
          .where((entry) => categoryReadCounts[entry.key] != entry.value)
          .map((entry) => (categoryReadCounts[entry.key] ?? 0) / entry.value)
          .toList();
      if (activeProgress.length > 1) {
        final minimumProgress = activeProgress.reduce(
          (left, right) => left < right ? left : right,
        );
        final maximumProgress = activeProgress.reduce(
          (left, right) => left > right ? left : right,
        );
        if (maximumProgress - minimumProgress > maximumProgressSkew) {
          throw const InvalidReadingScheduleException(
            'Balanced reading must distribute literary categories '
            'throughout the journey.',
          );
        }
      }
    }
  }

  int _calendarDayDistance(DateTime start, DateTime end) {
    final utcStart = DateTime.utc(start.year, start.month, start.day);
    final utcEnd = DateTime.utc(end.year, end.month, end.day);
    return utcEnd.difference(utcStart).inDays;
  }

  bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

class _GenreQueue {
  _GenreQueue({required this.chapters, required this.totalCount});

  final List<ReadingPlanChapter> chapters;
  final int totalCount;
  int index = 0;
  int readCount = 0;

  bool get isComplete => index >= chapters.length;
}
