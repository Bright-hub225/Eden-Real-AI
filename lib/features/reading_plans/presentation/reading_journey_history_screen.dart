import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../data/reading_plan_providers.dart';
import '../domain/reading_plan_models.dart';

class ReadingJourneyHistoryScreen extends ConsumerWidget {
  const ReadingJourneyHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(readingJourneyHistoryProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: history.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text('Journey history could not be loaded: $error'),
          ),
          data: (journeys) => ListView(
            padding: const EdgeInsets.fromLTRB(
              EdenSpacing.xl,
              EdenSpacing.lg,
              EdenSpacing.xl,
              EdenSpacing.xxxl,
            ),
            children: [
              Text(
                'Journey History',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: EdenSpacing.lg),
              if (journeys.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(EdenSpacing.xl),
                    child: Text('You have no previous reading journeys yet.'),
                  ),
                ),
              for (final journey in journeys)
                Padding(
                  padding: const EdgeInsets.only(bottom: EdenSpacing.md),
                  child: _JourneyHistoryCard(
                    journey: journey,
                    onChanged: () {
                      ref.invalidate(readingJourneyHistoryProvider);
                      ref.invalidate(activeReadingJourneyProvider);
                      ref.invalidate(readingJourneyProgressProvider);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyHistoryCard extends ConsumerWidget {
  const _JourneyHistoryCard({
    required this.journey,
    required this.onChanged,
  });

  final ReadingPlanJourney journey;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final percent = (journey.completionFraction * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EdenSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${journey.duration.title} · ${journey.arrangement.title}',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.sm),
            Wrap(
              spacing: EdenSpacing.xl,
              runSpacing: EdenSpacing.sm,
              children: [
                _Fact(
                  label: 'Status',
                  value: _statusLabel(journey.status),
                ),
                _Fact(
                  label: 'Started',
                  value: _formatDate(context, journey.startDate),
                ),
                _Fact(
                  label: 'Finished',
                  value: journey.completedAt == null
                      ? 'Not completed'
                      : _formatDate(context, journey.completedAt!),
                ),
                _Fact(
                  label: 'Progress',
                  value:
                      '$percent% · ${journey.completedChapterCount}/${journey.totalChapters}',
                ),
              ],
            ),
            const SizedBox(height: EdenSpacing.sm),
            LinearProgressIndicator(
              value: journey.completionFraction.clamp(0, 1),
              color: journey.status == ReadingJourneyStatus.completed
                  ? colors.primary
                  : colors.tertiary,
            ),
            const SizedBox(height: EdenSpacing.sm),
            if (journey.status == ReadingJourneyStatus.paused)
              FilledButton(
                onPressed: () => _resume(context, ref),
                child: const Text('Resume journey'),
              ),
            if (journey.status == ReadingJourneyStatus.active)
              Wrap(
                spacing: EdenSpacing.sm,
                children: [
                  TextButton(
                    onPressed: () => context.push('/reading-plans/active'),
                    child: const Text('Open journey'),
                  ),
                  TextButton(
                    onPressed: () => _archive(context, ref),
                    child: const Text('Archive journey'),
                  ),
                ],
              ),
            if (journey.status == ReadingJourneyStatus.completed ||
                journey.status == ReadingJourneyStatus.cancelled)
              TextButton(
                onPressed: () => context.push('/reading-plans'),
                child: const Text('Start a new journey'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _resume(BuildContext context, WidgetRef ref) async {
    await ref.read(readingPlanRepositoryProvider).resumeJourney(journey.id);
    await ref.read(readingPlanReminderServiceProvider).synchronize(
        await ref.read(readingPlanRepositoryProvider).loadActiveJourney());
    onChanged();
  }

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive this journey?'),
        content: const Text(
          'Your assignments and reading history will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep journey'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(readingPlanRepositoryProvider).archiveJourney(journey.id);
    await ref
        .read(readingPlanReminderServiceProvider)
        .cancelJourney(journey.id);
    onChanged();
  }

  String _statusLabel(ReadingJourneyStatus status) => switch (status) {
        ReadingJourneyStatus.active => 'Active',
        ReadingJourneyStatus.completed => 'Completed',
        ReadingJourneyStatus.paused => 'Paused',
        ReadingJourneyStatus.cancelled => 'Archived',
      };
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 170,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
}

String _formatDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);
