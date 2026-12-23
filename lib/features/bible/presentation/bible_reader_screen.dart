import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/eden_brand_icon.dart';
import '../../../app/providers/database_providers.dart';
import '../../../app/providers/settings_providers.dart';
import '../../../app/providers/user_data_providers.dart';
import '../../../core/database/database_models.dart';
import '../data/bible_research_repository.dart';
import '../../study/data/user_study_repository.dart';
import 'bible_reference_navigation.dart';
import 'bible_research_detail_visibility.dart';

class BibleReaderScreen extends ConsumerStatefulWidget {
  const BibleReaderScreen({
    super.key,
    this.initialBook,
    this.initialChapter,
    this.initialVerse,
    this.initialEndVerse,
    this.initialTranslation,
  });

  final String? initialBook;
  final int? initialChapter;
  final int? initialVerse;
  final int? initialEndVerse;
  final String? initialTranslation;

  @override
  ConsumerState<BibleReaderScreen> createState() => _BibleReaderScreenState();
}

class _BibleReaderScreenState extends ConsumerState<BibleReaderScreen> {
  static const _maxCachedChapters = 3;

  late Future<List<BibleLocation>> _locationsFuture;
  late Future<ReadingProgress?> _progressFuture;
  final Map<String, Future<List<BibleVerse>>> _chapterFutures =
      <String, Future<List<BibleVerse>>>{};
  BibleLocation? _selectedLocation;
  bool _studyToolsOpen = false;
  bool _interlinearStudyMode = false;
  String? _lastRecordedLocation;

  @override
  void initState() {
    super.initState();
    _locationsFuture = ref.read(bibleRepositoryProvider).availableLocations();
    _progressFuture = ref.read(userStudyRepositoryProvider).latestProgress();
  }

