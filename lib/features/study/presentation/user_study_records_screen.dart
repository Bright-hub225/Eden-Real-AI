import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/user_data_providers.dart';
import '../data/user_study_repository.dart';

class UserStudyRecordsScreen extends ConsumerStatefulWidget {
  const UserStudyRecordsScreen({required this.type, super.key});

  final UserStudyRecordType type;

  @override
  ConsumerState<UserStudyRecordsScreen> createState() =>
      _UserStudyRecordsScreenState();
}

class _UserStudyRecordsScreenState
    extends ConsumerState<UserStudyRecordsScreen> {
  late Future<List<UserStudyRecord>> _recordsFuture;
  final TextEditingController _searchController = TextEditingController();
  DateTimeRange? _dateRange;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadRecords() {
    _recordsFuture = ref.read(userStudyRepositoryProvider).records(
          type: widget.type,
          query: _query,
          fromDate: _dateRange?.start,
          throughDate: _dateRange?.end,
        );
  }

  void _refreshRecords() {
    setState(_loadRecords);
  }

  @override
  Widget build(BuildContext context) {
    final title = _titleFor(widget.type);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            EdenSpacing.xl,
            EdenSpacing.lg,
            EdenSpacing.xl,
            EdenSpacing.xxxl,
          ),
          children: [
            Text(
              title,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.xs),
            Text(
              _descriptionFor(widget.type),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: EdenSpacing.lg),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) {
                _query = value;
                _refreshRecords();
              },
              decoration: InputDecoration(
                hintText: widget.type == UserStudyRecordType.note
                    ? 'Search verse reference or note text'
                    : 'Search by verse reference',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          _query = '';
                          _refreshRecords();
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: EdenSpacing.md),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: EdenSpacing.sm,
              runSpacing: EdenSpacing.xs,
              children: [
                OutlinedButton.icon(
                  onPressed: _chooseDateRange,
                  icon: const Icon(Icons.calendar_month_rounded),
                  label: Text(
                    _dateRange == null
                        ? 'Filter by date'
                        : _dateRangeLabel(context, _dateRange!),
                  ),
                ),
                if (_dateRange != null)
                  TextButton.icon(
                    onPressed: () {
                      _dateRange = null;
                      _refreshRecords();
                    },
                    icon: const Icon(Icons.clear_rounded),
                    label: const Text('Clear dates'),
                  ),
              ],
            ),
            const SizedBox(height: EdenSpacing.md),
            FutureBuilder<List<UserStudyRecord>>(
              future: _recordsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(EdenSpacing.xxl),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return _RecordsError(
                    message: '${snapshot.error}',
                    onRetry: _refreshRecords,
                  );
                }
                final records = snapshot.data ?? const <UserStudyRecord>[];
                if (records.isEmpty) {
                  return _RecordsEmpty(
                    type: widget.type,
                    hasFilters: _query.isNotEmpty || _dateRange != null,
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: EdenSpacing.xs,
                        bottom: EdenSpacing.sm,
                      ),
                      child: Text(
                        '${records.length} ${records.length == 1 ? 'record' : 'records'}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    for (final record in records)
                      _StudyRecordTile(record: record),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseDateRange() async {
    final now = DateTime.now();
    final selection = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year + 10),
      initialDateRange: _dateRange,
      helpText: 'Filter saved study by date',
      saveText: 'Apply',
    );
    if (selection == null || !mounted) return;
    _dateRange = selection;
    _refreshRecords();
  }
}

class _StudyRecordTile extends StatelessWidget {
  const _StudyRecordTile({required this.record});

  final UserStudyRecord record;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dateLabel =
        record.type == UserStudyRecordType.bookmark ? 'Saved' : 'Updated';
    return Card(
      margin: const EdgeInsets.only(bottom: EdenSpacing.sm),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: EdenSpacing.lg,
          vertical: EdenSpacing.xs,
        ),
        leading: Icon(
          _iconFor(record.type),
          color: record.type == UserStudyRecordType.highlight
              ? _highlightColor(record.color, colors)
              : colors.primary,
        ),
        title: Text(
          '${record.book} ${record.chapter}:${record.verse}',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: EdenSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$dateLabel · ${MaterialLocalizations.of(context).formatMediumDate(record.recordedAt)}',
              ),
              if (record.content != null) ...[
                const SizedBox(height: EdenSpacing.xs),
                Text(
                  record.content!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () => context.push(
          Uri(
            path: '/bible',
            queryParameters: {
              'book': record.book,
              'chapter': '${record.chapter}',
              'verse': '${record.verse}',
            },
          ).toString(),
        ),
      ),
    );
  }
}

class _RecordsEmpty extends StatelessWidget {
  const _RecordsEmpty({required this.type, required this.hasFilters});

  final UserStudyRecordType type;
  final bool hasFilters;

  @override
  Widget build(BuildContext context) {
    final message = hasFilters
        ? 'No ${_titleFor(type).toLowerCase()} match those search and date filters.'
        : 'Long-press a verse in the Bible to add your first ${_titleFor(type).toLowerCase().replaceFirst(RegExp(r's$'), '')}.';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: EdenSpacing.xxxl),
      child: Column(
        children: [
          Icon(
            hasFilters ? Icons.search_off_rounded : _iconFor(type),
            size: 36,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: EdenSpacing.md),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _RecordsError extends StatelessWidget {
  const _RecordsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text('Saved study could not be loaded: $message'),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      );
}

String _titleFor(UserStudyRecordType type) => switch (type) {
      UserStudyRecordType.bookmark => 'Bookmarks',
      UserStudyRecordType.highlight => 'Highlights',
      UserStudyRecordType.note => 'Notes',
    };

String _descriptionFor(UserStudyRecordType type) => switch (type) {
      UserStudyRecordType.bookmark =>
        'Return to the verses you marked for later study.',
      UserStudyRecordType.highlight =>
        'Review highlighted passages and when you last updated them.',
      UserStudyRecordType.note =>
        'Search your personal notes and revisit their Scripture context.',
    };

IconData _iconFor(UserStudyRecordType type) => switch (type) {
      UserStudyRecordType.bookmark => Icons.bookmark_rounded,
      UserStudyRecordType.highlight => Icons.highlight_rounded,
      UserStudyRecordType.note => Icons.sticky_note_2_outlined,
    };

Color _highlightColor(String? name, ColorScheme colors) => switch (name) {
      'yellow' => const Color(0xFFE0A800),
      'green' => const Color(0xFF2E7D32),
      'pink' => const Color(0xFFC2185B),
      'purple' => const Color(0xFF7B1FA2),
      'blue' => const Color(0xFF1976D2),
      _ => colors.primary,
    };

String _dateRangeLabel(BuildContext context, DateTimeRange range) {
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatShortDate(range.start)} – ${localizations.formatShortDate(range.end)}';
}
