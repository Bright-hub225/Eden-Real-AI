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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<BibleLocation>>(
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
            _recordProgress(selected, settings.rememberLastPosition);
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _ReaderContent(
                key: ValueKey(selected),
                location: selected,
                locations: locations,
                fontSize: _fontSize,
                showVerseNumbers: settings.showVerseNumbers,
                onLocationChanged: (location) => setState(() => _selectedLocation = location),
                onFontSizeChanged: (size) => setState(() => _fontSize = size),
                studyMode: _studyMode,
                onStudyModeChanged: (enabled) => setState(() => _studyMode = enabled),
              ),
            );
          },
        );
      },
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
  const _ReaderContent({super.key, required this.location, required this.locations, required this.fontSize, required this.showVerseNumbers, required this.onLocationChanged, required this.onFontSizeChanged, required this.studyMode, required this.onStudyModeChanged});

  final BibleLocation location;
  final List<BibleLocation> locations;
  final double fontSize;
  final bool showVerseNumbers;
  final ValueChanged<BibleLocation> onLocationChanged;
  final ValueChanged<double> onFontSizeChanged;
  final bool studyMode;
  final ValueChanged<bool> onStudyModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<BibleVerse>>(
      future: ref.read(bibleRepositoryProvider).loadChapter(book: location.book, chapter: location.chapter),
      builder: (context, snapshot) {
        final verses = snapshot.data ?? const <BibleVerse>[];
        return Column(children: [
          _ReaderToolbar(location: location, locations: locations, fontSize: fontSize, onLocationChanged: onLocationChanged, onFontSizeChanged: onFontSizeChanged, studyMode: studyMode, onStudyModeChanged: onStudyModeChanged),
          if (studyMode) const _StudyToolsPanel(),
          Expanded(
            child: snapshot.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : verses.isEmpty
                    ? const _Unavailable(message: 'No verses were returned for this chapter.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        itemCount: verses.length,
                        itemBuilder: (context, index) => GestureDetector(
                          onLongPress: () => _showVerseActions(context, ref, verses[index]),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text.rich(TextSpan(children: [
                              if (showVerseNumbers) TextSpan(text: '${verses[index].verse}  ', style: TextStyle(fontSize: fontSize * 0.7, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                              TextSpan(text: verses[index].text, style: TextStyle(fontSize: fontSize, height: 1.55)),
                            ])),
                          ),
                        ),
                      ),
          ),
        ]);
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
    return Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Row(children: [
      Expanded(child: DropdownButton<BibleLocation>(isExpanded: true, value: location, onChanged: (value) { if (value != null) onLocationChanged(value); }, items: [for (final item in locations) DropdownMenuItem(value: item, child: Text('${item.book} ${item.chapter}'))])),
      IconButton(tooltip: 'Decrease text size', onPressed: fontSize > 14 ? () => onFontSizeChanged(fontSize - 1) : null, icon: const Icon(Icons.text_decrease_rounded)),
      IconButton(tooltip: 'Increase text size', onPressed: fontSize < 28 ? () => onFontSizeChanged(fontSize + 1) : null, icon: const Icon(Icons.text_increase_rounded)),
      IconButton(tooltip: studyMode ? 'Close study tools' : 'Open study tools', onPressed: () => onStudyModeChanged(!studyMode), icon: Icon(studyMode ? Icons.close_rounded : Icons.menu_book_rounded)),
    ]));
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
        final categories = snapshot.data!.categories;
        const tools = <String>[
          "Strong's tables",
          'lexicon tables',
          'morphology tables',
          'cross-reference tables',
          'geography tables',
          'topic tables',
        ];
        return Card(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Study tools', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              for (final tool in tools)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(categories[tool]?.isNotEmpty == true ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded),
                  title: Text(_toolLabel(tool)),
                  subtitle: Text(categories[tool]?.isNotEmpty == true ? '${categories[tool]!.length} real table(s) detected' : 'Unavailable in this database edition'),
                  enabled: categories[tool]?.isNotEmpty == true,
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => context.push('/bible/research'),
                  icon: const Icon(Icons.biotech_rounded),
                  label: const Text('Deep research'),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}

class _StudyMessage extends StatelessWidget {
  const _StudyMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.all(12), child: Text(message));
}

String _toolLabel(String category) {
  if (category == "Strong's tables") return "Strong's word study";
  return category.replaceFirst(' tables', '');
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(message, textAlign: TextAlign.center)));
}