  Future<List<BibleVerse>> _chapterFutureFor(BibleLocation location) {
    final key = _chapterKey(location);
    final cached = _chapterFutures.remove(key);
    if (cached != null) {
      _chapterFutures[key] = cached;
      return cached;
    }

    late final Future<List<BibleVerse>> future;
    future = Future<List<BibleVerse>>.sync(
      () => ref.read(bibleRepositoryProvider).loadChapter(
            book: location.book,
            chapter: location.chapter,
            translation: widget.initialTranslation,
          ),
    ).catchError((Object error, StackTrace stackTrace) {
      if (identical(_chapterFutures[key], future)) {
        _chapterFutures.remove(key);
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    _chapterFutures[key] = future;
    while (_chapterFutures.length > _maxCachedChapters) {
      _chapterFutures.remove(_chapterFutures.keys.first);
    }
    return future;
  }

  String _chapterKey(BibleLocation location) =>
      '${location.book}:${location.chapter}:${widget.initialTranslation ?? ''}';

  void _prefetchAdjacentChapters(
      BibleLocation location, List<BibleLocation> locations) {
    final index = locations.indexWhere(
      (item) => item.book == location.book && item.chapter == location.chapter,
    );
    if (index == -1) return;

    final adjacentIndexes = [index - 1, index + 1]
        .where((adjacentIndex) =>
            adjacentIndex >= 0 && adjacentIndex < locations.length)
        .toList();
    final retainedKeys = <String>{_chapterKey(location)};
    for (final adjacentIndex in adjacentIndexes) {
      retainedKeys.add(_chapterKey(locations[adjacentIndex]));
    }
    _chapterFutures.removeWhere((key, _) => !retainedKeys.contains(key));

    for (final adjacentIndex in adjacentIndexes) {
      final future = _chapterFutureFor(locations[adjacentIndex]);
      unawaited(future.then<void>(
        (_) {},
        onError: (Object error, StackTrace _) {
          developer.log(
            'Adjacent chapter prefetch failed (${error.runtimeType}).',
            name: 'eden.bible.reader',
          );
        },
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<BibleLocation>>(
          future: _locationsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _Unavailable(
                  message: 'Bible data could not be loaded: ${snapshot.error}');
            }
            final locations = snapshot.data ?? const <BibleLocation>[];
            if (locations.isEmpty) {
              return const _Unavailable(
                  message:
                      'No readable Bible text table was discovered in this database edition.');
            }
            return FutureBuilder<ReadingProgress?>(
              future: _progressFuture,
              builder: (context, progressSnapshot) {
                if (progressSnapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final settingsAsync = ref.watch(settingsProvider);
                if (settingsAsync.hasError) {
                  return _Unavailable(
                    message: 'Reading preferences could not be loaded.',
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(settingsProvider),
                  );
                }
                final settings =
                    settingsAsync.valueOrNull ?? const SettingsState();
                final requested = _validRequestedLocation(locations);
                final restored = settings.rememberLastPosition
                    ? _validSavedLocation(progressSnapshot.data, locations)
                    : null;
                final selected = _selectedLocation ??
                    requested ??
                    restored ??
                    locations.first;
                _selectedLocation ??= selected;
                _recordProgress(selected, settings.rememberLastPosition);
                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _ReaderContent(
                    key: ValueKey(selected),
                    location: selected,
                    focusedVerse:
                        requested == selected ? widget.initialVerse : null,
                    focusedEndVerse:
                        requested == selected ? widget.initialEndVerse : null,
                    locations: locations,
                    chapterFuture: _chapterFutureFor(selected),
                    fontSize: settings.readerFontSize,
                    showVerseNumbers: settings.showVerseNumbers,
                    readerLineSpacing: settings.readerLineSpacing,
                    scriptureFontStyle: settings.scriptureFontStyle,
                    readerBackground: settings.readerBackground,
                    translation: widget.initialTranslation,
                    onChapterLoaded: () {
                      final current = _selectedLocation;
                      if (current?.book == selected.book &&
                          current?.chapter == selected.chapter) {
                        _prefetchAdjacentChapters(selected, locations);
                      }
                    },
                    onLocationChanged: (location) {
                      setState(() {
                        _selectedLocation = location;
                      });
                    },
                    onFontSizeChanged: (size) {
                      ref
                          .read(settingsProvider.notifier)
                          .setReaderFontSize(size);
                    },
                    studyMode: _studyToolsOpen,
                    onStudyModeChanged: (enabled) =>
                        setState(() => _studyToolsOpen = enabled),
                    interlinearStudyMode: _interlinearStudyMode,
                    onInterlinearStudyModeChanged: (enabled) =>
                        setState(() => _interlinearStudyMode = enabled),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  BibleLocation? _validSavedLocation(
      ReadingProgress? progress, List<BibleLocation> locations) {
    if (progress == null || progress.chapter <= 0 || progress.book.isEmpty) {
      return null;
    }
    for (final location in locations) {
      if (location.book == progress.book &&
          location.chapter == progress.chapter) {
        return location;
      }
    }
    return null;
  }

  BibleLocation? _validRequestedLocation(List<BibleLocation> locations) {
    if (widget.initialBook == null || widget.initialChapter == null) {
      return null;
    }
    for (final location in locations) {
      if (location.book == widget.initialBook &&
          location.chapter == widget.initialChapter) {
        return location;
      }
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

class _ReaderContent extends ConsumerStatefulWidget {
  const _ReaderContent(
      {super.key,
      required this.location,
      required this.focusedVerse,
      required this.focusedEndVerse,
      required this.locations,
      required this.chapterFuture,
      required this.fontSize,
      required this.showVerseNumbers,
      required this.readerLineSpacing,
      required this.scriptureFontStyle,
      required this.readerBackground,
      required this.translation,
      required this.onChapterLoaded,
      required this.onLocationChanged,
      required this.onFontSizeChanged,
      required this.studyMode,
      required this.onStudyModeChanged,
      required this.interlinearStudyMode,
      required this.onInterlinearStudyModeChanged});

  final BibleLocation location;
  final int? focusedVerse;
  final int? focusedEndVerse;
  final List<BibleLocation> locations;
  final Future<List<BibleVerse>> chapterFuture;
  final double fontSize;
  final bool showVerseNumbers;
  final ReaderLineSpacing readerLineSpacing;
  final ScriptureFontStyle scriptureFontStyle;
  final ReaderBackground readerBackground;
  final String? translation;
  final VoidCallback onChapterLoaded;
  final ValueChanged<BibleLocation> onLocationChanged;
  final ValueChanged<double> onFontSizeChanged;
  final bool studyMode;
  final ValueChanged<bool> onStudyModeChanged;
  final bool interlinearStudyMode;
  final ValueChanged<bool> onInterlinearStudyModeChanged;

  @override
  ConsumerState<_ReaderContent> createState() => _ReaderContentState();
}

class _ReaderContentState extends ConsumerState<_ReaderContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _highlightController;
  late final Animation<Color?> _highlightColor;
  final Map<int, GlobalKey> _verseKeys = <int, GlobalKey>{};
  final Map<int, String> _savedHighlightColors = <int, String>{};
  late final Future<void> _savedHighlightsLoad;
  bool _focusScheduled = false;
  bool _adjacentPrefetchScheduled = false;
  int _navigationGeneration = 0;
  double _horizontalDragDistance = 0;
  Future<Map<int, BibleInterlinearVerse>>? _interlinearFuture;

  @override
  void initState() {
    super.initState();
    if (widget.interlinearStudyMode) _loadInterlinearData();
    _highlightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    const clear = Color(0x00FFD54F);
    const yellow = Color(0xA6FFD54F);
    _highlightColor = TweenSequence<Color?>([
      for (var pulse = 0; pulse < 3; pulse++) ...[
        TweenSequenceItem(
          tween: ColorTween(begin: clear, end: yellow)
              .chain(CurveTween(curve: Curves.easeInOut)),
          weight: 1,
        ),
        TweenSequenceItem(
          tween: ColorTween(begin: yellow, end: clear)
              .chain(CurveTween(curve: Curves.easeInOut)),
          weight: 1,
        ),
      ],
    ]).animate(_highlightController);
    _savedHighlightsLoad = _loadSavedHighlights();
    unawaited(_savedHighlightsLoad);
  }

  Future<void> _loadSavedHighlights() async {
    try {
      final highlights = await ref.read(userStudyRepositoryProvider).highlights(
            book: widget.location.book,
            chapter: widget.location.chapter,
          );
      if (!mounted) return;
      setState(() {
        _savedHighlightColors
          ..clear()
          ..addEntries(
            highlights.map(
              (highlight) => MapEntry(highlight.verse, highlight.color),
            ),
          );
      });
    } catch (error, stackTrace) {
      developer.log(
        'Could not load saved highlights for ${widget.location.book} ${widget.location.chapter}.',
        name: 'eden.bible.reader.highlights',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  void didUpdateWidget(covariant _ReaderContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interlinearStudyMode &&
        (oldWidget.location != widget.location ||
            (!oldWidget.interlinearStudyMode && _interlinearFuture == null))) {
      _loadInterlinearData();
    }
    if (oldWidget.focusedVerse != widget.focusedVerse ||
        oldWidget.focusedEndVerse != widget.focusedEndVerse) {
      _navigationGeneration++;
      _focusScheduled = false;
      _highlightController.stop();
      _highlightController.value = 0;
    }
  }

  void _loadInterlinearData() {
    _interlinearFuture =
        ref.read(bibleResearchRepositoryProvider).loadInterlinearChapter(
              book: widget.location.book,
              chapter: widget.location.chapter,
              includeUnlinkedKjvWords: false,
            );
  }

  @override
  void dispose() {
    _highlightController.dispose();
    super.dispose();
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    _horizontalDragDistance += details.primaryDelta ?? 0;
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    final distance = _horizontalDragDistance;
    _horizontalDragDistance = 0;
    final velocity = details.primaryVelocity ?? 0;
    if (distance.abs() < 60 && velocity.abs() < 250) return;

    final index = widget.locations.indexWhere(
      (location) =>
          location.book == widget.location.book &&
          location.chapter == widget.location.chapter,
    );
    if (index == -1) return;

    final direction = distance.abs() >= 60 ? distance.sign : velocity.sign;
    final nextIndex = index + (direction < 0 ? 1 : -1);
    if (nextIndex < 0 || nextIndex >= widget.locations.length) return;

    widget.onLocationChanged(widget.locations[nextIndex]);
  }

  Widget _buildChapterContent(
    List<BibleVerse> verses,
    _ReaderPalette palette,
  ) {
    if (!widget.interlinearStudyMode) {
      return _buildVerseList(verses, palette);
    }

    final future = _interlinearFuture;
    if (future == null) {
      return _buildVerseList(
        verses,
        palette,
        status: _InterlinearStatus(
          message: 'Study Mode could not start loading original-language data.',
          onRetry: () => setState(_loadInterlinearData),
        ),
      );
    }
    return FutureBuilder<Map<int, BibleInterlinearVerse>>(
      future: future,
      builder: (context, snapshot) {
        Widget? status;
        if (snapshot.connectionState != ConnectionState.done) {
          status = const _InterlinearStatus(
            message: 'Loading original-language study data…',
          );
        } else if (snapshot.hasError) {
          status = _InterlinearStatus(
            message: 'Original-language study data could not be loaded.',
            onRetry: () => setState(_loadInterlinearData),
          );
        } else if (_hasNonKjvTranslation(widget.translation)) {
          status = const _InterlinearStatus(
            message:
                'Original-language links in this database align to KJV wording; links may not match the selected translation word for word.',
          );
        }
        return _buildVerseList(
          verses,
          palette,
          interlinear: snapshot.data,
          status: status,
        );
      },
    );
  }

  Widget _buildVerseList(
    List<BibleVerse> verses,
    _ReaderPalette palette, {
    Map<int, BibleInterlinearVerse>? interlinear,
    Widget? status,
  }) {
    final statusItemCount = status == null ? 0 : 1;
    Widget buildVerseItem(int verseIndex) {
      final verse = verses[verseIndex];
      final interlinearVerse =
          widget.interlinearStudyMode && interlinear != null
              ? interlinear[verse.verse]
              : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildVerse(verse, palette),
          if (interlinearVerse != null)
            _buildInterlinearVerse(
              verse,
              verses,
              verseIndex,
              interlinearVerse,
            ),
          const SizedBox(height: 10),
        ],
      );
    }

    if (widget.focusedVerse != null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (status != null) status,
            for (var index = 0; index < verses.length; index++)
              buildVerseItem(index),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      itemCount: verses.length + statusItemCount,
      itemBuilder: (context, itemIndex) {
        if (statusItemCount == 1 && itemIndex == 0) return status!;
        final verseIndex = itemIndex - statusItemCount;
        return buildVerseItem(verseIndex);
      },
    );
  }

  Widget _buildInterlinearVerse(
    BibleVerse verse,
    List<BibleVerse> chapterVerses,
    int verseIndex,
    BibleInterlinearVerse interlinear,
  ) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 400;
    final words = [...interlinear.words]
      ..sort((left, right) => left.position.compareTo(right.position));
    final noLinks = words.isEmpty;
    final sourceOrderLabel =
        words.isEmpty ? 'Original-language' : words.first.language;

    return Card(
      key: ValueKey('interlinear-verse-${verse.verse}'),
      margin: EdgeInsets.only(top: compact ? 4 : 6),
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: EdgeInsets.all(compact ? 8 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (interlinear.hgibVerseText?.trim().isNotEmpty == true) ...[
              Directionality(
                textDirection: sourceOrderLabel == 'Hebrew' ||
                        sourceOrderLabel == 'Aramaic'
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                child: Text(
                  interlinear.hgibVerseText!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: widget.fontSize,
                    fontFamily: widget.scriptureFontStyle.fontFamily,
                    height: widget.readerLineSpacing.height,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              SizedBox(height: compact ? 4 : 8),
            ],
            if (noLinks)
              Text(
                'No direct source-language word links are available for this verse.',
                style: theme.textTheme.bodySmall,
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _InterlinearWordGrid(
                  words: words,
                  fontSize: widget.fontSize,
                  fontFamily: widget.scriptureFontStyle.fontFamily,
                  lineHeight: widget.readerLineSpacing.height,
                  compact: compact,
                  onOpen: (word, strongNumber) => _showWordStudy(
                    word,
                    verse,
                    chapterVerses,
                    verseIndex,
                    selectedStrongNumber: strongNumber,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showWordStudy(
    BibleInterlinearWord word,
    BibleVerse verse,
    List<BibleVerse> chapterVerses,
    int verseIndex, {
    String? selectedStrongNumber,
  }) {
    final repository = ref.read(bibleResearchRepositoryProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _WordStudySheet(
        word: word,
        verse: verse,
        chapterVerses: chapterVerses,
        verseIndex: verseIndex,
        selectedStrongNumber: selectedStrongNumber,
        loadDetails: () => repository.loadWordStudyDetails(
          word,
          selectedStrongIdentifier: selectedStrongNumber,
        ),
        onShowOccurrences: (identifier) =>
            _showWordOccurrences(sheetContext, word, identifier),
      ),
    );
  }

  void _showWordOccurrences(
    BuildContext wordSheetContext,
    BibleInterlinearWord word,
    String? strongIdentifier,
  ) {
    final future = ref
        .read(bibleResearchRepositoryProvider)
        .findWordOccurrences(word, strongIdentifier: strongIdentifier);
    showModalBottomSheet<void>(
      context: wordSheetContext,
      showDragHandle: true,
      builder: (occurrenceContext) => SafeArea(
        child: FutureBuilder<List<BibleResearchReference>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              developer.log(
                'Strong-number occurrence search failed.',
                name: 'eden.bible.reader',
                error: snapshot.error,
                stackTrace: snapshot.stackTrace,
              );
              return Padding(
                padding: const EdgeInsets.all(24),
                child: const Text(
                  'Other occurrences could not be loaded. Please try again.',
                ),
              );
            }
            final references = snapshot.data ?? const [];
            if (references.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child:
                    Text('No other occurrences were found in this database.'),
              );
            }
            return SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.6,
              child: ListView(
                children: [
                  for (final reference in references)
                    ListTile(
                      title: Text(reference.label),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            _occurrenceVerseTextSpan(
                              context,
                              reference.text,
                              reference.highlightWords,
                            ),
                            key: ValueKey(
                              'bible-occurrence-${reference.label}',
                            ),
                          ),
                          for (final detail in reference.details.entries.where(
                            (detail) =>
                                !const {
                                  'Occurrence match basis',
                                  'KJV verse mapping',
                                  'Result set',
                                }.contains(detail.key) &&
                                shouldDisplayBibleResearchDetail(
                                  detail.key,
                                  detail.value,
                                ),
                          ))
                            Text('${detail.key}: ${detail.value}'),
                        ],
                      ),
                      onTap: () {
                        Navigator.of(occurrenceContext).pop();
                        Navigator.of(wordSheetContext).pop();
                        if (mounted) {
                          openBibleReference(
                            this.context,
                            book: reference.book,
                            chapter: reference.chapter,
                            verse: reference.verse,
                          );
                        }
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  TextSpan _occurrenceVerseTextSpan(
    BuildContext context,
    String text,
    List<String> highlightWords,
  ) {
    final candidates = highlightWords
        .map((word) => word.trim())
        .where((word) => word.isNotEmpty)
        .toSet()
        .toList()
      ..sort((left, right) => right.length.compareTo(left.length));
    final matches = <RegExpMatch>[];
    for (final candidate in candidates) {
      final pattern = RegExp(
        '\\b${RegExp.escape(candidate)}\\b',
        caseSensitive: false,
      );
      for (final match in pattern.allMatches(text)) {
        final overlaps = matches.any(
          (existing) =>
              match.start < existing.end && existing.start < match.end,
        );
        if (!overlaps) matches.add(match);
      }
    }
    matches.sort((left, right) => left.start.compareTo(right.start));

    final spans = <TextSpan>[];
    var cursor = 0;
    final theme = Theme.of(context);
    for (final match in matches) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: TextStyle(
            backgroundColor: theme.colorScheme.tertiaryContainer,
            color: theme.colorScheme.onTertiaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(children: spans.isEmpty ? [TextSpan(text: text)] : spans);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<BibleVerse>>(
      future: widget.chapterFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _Unavailable(
            message: 'This chapter could not be loaded: ${snapshot.error}',
          );
        }

        final verses = snapshot.data ?? const <BibleVerse>[];
        final theme = Theme.of(context);
        final palette =
            _ReaderPalette.from(widget.readerBackground, theme.colorScheme);
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError &&
            !_adjacentPrefetchScheduled) {
          _adjacentPrefetchScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onChapterLoaded();
          });
        }
        if (snapshot.connectionState == ConnectionState.done &&
            widget.focusedVerse != null &&
            !_focusScheduled) {
          _focusScheduled = true;
          final navigationGeneration = _navigationGeneration;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _scrollToAndHighlight(verses, navigationGeneration);
          });
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth =
                constraints.maxWidth > 960 ? 960.0 : constraints.maxWidth;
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
                      location: widget.location,
                      locations: widget.locations,
                      translation: widget.translation,
                      fontSize: widget.fontSize,
                      onLocationChanged: widget.onLocationChanged,
                      onFontSizeChanged: widget.onFontSizeChanged,
                      studyMode: widget.studyMode,
                      onStudyModeChanged: widget.onStudyModeChanged,
                      interlinearStudyMode: widget.interlinearStudyMode,
                      onInterlinearStudyModeChanged:
                          widget.onInterlinearStudyModeChanged,
                    ),
                    if (widget.studyMode) const _StudyToolsPanel(),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) =>
                            _horizontalDragDistance = 0,
                        onHorizontalDragUpdate: _handleHorizontalDragUpdate,
                        onHorizontalDragEnd: _handleHorizontalDragEnd,
                        onHorizontalDragCancel: () =>
                            _horizontalDragDistance = 0,
                        child: ColoredBox(
                          key: const ValueKey('scriptureReaderBackground'),
                          color: palette.background,
                          child: snapshot.connectionState !=
                                  ConnectionState.done
                              ? const Center(child: CircularProgressIndicator())
                              : verses.isEmpty
                                  ? const _Unavailable(
                                      message:
                                          'No verses were returned for this chapter.')
                                  : _buildChapterContent(verses, palette),
                        ),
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

  Widget _buildVerse(BibleVerse verse, _ReaderPalette palette) {
    final isHighlighted = _isTargetVerse(verse.verse);
    final savedHighlightColor =
        _persistentHighlightColor(_savedHighlightColors[verse.verse]);
    final key = _verseKeys.putIfAbsent(verse.verse, GlobalKey.new);
    final verseContent = Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      child: RichText(
        text: TextSpan(
          children: [
            if (widget.showVerseNumbers)
              TextSpan(
                text: '${verse.verse} ',
                style: TextStyle(
                  fontSize: widget.fontSize * 0.67,
                  fontWeight: FontWeight.w700,
                  fontFamily: widget.scriptureFontStyle.fontFamily,
                  color: palette.verseNumber,
                  height: widget.readerLineSpacing.height,
                ),
              ),
            TextSpan(
              text: verse.text,
              style: TextStyle(
                fontSize: widget.fontSize,
                fontFamily: widget.scriptureFontStyle.fontFamily,
                height: widget.readerLineSpacing.height,
                letterSpacing: 0.1,
                color: palette.text,
              ),
            ),
          ],
        ),
      ),
    );

    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _showVerseActions(context, ref, verse),
      child: isHighlighted
          ? AnimatedBuilder(
              animation: _highlightColor,
              builder: (context, child) {
                final flashColor = _highlightColor.value ?? Colors.transparent;
                final color = savedHighlightColor == null
                    ? flashColor
                    : Color.alphaBlend(flashColor, savedHighlightColor);
                return DecoratedBox(
                  key: ValueKey('bibleVerseHighlight-${verse.verse}'),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: child,
                );
              },
              child: verseContent,
            )
          : savedHighlightColor == null
              ? verseContent
              : DecoratedBox(
                  key: ValueKey('bibleVerseSavedHighlight-${verse.verse}'),
                  decoration: BoxDecoration(
                    color: savedHighlightColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: verseContent,
                ),
    );
  }

  bool _isTargetVerse(int verse) {
    final start = widget.focusedVerse;
    if (start == null) return false;
    final end = widget.focusedEndVerse ?? start;
    return verse >= start && verse <= end;
  }

  Future<void> _scrollToAndHighlight(
    List<BibleVerse> verses,
    int navigationGeneration,
  ) async {
    if (!mounted || navigationGeneration != _navigationGeneration) return;
    final start = widget.focusedVerse!;
    final end = widget.focusedEndVerse ?? start;
    final availableVerses = verses.map((verse) => verse.verse).toSet();
    if (end < start ||
        end - start + 1 > availableVerses.length ||
        List<int>.generate(end - start + 1, (index) => start + index)
            .any((verse) => !availableVerses.contains(verse))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('The selected passage is not available in this Bible.'),
      ));
      return;
    }
    final target = _verseKeys[start]?.currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(
      target,
      alignment: 0.2,
      duration: const Duration(milliseconds: 250),
    );
    if (mounted && navigationGeneration == _navigationGeneration) {
      _highlightController.forward(from: 0);
    }
  }

  Future<void> _showVerseActions(
      BuildContext context, WidgetRef ref, BibleVerse verse) async {
    await _savedHighlightsLoad;
    if (!mounted || !context.mounted) return;
    final hasSavedHighlight = _savedHighlightColors.containsKey(verse.verse);
    final addNote = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
          child: Wrap(children: [
        ListTile(
            leading: const EdenBrandIcon(),
            title: const Text('Ask Eden AI'),
            onTap: () async {
              Navigator.pop(sheetContext);
              try {
                final chapterVerses = await widget.chapterFuture;
                if (!mounted || !context.mounted) return;
                final contextVerses = chapterVerses
                    .where((item) =>
                        item.verse >= verse.verse - 6 &&
                        item.verse <= verse.verse + 6)
                    .toList(growable: false);
                final passageContext = contextVerses
                    .map((item) =>
                        '${verse.book} ${verse.chapter}:${item.verse}'
                        '${item.verse == verse.verse ? ' [selected verse]' : ''}: '
                        '${item.text}')
                    .join('\n');
                context.push(
                  Uri(
                    path: '/eden-ai',
                    queryParameters: {
                      'context':
                          '${verse.book} ${verse.chapter}:${verse.verse}',
                      'passageContext': passageContext,
                      if (widget.translation != null)
                        'passageTranslation': widget.translation!,
                      'autoThemeAnalysis': 'true',
                    },
                  ).toString(),
                );
              } catch (error, stackTrace) {
                developer.log(
                  'Could not prepare verse context for Eden AI.',
                  name: 'eden.bible.reader',
                  error: error,
                  stackTrace: stackTrace,
                );
                if (mounted && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not prepare this verse for Eden AI. Please try again.',
                      ),
                    ),
                  );
                }
              }
            }),
        ListTile(
            leading: const Icon(Icons.bookmark_add_outlined),
            title: const Text('Bookmark'),
            onTap: () async {
              await ref
                  .read(userStudyRepositoryProvider)
                  .toggleBookmark(verse: verse);
              if (mounted) ref.invalidate(homeDashboardProvider);
              if (sheetContext.mounted) Navigator.pop(sheetContext);
            }),
        ListTile(
            leading: Icon(hasSavedHighlight
                ? Icons.highlight_off_outlined
                : Icons.palette_outlined),
            title: Text(hasSavedHighlight ? 'Remove highlight' : 'Highlight'),
            onTap: () async {
              if (hasSavedHighlight) {
                try {
                  await ref
                      .read(userStudyRepositoryProvider)
                      .removeHighlight(verse: verse);
                  if (!mounted) return;
                  ref.invalidate(homeDashboardProvider);
                  setState(() => _savedHighlightColors.remove(verse.verse));
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Highlight removed from ${verse.book} '
                        '${verse.chapter}:${verse.verse}.',
                      ),
                    ),
                  );
                } catch (error, stackTrace) {
                  developer.log(
                    'Could not remove a verse highlight.',
                    name: 'eden.bible.reader.highlights',
                    error: error,
                    stackTrace: stackTrace,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'The highlight could not be removed. Please try again.',
                        ),
                      ),
                    );
                  }
                }
                return;
              }

              final selectedColor = await showModalBottomSheet<String>(
                context: context,
                showDragHandle: true,
                builder: (pickerContext) => _HighlightColorPicker(
                  selectedColor: _savedHighlightColors[verse.verse],
                ),
              );
              if (selectedColor == null || !mounted) return;
              try {
                await ref
                    .read(userStudyRepositoryProvider)
                    .saveHighlight(verse: verse, color: selectedColor);
                if (!mounted) return;
                ref.invalidate(homeDashboardProvider);
                setState(
                    () => _savedHighlightColors[verse.verse] = selectedColor);
                if (sheetContext.mounted) Navigator.pop(sheetContext);
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '${_highlightColorLabel(selectedColor)} highlight saved for '
                      '${verse.book} ${verse.chapter}:${verse.verse}.',
                    ),
                  ),
                );
              } catch (error, stackTrace) {
                developer.log(
                  'Could not save a verse highlight.',
                  name: 'eden.bible.reader.highlights',
                  error: error,
                  stackTrace: stackTrace,
                );
                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'The highlight could not be saved. Please try again.',
                      ),
                    ),
                  );
                }
              }
            }),
        ListTile(
            leading: const Icon(Icons.note_add_outlined),
            title: const Text('Add note'),
            onTap: () {
              Navigator.pop(sheetContext, true);
            }),
      ])),
    );
    if (addNote == true && context.mounted) {
      await _addNote(context, ref, verse);
    }
  }

  Future<void> _addNote(
      BuildContext context, WidgetRef ref, BibleVerse verse) async {
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _VerseNoteDialog(verse: verse),
    );
    if (body != null && body.isNotEmpty && context.mounted) {
      await ref
          .read(userStudyRepositoryProvider)
          .saveNote(verse: verse, body: body);
      if (mounted) ref.invalidate(homeDashboardProvider);
    }
  }
}

