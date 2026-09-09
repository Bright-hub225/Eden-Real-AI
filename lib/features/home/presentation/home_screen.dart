import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _HomeError(message: 'Home data is unavailable: $error'),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Text(_greeting(DateTime.now()), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('Read. Study. Research Scripture.', style: TextStyle(fontSize: 16)),
        if (data.isOffline) const Padding(padding: EdgeInsets.only(top: 8), child: Text('OFFLINE · Bible and saved study remain available.')),
        const HomeSectionTitle(title: 'Your next step'),
        _NextStepCard(recommendation: nextStep),
        const HomeSectionTitle(title: 'Daily Scripture'),
        DailyVerseCard(snapshot: AsyncSnapshot.withData(ConnectionState.done, data.dailyVerse)),
        const HomeSectionTitle(title: 'Continue your journey'),
        ContinueReadingCard(progress: progress),
        const HomeSectionTitle(title: 'Quick actions'),
        const QuickActions(),
        if (hasStudy) ...[
          const HomeSectionTitle(title: 'My study'),
          _StudySummary(summary: data.studySummary),
        ] else ...[
          const HomeSectionTitle(title: 'My study'),
          const HomeEmptyCard(title: 'Save what you discover', message: 'Long-press a verse to create a bookmark, highlight, or note.', icon: Icons.collections_bookmark_outlined),
        ],
        const HomeSectionTitle(title: 'Eden AI'),
        const HomeAiCard(),
        const HomeSectionTitle(title: 'Scripture Explorer'),
        const HomeEmptyCard(title: 'Take one passage deeper', message: 'Open Bible Research to explore the source-backed domains available in this database edition.', icon: Icons.explore_outlined),
      ],
    );
  }
}

class _NextStepCard extends StatelessWidget {
  const _NextStepCard({required this.recommendation});

  final HomeRecommendation recommendation;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: const Icon(Icons.next_plan_outlined, size: 30),
      title: Text(recommendation.title, style: const TextStyle(fontWeight: FontWeight.w800)),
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
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Wrap(spacing: 24, runSpacing: 12, children: [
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

class _HomeError extends StatelessWidget {
  const _HomeError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center)));
}

String _greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  if (now.hour < 21) return 'Good evening';
  return 'Good night';
}
