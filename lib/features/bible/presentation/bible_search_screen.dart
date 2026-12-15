import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/eden_state_widgets.dart';
import '../../../app/providers/database_providers.dart';
import '../../../app/providers/user_data_providers.dart';
import '../data/bible_search_repository.dart';
import '../data/bible_search_history_repository.dart';
import 'bible_reference_navigation.dart';

class BibleSearchScreen extends ConsumerStatefulWidget {
  const BibleSearchScreen({super.key});

  @override
  ConsumerState<BibleSearchScreen> createState() => _BibleSearchScreenState();
}

class _BibleSearchScreenState extends ConsumerState<BibleSearchScreen> {
  static const _initialResultCount = 30;
  static const _allSearchResultsLimit = 31102;
  static const _oldTestamentBooks = {
    'Genesis',
    'Exodus',
    'Leviticus',
    'Numbers',
    'Deuteronomy',
    'Joshua',
    'Judges',
    'Ruth',
    '1 Samuel',
    '2 Samuel',
    '1 Kings',
    '2 Kings',
    '1 Chronicles',
    '2 Chronicles',
    'Ezra',
    'Nehemiah',
    'Esther',
    'Job',
    'Psalms',
    'Proverbs',
    'Ecclesiastes',
    'Song of Solomon',
    'Isaiah',
    'Jeremiah',
    'Lamentations',
    'Ezekiel',
    'Daniel',
    'Hosea',
    'Joel',
    'Amos',
    'Obadiah',
    'Jonah',
    'Micah',
    'Nahum',
    'Habakkuk',
    'Zephaniah',
    'Haggai',
    'Zechariah',
    'Malachi',
  };

