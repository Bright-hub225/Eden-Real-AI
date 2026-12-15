import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../domain/reading_plan_models.dart';
import '../domain/reading_schedule_engine.dart';

class ActiveReadingJourneyExistsException implements Exception {
  const ActiveReadingJourneyExistsException();

  @override
  String toString() =>
      'An active complete-Bible reading journey already exists.';
}

class ReadingPlanRepository implements ReadingPlanProgressStore {
  ReadingPlanRepository(
    this._service, {
    this.userId,
    this.databaseOpener,
  });

  final UserDatabaseService _service;
  final String? userId;
  final Future<Database> Function()? databaseOpener;

  static int _idCounter = 0;

  Future<Database> _openDatabase() => databaseOpener?.call() ?? _service.open();

  Future<ReadingPlanJourney?> loadActiveJourney() async {
    final database = await _openDatabase();
    final rows = await database.query(
      'reading_plan_journeys',
      where: 'status = ? AND $_userWhere',
      whereArgs: ['active', ..._userArgs],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _loadJourney(database, rows.single);
  }

  Future<List<ReadingPlanJourney>> loadJourneyHistory() async {
    final database = await _openDatabase();
    final rows = await database.query(
      'reading_plan_journeys',
      where: _userWhere,
      whereArgs: _userArgs,
      orderBy: 'created_at DESC',
    );
    final journeys = <ReadingPlanJourney>[];
    for (final row in rows) {
      journeys.add(await _loadJourney(database, row));
    }
    return journeys;
  }

  Future<void> updateJourneyPreferences(
    String journeyId,
    ReadingPlanPreferences preferences,
  ) async {
    _validatePreferences(preferences);
    final database = await _openDatabase();
    await database.transaction((transaction) async {
      final journeys = await transaction.query(
        'reading_plan_journeys',
        columns: ['journey_id'],
        where: 'journey_id = ? AND $_userWhere',
        whereArgs: [journeyId, ..._userArgs],
        limit: 1,
      );
      if (journeys.isEmpty) {
        throw StateError('The reading journey is not available to this user.');
      }
      await transaction.update(
        'reading_plan_preferences',
        {
          'daily_reminder_enabled': preferences.dailyReminderEnabled ? 1 : 0,
          'reminder_hour': preferences.reminderHour,
          'reminder_minute': preferences.reminderMinute,
          'adaptive_scheduling_enabled':
              preferences.adaptiveSchedulingEnabled ? 1 : 0,
          'reading_ahead_enabled': preferences.readingAheadEnabled ? 1 : 0,
        },
        where: 'journey_id = ?',
        whereArgs: [journeyId],
      );
      await transaction.update(
        'reading_plan_journeys',
        {
          'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        },
        where: 'journey_id = ? AND $_userWhere',
        whereArgs: [journeyId, ..._userArgs],
      );
    });
  }

  Future<ReadingPlanJourney> pauseJourney(String journeyId) async =>
      _setJourneyStatus(
        journeyId,
        ReadingJourneyStatus.paused,
        pausedAt: DateTime.now().toUtc(),
      );

  Future<ReadingPlanJourney> resumeJourney(String journeyId) async =>
      _setJourneyStatus(journeyId, ReadingJourneyStatus.active);

  Future<ReadingPlanJourney> archiveJourney(String journeyId) async =>
      _setJourneyStatus(
        journeyId,
        ReadingJourneyStatus.cancelled,
        cancelledAt: DateTime.now().toUtc(),
      );

  Future<ReadingPlanJourney> _setJourneyStatus(
    String journeyId,
    ReadingJourneyStatus status, {
    DateTime? pausedAt,
    DateTime? cancelledAt,
  }) async {
    final database = await _openDatabase();
    await database.transaction((transaction) async {
      final List<String> allowedStatuses;
      switch (status) {
        case ReadingJourneyStatus.paused:
          allowedStatuses = const ['active'];
          break;
        case ReadingJourneyStatus.active:
          allowedStatuses = const ['paused'];
          break;
        case ReadingJourneyStatus.cancelled:
          allowedStatuses = const ['active', 'paused'];
          break;
        default:
          allowedStatuses = const <String>[];
      }
      if (allowedStatuses.isEmpty) {
        throw StateError(
            'The reading journey cannot transition to that state.');
      }
      final placeholders = List.filled(allowedStatuses.length, '?').join(', ');
      final rows = await transaction.query(
        'reading_plan_journeys',
        columns: ['journey_id'],
        where: 'journey_id = ? AND status IN ($placeholders) AND $_userWhere',
        whereArgs: [
          journeyId,
          ...allowedStatuses,
          ..._userArgs,
        ],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError(
            'The reading journey cannot transition to that state.');
      }
      if (status == ReadingJourneyStatus.active) {
        final activeRows = await transaction.query(
          'reading_plan_journeys',
          columns: ['journey_id'],
          where: 'status = ? AND $_userWhere',
          whereArgs: ['active', ..._userArgs],
          limit: 1,
        );
        if (activeRows.isNotEmpty &&
            '${activeRows.single['journey_id']}' != journeyId) {
          throw const ActiveReadingJourneyExistsException();
        }
      }
      final values = <String, Object?>{
        'status': status.name,
        'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        'paused_at': pausedAt == null ? null : _dateKey(pausedAt),
        'cancelled_at': cancelledAt == null ? null : _dateKey(cancelledAt),
      };
      await transaction.update(
        'reading_plan_journeys',
        values,
        where: 'journey_id = ? AND $_userWhere',
        whereArgs: [journeyId, ..._userArgs],
      );
    });
    final journeyRow = await database.query(
      'reading_plan_journeys',
      where: 'journey_id = ? AND $_userWhere',
      whereArgs: [journeyId, ..._userArgs],
      limit: 1,
    );
    return _loadJourney(database, journeyRow.single);
  }

  Future<ReadingPlanJourney> activate(ReadingPlanSchedule schedule,
      {required ReadingPlanConfiguration configuration}) async {
    _validateForPersistence(schedule, configuration);
    _validatePreferences(configuration.preferences);
    final database = await _openDatabase();
    final journeyId = _newJourneyId();
    final startedAt = _dateKey(schedule.startDate);
    final expectedEnd = _dateKey(schedule.expectedCompletionDate);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    await database.transaction((transaction) async {
      final activeRows = await transaction.query(
        'reading_plan_journeys',
        columns: ['journey_id'],
        where: 'status = ? AND $_userWhere',
        whereArgs: ['active', ..._userArgs],
        limit: 1,
      );
      if (activeRows.isNotEmpty) {
        throw const ActiveReadingJourneyExistsException();
      }

      await transaction.insert('reading_plan_journeys', {
        'journey_id': journeyId,
        'user_id': userId,
        'duration_months': schedule.duration.months,
        'arrangement': schedule.arrangement.name,
        'started_at': startedAt,
        'expected_completion_at': expectedEnd,
        'status': ReadingJourneyStatus.active.name,
        'total_chapters': schedule.totalChapters,
        'created_at': now,
        'updated_at': now,
      });
      final preferences = configuration.preferences;
      await transaction.insert('reading_plan_preferences', {
        'journey_id': journeyId,
        'daily_reminder_enabled': preferences.dailyReminderEnabled ? 1 : 0,
        'reminder_hour': preferences.reminderHour,
        'reminder_minute': preferences.reminderMinute,
        'adaptive_scheduling_enabled':
            preferences.adaptiveSchedulingEnabled ? 1 : 0,
        'reading_ahead_enabled': preferences.readingAheadEnabled ? 1 : 0,
      });

      await _insertScheduleAssignments(transaction, journeyId, schedule);
    });

    return ReadingPlanJourney(
      id: journeyId,
      userId: userId,
      duration: schedule.duration,
      arrangement: schedule.arrangement,
      startDate: schedule.startDate,
      expectedCompletionDate: schedule.expectedCompletionDate,
      status: ReadingJourneyStatus.active,
      preferences: configuration.preferences,
      days: schedule.days,
      completedChapterCount: 0,
      totalChapters: schedule.totalChapters,
    );
  }

  Future<void> replaceSchedulePreservingProgress({
    required String journeyId,
    required ReadingPlanSchedule schedule,
  }) async {
    _validateForPersistence(
      schedule,
      ReadingPlanConfiguration(startDate: schedule.startDate),
    );
    final database = await _openDatabase();
    await database.transaction((transaction) async {
      final journeys = await transaction.query(
        'reading_plan_journeys',
        columns: ['duration_months', 'arrangement', 'schedule_version'],
        where: 'journey_id = ? AND status = ? AND $_userWhere',
        whereArgs: [journeyId, 'active', ..._userArgs],
        limit: 1,
      );
      if (journeys.isEmpty) {
        throw StateError('The active reading journey is not available.');
      }
      final journey = journeys.single;
      if (_intValue(journey['duration_months']) != schedule.duration.months ||
          '${journey['arrangement']}' != schedule.arrangement.name) {
        throw ArgumentError(
          'A replacement schedule must keep the journey duration and '
          'reading arrangement.',
        );
      }

      await transaction.delete(
        'reading_plan_chapters',
        where: 'journey_id = ?',
        whereArgs: [journeyId],
      );
      await transaction.delete(
        'reading_plan_days',
        where: 'journey_id = ?',
        whereArgs: [journeyId],
      );
      await _insertScheduleAssignments(transaction, journeyId, schedule);
      await transaction.update(
        'reading_plan_journeys',
        {
          'started_at': _dateKey(schedule.startDate),
          'expected_completion_at': _dateKey(schedule.expectedCompletionDate),
          'schedule_version': _intValue(journey['schedule_version']) + 1,
          'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        },
        where: 'journey_id = ? AND $_userWhere',
        whereArgs: [journeyId, ..._userArgs],
      );
    });
  }

  @override
  Future<void> recordChapterOpened(ChapterOpeningRecord record) async {
    final database = await _openDatabase();
    await database.transaction((transaction) async {
      await _ensureAssignedChapter(
        transaction,
        journeyId: record.journeyId,
        bookOrder: record.bookOrder,
        chapterNumber: record.chapterNumber,
      );
      final existing = await transaction.query(
        'reading_plan_chapter_openings',
        columns: ['journey_id'],
        where: 'journey_id = ? AND book_order = ? AND chapter_number = ?',
        whereArgs: [
          record.journeyId,
          record.bookOrder,
          record.chapterNumber,
        ],
        limit: 1,
      );
      if (existing.isNotEmpty) return;
      await transaction.insert('reading_plan_chapter_openings', {
        'journey_id': record.journeyId,
        'book_order': record.bookOrder,
        'chapter_number': record.chapterNumber,
        'opened_at': record.openedAt.toUtc().millisecondsSinceEpoch,
      });
    });
  }

  @override
  Future<void> confirmChapterCompleted(ChapterCompletionRecord record) async {
    final database = await _openDatabase();
    await database.transaction((transaction) async {
      await _ensureAssignedChapter(
        transaction,
        journeyId: record.journeyId,
        bookOrder: record.bookOrder,
        chapterNumber: record.chapterNumber,
      );
      await transaction.insert(
        'reading_plan_chapter_completions',
        {
          'journey_id': record.journeyId,
          'book_order': record.bookOrder,
          'chapter_number': record.chapterNumber,
          'completed_at': record.completedAt.toUtc().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final countRow = await transaction.rawQuery(
        'SELECT COUNT(*) AS completed_count '
        'FROM reading_plan_chapter_completions WHERE journey_id = ?',
        [record.journeyId],
      );
      final journeyRow = await transaction.query(
        'reading_plan_journeys',
        columns: ['total_chapters'],
        where: 'journey_id = ? AND status = ? AND $_userWhere',
        whereArgs: [record.journeyId, 'active', ..._userArgs],
        limit: 1,
      );
      if (journeyRow.isNotEmpty &&
          _intValue(countRow.single['completed_count']) ==
              _intValue(journeyRow.single['total_chapters'])) {
        final now = DateTime.now().toUtc();
        await transaction.update(
          'reading_plan_journeys',
          {
            'status': ReadingJourneyStatus.completed.name,
            'completed_at': _dateKey(now),
            'updated_at': now.millisecondsSinceEpoch,
          },
          where: 'journey_id = ? AND $_userWhere',
          whereArgs: [record.journeyId, ..._userArgs],
        );
      }
    });
  }

  Future<List<ChapterOpeningRecord>> loadChapterOpenings(
      String journeyId) async {
    final database = await _openDatabase();
    if (!await _journeyBelongsToCurrentUser(database, journeyId)) {
      return const [];
    }
    final rows = await database.query(
      'reading_plan_chapter_openings',
      where: 'journey_id = ?',
      whereArgs: [journeyId],
      orderBy: 'opened_at',
    );
    return rows
        .map((row) => ChapterOpeningRecord(
              journeyId: journeyId,
              bookOrder: _intValue(row['book_order']),
              chapterNumber: _intValue(row['chapter_number']),
              openedAt: DateTime.fromMillisecondsSinceEpoch(
                _intValue(row['opened_at']),
                isUtc: true,
              ),
            ))
        .toList(growable: false);
  }

  Future<List<ChapterCompletionRecord>> loadChapterCompletions(
      String journeyId) async {
    final database = await _openDatabase();
    if (!await _journeyBelongsToCurrentUser(database, journeyId)) {
      return const [];
    }
    final rows = await database.query(
      'reading_plan_chapter_completions',
      where: 'journey_id = ?',
      whereArgs: [journeyId],
      orderBy: 'completed_at',
    );
    return rows
        .map((row) => ChapterCompletionRecord(
              journeyId: journeyId,
              bookOrder: _intValue(row['book_order']),
              chapterNumber: _intValue(row['chapter_number']),
              completedAt: DateTime.fromMillisecondsSinceEpoch(
                _intValue(row['completed_at']),
                isUtc: true,
              ),
            ))
        .toList(growable: false);
  }

  String get _userWhere => userId == null ? 'user_id IS NULL' : 'user_id = ?';

  List<Object?> get _userArgs => userId == null ? const [] : [userId];

  Future<bool> _journeyBelongsToCurrentUser(
    DatabaseExecutor database,
    String journeyId,
  ) async {
    final rows = await database.query(
      'reading_plan_journeys',
      columns: ['journey_id'],
      where: 'journey_id = ? AND $_userWhere',
      whereArgs: [journeyId, ..._userArgs],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<ReadingPlanJourney> _loadJourney(
    DatabaseExecutor database,
    Map<String, Object?> journeyRow,
  ) async {
    final journeyId = '${journeyRow['journey_id']}';
    final preferenceRows = await database.query(
      'reading_plan_preferences',
      where: 'journey_id = ?',
      whereArgs: [journeyId],
      limit: 1,
    );
    if (preferenceRows.isEmpty) {
      throw StateError('Reading journey configuration is missing.');
    }
    final dayRows = await database.query(
      'reading_plan_days',
      where: 'journey_id = ?',
      whereArgs: [journeyId],
      orderBy: 'day_number',
    );
    final chapterRows = await database.query(
      'reading_plan_chapters',
      where: 'journey_id = ?',
      whereArgs: [journeyId],
      orderBy: 'day_number, chapter_position',
    );
    final chaptersByDay = <int, List<ReadingPlanChapter>>{};
    for (final row in chapterRows) {
      final dayNumber = _intValue(row['day_number']);
      chaptersByDay.putIfAbsent(dayNumber, () => []).add(
            ReadingPlanChapter(
              bookId: '${row['book_id']}',
              bookOrder: _intValue(row['book_order']),
              bookName: '${row['book_name']}',
              chapterNumber: _intValue(row['chapter_number']),
              verseCount: _intValue(row['verse_count']),
            ),
          );
    }
    final days = dayRows
        .map((row) => ReadingDayAssignment(
              dayNumber: _intValue(row['day_number']),
              date: _parseDate('${row['reading_date']}'),
              chapters: List.unmodifiable(
                  chaptersByDay[_intValue(row['day_number'])] ?? const []),
              estimatedVerses: _intValue(row['estimated_verses']),
            ))
        .toList(growable: false);
    final preferences = preferenceRows.single;
    final completedCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(*) FROM reading_plan_chapter_completions '
          'WHERE journey_id = ?',
          [journeyId],
        )) ??
        0;
    return ReadingPlanJourney(
      id: journeyId,
      userId: journeyRow['user_id'] as String?,
      duration: ReadingPlanDuration.fromMonths(
          _intValue(journeyRow['duration_months'])),
      arrangement:
          ReadingArrangement.values.byName('${journeyRow['arrangement']}'),
      startDate: _parseDate('${journeyRow['started_at']}'),
      expectedCompletionDate:
          _parseDate('${journeyRow['expected_completion_at']}'),
      status: ReadingJourneyStatus.values.byName('${journeyRow['status']}'),
      preferences: ReadingPlanPreferences(
        dailyReminderEnabled:
            _intValue(preferences['daily_reminder_enabled']) == 1,
        reminderHour: _intValue(preferences['reminder_hour']),
        reminderMinute: _intValue(preferences['reminder_minute']),
        adaptiveSchedulingEnabled:
            _intValue(preferences['adaptive_scheduling_enabled']) == 1,
        readingAheadEnabled:
            _intValue(preferences['reading_ahead_enabled']) == 1,
      ),
      days: days,
      completedChapterCount: completedCount,
      totalChapters: _intValue(journeyRow['total_chapters']),
      completedAt: _optionalDate(journeyRow['completed_at']),
      pausedAt: _optionalDate(journeyRow['paused_at']),
      scheduleVersion: _intValue(journeyRow['schedule_version']),
    );
  }

  Future<void> _ensureAssignedChapter(
    DatabaseExecutor database, {
    required String journeyId,
    required int bookOrder,
    required int chapterNumber,
  }) async {
    final journeyRows = await database.query(
      'reading_plan_journeys',
      columns: ['journey_id'],
      where: 'journey_id = ? AND $_userWhere',
      whereArgs: [journeyId, ..._userArgs],
      limit: 1,
    );
    if (journeyRows.isEmpty) {
      throw StateError('The reading journey is not available to this user.');
    }
    final chapterRows = await database.query(
      'reading_plan_chapters',
      columns: ['chapter_number'],
      where: 'journey_id = ? AND book_order = ? AND chapter_number = ?',
      whereArgs: [journeyId, bookOrder, chapterNumber],
      limit: 1,
    );
    if (chapterRows.isEmpty) {
      throw ArgumentError(
        'The chapter is not assigned to this reading journey.',
      );
    }
  }

  Future<void> _insertScheduleAssignments(
    DatabaseExecutor database,
    String journeyId,
    ReadingPlanSchedule schedule,
  ) async {
    for (final day in schedule.days) {
      await database.insert('reading_plan_days', {
        'journey_id': journeyId,
        'day_number': day.dayNumber,
        'reading_date': _dateKey(day.date),
        'estimated_verses': day.estimatedVerses,
      });
      for (var index = 0; index < day.chapters.length; index++) {
        final chapter = day.chapters[index];
        await database.insert('reading_plan_chapters', {
          'journey_id': journeyId,
          'day_number': day.dayNumber,
          'chapter_position': index,
          'book_id': chapter.bookId,
          'book_order': chapter.bookOrder,
          'book_name': chapter.bookName,
          'chapter_number': chapter.chapterNumber,
          'verse_count': chapter.verseCount,
        });
      }
    }
  }

  void _validateForPersistence(
    ReadingPlanSchedule schedule,
    ReadingPlanConfiguration configuration,
  ) {
    if (schedule.arrangement == ReadingArrangement.chronological ||
        schedule.totalChapters != 1189 ||
        schedule.days.isEmpty ||
        !_sameDate(schedule.startDate, configuration.startDate) ||
        !_sameDate(schedule.days.first.date, schedule.startDate) ||
        !_sameDate(
          schedule.days.last.date,
          schedule.expectedCompletionDate,
        ) ||
        !_sameDate(
          ReadingScheduleEngine.addCalendarMonths(
            schedule.startDate,
            schedule.duration.months,
          ),
          schedule.expectedCompletionDate,
        )) {
      throw ArgumentError('The reading plan schedule is invalid.');
    }
    final keys = <String>{};
    var chapterCount = 0;
    for (var dayIndex = 0; dayIndex < schedule.days.length; dayIndex++) {
      final day = schedule.days[dayIndex];
      if (day.dayNumber != dayIndex + 1 ||
          !_sameDate(
            day.date,
            DateTime(schedule.startDate.year, schedule.startDate.month,
                schedule.startDate.day + dayIndex),
          ) ||
          day.chapters.isEmpty) {
        throw ArgumentError(
            'The reading plan has an invalid daily assignment.');
      }
      for (final chapter in day.chapters) {
        if (chapter.bookOrder < 1 ||
            chapter.bookOrder > 66 ||
            chapter.chapterNumber < 1 ||
            !keys.add(chapter.uniqueKey)) {
          throw ArgumentError(
            'The reading plan contains an invalid or duplicate chapter.',
          );
        }
        chapterCount++;
      }
    }
    if (chapterCount != schedule.totalChapters || keys.length != 1189) {
      throw ArgumentError(
        'The reading plan must assign every Bible chapter exactly once.',
      );
    }
    final canonicalCatalog =
        schedule.days.expand((day) => day.chapters).toList()
          ..sort((left, right) {
            final byBook = left.bookOrder.compareTo(right.bookOrder);
            return byBook != 0
                ? byBook
                : left.chapterNumber.compareTo(right.chapterNumber);
          });
    const ReadingScheduleEngine().validate(schedule, canonicalCatalog);
  }

  void _validatePreferences(ReadingPlanPreferences preferences) {
    if (preferences.reminderHour < 0 ||
        preferences.reminderHour > 23 ||
        preferences.reminderMinute < 0 ||
        preferences.reminderMinute > 59) {
      throw ArgumentError('The preferred reminder time is invalid.');
    }
  }

  String _newJourneyId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    return 'reading-$timestamp-${_idCounter++}';
  }

  String _dateKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  DateTime _parseDate(String date) {
    final parsed = DateTime.parse(date);
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  DateTime? _optionalDate(Object? value) {
    if (value == null) return null;
    final text = '$value';
    if (text.isEmpty) return null;
    return _parseDate(text);
  }

  bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  int _intValue(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? 0;
}
