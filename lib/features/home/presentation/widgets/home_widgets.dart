import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/widgets/eden_brand_icon.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/app_theme.dart';
import '../../../../core/database/database_models.dart';
import '../../../bible/presentation/bible_reference_navigation.dart';
import '../../../study/data/user_study_repository.dart';

class HomeSectionTitle extends StatelessWidget {
  const HomeSectionTitle({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding:
            const EdgeInsets.only(top: EdenSpacing.xxl, bottom: EdenSpacing.md),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
      );
}

class DailyVerseCard extends StatelessWidget {
  const DailyVerseCard({required this.snapshot, super.key});

  final AsyncSnapshot<BibleVerse?> snapshot;

  @override
  Widget build(BuildContext context) {
    final verse = snapshot.data;
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(left: BorderSide(color: colors.primary, width: 4)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            EdenSpacing.xxl, EdenSpacing.xxl, EdenSpacing.xxl, EdenSpacing.lg),
        child: snapshot.connectionState != ConnectionState.done
            ? const SizedBox(
                height: 120, child: Center(child: CircularProgressIndicator()))
            : verse == null
                ? const _DailyVerseUnavailable()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SCRIPTURE FOR TODAY',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8)),
                      const SizedBox(height: EdenSpacing.sm),
                      Text('${verse.book} ${verse.chapter}:${verse.verse}',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w700)),
                      const SizedBox(height: EdenSpacing.lg),
                      Text(verse.text,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                  height: 1.35, fontWeight: FontWeight.w600)),
                      const SizedBox(height: EdenSpacing.sm),
                      Text(_todayLabel(),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant)),
                      const SizedBox(height: EdenSpacing.lg),
                      Wrap(
                        spacing: EdenSpacing.sm,
                        runSpacing: EdenSpacing.sm,
                        children: [
                          FilledButton.icon(
                            onPressed: () => openBibleReference(
                              context,
                              book: verse.book,
                              chapter: verse.chapter,
                              verse: verse.verse,
                              translation: 'KJV',
                            ),
                            icon: const Icon(Icons.menu_book_rounded),
                            label: const Text('Read'),
                          ),
                          IconButton(
                              tooltip: 'Copy verse',
                              onPressed: () => _copyVerse(context, verse),
                              icon: const Icon(Icons.copy_rounded)),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }

  String _todayLabel() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }
}

class _DailyVerseUnavailable extends StatelessWidget {
  const _DailyVerseUnavailable();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 120,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Daily Scripture is unavailable in this database edition.',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      );
}

class ContinueReadingCard extends StatelessWidget {
  const ContinueReadingCard({required this.progress, super.key});

  final ReadingProgress? progress;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(EdenRadius.medium),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: EdenSpacing.lg, vertical: EdenSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                    top: EdenSpacing.xs, bottom: EdenSpacing.xs),
                child: Text('Continue Reading',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.play_circle_outline_rounded,
                    color: Theme.of(context).colorScheme.primary, size: 34),
                title: Text(
                    progress == null ? 'Start reading' : 'Resume reading',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                subtitle: Text(progress == null
                    ? 'No saved reading position yet. Open the offline Bible reader.'
                    : '${progress!.book} ${progress!.chapter} · Pick up where you left off'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.go('/bible'),
              ),
            ],
          ),
        ),
      );
}

class QuickActions extends StatelessWidget {
  const QuickActions({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: EdenSpacing.sm,
        runSpacing: EdenSpacing.sm,
        children: [
          _Action(
              icon: const Icon(Icons.menu_book_rounded),
              label: 'Read Bible',
              route: '/bible'),
          _Action(
              icon: const Icon(Icons.search_rounded),
              label: 'Search Scripture',
              route: '/bible/search'),
          _Action(
              icon: const EdenBrandIcon(),
              label: 'Ask Eden AI',
              route: '/eden-ai'),
        ],
      );
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.route});

  final Widget icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 158,
        child: OutlinedButton.icon(
          onPressed: () => context.go(route),
          icon: icon,
          label: Text(label, overflow: TextOverflow.ellipsis),
        ),
      );
}

class HomeAiCard extends StatelessWidget {
  const HomeAiCard({super.key});

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(EdenRadius.large),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
              horizontal: EdenSpacing.lg, vertical: EdenSpacing.sm),
          leading: const EdenBrandIcon(size: 26),
          title: Text('Ask Eden AI',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          subtitle: const Text(
              'Create an account to unlock authenticated AI Bible research.'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.go('/eden-ai'),
        ),
      );
}

class HomeEmptyCard extends StatelessWidget {
  const HomeEmptyCard(
      {required this.title,
      required this.message,
      required this.icon,
      super.key});

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(EdenRadius.medium),
        ),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: EdenSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: EdenSpacing.xs),
                    Text(message),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

void _copyVerse(BuildContext context, BibleVerse verse) {
  Clipboard.setData(ClipboardData(
      text: '${verse.book} ${verse.chapter}:${verse.verse}\n${verse.text}'));
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Verse copied')));
}
