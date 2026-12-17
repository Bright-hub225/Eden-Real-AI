import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../data/reading_plan_providers.dart';
import '../domain/reading_journey_progress.dart';

class ReadingJourneyHomeCard extends ConsumerWidget {
  const ReadingJourneyHomeCard({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(readingJourneyProgressProvider);
    return progress.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => _JourneyErrorCard(
        compact: compact,
        onRetry: () {
          ref.invalidate(activeReadingJourneyProvider);
          ref.invalidate(readingJourneyProgressProvider);
        },
      ),
      data: (journeyProgress) => journeyProgress == null
          ? _StartJourneyCard(compact: compact)
          : _ActiveJourneyCard(progress: journeyProgress, compact: compact),
    );
  }
}

class _StartJourneyCard extends StatelessWidget {
  const _StartJourneyCard({required this.compact});

  final bool compact;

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
          padding: EdgeInsets.all(
            compact ? EdenSpacing.md : EdenSpacing.lg,
          ),
          child: Row(
            children: [
              Container(
                width: compact ? 40 : 46,
                height: compact ? 40 : 46,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(EdenRadius.medium),
                ),
                child: Icon(Icons.menu_book_rounded, color: colors.primary),
              ),
              SizedBox(
                width: compact ? EdenSpacing.sm : EdenSpacing.md,
              ),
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
                      style: (compact
                              ? Theme.of(context).textTheme.bodySmall
                              : Theme.of(context).textTheme.bodyMedium)
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: EdenSpacing.xs),
                    Text(
                      'Choose a reading plan that fits your schedule and '
                      'discover the entire Bible at your own pace.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontSize: compact ? 11 : null,
                            height: compact ? 1.2 : null,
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
  const _ActiveJourneyCard({
    required this.progress,
    required this.compact,
  });

  final ReadingJourneyProgress progress;
  final bool compact;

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
          padding: EdgeInsets.all(
            compact ? EdenSpacing.md : EdenSpacing.lg,
          ),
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
              SizedBox(height: compact ? EdenSpacing.xs : EdenSpacing.sm),
              Text(
                '${journey.duration.title} · ${journey.arrangement.title}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              SizedBox(height: compact ? EdenSpacing.xs : EdenSpacing.sm),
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
                      height: compact ? 1.15 : null,
                    ),
              ),
              const SizedBox(height: EdenSpacing.xs),
              Text(
                'Day ${journey.journeyDayAt(DateTime.now())} of '
                '${journey.days.length} · ${journey.duration.title}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: compact ? 1.15 : null,
                    ),
              ),
              const SizedBox(height: EdenSpacing.xs),
              Text(
                todayStatus,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: compact ? 1.15 : null,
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
  const _JourneyErrorCard({
    required this.onRetry,
    required this.compact,
  });

  final VoidCallback onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(EdenRadius.large),
        child: Padding(
          padding: EdgeInsets.all(
            compact ? EdenSpacing.md : EdenSpacing.lg,
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded,
                  color: Theme.of(context).colorScheme.error),
              SizedBox(
                width: compact ? EdenSpacing.sm : EdenSpacing.md,
              ),
              const Expanded(
                child: Text('Your reading journey could not be loaded.'),
              ),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}
