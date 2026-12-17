import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/design/eden_state_widgets.dart';
import '../../../app/providers/user_data_providers.dart';
import '../../../core/database/eden_database_service.dart';
import '../../study/data/user_study_repository.dart';
import '../../reading_plans/presentation/reading_journey_home_card.dart';
import '../domain/home_dashboard.dart';
import 'widgets/home_widgets.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(homeDashboardProvider);
    return dashboard.when(
      loading: () => ValueListenableBuilder<int?>(
        valueListenable: EdenDatabaseService.databaseCopyProgress,
        builder: (context, bytesCopied, _) => bytesCopied == null
            ? const EdenLoadingState(
                message: 'Preparing your Scripture home',
              )
            : _DatabaseCopyLoadingState(bytesCopied: bytesCopied),
      ),
      error: (error, _) => EdenErrorState(
        title: 'Home data is unavailable',
        message: '$error',
      ),
      data: (data) => _HomeContent(data: data),
    );
  }
}

class _DatabaseCopyLoadingState extends StatelessWidget {
  const _DatabaseCopyLoadingState({required this.bytesCopied});

  final int bytesCopied;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final copiedMiB = (bytesCopied / (1024 * 1024)).toStringAsFixed(0);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Preparing the Bible database',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: EdenSpacing.md),
              const LinearProgressIndicator(),
              const SizedBox(height: EdenSpacing.sm),
              Text(
                '$copiedMiB MiB copied',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({required this.data});

  final HomeDashboardData data;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).shortestSide < 600;
    final nextStep = const HomeRecommendationService().nextStep(data);
    final progress = data.studySummary.progress;
    final hasStudy = data.studySummary.bookmarkCount +
            data.studySummary.highlightCount +
            data.studySummary.noteCount >
        0;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            compact ? EdenSpacing.md : EdenSpacing.xl,
            compact ? EdenSpacing.sm : EdenSpacing.lg,
            compact ? EdenSpacing.md : EdenSpacing.xl,
            compact ? EdenSpacing.xl : EdenSpacing.xxxl,
          ),
          children: [
            Text(_greeting(DateTime.now()),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: compact ? 24 : null,
                      fontWeight: FontWeight.w800,
                    )),
            const SizedBox(height: EdenSpacing.sm),
            Text('A quiet place to read, study, and understand Scripture.',
                style: compact
                    ? Theme.of(context).textTheme.bodyMedium
                    : Theme.of(context).textTheme.bodyLarge),
            SizedBox(height: compact ? EdenSpacing.lg : EdenSpacing.xxxl),
            ReadingJourneyHomeCard(compact: compact),
            SizedBox(height: compact ? EdenSpacing.sm : EdenSpacing.lg),
            HomeSectionTitle(title: 'Daily Verse', compact: compact),
            DailyVerseCard(
                snapshot: AsyncSnapshot.withData(
                    ConnectionState.done, data.dailyVerse),
                compact: compact),
            ContinueReadingCard(progress: progress, compact: compact),
            HomeSectionTitle(title: 'Study', compact: compact),
            QuickActions(compact: compact),
            SizedBox(height: compact ? EdenSpacing.sm : EdenSpacing.lg),
            hasStudy
                ? _StudySummary(summary: data.studySummary, compact: compact)
                : HomeEmptyCard(
                    title: 'Save what you discover',
                    message:
                        'Long-press a verse to create a bookmark, highlight, or note.',
                    icon: Icons.collections_bookmark_outlined,
                    compact: compact),
            HomeSectionTitle(title: 'Eden AI', compact: compact),
            HomeAiCard(compact: compact),
            SizedBox(height: compact ? EdenSpacing.sm : EdenSpacing.lg),
            if (data.studySummary.progress == null)
              _NextStepCard(recommendation: nextStep, compact: compact),
          ],
        ),
      ),
    );
  }
}

class _NextStepCard extends StatelessWidget {
  const _NextStepCard({
    required this.recommendation,
    required this.compact,
  });

  final HomeRecommendation recommendation;
  final bool compact;

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(EdenRadius.medium),
        child: ListTile(
          contentPadding: EdgeInsets.symmetric(
            horizontal: compact ? EdenSpacing.md : EdenSpacing.lg,
            vertical: compact ? EdenSpacing.xs : EdenSpacing.sm,
          ),
          leading: Icon(
            Icons.next_plan_outlined,
            size: compact ? 26 : 30,
          ),
          title: Text(recommendation.title,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          subtitle: Text(
            recommendation.subtitle,
            style: compact ? Theme.of(context).textTheme.bodySmall : null,
          ),
          trailing: const Icon(Icons.arrow_forward_rounded),
          onTap: () => context.go(recommendation.route),
        ),
      );
}

class _StudySummary extends StatelessWidget {
  const _StudySummary({required this.summary, required this.compact});

  final UserStudySummary summary;
  final bool compact;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(EdenRadius.medium),
      ),
      child: Padding(
          padding: EdgeInsets.all(
            compact ? EdenSpacing.md : EdenSpacing.lg,
          ),
          child: Wrap(
              spacing: compact ? EdenSpacing.lg : EdenSpacing.xxl,
              runSpacing: compact ? EdenSpacing.sm : EdenSpacing.md,
              children: [
                _Count(
                  label: 'Bookmarks',
                  value: summary.bookmarkCount,
                  type: UserStudyRecordType.bookmark,
                ),
                _Count(
                  label: 'Highlights',
                  value: summary.highlightCount,
                  type: UserStudyRecordType.highlight,
                ),
                _Count(
                  label: 'Notes',
                  value: summary.noteCount,
                  type: UserStudyRecordType.note,
                ),
              ])));
}

class _Count extends StatelessWidget {
  const _Count({
    required this.label,
    required this.value,
    required this.type,
  });

  final String label;
  final int value;
  final UserStudyRecordType type;

  @override
  Widget build(BuildContext context) {
    final route = switch (type) {
      UserStudyRecordType.bookmark => '/study/bookmarks',
      UserStudyRecordType.highlight => '/study/highlights',
      UserStudyRecordType.note => '/study/notes',
    };
    return Semantics(
      button: true,
      label: '$label, $value saved',
      child: InkWell(
        borderRadius: BorderRadius.circular(EdenRadius.small),
        onTap: () => context.push(route),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$value',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}

String _greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  if (now.hour < 21) return 'Good evening';
  return 'Good night';
}
