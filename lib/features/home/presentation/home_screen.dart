import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/design/eden_state_widgets.dart';
import '../../../app/providers/user_data_providers.dart';
import '../../study/data/user_study_repository.dart';
import '../domain/home_dashboard.dart';
import 'widgets/home_widgets.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(homeDashboardProvider);
    return dashboard.when(
      loading: () => const EdenLoadingState(message: 'Preparing your Scripture home'),
      error: (error, _) => EdenErrorState(
        title: 'Home data is unavailable',
        message: '$error',
      ),
      data: (data) => _HomeContent(data: data),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({required this.data});

  final HomeDashboardData data;

  @override
  Widget build(BuildContext context) {
    final nextStep = const HomeRecommendationService().nextStep(data);
    final progress = data.studySummary.progress;
    final hasStudy = data.studySummary.bookmarkCount + data.studySummary.highlightCount + data.studySummary.noteCount > 0;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
            padding: const EdgeInsets.fromLTRB(EdenSpacing.xl, EdenSpacing.lg, EdenSpacing.xl, EdenSpacing.xxxl),
            children: [
              Text(_greeting(DateTime.now()), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: EdenSpacing.sm),
              Text('A quiet place to read, study, and understand Scripture.', style: Theme.of(context).textTheme.bodyLarge),
              if (data.isOffline) ...[
                const SizedBox(height: EdenSpacing.md),
                const _OfflineNotice(),
              ],
              const SizedBox(height: EdenSpacing.xxxl),
              const HomeSectionTitle(title: 'Daily Verse'),
              DailyVerseCard(snapshot: AsyncSnapshot.withData(ConnectionState.done, data.dailyVerse)),
              ContinueReadingCard(progress: progress),
              const HomeSectionTitle(title: 'Study'),
              const QuickActions(),
              const SizedBox(height: EdenSpacing.lg),
              hasStudy
                  ? _StudySummary(summary: data.studySummary)
                  : const HomeEmptyCard(title: 'Save what you discover', message: 'Long-press a verse to create a bookmark, highlight, or note.', icon: Icons.collections_bookmark_outlined),
              const SizedBox(height: EdenSpacing.lg),
              const HomeEmptyCard(title: 'Take one passage deeper', message: 'Open Bible Research to explore the source-backed domains available in this database edition.', icon: Icons.explore_outlined),
              const HomeSectionTitle(title: 'Eden AI'),
              const HomeAiCard(),
              const SizedBox(height: EdenSpacing.lg),
              _NextStepCard(recommendation: nextStep),
            ],
        ),
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(Icons.cloud_off_outlined, size: 18, color: colors.onSurfaceVariant),
        const SizedBox(width: EdenSpacing.sm),
        Expanded(
          child: Text(
            'Offline mode · Bible and saved study remain available.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _NextStepCard extends StatelessWidget {
  const _NextStepCard({required this.recommendation});

  final HomeRecommendation recommendation;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(EdenRadius.medium),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: EdenSpacing.lg, vertical: EdenSpacing.sm),
      leading: const Icon(Icons.next_plan_outlined, size: 30),
      title: Text(recommendation.title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      subtitle: Text(recommendation.subtitle),
      trailing: const Icon(Icons.arrow_forward_rounded),
      onTap: () => context.go(recommendation.route),
    ),
  );
}

class _StudySummary extends StatelessWidget {
  const _StudySummary({required this.summary});

  final UserStudySummary summary;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(EdenRadius.medium),
    ),
    child: Padding(padding: const EdgeInsets.all(EdenSpacing.lg), child: Wrap(spacing: EdenSpacing.xxl, runSpacing: EdenSpacing.md, children: [
    _Count(label: 'Bookmarks', value: summary.bookmarkCount),
    _Count(label: 'Highlights', value: summary.highlightCount),
    _Count(label: 'Notes', value: summary.noteCount),
  ])));
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('$value', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)), Text(label)]);
}

String _greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  if (now.hour < 21) return 'Good evening';
  return 'Good night';
}
