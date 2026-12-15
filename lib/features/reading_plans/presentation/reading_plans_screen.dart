import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../data/reading_plan_providers.dart';
import '../domain/reading_plan_models.dart';

class ReadingPlansScreen extends ConsumerStatefulWidget {
  const ReadingPlansScreen({super.key});

  @override
  ConsumerState<ReadingPlansScreen> createState() => _ReadingPlansScreenState();
}

class _ReadingPlansScreenState extends ConsumerState<ReadingPlansScreen> {
  ReadingPlanDuration _duration = ReadingPlanDuration.oneYear;
  ReadingArrangement _arrangement = ReadingArrangement.canonical;

  @override
  Widget build(BuildContext context) {
    final activeJourney = ref.watch(activeReadingJourneyProvider);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            EdenSpacing.xl,
            EdenSpacing.lg,
            EdenSpacing.xl,
            EdenSpacing.xxxl,
          ),
          children: [
            Text(
              'Bible Reading Plans',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.sm),
            Text(
              'Choose a pace and reading approach for your journey through '
              'all 66 books of the Bible.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: EdenSpacing.xxl),
            Text(
              'Active Journey',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.sm),
            activeJourney.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => _ActiveJourneyLoadError(
                message: '$error',
                onRetry: () => ref.invalidate(activeReadingJourneyProvider),
              ),
              data: (journey) => journey == null
                  ? const _NoActiveJourneyCard()
                  : _CurrentJourneyCard(
                      journey: journey,
                      onOpen: () => context.push('/reading-plans/active'),
                    ),
            ),
            const SizedBox(height: EdenSpacing.xxl),
            Text(
              'Choose Your Duration',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.sm),
            Text(
              'Each pace uses calendar months. Daily assignments vary to '
              'respect the reading sequence and chapter lengths.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: EdenSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 620 ? 3 : 2;
                final itemWidth =
                    (constraints.maxWidth - EdenSpacing.sm * (columns - 1)) /
                        columns;
                return Wrap(
                  spacing: EdenSpacing.sm,
                  runSpacing: EdenSpacing.sm,
                  children: [
                    for (final duration in ReadingPlanDuration.values)
                      SizedBox(
                        width: itemWidth,
                        child: _DurationOption(
                          duration: duration,
                          selected: _duration == duration,
                          onTap: () => setState(() => _duration = duration),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: EdenSpacing.xxl),
            Text(
              'Choose Your Reading Arrangement',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.md),
            for (final arrangement in ReadingArrangement.values)
              Padding(
                padding: const EdgeInsets.only(bottom: EdenSpacing.sm),
                child: _ArrangementOption(
                  arrangement: arrangement,
                  selected: _arrangement == arrangement,
                  onTap: () => setState(() => _arrangement = arrangement),
                ),
              ),
            if (_arrangement == ReadingArrangement.chronological) ...[
              const SizedBox(height: EdenSpacing.sm),
              const _ChronologyNotice(),
            ],
            const SizedBox(height: EdenSpacing.lg),
            activeJourney.when(
              loading: () => const FilledButton(
                onPressed: null,
                child: Text('Loading active journey…'),
              ),
              error: (_, __) => const FilledButton(
                onPressed: null,
                child: Text('Journey status unavailable'),
              ),
              data: (journey) => FilledButton.icon(
                onPressed: () {
                  if (journey != null) {
                    context.push('/reading-plans/active');
                    return;
                  }
                  context.push(
                    '/reading-plans/preview'
                    '?duration=${_duration.name}'
                    '&arrangement=${_arrangement.name}',
                  );
                },
                icon: Icon(
                  journey == null
                      ? Icons.tune_rounded
                      : Icons.auto_stories_rounded,
                ),
                label: Text(
                  journey == null
                      ? 'Preview This Journey'
                      : 'View Active Journey',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DurationOption extends StatelessWidget {
  const _DurationOption({
    required this.duration,
    required this.selected,
    required this.onTap,
  });

  final ReadingPlanDuration duration;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${duration.title}. ${duration.intensity}',
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(EdenRadius.medium),
        child: InkWell(
          borderRadius: BorderRadius.circular(EdenRadius.medium),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 92),
            padding: const EdgeInsets.all(EdenSpacing.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(EdenRadius.medium),
              border: Border.all(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        duration.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: selected ? colors.primary : null,
                            ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check_circle_rounded,
                          size: 18, color: colors.primary),
                  ],
                ),
                const SizedBox(height: EdenSpacing.xs),
                Text(
                  duration.intensity,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArrangementOption extends StatelessWidget {
  const _ArrangementOption({
    required this.arrangement,
    required this.selected,
    required this.onTap,
  });

  final ReadingArrangement arrangement;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${arrangement.title}. ${arrangement.description} ${arrangement.approach}',
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(EdenRadius.medium),
        child: InkWell(
          borderRadius: BorderRadius.circular(EdenRadius.medium),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(EdenSpacing.lg),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(EdenRadius.medium),
              border: Border.all(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: EdenSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        arrangement.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: EdenSpacing.xs),
                      Text(arrangement.description),
                      const SizedBox(height: EdenSpacing.xs),
                      Text(
                        arrangement.approach,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoActiveJourneyCard extends StatelessWidget {
  const _NoActiveJourneyCard();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(EdenSpacing.lg),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(EdenRadius.medium),
        ),
        child: const Text(
          'You do not have an active reading journey yet. '
          'Choose a duration and arrangement below to begin.',
        ),
      );
}

class _CurrentJourneyCard extends StatelessWidget {
  const _CurrentJourneyCard({
    required this.journey,
    required this.onOpen,
  });

  final ReadingPlanJourney journey;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.auto_stories_rounded),
          title:
              Text('${journey.duration.title} · ${journey.arrangement.title}'),
          subtitle: Text(
            '${(journey.completionFraction * 100).round()}% complete · '
            '${journey.completedChapterCount} of ${journey.totalChapters} chapters',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onOpen,
        ),
      );
}

class _ActiveJourneyLoadError extends StatelessWidget {
  const _ActiveJourneyLoadError({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(EdenSpacing.lg),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(EdenRadius.medium),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Could not load journey status: $message'),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      );
}

class _ChronologyNotice extends StatelessWidget {
  const _ChronologyNotice();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(EdenSpacing.md),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(EdenRadius.medium),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded),
            SizedBox(width: EdenSpacing.sm),
            Expanded(
              child: Text(
                'Chronological selection is available, but a verified '
                'chapter-order source is not included yet. No schedule will '
                'be invented.',
              ),
            ),
          ],
        ),
      );
}

class InvalidReadingPlanRouteScreen extends StatelessWidget {
  const InvalidReadingPlanRouteScreen({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This reading plan selection is not valid.'),
              const SizedBox(height: EdenSpacing.md),
              FilledButton(
                onPressed: () => context.go('/reading-plans'),
                child: const Text('Choose a reading plan'),
              ),
            ],
          ),
        ),
      );
}