  final _controller = TextEditingController();
  Future<List<BibleSearchResult>>? _results;
  List<BibleSearchHistoryEntry> _historyEntries = const [];
  String? _lastQuery;
  String? _historyError;
  BibleSearchMode _mode = BibleSearchMode.word;
  String _selectedScope = 'All scripture';
  bool _showAllResults = false;
  bool _showHistory = false;
  bool _historyLoading = false;
  int _historyRequestId = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      setState(() {
        _results = null;
        _lastQuery = null;
        _showHistory = false;
      });
      return;
    }
    setState(() {
      _showHistory = false;
      _selectedScope = 'All scripture';
      _showAllResults = false;
      _lastQuery = query;
      _results = ref.read(bibleSearchRepositoryProvider).search(
            query,
            limit: _allSearchResultsLimit,
            mode: _mode,
          );
    });
    unawaited(_recordSearch(query));
  }

  Future<void> _recordSearch(String query) async {
    try {
      await ref.read(bibleSearchHistoryRepositoryProvider).record(query);
    } catch (error, stackTrace) {
      developer.log(
        'Could not save a Scripture Search query.',
        name: 'eden.bible.search.history',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Search history could not be updated.')),
        );
      }
    }
  }

  void _toggleHistory() {
    final showHistory = !_showHistory;
    setState(() {
      _showHistory = showHistory;
    });
    if (showHistory) unawaited(_loadHistory());
  }

  Future<void> _loadHistory() async {
    final requestId = ++_historyRequestId;
    setState(() {
      _historyLoading = true;
      _historyError = null;
    });
    try {
      final entries =
          await ref.read(bibleSearchHistoryRepositoryProvider).load();
      if (!mounted || requestId != _historyRequestId) return;
      setState(() {
        _historyEntries = entries;
        _historyLoading = false;
      });
    } catch (error, stackTrace) {
      developer.log(
        'Could not load Scripture Search history.',
        name: 'eden.bible.search.history',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted || requestId != _historyRequestId) return;
      setState(() {
        _historyLoading = false;
        _historyError =
            'We could not load your search history. Please try again.';
      });
    }
  }

  Future<void> _clearHistory() async {
    final requestId = ++_historyRequestId;
    try {
      final repository = ref.read(bibleSearchHistoryRepositoryProvider);
      await repository.clear();
      if (!mounted || requestId != _historyRequestId) return;
      setState(() {
        _historyEntries = const [];
        _historyError = null;
        _historyLoading = false;
      });
    } catch (error, stackTrace) {
      developer.log(
        'Could not clear Scripture Search history.',
        name: 'eden.bible.search.history',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted || requestId != _historyRequestId) return;
      setState(() => _historyLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Search history could not be cleared.')),
      );
    }
  }

  void _selectScope(String scope) {
    if (scope == _selectedScope) return;
    setState(() {
      _selectedScope = scope;
      _showAllResults = false;
    });
  }

  List<BibleSearchResult> _resultsForScope(
    List<BibleSearchResult> results,
  ) {
    if (_selectedScope == 'All scripture') return results;
    if (_selectedScope == 'Old Testament') {
      return results
          .where((result) => _oldTestamentBooks.contains(result.verse.book))
          .toList();
    }
    if (_selectedScope == 'New Testament') {
      return results
          .where((result) => !_oldTestamentBooks.contains(result.verse.book))
          .toList();
    }
    return results
        .where((result) => result.verse.book == _selectedScope)
        .toList();
  }

  Widget _buildHistory() {
    final theme = Theme.of(context);
    if (_historyLoading) {
      return const EdenLoadingState(
        message: 'Loading search history…',
        icon: Icons.history_rounded,
      );
    }
    final historyError = _historyError;
    if (historyError != null) {
      return EdenErrorState(
        title: 'Search history unavailable',
        message: historyError,
        onRetry: () => unawaited(_loadHistory()),
      );
    }
    if (_historyEntries.isEmpty) {
      return const EdenEmptyState(
        title: 'No search history yet',
        message: 'Your recent Scripture searches will appear here.',
        icon: Icons.history_rounded,
      );
    }
    return ListView.separated(
      key: const ValueKey('bible_search_history'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      itemCount: _historyEntries.length + 1,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        color: theme.colorScheme.outlineVariant,
      ),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Text(
              'Recent searches',
              style: theme.textTheme.titleMedium,
            ),
          );
        }
        final entry = _historyEntries[index - 1];
        return ListTile(
          leading: const Icon(Icons.history_rounded),
          title: Text(entry.query),
          subtitle: Text(
            MaterialLocalizations.of(context).formatMediumDate(
              entry.searchedAt,
            ),
          ),
          onTap: () {
            _controller.text = entry.query;
            _search();
          },
        );
      },
    );
  }

  void _selectMode(Set<BibleSearchMode> selection) {
    if (selection.isEmpty || selection.first == _mode) return;
    setState(() => _mode = selection.first);
    if (_results != null && _controller.text.trim().isNotEmpty) _search();
  }

  Future<void> _openSearchResult(BibleSearchResult result) async {
    final verse = result.verse;
    try {
      final chapter = await ref.read(bibleRepositoryProvider).loadChapter(
            book: verse.book,
            chapter: verse.chapter,
            translation: 'KJV',
          );
      if (!mounted) return;
      if (!chapter.any((candidate) => candidate.verse == verse.verse)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This passage is not available in the KJV database.'),
          ),
        );
        return;
      }
      openBibleReference(
        context,
        book: verse.book,
        chapter: verse.chapter,
        verse: verse.verse,
        translation: 'KJV',
      );
    } catch (error, stackTrace) {
      developer.log(
        'Could not open a Scripture Search result.',
        name: 'eden.bible.search.navigation',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('This passage could not be opened. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _controller.text.trim();

    return Scaffold(
      appBar: AppBar(
        title: Text(_showHistory ? 'Search history' : 'Search Scripture'),
        actions: [
          if (_showHistory)
            IconButton(
              tooltip: 'Clear search history',
              onPressed: _clearHistory,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          IconButton(
            tooltip: _showHistory ? 'Close search history' : 'Search history',
            onPressed: _toggleHistory,
            icon: Icon(
              _showHistory ? Icons.search_rounded : Icons.history_rounded,
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth =
              constraints.maxWidth > 960 ? 960.0 : constraints.maxWidth;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: theme.colorScheme.outlineVariant),
                      ),
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: InputDecoration(
                          hintText: _mode == BibleSearchMode.word
                              ? 'Search for a word or reference'
                              : 'Search for an exact phrase',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: IconButton(
                            tooltip: 'Search',
                            onPressed: _search,
                            icon: const Icon(Icons.arrow_forward_rounded),
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<BibleSearchMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: BibleSearchMode.word,
                            icon: Icon(Icons.text_fields_rounded),
                            label: Text('Word search'),
                          ),
                          ButtonSegment(
                            value: BibleSearchMode.phrase,
                            icon: Icon(Icons.format_quote_rounded),
                            label: Text('Phrase search'),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: _selectMode,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _showHistory
                        ? _buildHistory()
                        : _results == null
                            ? _SearchHint(query: query)
                            : FutureBuilder<List<BibleSearchResult>>(
                                future: _results,
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState !=
                                      ConnectionState.done) {
                                    return const EdenLoadingState(
                                      message: 'Searching Scripture…',
                                      icon: Icons.search_rounded,
                                    );
                                  }
                                  if (snapshot.hasError) {
                                    final error = snapshot.error;
                                    return EdenErrorState(
                                      title: error is BibleSearchQueryException
                                          ? 'Invalid search query'
                                          : 'Search unavailable',
                                      message: error
                                              is BibleSearchQueryException
                                          ? error.message
                                          : 'We could not complete that search. Please try again.',
                                      onRetry: _search,
                                    );
                                  }

                                  final results = snapshot.data ??
                                      const <BibleSearchResult>[];
                                  if (results.isEmpty) {
                                    return EdenEmptyState(
                                      title: 'No matching verses found',
                                      message: _lastQuery == null ||
                                              _lastQuery!.isEmpty
                                          ? 'Search the Bible by word, phrase, or reference.'
                                          : 'No verses matched “$_lastQuery”. Try a shorter phrase, a different word, or a fuller reference.',
                                      icon: Icons.search_off_rounded,
                                    );
                                  }

                                  return _buildSearchResults(
                                    theme,
                                    results,
                                    query,
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchResults(
    ThemeData theme,
    List<BibleSearchResult> results,
    String query,
  ) {
    final bookCounts = <String, int>{};
    var oldTestamentCount = 0;
    var newTestamentCount = 0;
    for (final result in results) {
      final book = result.verse.book;
      bookCounts.update(book, (count) => count + 1, ifAbsent: () => 1);
      if (_oldTestamentBooks.contains(book)) {
        oldTestamentCount++;
      } else {
        newTestamentCount++;
      }
    }
    final scopes = <String>[
      'All scripture',
      if (oldTestamentCount > 0) 'Old Testament',
      if (newTestamentCount > 0) 'New Testament',
      ...bookCounts.keys,
    ];
    final selectedResults = _resultsForScope(results);
    final shownResults = _showAllResults
        ? selectedResults
        : selectedResults.take(_initialResultCount).toList();
    final occurrenceCount =
        selectedResults.where((result) => !result.isApproximate).fold<int>(
              0,
              (total, result) => total + _resultOccurrenceCount(result, query),
            );
    final isLocationSearch = selectedResults.any(
      (result) => result.retrievalPaths.any(
        (path) => const [
          'passage:',
          'book:',
          'book-sample:',
          'chapter-range:',
          'chapter-section:',
          'context:',
        ].any((prefix) => path.startsWith(prefix)),
      ),
    );
    final allResultsLoaded =
        results.isNotEmpty && results.first.total <= results.length;
    final counts = <String, int>{
      'All scripture': results.length,
      if (oldTestamentCount > 0) 'Old Testament': oldTestamentCount,
      if (newTestamentCount > 0) 'New Testament': newTestamentCount,
      ...bookCounts,
    };

    return ListView.separated(
      key: const ValueKey('bible_search_results'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      itemCount: shownResults.length + 1,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        indent: 8,
        endIndent: 8,
        color: theme.colorScheme.outlineVariant,
      ),
      itemBuilder: (context, index) {
        if (index == 0) {
          final firstResult = selectedResults.first;
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  firstResult.isApproximate
                      ? 'No exact match. Showing ${selectedResults.length} close spelling matches.'
                      : isLocationSearch
                          ? '${selectedResults.length} verses in the selected passage'
                          : allResultsLoaded
                              ? '$occurrenceCount ${occurrenceCount == 1 ? 'occurrence' : 'occurrences'} in ${selectedResults.length} matching ${selectedResults.length == 1 ? 'verse' : 'verses'} across the Bible'
                              : 'At least $occurrenceCount occurrences in ${selectedResults.length} loaded matching verses',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final scope in scopes)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              '${scope == 'All scripture' ? 'All' : scope} '
                              '(${counts[scope]})',
                            ),
                            selected: _selectedScope == scope,
                            onSelected: (_) => _selectScope(scope),
                          ),
                        ),
                    ],
                  ),
                ),
                if (selectedResults.length > _initialResultCount)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(
                        () => _showAllResults = !_showAllResults,
                      ),
                      child: Text(_showAllResults ? 'Show fewer' : 'Show all'),
                    ),
                  ),
              ],
            ),
          );
        }
        final result = shownResults[index - 1];
        final verseOccurrenceCount = _resultOccurrenceCount(result, query);
        final reference =
            '${result.verse.book} ${result.verse.chapter}:${result.verse.verse}';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: InkWell(
            key: ValueKey(
              'bible_search_result_'
              '${result.verse.book}_'
              '${result.verse.chapter}_'
              '${result.verse.verse}',
            ),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openSearchResult(result),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reference,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodyLarge?.copyWith(
                        height: 1.6,
                        color: theme.colorScheme.onSurface,
                      ),
                      children: _buildHighlightedSpans(
                        context,
                        result.verse.text,
                        query,
                        matchedTerms: result.matchedTerms,
                      ),
                    ),
                  ),
                  if (!result.isApproximate && !isLocationSearch) ...[
                    const SizedBox(height: 4),
                    Text(
                      '$verseOccurrenceCount '
                      '${verseOccurrenceCount == 1 ? 'occurrence' : 'occurrences'} in this verse',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (result.isApproximate) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Close spelling match',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.secondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<InlineSpan> _buildHighlightedSpans(
    BuildContext context,
    String text,
    String query, {
    List<String> matchedTerms = const [],
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return [TextSpan(text: text)];
    }

    final theme = Theme.of(context);
    final spans = <InlineSpan>[];
    final terms = matchedTerms.isNotEmpty
        ? matchedTerms
        : _mode == BibleSearchMode.word
            ? _searchTokens(trimmed)
            : [trimmed.replaceAll('"', '')];
    final uniqueTerms = terms.where((term) => term.isNotEmpty).toSet().toList()
      ..sort((left, right) => right.length.compareTo(left.length));
    if (uniqueTerms.isEmpty) return [TextSpan(text: text)];
    final matches = RegExp(
      uniqueTerms.map(RegExp.escape).join('|'),
      caseSensitive: false,
    ).allMatches(text);
    var previousEnd = 0;
    for (final match in matches) {
      if (match.start > previousEnd) {
        spans.add(TextSpan(text: text.substring(previousEnd, match.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
            background: Paint()
              ..color = theme.colorScheme.primary.withValues(alpha: 0.12),
          ),
        ),
      );
      previousEnd = match.end;
    }
    if (previousEnd < text.length) {
      spans.add(TextSpan(text: text.substring(previousEnd)));
    }
    return spans;
  }

  List<String> _searchTokens(String value) => RegExp(
        r'[\p{L}\p{N}]+',
        unicode: true,
      )
          .allMatches(value.toLowerCase())
          .map((match) => match.group(0)!)
          .toList();

  int _resultOccurrenceCount(BibleSearchResult result, String query) {
    if (_mode == BibleSearchMode.word) {
      final terms = _searchTokens(query).toSet();
      return _searchTokens(result.verse.text).where(terms.contains).length;
    }

    final trimmed = query.trim();
    final phrase = trimmed.startsWith('"') && trimmed.endsWith('"') ||
            trimmed.startsWith('“') && trimmed.endsWith('”') ||
            trimmed.startsWith('‘') && trimmed.endsWith('’')
        ? trimmed.substring(1, trimmed.length - 1).trim()
        : trimmed;
    if (phrase.isEmpty) return 0;

    final normalizedText = result.verse.text.toLowerCase();
    final normalizedPhrase = phrase.toLowerCase();
    var count = 0;
    var start = 0;
    while (true) {
      final match = normalizedText.indexOf(normalizedPhrase, start);
      if (match < 0) return count;
      final end = match + normalizedPhrase.length;
      final wholePhrase =
          (match == 0 || !_isWordCharacterAt(normalizedText, match - 1)) &&
              (end == normalizedText.length ||
                  !_isWordCharacterAt(normalizedText, end));
      if (wholePhrase) count++;
      start = match + 1;
    }
  }

  bool _isWordCharacterAt(String value, int index) =>
      RegExp(r'[\p{L}\p{N}]', unicode: true)
          .hasMatch(String.fromCharCode(value.codeUnitAt(index)));
}

class _SearchHint extends StatelessWidget {
  const _SearchHint({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    if (query.isNotEmpty) {
      return const EdenLoadingState(
        message: 'Preparing Scripture results…',
        icon: Icons.search_rounded,
      );
    }

    return const EdenEmptyState(
      title: 'Search the Bible',
      message:
          'Choose Word search for individual terms or Phrase search for exact word order. Spelling variations are checked when there is no exact match.',
      icon: Icons.search_rounded,
    );
  }
}
