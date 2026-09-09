import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/database_providers.dart';
import '../../../core/database/database_models.dart';

class ScriptureExplorerScreen extends ConsumerWidget {
  const ScriptureExplorerScreen({super.key, required this.book, required this.chapter, required this.verse});

  final String book;
  final int chapter;
  final int verse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bible = ref.read(bibleRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Scripture Explorer')),
      body: FutureBuilder<List<BibleVerse>>(
        future: bible.loadChapter(book: book, chapter: chapter),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return _Message(message: 'Scripture could not be loaded: ${snapshot.error}');
          final verses = snapshot.data ?? const <BibleVerse>[];
          final selected = verses.where((item) => item.verse == verse).firstOrNull;
          if (selected == null) return const _Message(message: 'This verse is not available in the current Bible edition.');
          return ListView(padding: const EdgeInsets.all(20), children: [
            Text('$book $chapter:$verse', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Card(color: Theme.of(context).colorScheme.primaryContainer, child: Padding(padding: const EdgeInsets.all(18), child: Text(selected.text, style: Theme.of(context).textTheme.titleLarge?.copyWith(height: 1.4)))),
            const SizedBox(height: 18),
            _ContextSection(title: 'Context', child: _SurroundingPassage(verses: verses, verse: verse)),
            const SizedBox(height: 12),
            FutureBuilder<DatabaseDiagnostics>(
              future: bible.inspectDatabase(),
              builder: (context, diagnosticSnapshot) {
                if (!diagnosticSnapshot.hasData) return const SizedBox.shrink();
                final categories = diagnosticSnapshot.data!.categories;
                final available = categories.entries.where((entry) => entry.key != 'Bible text tables' && entry.key != 'book tables' && entry.key != 'chapter tables' && entry.key != 'verse tables' && entry.value.isNotEmpty).toList();
                return _ContextSection(title: 'Verified research domains', child: available.isEmpty ? const Text('Only Bible text is currently available for this passage.') : Column(children: [for (final entry in available) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.verified_outlined), title: Text(entry.key.replaceFirst(' tables', '')), subtitle: Text(entry.value.join(', ')))]));
              },
            ),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => context.push(Uri(path: '/eden-ai', queryParameters: {'context': '$book $chapter:$verse'}).toString()), icon: const Icon(Icons.auto_awesome_rounded), label: const Text('Prepare for Eden AI')),
          ]);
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
    final surrounding = verses.where((item) => item.verse >= verse - 2 && item.verse <= verse + 2).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final item in surrounding) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${item.verse}  ${item.text}'))]);
  }
}

class _ContextSection extends StatelessWidget {
  const _ContextSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)), const SizedBox(height: 8), child])));
}

class _Message extends StatelessWidget {
  const _Message({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center)));
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
