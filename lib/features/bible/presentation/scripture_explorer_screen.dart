import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/eden_brand_icon.dart';
import '../../../app/providers/database_providers.dart';
import '../../../core/database/database_models.dart';

class ScriptureExplorerScreen extends ConsumerWidget {
  const ScriptureExplorerScreen(
      {super.key,
      required this.book,
      required this.chapter,
      required this.verse,
      this.translation});

  final String book;
  final int chapter;
  final int verse;
  final String? translation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bible = ref.read(bibleRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Scripture Explorer')),
      body: FutureBuilder<List<BibleVerse>>(
        future: bible.loadChapter(
          book: book,
          chapter: chapter,
          translation: translation,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _Message(
                message: 'Scripture could not be loaded: ${snapshot.error}');
          }

          final verses = snapshot.data ?? const <BibleVerse>[];
          final selected =
              verses.where((item) => item.verse == verse).firstOrNull;
          if (selected == null) {
            return const _Message(
                message:
                    'This verse is not available in the current Bible edition.');
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth =
                  constraints.maxWidth > 960 ? 960.0 : constraints.maxWidth;
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                    children: [
                      Text(
                        '$book $chapter:$verse',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Passage context from the selected Bible text.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Selected verse',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              selected.text,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    height: 1.5,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _ContextSection(
                        title: 'Context passage',
                        child:
                            _SurroundingPassage(verses: verses, verse: verse),
                      ),
                      const SizedBox(height: 12),
                      _ContextSection(
                        title: 'Study context',
                        child: Text(
                          'Read the surrounding passage, then use Eden AI or the verse actions to keep studying this text in context.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    height: 1.5,
                                  ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: () {
                          final contextVerses = verses
                              .where((item) =>
                                  item.verse >= verse - 6 &&
                                  item.verse <= verse + 6)
                              .toList();
                          final passageContext = contextVerses
                              .map((item) => '$book $chapter:${item.verse}'
                                  '${item.verse == verse ? ' [selected verse]' : ''}: '
                                  '${item.text}')
                              .join('\n');
                          context.push(
                            Uri(
                              path: '/eden-ai',
                              queryParameters: {
                                'context': '$book $chapter:$verse',
                                'passageContext': passageContext,
                                if (translation != null)
                                  'passageTranslation': translation!,
                                'autoThemeAnalysis': 'true',
                              },
                            ).toString(),
                          );
                        },
                        icon: const EdenBrandIcon(),
                        label: const Text('Prepare for Eden AI'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SurroundingPassage extends StatelessWidget {
  const _SurroundingPassage({required this.verses, required this.verse});

  final List<BibleVerse> verses;
  final int verse;

  @override
  Widget build(BuildContext context) {
    final surrounding = verses
        .where((item) => item.verse >= verse - 2 && item.verse <= verse + 2)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in surrounding)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${item.verse}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: item.verse == verse
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                Expanded(
                  child: Text(
                    item.text,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          height: 1.6,
                          color: item.verse == verse
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ContextSection extends StatelessWidget {
  const _ContextSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(message, textAlign: TextAlign.center)));
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
