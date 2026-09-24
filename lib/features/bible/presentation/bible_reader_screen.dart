import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/database_providers.dart';
import '../../../app/providers/settings_providers.dart';
import '../../../app/providers/user_data_providers.dart';
import '../../../core/database/database_models.dart';
import '../../study/data/user_study_repository.dart';

class BibleReaderScreen extends ConsumerStatefulWidget {
  const BibleReaderScreen({super.key});

  @override
  ConsumerState<BibleReaderScreen> createState() => _BibleReaderScreenState();
}

class _BibleReaderScreenState extends ConsumerState<BibleReaderScreen> {
  late Future<List<BibleLocation>> _locationsFuture;
  late Future<ReadingProgress?> _progressFuture;
  final Map<String, Future<List<BibleVerse>>> _chapterFutures = <String, Future<List<BibleVerse>>>{};
  BibleLocation? _selectedLocation;
  double _fontSize = 18;
  bool _studyMode = false;
  String? _lastRecordedLocation;

  @override
  void initState() {
    super.initState();
    _locationsFuture = ref.read(bibleRepositoryProvider).availableLocations();
    _progressFuture = ref.read(userStudyRepositoryProvider).latestProgress();
  }

  Future<List<BibleVerse>> _chapterFutureFor(BibleLocation location) {
    final key = '${location.book}:${location.chapter}';
    return _chapterFutures.putIfAbsent(key, () => ref.read(bibleRepositoryProvider).loadChapter(book: location.book, chapter: location.chapter));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<BibleLocation>>(
          future: _locationsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return _Unavailable(message: 'Bible data could not be loaded: ${snapshot.error}');
            final locations = snapshot.data ?? const <BibleLocation>[];
            if (locations.isEmpty) return const _Unavailable(message: 'No readable Bible text table was discovered in this database edition.');
            return FutureBuilder<ReadingProgress?>(
              future: _progressFuture,
              builder: (context, progressSnapshot) {
                if (progressSnapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                final settings = ref.watch(settingsProvider).valueOrNull ?? const SettingsState();
                final restored = settings.rememberLastPosition ? _validSavedLocation(progressSnapshot.data, locations) : null;
                final selected = _selectedLocation ?? restored ?? locations.first;
                _selectedLocation ??= selected;
                _recordProgress(selected, settings.rememberLastPosition);
                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _ReaderContent(
                    key: ValueKey(selected),
                    location: selected,
                    locations: locations,
                    chapterFuture: _chapterFutureFor(selected),
                    fontSize: _fontSize,
                    showVerseNumbers: settings.showVerseNumbers,
                    onLocationChanged: (location) {
                      setState(() {
                        _selectedLocation = location;
                      });
                    },
                    onFontSizeChanged: (size) => setState(() => _fontSize = size),
                    studyMode: _studyMode,
                    onStudyModeChanged: (enabled) => setState(() => _studyMode = enabled),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  BibleLocation? _validSavedLocation(ReadingProgress? progress, List<BibleLocation> locations) {
    if (progress == null || progress.chapter <= 0 || progress.book.isEmpty) return null;
    for (final location in locations) {
      if (location.book == progress.book && location.chapter == progress.chapter) return location;
    }
    return null;
  }

  void _recordProgress(BibleLocation location, bool rememberLastPosition) {
    if (!rememberLastPosition) return;
    final key = '${location.book}:${location.chapter}';
    if (_lastRecordedLocation == key) return;
    _lastRecordedLocation = key;
    ref.read(userStudyRepositoryProvider).saveProgress(location: location);
  }
}

class _ReaderContent extends ConsumerWidget {
  const _ReaderContent({super.key, required this.location, required this.locations, required this.chapterFuture, required this.fontSize, required this.showVerseNumbers, required this.onLocationChanged, required this.onFontSizeChanged, required this.studyMode, required this.onStudyModeChanged});

  final BibleLocation location;
  final List<BibleLocation> locations;
  final Future<List<BibleVerse>> chapterFuture;
  final double fontSize;
  final bool showVerseNumbers;
  final ValueChanged<BibleLocation> onLocationChanged;
  final ValueChanged<double> onFontSizeChanged;
  final bool studyMode;
  final ValueChanged<bool> onStudyModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<BibleVerse>>(
      future: chapterFuture,
      builder: (context, snapshot) {
        final verses = snapshot.data ?? const <BibleVerse>[];
        final theme = Theme.of(context);

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth > 960 ? 960.0 : constraints.maxWidth;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth,
                  maxHeight: constraints.maxHeight,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    _ReaderToolbar(
                      location: location,
                      locations: locations,
                      fontSize: fontSize,
                      onLocationChanged: onLocationChanged,
                      onFontSizeChanged: onFontSizeChanged,
                      studyMode: studyMode,
                      onStudyModeChanged: onStudyModeChanged,
                    ),
                    if (studyMode) const _StudyToolsPanel(),
                    Expanded(
                      child: snapshot.connectionState != ConnectionState.done
                          ? const Center(child: CircularProgressIndicator())
                          : verses.isEmpty
                              ? const _Unavailable(message: 'No verses were returned for this chapter.')
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                                  separatorBuilder: (context, index) => const SizedBox(height: 10),
                                  itemCount: verses.length,
                                  itemBuilder: (context, index) {
                                    final verse = verses[index];
                                    return GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onLongPress: () => _showVerseActions(context, ref, verse),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 2),
                                        child: RichText(
                                          text: TextSpan(
                                            children: [
                                              if (showVerseNumbers)
                                                TextSpan(
                                                  text: '${verse.verse} ',
                                                  style: TextStyle(
                                                    fontSize: fontSize * 0.67,
                                                    fontWeight: FontWeight.w700,
                                                    color: theme.colorScheme.primary,
                                                    height: 1.9,
                                                  ),
                                                ),
                                              TextSpan(
                                                text: verse.text,
                                                style: TextStyle(
                                                  fontSize: fontSize,
                                                  height: 1.9,
                                                  letterSpacing: 0.1,
                                                  color: theme.colorScheme.onSurface,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showVerseActions(BuildContext context, WidgetRef ref, BibleVerse verse) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(child: Wrap(children: [
        ListTile(leading: const Icon(Icons.auto_awesome_rounded), title: const Text('Ask Eden AI'), onTap: () { Navigator.pop(context); context.push(Uri(path: '/eden-ai', queryParameters: {'context': '${verse.book} ${verse.chapter}:${verse.verse}'}).toString()); }),
        ListTile(leading: const Icon(Icons.explore_outlined), title: const Text('Research this verse'), onTap: () { Navigator.pop(context); context.push(Uri(path: '/bible/explorer', queryParameters: {'book': verse.book, 'chapter': '${verse.chapter}', 'verse': '${verse.verse}'}).toString()); }),
        ListTile(leading: const Icon(Icons.bookmark_add_outlined), title: const Text('Bookmark'), onTap: () async { await ref.read(userStudyRepositoryProvider).toggleBookmark(verse: verse); if (context.mounted) Navigator.pop(context); }),
        ListTile(leading: const Icon(Icons.palette_outlined), title: const Text('Highlight'), onTap: () async { await ref.read(userStudyRepositoryProvider).saveHighlight(verse: verse); if (context.mounted) Navigator.pop(context); }),
        ListTile(leading: const Icon(Icons.note_add_outlined), title: const Text('Add note'), onTap: () async { await _addNote(context, ref, verse); }),
      ])),
    );
  }

  Future<void> _addNote(BuildContext context, WidgetRef ref, BibleVerse verse) async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Note on ${verse.book} ${verse.chapter}:${verse.verse}'),
        content: TextField(controller: controller, autofocus: true, maxLines: 4, decoration: const InputDecoration(hintText: 'Write a study note')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () async { final body = controller.text.trim(); if (body.isNotEmpty) await ref.read(userStudyRepositoryProvider).saveNote(verse: verse, body: body); if (context.mounted) Navigator.pop(context); }, child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
  }
}

class _ReaderToolbar extends StatelessWidget {
  const _ReaderToolbar({required this.location, required this.locations, required this.fontSize, required this.onLocationChanged, required this.onFontSizeChanged, required this.studyMode, required this.onStudyModeChanged});

  final BibleLocation location;
  final List<BibleLocation> locations;
  final double fontSize;
  final ValueChanged<BibleLocation> onLocationChanged;
  final ValueChanged<double> onFontSizeChanged;
  final bool studyMode;
  final ValueChanged<bool> onStudyModeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentIndex = locations.indexWhere((item) => item.book == location.book && item.chapter == location.chapter);
    final canGoPrevious = currentIndex > 0;
    final canGoNext = currentIndex >= 0 && currentIndex < locations.length - 1;

    return Container(
      key: const ValueKey('bible_reader_header'),
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous chapter',
                onPressed: canGoPrevious ? () => onLocationChanged(locations[currentIndex - 1]) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      location.book,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Chapter ${location.chapter}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Next chapter',
                onPressed: canGoNext ? () => onLocationChanged(locations[currentIndex + 1]) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              IconButton(
                tooltip: 'Decrease text size',
                onPressed: fontSize > 14 ? () => onFontSizeChanged(fontSize - 1) : null,
                icon: const Icon(Icons.text_decrease_rounded),
              ),
              IconButton(
                tooltip: 'Increase text size',
                onPressed: fontSize < 28 ? () => onFontSizeChanged(fontSize + 1) : null,
                icon: const Icon(Icons.text_increase_rounded),
              ),
              IconButton(
                tooltip: studyMode ? 'Close study tools' : 'Open study tools',
                onPressed: () => onStudyModeChanged(!studyMode),
                icon: Icon(studyMode ? Icons.close_rounded : Icons.menu_book_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<BibleLocation>(
            isExpanded: true,
            initialValue: location,
            decoration: const InputDecoration.collapsed(hintText: 'Select chapter'),
            onChanged: (value) {
              if (value != null) onLocationChanged(value);
            },
            items: [
              for (final item in locations)
                DropdownMenuItem(
                  value: item,
                  child: Text('${item.book} ${item.chapter}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StudyToolsPanel extends ConsumerWidget {
  const _StudyToolsPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<DatabaseDiagnostics>(
      future: ref.read(bibleRepositoryProvider).inspectDatabase(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
        if (snapshot.hasError || !snapshot.hasData) return const _StudyMessage(message: 'Study metadata is unavailable.');

        final theme = Theme.of(context);
        final report = snapshot.data!;
        final categories = report.categories;
        final rowCounts = report.categoryRowCounts;
        final coreTools = <MapEntry<String, List<String>>>[
          for (final entry in categories.entries)
            if (entry.key == 'Bible text tables' || entry.key == 'book tables' || entry.key == 'chapter tables' || entry.key == 'verse tables' || entry.key == 'FTS5 tables')
              entry,
        ];
        final advancedTools = <MapEntry<String, List<String>>>[
          for (final entry in categories.entries)
            if (entry.key != 'FTS5 tables' && entry.key != 'Bible text tables' && entry.key != 'book tables' && entry.key != 'chapter tables' && entry.key != 'verse tables')
              entry,
        ];
        final available = advancedTools.where((entry) => entry.value.isNotEmpty).toList();
        final unavailable = advancedTools.where((entry) => entry.value.isEmpty).toList();

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Study tools',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final entry in coreTools.where((entry) => entry.value.isNotEmpty))
                _StudyToolRow(label: _toolLabel(entry.key), status: '${rowCounts[entry.key] ?? 0} records across ${entry.value.length} exact table(s)', tableNames: entry.value, available: true, theme: theme),
              if (available.isEmpty && unavailable.isEmpty)
                Text(
                  'Bible reading and search data are available. This edition does not expose extra study metadata tables.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                )
              else ...[
                for (final entry in available)
                  _StudyToolRow(label: _toolLabel(entry.key), status: '${rowCounts[entry.key] ?? 0} records across ${entry.value.length} exact table(s)', tableNames: entry.value, available: true, theme: theme),
                if (unavailable.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Not available in this database edition',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  for (final entry in unavailable)
                    _StudyToolRow(label: _toolLabel(entry.key), status: 'No matching schema table found', tableNames: const [], available: false, theme: theme),
                ],
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => context.push('/bible/research'),
                  icon: const Icon(Icons.biotech_rounded),
                  label: const Text('Deep research'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StudyToolRow extends StatelessWidget {
  const _StudyToolRow({required this.label, required this.status, required this.tableNames, required this.available, required this.theme});

  final String label;
  final String status;
  final List<String> tableNames;
  final bool available;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          available ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
          size: 18,
          color: available ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (tableNames.isNotEmpty)
                Text(
                  tableNames.join(', '),
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StudyMessage extends StatelessWidget {
  const _StudyMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.all(12), child: Text(message));
}

String _toolLabel(String category) {
  if (category == "Strong's tables") return "Strong's word study";
  if (category == 'original-language tables') return 'Original-language study';
  return category.replaceFirst(' tables', '');
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center)));
}
