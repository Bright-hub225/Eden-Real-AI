import 'dart:async';

import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:eden_bible/features/home/data/home_activity_service.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _PendingBibleRepository extends BibleRepository {
  _PendingBibleRepository(this.result) : super(EdenDatabaseService());

  final Completer<BibleVerse?> result;
  bool started = false;

  @override
  Future<BibleVerse?> loadDailyVerse({DateTime? date}) {
    started = true;
    return result.future;
  }
}

class _PendingStudyRepository extends UserStudyRepository {
  _PendingStudyRepository(this.result) : super(UserDatabaseService());

  final Completer<UserStudySummary> result;
  bool started = false;

  @override
  Future<UserStudySummary> summary() {
    started = true;
    return result.future;
  }
}

void main() {
  test('Home loads the daily verse and study summary concurrently', () async {
    final bibleResult = Completer<BibleVerse?>();
    final studyResult = Completer<UserStudySummary>();
    final bibleRepository = _PendingBibleRepository(bibleResult);
    final studyRepository = _PendingStudyRepository(studyResult);
    final service = HomeActivityService(bibleRepository, studyRepository);
    final pendingLoad = service.load();

    expect(bibleRepository.started, isTrue);
    expect(studyRepository.started, isTrue);

    const verse = BibleVerse(
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'For God so loved the world',
    );
    const summary = UserStudySummary(
      progress: null,
      bookmarkCount: 0,
      highlightCount: 0,
      noteCount: 0,
    );
    bibleResult.complete(verse);
    studyResult.complete(summary);

    final dashboard = await pendingLoad;
    expect(dashboard.dailyVerse, same(verse));
    expect(dashboard.studySummary, same(summary));
    expect(dashboard.isOffline, isTrue);
  });

  test('Home propagates daily verse failures', () async {
    final bibleResult = Completer<BibleVerse?>();
    final studyResult = Completer<UserStudySummary>();
    final service = HomeActivityService(
      _PendingBibleRepository(bibleResult),
      _PendingStudyRepository(studyResult),
    );
    final pendingLoad = service.load();

    bibleResult.completeError(StateError('Bible query failed'));
    studyResult.complete(const UserStudySummary(
      progress: null,
      bookmarkCount: 0,
      highlightCount: 0,
      noteCount: 0,
    ));

    await expectLater(pendingLoad, throwsA(isA<StateError>()));
  });

  test('Home propagates study summary failures', () async {
    final bibleResult = Completer<BibleVerse?>();
    final studyResult = Completer<UserStudySummary>();
    final service = HomeActivityService(
      _PendingBibleRepository(bibleResult),
      _PendingStudyRepository(studyResult),
    );
    final pendingLoad = service.load();

    bibleResult.complete(null);
    studyResult.completeError(StateError('Study summary query failed'));

    await expectLater(pendingLoad, throwsA(isA<StateError>()));
  });
}
