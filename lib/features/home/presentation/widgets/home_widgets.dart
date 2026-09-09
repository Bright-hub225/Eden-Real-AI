import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/database/database_models.dart';
import '../../../study/data/user_study_repository.dart';

class HomeSectionTitle extends StatelessWidget {
  const HomeSectionTitle({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
  );
}

class DailyVerseCard extends StatelessWidget {
  const DailyVerseCard({required this.snapshot, super.key});

  final AsyncSnapshot<BibleVerse?> snapshot;

  @override
  Widget build(BuildContext context) {
    final verse = snapshot.data;
    return Card(
      color: Theme.of(context).colorScheme.primary,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: snapshot.connectionState != ConnectionState.done
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(color: Colors.white)))
            : verse == null
                ? const _DailyVerseUnavailable()
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 28),
                    const SizedBox(height: 16),
                    const Text('DAILY SCRIPTURE', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                    const SizedBox(height: 8),
                    Text('${verse.book} ${verse.chapter}:${verse.verse}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(verse.text, style: const TextStyle(color: Colors.white, fontSize: 20, height: 1.35, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(_todayLabel(), style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton.icon(onPressed: () => context.go('/bible'), icon: const Icon(Icons.menu_book_rounded), label: const Text('Read'), style: _lightButtonStyle),
                      OutlinedButton.icon(onPressed: () => context.go('/bible/research'), icon: const Icon(Icons.biotech_rounded), label: const Text('Research'), style: _lightButtonStyle),
                      IconButton(tooltip: 'Copy verse', onPressed: () => _copyVerse(context, verse), icon: const Icon(Icons.copy_rounded, color: Colors.white)),
                      IconButton(tooltip: 'Ask Eden AI', onPressed: () => context.go('/eden-ai'), icon: const Icon(Icons.auto_awesome_rounded, color: Colors.white)),
                    ]),
                  ]),
      ),
    );
  }

  ButtonStyle get _lightButtonStyle => OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54));

  String _todayLabel() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }
}

class _DailyVerseUnavailable extends StatelessWidget {
  const _DailyVerseUnavailable();

  @override
  Widget build(BuildContext context) => const SizedBox(height: 120, child: Align(alignment: Alignment.centerLeft, child: Text('Daily Scripture is unavailable in this database edition.', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700))));
}

class ContinueReadingCard extends StatelessWidget {
  const ContinueReadingCard({required this.progress, super.key});

  final ReadingProgress? progress;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      leading: Icon(Icons.play_circle_outline_rounded, color: Theme.of(context).colorScheme.primary, size: 34),
      title: Text(progress == null ? 'START READING' : 'CONTINUE READING', style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(progress == null ? 'No saved reading position yet. Open the offline Bible reader.' : '${progress!.book} ${progress!.chapter} · Pick up where you left off'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.go('/bible'),
    ),
  );
}

class QuickActions extends StatelessWidget {
  const QuickActions({super.key});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
    _Action(icon: Icons.menu_book_rounded, label: 'Read Bible', route: '/bible'),
    _Action(icon: Icons.search_rounded, label: 'Search Scripture', route: '/bible/search'),
    _Action(icon: Icons.biotech_rounded, label: 'Research', route: '/bible/research'),
    _Action(icon: Icons.auto_awesome_rounded, label: 'Ask Eden AI', route: '/eden-ai'),
    _Action(icon: Icons.notifications_none_rounded, label: 'Notifications', route: '/notifications'),
  ]);
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.route});

  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => SizedBox(width: 158, child: OutlinedButton.icon(onPressed: () => context.go(route), icon: Icon(icon), label: Text(label, overflow: TextOverflow.ellipsis)));
}

class HomeAiCard extends StatelessWidget {
  const HomeAiCard({super.key});

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: const Icon(Icons.auto_awesome_rounded, size: 30),
      title: const Text('ASK EDEN AI', style: TextStyle(fontWeight: FontWeight.w800)),
      subtitle: const Text('Create an account to unlock authenticated AI Bible research.'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.go('/eden-ai'),
    ),
  );
}

class HomeEmptyCard extends StatelessWidget {
  const HomeEmptyCard({required this.title, required this.message, required this.icon, super.key});

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, color: Theme.of(context).colorScheme.primary),
    const SizedBox(width: 12),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 4), Text(message)])),
  ])));
}

void _copyVerse(BuildContext context, BibleVerse verse) {
  Clipboard.setData(ClipboardData(text: '${verse.book} ${verse.chapter}:${verse.verse}\n${verse.text}'));
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verse copied')));
}