class _HighlightColorPicker extends StatelessWidget {
  const _HighlightColorPicker({required this.selectedColor});

  final String? selectedColor;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose highlight color',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in _highlightPalette.entries)
                    ChoiceChip(
                      key: ValueKey('highlight_color_${entry.key}'),
                      avatar: CircleAvatar(
                        backgroundColor: entry.value,
                        radius: 9,
                      ),
                      label: Text(_highlightColorLabel(entry.key)),
                      selected: selectedColor == entry.key,
                      onSelected: (_) => Navigator.pop(context, entry.key),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
}

const Map<String, Color> _highlightPalette = {
  'yellow': Color(0xFFFFEB3B),
  'green': Color(0xFF81C784),
  'blue': Color(0xFF64B5F6),
  'pink': Color(0xFFF48FB1),
  'purple': Color(0xFFBA68C8),
};

Color? _persistentHighlightColor(String? name) {
  final color = _highlightPalette[name];
  return color?.withValues(alpha: 0.38);
}

String _highlightColorLabel(String name) =>
    '${name[0].toUpperCase()}${name.substring(1)}';

class _VerseNoteDialog extends StatefulWidget {
  const _VerseNoteDialog({required this.verse});

  final BibleVerse verse;

  @override
  State<_VerseNoteDialog> createState() => _VerseNoteDialogState();
}

class _VerseNoteDialogState extends State<_VerseNoteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(
            'Note on ${widget.verse.book} ${widget.verse.chapter}:${widget.verse.verse}'),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Write a study note'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      );
}

