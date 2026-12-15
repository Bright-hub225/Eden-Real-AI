import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../data/reading_plan_providers.dart';
import '../domain/reading_journey_progress.dart';

class ReadingJourneyHomeCard extends ConsumerWidget {
  const ReadingJourneyHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(readingJourneyProgressProvider);
    return progress.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => _JourneyErrorCard(
        onRetry: () {
          ref.invalidate(activeReadingJourneyProvider);
          ref.invalidate(readingJourneyProgressProvider);
        },
      ),
      data: (journeyProgress) => journeyProgress == null
          ? const _StartJourneyCard()
          : _ActiveJourneyCard(progress: journeyProgress),
    );
  }
}

class _StartJourneyCard extends StatelessWidget {
  const _StartJourneyCard();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(EdenRadius.large),
      child: InkWell(
        borderRadius: BorderRadius.circular(EdenRadius.large),
        onTap: () => context.push('/reading-plans'),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.lg),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(EdenRadius.medium),
                ),
                child: Icon(Icons.menu_book_rounded, color: colors.primary),
              ),
              const SizedBox(width: EdenSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bible Reading Journey',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: EdenSpacing.xs),
                    Text(
                      'Your journey through the Bible starts here.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: EdenSpacing.xs),
                    Text(
                      'Choose a reading plan that fits your schedule and '
                      'discover the entire Bible at your own pace.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: EdenSpacing.sm),
              Icon(Icons.chevron_right_rounded, color: colors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveJourneyCard extends StatelessWidget {
  const _ActiveJourneyCard({required this.progress});

  final ReadingJourneyProgress progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final journey = progress.journey;
    final today = progress.dayForDate(DateTime.now());
    final percent = (progress.completionFraction * 100).round();
    final todayStatus = today == null
        ? 'No reading scheduled today'
        : today.isComplete
            ? 'Today’s reading is complete'
            : '${today.completedChapterCount} of '
                '${today.totalChapterCount} chapters complete today';
    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(EdenRadius.large),
      child: InkWell(
        borderRadius: BorderRadius.circular(EdenRadius.large),
        onTap: () => context.push('/reading-plans/active'),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_stories_rounded, color: colors.primary),
                  const SizedBox(width: EdenSpacing.sm),
                  Expanded(
                    child: Text(
                      'Bible Reading Journey',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.primary),
                ],
              ),
              const SizedBox(height: EdenSpacing.sm),
              Text(
                '${journey.duration.title} · ${journey.arrangement.title}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: EdenSpacing.sm),
              Semantics(
                label: '$percent percent complete, '
                    '${progress.completedChapterCount} of '
                    '${progress.totalAssignedChapterCount} chapters',
                child: LinearProgressIndicator(
                  value: progress.completionFraction.clamp(0, 1),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(EdenRadius.pill),
                ),
              ),
              const SizedBox(height: EdenSpacing.xs),
              Text(
                '$percent% · ${progress.completedChapterCount} of '
                '${progress.totalAssignedChapterCount} chapters completed · '
                '${progress.remainingChapterCount} remaining',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: EdenSpacing.xs),
              Text(
                'Day ${journey.journeyDayAt(DateTime.now())} of '
                '${journey.days.length} · ${journey.duration.title}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: EdenSpacing.xs),
              Text(
                todayStatus,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => context.push('/reading-plans/active'),
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('Continue Reading'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyErrorCard extends StatelessWidget {
  const _JourneyErrorCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(EdenRadius.large),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.lg),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded,
                  color: Theme.of(context).colorScheme.error),
              const SizedBox(width: EdenSpacing.md),
              const Expanded(
                child: Text('Your reading journey could not be loaded.'),
              ),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}
