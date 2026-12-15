import 'dart:io';

import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_search_repository.dart';
import 'package:eden_bible/features/reading_plans/data/reading_plan_schedule_service.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_plan_models.dart';
import 'package:eden_bible/features/reading_plans/domain/reading_schedule_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  late EdenDatabaseService databaseService;
  late ReadingPlanScheduleService scheduleService;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('eden_plan_corpus_');
    databaseService = EdenDatabaseService(
      documentsDirectoryProvider: () async => directory,
    );
    scheduleService = ReadingPlanScheduleService(
      BibleSearchRepository(databaseService),
    );
  });

  tearDownAll(() async {
    await databaseService.close();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('generates all available combinations from the packaged KJV catalog',
      () async {
    for (final duration in ReadingPlanDuration.values) {
      for (final arrangement in ReadingArrangement.values) {
        if (arrangement == ReadingArrangement.chronological) {
          await expectLater(
            scheduleService.generate(
              duration: duration,
              arrangement: arrangement,
              startDate: DateTime(2024, 2, 29),
            ),
            throwsA(isA<ChronologicalDatasetUnavailableException>()),
          );
          continue;
        }

        final schedule = await scheduleService.generate(
          duration: duration,
          arrangement: arrangement,
          startDate: DateTime(2024, 2, 29),
        );
        final chapters = schedule.days.expand((day) => day.chapters).toList();
        expect(schedule.totalChapters, 1189);
        expect(chapters, hasLength(1189));
        expect(
          chapters.map((chapter) => chapter.uniqueKey).toSet(),
          hasLength(1189),
        );
        expect(
          chapters.map((chapter) => chapter.bookOrder).toSet(),
          hasLength(66),
        );
        if (arrangement == ReadingArrangement.canonical) {
          expect(chapters.first.bookName, 'Genesis');
          expect(chapters.last.bookName, 'Revelation');
        }
      }
    }
  });
}
