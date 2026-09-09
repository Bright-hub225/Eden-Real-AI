import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/database_providers.dart';
import '../../../core/database/database_models.dart';

class DeepResearchScreen extends ConsumerWidget {
  const DeepResearchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<DatabaseDiagnostics>(
      future: ref.read(bibleRepositoryProvider).inspectDatabase(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError || !snapshot.hasData) return const _ResearchUnavailable(message: 'Research metadata is unavailable.');
        final report = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Deep research', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Explore only information present in the local Eden Bible edition.'),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Research trust model', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  const _ProvenanceRow(label: 'SOURCE', description: 'Directly read from the local SQLite database.'),
                  const _ProvenanceRow(label: 'DERIVED', description: 'Computed from discovered database relationships.'),
                  const _ProvenanceRow(label: 'UNAVAILABLE', description: 'No matching table was found in this edition.'),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            for (final entry in report.categories.entries.where((entry) => entry.key != 'FTS5 tables'))
              _ResearchDomain(name: _domainName(entry.key), tables: entry.value),
          ],
        );
      },
    );
  }
}

class _ResearchDomain extends StatelessWidget {
  const _ResearchDomain({required this.name, required this.tables});

  final String name;
  final List<String> tables;

  @override
  Widget build(BuildContext context) {
    final available = tables.isNotEmpty;
    return Card(
      child: ListTile(
        leading: Icon(available ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded),
        title: Text(name),
        subtitle: Text(available ? 'SOURCE: ${tables.join(', ')}' : 'UNAVAILABLE in this database edition'),
        enabled: available,
      ),
    );
  }
}

class _ProvenanceRow extends StatelessWidget {
  const _ProvenanceRow({required this.label, required this.description});

  final String label;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text.rich(TextSpan(children: [
      TextSpan(text: '$label  ', style: const TextStyle(fontWeight: FontWeight.w700)),
      TextSpan(text: description),
    ])),
  );
}

class _ResearchUnavailable extends StatelessWidget {
  const _ResearchUnavailable({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center)));
}

String _domainName(String category) => category.replaceFirst(' tables', '').replaceFirst(' tables', '');