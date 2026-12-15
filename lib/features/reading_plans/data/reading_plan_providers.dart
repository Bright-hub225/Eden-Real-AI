import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/authentication_providers.dart';
import '../../../app/providers/database_providers.dart';
import '../../../app/providers/user_data_providers.dart';
import '../domain/adaptive_reading_schedule.dart';
import '../domain/reading_journey_progress.dart';
import '../domain/reading_plan_models.dart';
import 'reading_plan_repository.dart';
import 'reading_plan_reminder_service.dart';
import 'reading_plan_schedule_service.dart';

final readingPlanRepositoryProvider = Provider<ReadingPlanRepository>((ref) {
  final userId = ref.watch(authenticationStateProvider).user?.id;
  return ReadingPlanRepository(
    ref.watch(userDatabaseServiceProvider),
    userId: userId,
  );
});

final activeReadingJourneyProvider = FutureProvider<ReadingPlanJourney?>((ref) {
  return ref.watch(readingPlanRepositoryProvider).loadActiveJourney();
});

final readingJourneyProgressProvider =
    FutureProvider<ReadingJourneyProgress?>((ref) async {
  final journey = await ref.watch(activeReadingJourneyProvider.future);
  if (journey == null) return null;

  final repository = ref.watch(readingPlanRepositoryProvider);
  final openingsFuture = repository.loadChapterOpenings(journey.id);
  final completionsFuture = repository.loadChapterCompletions(journey.id);
  final openings = await openingsFuture;
  final completions = await completionsFuture;
  return ReadingJourneyProgress.fromRecords(
    journey: journey,
    openings: openings,
    completions: completions,
  );
});

final adaptiveReadingProposalProvider =
    FutureProvider<AdaptiveReadingProposal?>((ref) async {
  final progress = await ref.watch(readingJourneyProgressProvider.future);
  if (progress == null) return null;
  if (!progress.journey.preferences.adaptiveSchedulingEnabled) return null;
  return const AdaptiveReadingScheduler()
      .propose(progress: progress, now: DateTime.now());
});

final readingJourneyHistoryProvider =
    FutureProvider<List<ReadingPlanJourney>>((ref) {
  return ref.watch(readingPlanRepositoryProvider).loadJourneyHistory();
});

final readingPlanReminderServiceProvider = Provider<ReadingPlanReminderStore>(
  (ref) => ReadingPlanReminderService(),
);

final readingPlanReminderSyncProvider = FutureProvider<void>((ref) async {
  final journey = await ref.watch(activeReadingJourneyProvider.future);
  await ref.watch(readingPlanReminderServiceProvider).synchronize(journey);
});

typedef ReadingPlanPreviewRequest = ({
  ReadingPlanDuration duration,
  ReadingArrangement arrangement,
  DateTime startDate,
});

final readingPlanPreviewProvider =
    FutureProvider.family<ReadingPlanSchedule, ReadingPlanPreviewRequest>(
        (ref, request) {
  return ref.watch(readingPlanScheduleServiceProvider).generate(
        duration: request.duration,
        arrangement: request.arrangement,
        startDate: request.startDate,
      );
});

final readingPlanScheduleServiceProvider =
    Provider<ReadingPlanScheduleService>((ref) {
  return ReadingPlanScheduleService(
    ref.watch(bibleSearchRepositoryProvider),
  );
});
