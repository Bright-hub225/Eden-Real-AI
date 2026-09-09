import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/database_providers.dart';
import '../data/bible_search_repository.dart';

class BibleSearchScreen extends ConsumerStatefulWidget {
  const BibleSearchScreen({super.key});

  @override
  ConsumerState<BibleSearchScreen> createState() => _BibleSearchScreenState();
}

class _BibleSearchScreenState extends ConsumerState<BibleSearchScreen> {
  final _controller = TextEditingController();
  Future<List<BibleSearchResult>>? _results;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() => _results = ref.read(bibleSearchRepositoryProvider).search(query));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search Scripture')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), child: TextField(controller: _controller, textInputAction: TextInputAction.search, onSubmitted: (_) => _search(), decoration: InputDecoration(hintText: 'Search words or references', prefixIcon: const Icon(Icons.search_rounded), suffixIcon: IconButton(tooltip: 'Search', onPressed: _search, icon: const Icon(Icons.arrow_forward_rounded))))),
        Expanded(child: _results == null ? const _SearchHint() : FutureBuilder<List<BibleSearchResult>>(future: _results, builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Text('Search unavailable: ${snapshot.error}'));
          final results = snapshot.data ?? const <BibleSearchResult>[];
          if (results.isEmpty) return const Center(child: Text('No matching Scripture was found.'));
          return ListView.builder(padding: const EdgeInsets.all(16), itemCount: results.length, itemBuilder: (context, index) {
            final result = results[index];
            return ListTile(leading: Text('${result.verse.verse}', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)), title: Text('${result.verse.book} ${result.verse.chapter}'), subtitle: Text(result.verse.text));
          });
        })),
      ]),
    );
  }
}

class _SearchHint extends StatelessWidget {
  const _SearchHint();

  @override
  Widget build(BuildContext context) => const Center(child: Padding(padding: EdgeInsets.all(28), child: Text('Search the local Bible database by word, phrase, or reference.', textAlign: TextAlign.center)));
}