class _ReaderToolbar extends StatelessWidget {
  const _ReaderToolbar(
      {required this.location,
      required this.locations,
      required this.translation,
      required this.fontSize,
      required this.onLocationChanged,
      required this.onFontSizeChanged,
      required this.studyMode,
      required this.onStudyModeChanged,
      required this.interlinearStudyMode,
      required this.onInterlinearStudyModeChanged});

  final BibleLocation location;
  final List<BibleLocation> locations;
  final String? translation;
  final double fontSize;
  final ValueChanged<BibleLocation> onLocationChanged;
  final ValueChanged<double> onFontSizeChanged;
  final bool studyMode;
  final ValueChanged<bool> onStudyModeChanged;
  final bool interlinearStudyMode;
  final ValueChanged<bool> onInterlinearStudyModeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 400;
    final currentIndex = locations.indexWhere((item) =>
        item.book == location.book && item.chapter == location.chapter);
    final canGoPrevious = currentIndex > 0;
    final canGoNext = currentIndex >= 0 && currentIndex < locations.length - 1;
    final books = locations.map((item) => item.book).toSet().toList();
    final chapters = locations
        .where((item) => item.book == location.book)
        .map((item) => item.chapter)
        .toList();

    return Container(
      key: const ValueKey('bible_reader_header'),
      margin: compact
          ? const EdgeInsets.fromLTRB(12, 4, 12, 4)
          : const EdgeInsets.fromLTRB(16, 10, 16, 8),
      padding: compact
          ? const EdgeInsets.fromLTRB(8, 6, 8, 8)
          : const EdgeInsets.fromLTRB(12, 10, 12, 12),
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
                visualDensity:
                    compact ? VisualDensity.compact : VisualDensity.standard,
                onPressed: canGoPrevious
                    ? () => onLocationChanged(locations[currentIndex - 1])
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      compact
                          ? '${location.book} ${location.chapter}'
                          : location.book,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Chapter ${location.chapter}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (translation != null)
                      Text(
                        translation!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Next chapter',
                visualDensity:
                    compact ? VisualDensity.compact : VisualDensity.standard,
                onPressed: canGoNext
                    ? () => onLocationChanged(locations[currentIndex + 1])
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              IconButton(
                tooltip: 'Decrease text size',
                visualDensity:
                    compact ? VisualDensity.compact : VisualDensity.standard,
                onPressed: fontSize > 14
                    ? () => onFontSizeChanged(fontSize - 1)
                    : null,
                icon: const Icon(Icons.text_decrease_rounded),
              ),
              IconButton(
                tooltip: 'Increase text size',
                visualDensity:
                    compact ? VisualDensity.compact : VisualDensity.standard,
                onPressed: fontSize < 28
                    ? () => onFontSizeChanged(fontSize + 1)
                    : null,
                icon: const Icon(Icons.text_increase_rounded),
              ),
              IconButton(
                tooltip: studyMode ? 'Close study tools' : 'Open study tools',
                visualDensity:
                    compact ? VisualDensity.compact : VisualDensity.standard,
                onPressed: () => onStudyModeChanged(!studyMode),
                icon: Icon(
                    studyMode ? Icons.close_rounded : Icons.menu_book_rounded),
              ),
            ],
          ),
          SizedBox(height: compact ? 4 : 8),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('bible-book-selector'),
                  isExpanded: true,
                  menuMaxHeight: 420,
                  initialValue: location.book,
                  decoration: const InputDecoration(
                    labelText: 'Book',
                    isDense: true,
                  ),
                  onChanged: (book) {
                    if (book == null) return;
                    final bookLocations =
                        locations.where((item) => item.book == book);
                    final nextLocation = bookLocations.firstWhere(
                      (item) => item.chapter == 1,
                      orElse: () => bookLocations.first,
                    );
                    onLocationChanged(nextLocation);
                  },
                  items: [
                    for (final book in books)
                      DropdownMenuItem(
                        value: book,
                        child: Text(book, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                ),
              ),
              SizedBox(width: compact ? 8 : 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  key: const ValueKey('bible-chapter-selector'),
                  isExpanded: true,
                  menuMaxHeight: 420,
                  initialValue: location.chapter,
                  decoration: const InputDecoration(
                    labelText: 'Chapter',
                    isDense: true,
                  ),
                  onChanged: (chapter) {
                    if (chapter == null) return;
                    final nextLocation = locations.firstWhere(
                      (item) =>
                          item.book == location.book && item.chapter == chapter,
                    );
                    onLocationChanged(nextLocation);
                  },
                  items: [
                    for (final chapter in chapters)
                      DropdownMenuItem(
                        value: chapter,
                        child: Text('$chapter'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(top: compact ? 0 : 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Study Mode',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  label: 'Study Mode',
                  child: Switch.adaptive(
                    key: const ValueKey('bible-interlinear-study-mode'),
                    value: interlinearStudyMode,
                    onChanged: onInterlinearStudyModeChanged,
                  ),
                ),
              ],
            ),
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
    final theme = Theme.of(context);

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
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 0,
            children: [
              for (final category in bibleResearchCategories.where(
                (category) =>
                    category.id != 'morphology' &&
                    category.id != 'cross_references',
              ))
                ActionChip(
                  label: Text(category.title),
                  onPressed: () => context.push(
                    Uri(
                      path: '/bible/research/tool',
                      queryParameters: {'category': category.id},
                    ).toString(),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReaderPalette {
  const _ReaderPalette({
    required this.background,
    required this.text,
    required this.verseNumber,
  });

  final Color background;
  final Color text;
  final Color verseNumber;
  static _ReaderPalette from(
    ReaderBackground background,
    ColorScheme theme,
  ) =>
      switch (background) {
        ReaderBackground.system => _ReaderPalette(
            background: theme.surface,
            text: theme.onSurface,
            verseNumber: theme.primary,
          ),
        ReaderBackground.light => const _ReaderPalette(
            background: Color(0xFFFFFFFF),
            text: Color(0xFF1F1F1F),
            verseNumber: Color(0xFF005AA7),
          ),
        ReaderBackground.sepia => const _ReaderPalette(
            background: Color(0xFFF4ECD8),
            text: Color(0xFF3B3024),
            verseNumber: Color(0xFF76552F),
          ),
        ReaderBackground.dark => const _ReaderPalette(
            background: Color(0xFF161616),
            text: Color(0xFFF1EEE8),
            verseNumber: Color(0xFFF2C66D),
          ),
      };
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 12),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          )));
}

class _InterlinearStatus extends StatelessWidget {
  const _InterlinearStatus({
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Card(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(child: Text(message)),
              if (onRetry != null)
                TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    );
  }
}

bool _hasNonKjvTranslation(String? translation) {
  final normalized = translation?.trim().toLowerCase();
  return normalized != null &&
      normalized.isNotEmpty &&
      normalized != 'kjv' &&
      !normalized.contains('king james');
}

class _InterlinearWordGrid extends StatelessWidget {
  static const double _columnWidth = 112;

  const _InterlinearWordGrid({
    required this.words,
    required this.fontSize,
    required this.fontFamily,
    required this.lineHeight,
    required this.compact,
    required this.onOpen,
  });

  final List<BibleInterlinearWord> words;
  final double fontSize;
  final String? fontFamily;
  final double lineHeight;
  final bool compact;
  final void Function(BibleInterlinearWord word, String? strongNumber) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Table(
      defaultColumnWidth: const FixedColumnWidth(_columnWidth),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        _row(
          words,
          (word) {
            if (word.surfaceStatus == 'LEXEME_FALLBACK_NOT_EXACT_TOKEN') {
              return null;
            }
            return _text(
              word.originalLanguageGloss,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
              ),
            );
          },
        ),
        _row(
          words,
          (word) => InkWell(
            onTap: () => onOpen(word, null),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 44 : 48),
              child: Center(
                child: _text(
                  word.surfaceForm,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontFamily: fontFamily,
                    height: lineHeight,
                    letterSpacing: 0.1,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
        _row(
          words,
          (word) => _text(
            word.transliteration,
            style: theme.textTheme.bodySmall?.copyWith(fontSize: fontSize),
          ),
        ),
        _row(
          words,
          (word) => _text(
            word.morphologyTag,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: fontSize,
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.1,
            ),
          ),
        ),
        _row(
          words,
          (word) {
            final identifiers = word.strongIdentifiers.isEmpty
                ? [
                    for (var index = 0;
                        index < word.strongNumbers.length;
                        index++)
                      BibleStrongIdentifier(
                        baseNumber: word.strongNumbers[index],
                        tagOrder: index + 1,
                      ),
                  ]
                : word.strongIdentifiers;
            if (identifiers.isEmpty) return null;
            return Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final identifier in identifiers)
                  TextButton(
                    onPressed: () => onOpen(word, identifier.displayNumber),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      minimumSize: const Size(44, 28),
                      textStyle: theme.textTheme.labelLarge?.copyWith(
                        fontSize: fontSize,
                      ),
                    ),
                    child: Text(identifier.displayNumber),
                  ),
              ],
            );
          },
        ),
        _row(
          words,
          (word) {
            final linkedWords = word.alignments
                .expand((alignment) => alignment.kjvWords)
                .toSet()
                .toList();
            return _text(
              linkedWords.isEmpty ? null : linkedWords.join(' · '),
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: fontSize,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            );
          },
        ),
        _row(
          words,
          (word) => _text(
            word.lemma,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: fontSize,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        _row(
          words,
          (word) => _text(
            word.lemmaTransliteration,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: fontSize,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  TableRow _row(
    List<BibleInterlinearWord> words,
    Widget? Function(BibleInterlinearWord word) buildCell,
  ) {
    return TableRow(
      children: [
        for (final word in words)
          Directionality(
            textDirection:
                word.language == 'Hebrew' || word.language == 'Aramaic'
                    ? TextDirection.rtl
                    : TextDirection.ltr,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 6,
                vertical: compact ? 1 : 3,
              ),
              child: Center(child: buildCell(word) ?? const SizedBox.shrink()),
            ),
          ),
      ],
    );
  }

  Widget? _text(String? value, {required TextStyle? style}) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return Text(
      text,
      textAlign: TextAlign.center,
      softWrap: true,
      style: style,
    );
  }
}

class _WordStudySheet extends StatefulWidget {
  const _WordStudySheet({
    required this.word,
    required this.verse,
    required this.chapterVerses,
    required this.verseIndex,
    required this.selectedStrongNumber,
    required this.loadDetails,
    required this.onShowOccurrences,
  });

  final BibleInterlinearWord word;
  final BibleVerse verse;
  final List<BibleVerse> chapterVerses;
  final int verseIndex;
  final String? selectedStrongNumber;
  final Future<BibleWordStudyDetails> Function() loadDetails;
  final ValueChanged<String?> onShowOccurrences;

  @override
  State<_WordStudySheet> createState() => _WordStudySheetState();
}

class _WordStudySheetState extends State<_WordStudySheet> {
  late Future<BibleWordStudyDetails> _detailsFuture;

  @override
  void initState() {
    super.initState();
    _detailsFuture = widget.loadDetails();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: FutureBuilder<BibleWordStudyDetails>(
          future: _detailsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Word-study details could not be loaded: '
                        '${snapshot.error}'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () =>
                          setState(() => _detailsFuture = widget.loadDetails()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                20 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: _buildDetails(
                theme,
                snapshot.data!,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDetails(
    ThemeData theme,
    BibleWordStudyDetails details,
  ) {
    final word = widget.word;
    final contextVerses = <BibleVerse>[
      if (widget.verseIndex > 0) widget.chapterVerses[widget.verseIndex - 1],
      widget.verse,
      if (widget.verseIndex + 1 < widget.chapterVerses.length)
        widget.chapterVerses[widget.verseIndex + 1],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${word.language} word study',
          style:
              theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (widget.selectedStrongNumber != null)
          Text('Strong’s number: ${widget.selectedStrongNumber}'),
        const SizedBox(height: 12),
        _detailField('Original-script surface form', word.surfaceForm),
        _detailField('Transliteration', word.transliteration),
        _detailField('Dictionary lemma', word.lemma),
        _detailField('Lemma transliteration', word.lemmaTransliteration),
        if (widget.selectedStrongNumber == null)
          _detailField('Strong’s number', word.strongNumbers.join(', ')),
        _detailField('Morphology', word.morphologyTag),
        for (final alignment in word.alignments
            .where((alignment) => alignment.kjvWords.isNotEmpty))
          _detailField('KJV aligned word(s)', alignment.kjvWords.join(', ')),
        for (final morphology
            in details.morphology.where((item) => item.resolved))
          _detailField(
            'Parsing ${morphology.code}',
            morphology.description,
          ),
        if (details.strongEntries.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Strong’s lexical entry', style: theme.textTheme.titleMedium),
          for (final entry in details.strongEntries) ...[
            _detailField('Lexical form', entry.lemma),
            _detailField('Transliteration', entry.transliteration),
            _detailField('Dictionary definition', _plainText(entry.definition)),
            _detailField('Origin', _plainText(entry.derivation)),
            _detailField('Database status', entry.databaseStatus),
          ],
        ],
        if (details.lexiconEntries.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Lexicon', style: theme.textTheme.titleMedium),
          for (final entry in details.lexiconEntries) ...[
            _detailField('Lexicon lemma', entry.lemma),
            _detailField('Transliteration', entry.transliteration),
            _detailField('Lexicon language', entry.language),
            _detailField('Category', entry.category),
            _detailField('Dictionary brief gloss', entry.gloss),
            _detailField(
              'Dictionary definition',
              _plainText(entry.definition),
            ),
          ],
        ],
        if (contextVerses.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Verse context', style: theme.textTheme.titleMedium),
          for (final verse in contextVerses)
            _detailField(
              '${verse.book} ${verse.chapter}:${verse.verse}',
              verse.text,
            ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () =>
              widget.onShowOccurrences(widget.selectedStrongNumber),
          icon: const Icon(Icons.manage_search_rounded),
          label: const Text('Search other occurrences'),
        ),
      ],
    );
  }

  Widget _detailField(String label, String? value) {
    final content = value?.trim() ?? '';
    if (!shouldDisplayBibleResearchDetail(label, content)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text('$label: $content'),
    );
  }
}

String _plainText(String value) => value
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', '\'')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
