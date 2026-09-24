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
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return const _ResearchUnavailable(message: 'Research metadata is unavailable.');
        }

        final report = snapshot.data!;
        final rowCounts = report.categoryRowCounts;
        final domains = report.categories.entries.where((entry) => entry.key != 'FTS5 tables').toList();
        final coreDomains = domains.where((entry) => entry.key == 'Bible text tables' || entry.key == 'book tables' || entry.key == 'chapter tables' || entry.key == 'verse tables').toList();
        final advancedDomains = domains.where((entry) => !coreDomains.contains(entry)).toList();
        final availableDomains = advancedDomains.where((entry) => entry.value.isNotEmpty).toList();
        final unavailableDomains = advancedDomains.where((entry) => entry.value.isEmpty).toList();

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth > 960 ? 960.0 : constraints.maxWidth;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  children: [
                    Text(
                      'Deep research',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Local Bible provenance, database-backed domains, and trust signals for the edition in use.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.shield_outlined, color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 8),
                              Text(
                                'Trust model',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const _ProvenanceRow(label: 'SOURCE', description: 'Directly read from the local SQLite database.'),
                          const _ProvenanceRow(label: 'DERIVED', description: 'Computed from discovered database relationships.'),
                          const _ProvenanceRow(label: 'UNAVAILABLE', description: 'No matching table was found in this edition.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Verified domains',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    for (final entry in coreDomains.where((entry) => entry.value.isNotEmpty)) ...[
                      const SizedBox(height: 10),
                      _ResearchDomain(name: _domainName(entry.key), tables: entry.value, rowCount: rowCounts[entry.key] ?? 0),
                    ],
                    if (availableDomains.isEmpty)
                      Text(
                        'Core Bible data is verified. No additional research tables are present in this database edition.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      )
                    else ...[
                      for (final entry in availableDomains) ...[
                        const SizedBox(height: 10),
                        _ResearchDomain(name: _domainName(entry.key), tables: entry.value, rowCount: rowCounts[entry.key] ?? 0),
                      ],
                    ],
                    if (unavailableDomains.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(
                        'Not available in this database edition',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final entry in unavailableDomains)
                            Chip(
                              label: Text(_domainName(entry.key)),
                              avatar: const Icon(Icons.info_outline_rounded, size: 18),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ResearchDomain extends StatelessWidget {
  const _ResearchDomain({required this.name, required this.tables, required this.rowCount});

  final String name;
  final List<String> tables;
  final int rowCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = tables.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: available ? theme.colorScheme.surface : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: available ? theme.colorScheme.outlineVariant : theme.colorScheme.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: available ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerHighest,
            ),
            child: Icon(
              available ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
              color: available ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  available ? '$rowCount records detected in this edition' : 'Unavailable in this database edition',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (available) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: tables
                        .map((table) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                table,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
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
        padding: const EdgeInsets.only(bottom: 8),
        child: RichText(
          text: TextSpan(
            style: Theme.of(context).textTheme.bodyMedium,
            children: [
              TextSpan(text: '$label  ', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: description),
            ],
          ),
        ),
      );
}

class _ResearchUnavailable extends StatelessWidget {
  const _ResearchUnavailable({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center)));
}

String _domainName(String category) => category.replaceFirst(' tables', '').replaceFirst(' tables', '');