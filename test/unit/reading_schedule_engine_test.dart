import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_schedule_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const engine = ReadingScheduleEngine();
  final catalog = _makeCatalog();

  test('calendar durations clamp month ends and handle leap years', () {
    expect(
      ReadingScheduleEngine.addCalendarMonths(DateTime(2024, 1, 31), 2),
      DateTime(2024, 3, 31),
    );
    expect(
      ReadingScheduleEngine.addCalendarMonths(DateTime(2024, 2, 29), 12),
      DateTime(2025, 2, 28),
    );
    expect(
      ReadingScheduleEngine.addCalendarMonths(DateTime(2023, 1, 1), 12),
      DateTime(2024, 1, 1),
    );
  });

  test('all available duration and arrangement combinations cover the corpus',
      () {
    final startDate = DateTime(2024, 2, 29);
    for (final duration in ReadingPlanDuration.values) {
      for (final arrangement in ReadingArrangement.values) {
        if (arrangement == ReadingArrangement.chronological) {
          expect(
            () => engine.generate(
              duration: duration,
              arrangement: arrangement,
              startDate: startDate,
              canonicalChapters: catalog,
            ),
            throwsA(isA<ChronologicalDatasetUnavailableException>()),
          );
          continue;
        }

        final schedule = engine.generate(
          duration: duration,
          arrangement: arrangement,
          startDate: startDate,
          canonicalChapters: catalog,
        );
        engine.validate(schedule, catalog);

        final assigned = schedule.days
            .expand((day) => day.chapters)
            .map((chapter) => chapter.uniqueKey)
            .toList();
        expect(schedule.totalChapters, 1189);
        expect(schedule.days, isNotEmpty);
        expect(schedule.days.every((day) => day.chapters.isNotEmpty), isTrue);
        expect(assigned.toSet(), hasLength(1189));
        expect(schedule.firstSevenDays, hasLength(7));
        expect(schedule.startDate, startDate);
        expect(
          schedule.expectedCompletionDate,
          ReadingScheduleEngine.addCalendarMonths(
            startDate,
            duration.months,
          ),
        );

        final repeated = engine.generate(
          duration: duration,
          arrangement: arrangement,
          startDate: startDate,
          canonicalChapters: catalog,
        );
        expect(
          repeated.days
              .expand((day) => day.chapters)
              .map((chapter) => chapter.uniqueKey),
          orderedEquals(assigned),
        );
      }
    }
  });

  test('validator rejects a manually constructed chronological schedule', () {
    final canonicalSchedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.canonical,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );

    expect(
      () => engine.validate(
        _withArrangement(
          canonicalSchedule,
          ReadingArrangement.chronological,
        ),
        catalog,
      ),
      throwsA(isA<ChronologicalDatasetUnavailableException>()),
    );
  });

  test('canonical arrangement preserves the database order', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.canonical,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    expect(
      schedule.days
          .expand((day) => day.chapters)
          .map((chapter) => chapter.uniqueKey),
      catalog.map((chapter) => chapter.uniqueKey),
    );
  });

  test('Old and New Testament arrangement preserves both internal orders', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.sixMonths,
      arrangement: ReadingArrangement.oldAndNewTogether,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final readings = schedule.days.expand((day) => day.chapters).toList();
    for (final testamentIsOld in [true, false]) {
      final testament = readings
          .where((chapter) => (chapter.bookOrder <= 39) == testamentIsOld)
          .toList();
      final canonical = catalog
          .where((chapter) => (chapter.bookOrder <= 39) == testamentIsOld)
          .toList();
      expect(
        testament.map((chapter) => chapter.uniqueKey),
        canonical.map((chapter) => chapter.uniqueKey),
      );
    }
    expect(readings.first.bookOrder, lessThanOrEqualTo(39));
    expect(readings.skip(1).first.bookOrder, greaterThan(39));
  });

  test('balanced arrangement rotates literary groupings and keeps book order',
      () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.balanced,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final readings = schedule.days.expand((day) => day.chapters).toList();
    final firstBookOrders = <int>[];
    for (final chapter in readings.take(32)) {
      if (firstBookOrders.isEmpty ||
          firstBookOrders.last != chapter.bookOrder) {
        firstBookOrders.add(chapter.bookOrder);
      }
    }
    expect(firstBookOrders.toSet().length, greaterThan(3));
    for (var bookOrder = 1; bookOrder <= 66; bookOrder++) {
      final bookChapters =
          readings.where((chapter) => chapter.bookOrder == bookOrder).toList();
      expect(
        bookChapters.map((chapter) => chapter.chapterNumber),
        orderedEquals(
          catalog
              .where((chapter) => chapter.bookOrder == bookOrder)
              .map((chapter) => chapter.chapterNumber),
        ),
      );
    }
  });

  test('validator rejects reordered canonical chapters', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.canonical,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final reordered = [...catalog];
    final first = reordered[0];
    reordered[0] = reordered[1];
    reordered[1] = first;

    expect(
      () => engine.validate(_withChapterOrder(schedule, reordered), catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });

  test('validator rejects missing and duplicate canonical chapters', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.canonical,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final dayWithMultipleChapters =
        schedule.days.indexWhere((day) => day.chapters.length > 1);
    final daysMissingChapter = [...schedule.days];
    final day = daysMissingChapter[dayWithMultipleChapters];
    final missing = day.chapters.last;
    daysMissingChapter[dayWithMultipleChapters] = ReadingDayAssignment(
      dayNumber: day.dayNumber,
      date: day.date,
      chapters: day.chapters.take(day.chapters.length - 1).toList(),
      estimatedVerses: day.estimatedVerses - missing.verseCount,
    );
    expect(
      () => engine.validate(_withDays(schedule, daysMissingChapter), catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );

    final duplicated = [...catalog];
    duplicated[0] = duplicated[1];
    expect(
      () => engine.validate(_withChapterOrder(schedule, duplicated), catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });

  test('validator rejects fully sequential Testament blocks', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.sixMonths,
      arrangement: ReadingArrangement.oldAndNewTogether,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final sequentialTestaments = [
      ...catalog.where((chapter) => chapter.bookOrder <= 39),
      ...catalog.where((chapter) => chapter.bookOrder > 39),
    ];

    expect(
      () => engine.validate(
        _withChapterOrder(schedule, sequentialTestaments),
        catalog,
      ),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });

  test('validator rejects canonical order labelled Balanced', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.balanced,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );

    expect(
      () => engine.validate(_withChapterOrder(schedule, catalog), catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });

  test('validator rejects invalid book and chapter identifiers', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.balanced,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final firstDay = schedule.days.first;
    final firstChapter = firstDay.chapters.first;
    final invalidBook = _withDays(schedule, [
      ReadingDayAssignment(
        dayNumber: firstDay.dayNumber,
        date: firstDay.date,
        chapters: [
          ReadingPlanChapter(
            bookId: firstChapter.bookId,
            bookOrder: 66,
            bookName: firstChapter.bookName,
            chapterNumber: firstChapter.chapterNumber,
            verseCount: firstChapter.verseCount,
          ),
          ...firstDay.chapters.skip(1),
        ],
        estimatedVerses: firstDay.estimatedVerses,
      ),
      ...schedule.days.skip(1),
    ]);
    expect(
      () => engine.validate(invalidBook, catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );

    final invalidChapter = _withChapterOrder(schedule, [
      ReadingPlanChapter(
        bookId: firstChapter.bookId,
        bookOrder: firstChapter.bookOrder,
        bookName: firstChapter.bookName,
        chapterNumber: 999,
        verseCount: firstChapter.verseCount,
      ),
      ...schedule.days.expand((day) => day.chapters).skip(1),
    ]);
    expect(
      () => engine.validate(invalidChapter, catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });

  test('validator rejects incorrect and missing schedule dates', () {
    final schedule = engine.generate(
      duration: ReadingPlanDuration.oneYear,
      arrangement: ReadingArrangement.canonical,
      startDate: DateTime(2025, 1, 1),
      canonicalChapters: catalog,
    );
    final invalidDates = [...schedule.days];
    final day = invalidDates[1];
    invalidDates[1] = ReadingDayAssignment(
      dayNumber: day.dayNumber,
      date: day.date.add(const Duration(days: 1)),
      chapters: day.chapters,
      estimatedVerses: day.estimatedVerses,
    );
    expect(
      () => engine.validate(_withDays(schedule, invalidDates), catalog),
      throwsA(isA<InvalidReadingScheduleException>()),
    );

    expect(
      () => engine.validate(
        _withDays(schedule, schedule.days.take(schedule.days.length - 1)),
        catalog,
      ),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });

  test('rejects a catalog with a missing chapter', () {
    final incomplete =
        catalog.where((chapter) => chapter.uniqueKey != 'book-1:1');
    expect(
      () => engine.generate(
        duration: ReadingPlanDuration.oneYear,
        arrangement: ReadingArrangement.canonical,
        startDate: DateTime(2025, 1, 1),
        canonicalChapters: incomplete.toList(),
      ),
      throwsA(isA<InvalidReadingScheduleException>()),
    );
  });
}

List<ReadingPlanChapter> _makeCatalog() => [
      for (var bookOrder = 1; bookOrder <= 66; bookOrder++)
        for (var chapter = 1; chapter <= (bookOrder == 1 ? 19 : 18); chapter++)
          ReadingPlanChapter(
            bookId: 'book-$bookOrder',
            bookOrder: bookOrder,
            bookName: 'Book $bookOrder',
            chapterNumber: chapter,
            verseCount: 10 + (bookOrder * 7 + chapter * 11) % 70,
          ),
    ];

ReadingPlanSchedule _withChapterOrder(
  ReadingPlanSchedule schedule,
  List<ReadingPlanChapter> chapters,
) {
  var offset = 0;
  final days = <ReadingDayAssignment>[];
  for (final day in schedule.days) {
    final assigned = chapters.skip(offset).take(day.chapters.length).toList();
    offset += assigned.length;
    days.add(ReadingDayAssignment(
      dayNumber: day.dayNumber,
      date: day.date,
      chapters: assigned,
      estimatedVerses:
          assigned.fold<int>(0, (total, chapter) => total + chapter.verseCount),
    ));
  }
  if (offset != chapters.length) {
    throw ArgumentError('Chapter sequence does not fit the schedule days.');
  }
  return _withDays(schedule, days);
}

ReadingPlanSchedule _withArrangement(
  ReadingPlanSchedule schedule,
  ReadingArrangement arrangement,
) =>
    ReadingPlanSchedule(
      duration: schedule.duration,
      arrangement: arrangement,
      startDate: schedule.startDate,
      expectedCompletionDate: schedule.expectedCompletionDate,
      days: schedule.days,
      totalChapters: schedule.totalChapters,
      totalVerses: schedule.totalVerses,
    );

ReadingPlanSchedule _withDays(
  ReadingPlanSchedule schedule,
  Iterable<ReadingDayAssignment> days,
) {
  final assignments = days.toList(growable: false);
  return ReadingPlanSchedule(
    duration: schedule.duration,
    arrangement: schedule.arrangement,
    startDate: schedule.startDate,
    expectedCompletionDate: schedule.expectedCompletionDate,
    days: assignments,
    totalChapters: schedule.totalChapters,
    totalVerses: assignments.fold<int>(
      0,
      (total, day) => total + day.estimatedVerses,
    ),
  );
}
