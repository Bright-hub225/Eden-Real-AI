import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/eden_brand_icon.dart';
import '../../../app/providers/database_providers.dart';
import '../data/bible_research_repository.dart';
import '../../original_language_keyboard/application/original_language_keyboard_controller.dart';
import '../../original_language_keyboard/domain/original_language.dart';
import '../../original_language_keyboard/domain/original_language_search_normalizer.dart';
import '../../original_language_keyboard/presentation/original_language_keyboard_sheet.dart';
import 'bible_reference_navigation.dart';
import 'bible_research_detail_visibility.dart';

class DeepResearchScreen extends ConsumerStatefulWidget {
  const DeepResearchScreen({super.key, this.category});

  final String? category;

  @override
  ConsumerState<DeepResearchScreen> createState() => _DeepResearchScreenState();
}

class _DeepResearchScreenState extends ConsumerState<DeepResearchScreen> {
  final _controller = TextEditingController();
  late final _keyboardController =
      OriginalLanguageKeyboardController(_controller);
  Future<List<BibleResearchItem>>? _results;
  String? _lastQuery;

  BibleResearchCategory? get _category {
    for (final category in bibleResearchCategories) {
      if (category.id == widget.category) return category;
    }
    return null;
  }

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
      });
      return;
    }

    final repository = ref.read(bibleResearchRepositoryProvider);
    final future = _category == null
        ? repository.deepResearch(query)
        : repository.search(_category!.id, query);
    setState(() {
      _lastQuery = query;
      _results = future;
    });
  }

  void _openOriginalLanguageKeyboard(OriginalLanguage language) {
    FocusScope.of(context).unfocus();
    showOriginalLanguageKeyboard(
      context: context,
      language: language,
      controller: _keyboardController,
      onSearch: _search,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = _category;
    final deepResearch = category == null;
    final keyboardLanguage = originalLanguageForResearchCategory(category?.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(category?.title ?? 'Deep research'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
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
                        textDirection:
                            keyboardLanguage == OriginalLanguage.hebrew
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                        textAlign: keyboardLanguage == OriginalLanguage.hebrew
                            ? TextAlign.right
                            : TextAlign.left,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: InputDecoration(
                          hintText: category == null
                              ? 'Search a verse or word'
                              : 'Search ${category.title.toLowerCase()}',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: SizedBox(
                            width: keyboardLanguage == null ? 48 : 96,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (keyboardLanguage != null)
                                  IconButton(
                                    tooltip: keyboardLanguage ==
                                            OriginalLanguage.hebrew
                                        ? 'Open Hebrew keyboard'
                                        : 'Open Greek keyboard',
                                    onPressed: () =>
                                        _openOriginalLanguageKeyboard(
                                      keyboardLanguage,
                                    ),
                                    icon:
                                        const Icon(Icons.keyboard_alt_outlined),
                                  ),
                                IconButton(
                                  tooltip: 'Search Scripture',
                                  onPressed: _search,
                                  icon: const Icon(Icons.arrow_forward_rounded),
                                ),
                              ],
                            ),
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
                  if (deepResearch) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: _ResearchIntro(theme: theme),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Explore research tools',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 118,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final item in bibleResearchCategories)
                            SizedBox(
                              width: 240,
                              child: Card(
                                child: ListTile(
                                  title: Text(item.title),
                                  subtitle: Text(
                                    item.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing:
                                      const Icon(Icons.chevron_right_rounded),
                                  onTap: () => context.push(
                                    Uri(
                                      path: '/bible/research/tool',
                                      queryParameters: {
                                        'category': item.id,
                                      },
                                    ).toString(),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          category.description,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: _results == null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                deepResearch
                                    ? 'Enter a passage or word to explore actual local evidence.'
                                    : _emptyPrompt(category),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : FutureBuilder<List<BibleResearchItem>>(
                            future: _results,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState !=
                                  ConnectionState.done) {
                                return const Center(
                                    child: CircularProgressIndicator());
                              }
                              if (snapshot.hasError) {
                                return _ResearchError(
                                  message: '${snapshot.error}',
                                  onRetry: _search,
                                );
                              }

                              final items =
                                  snapshot.data ?? const <BibleResearchItem>[];
                              if (items.isEmpty) {
                                return Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      'No matching local records were found for “${_lastQuery ?? ''}”. Try a Strong’s number, a shorter word, or a full verse reference.',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                );
                              }

                              return ListView.separated(
                                key: const ValueKey('deep_research_results'),
                                padding:
                                    const EdgeInsets.fromLTRB(16, 8, 16, 28),
                                itemCount: items.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) =>
                                    _ResearchItemCard(
                                  item: items[index],
                                  searchQuery: _lastQuery ?? '',
                                ),
                              );
                            },
                          ),
                  ),
                  if (_lastQuery != null && deepResearch)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: OutlinedButton.icon(
                        onPressed: () => context.push(
                          Uri(
                            path: '/eden-ai',
                            queryParameters: {'context': _lastQuery},
                          ).toString(),
                        ),
                        icon: const EdenBrandIcon(),
                        label: const Text('Continue with Eden AI'),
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
}

class _ResearchIntro extends StatelessWidget {
  const _ResearchIntro({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Local database evidence',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Explore KJV passages, Strong’s entries, lexicons, morphology, and derived cross-references. Results are database records, not generated explanations.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
}

class _ResearchItemCard extends StatelessWidget {
  const _ResearchItemCard({
    required this.item,
    required this.searchQuery,
  });

  final BibleResearchItem item;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleIsReference = item.references.any(
      (reference) => reference.label == item.title,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!titleIsReference &&
                shouldDisplayBibleResearchDetail(item.title, item.title))
              _highlightedResearchText(
                context,
                item.title,
                searchQuery,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            if (shouldDisplayBibleResearchDetail(
              'description',
              item.description,
            )) ...[
              const SizedBox(height: 8),
              _highlightedResearchText(
                context,
                item.description,
                searchQuery,
                style: theme.textTheme.bodyMedium,
              ),
            ],
            for (final field in item.fields.entries
                .where((field) => shouldDisplayBibleResearchDetail(
                      field.key,
                      field.value,
                    ))) ...[
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  children: [
                    TextSpan(
                      text: '${field.key}: ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    ..._researchHighlightSpans(
                      context,
                      field.value,
                      searchQuery,
                    ),
                  ],
                ),
              ),
            ],
            for (final reference in item.references)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: _highlightedResearchText(
                  context,
                  reference.label,
                  searchQuery,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _HighlightedResearchVerse(
                      reference: reference,
                      searchQuery: searchQuery,
                    ),
                    for (final detail in reference.details.entries.where(
                      (detail) => shouldDisplayBibleResearchDetail(
                        detail.key,
                        detail.value,
                      ),
                    ))
                      _highlightedResearchText(
                        context,
                        '${detail.key}: ${detail.value}',
                        searchQuery,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => openBibleReference(
                  context,
                  book: reference.book,
                  chapter: reference.chapter,
                  verse: reference.verse,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HighlightedResearchVerse extends StatelessWidget {
  const _HighlightedResearchVerse({
    required this.reference,
    required this.searchQuery,
  });

  final BibleResearchReference reference;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = reference.text;
    return _highlightedResearchText(
      context,
      text,
      searchQuery,
      key: ValueKey('bible-research-reference-${reference.label}'),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium,
      highlightTerms: [
        if (reference.highlightText?.trim().isNotEmpty == true)
          reference.highlightText!.trim(),
        ...reference.highlightWords,
      ],
    );
  }
}

Widget _highlightedResearchText(
  BuildContext context,
  String text,
  String searchQuery, {
  Key? key,
  TextStyle? style,
  int? maxLines,
  TextOverflow? overflow,
  Iterable<String> highlightTerms = const [],
}) =>
    Text.rich(
      TextSpan(
        children: _researchHighlightSpans(
          context,
          text,
          searchQuery,
          additionalTerms: highlightTerms,
        ),
      ),
      key: key,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
    );

List<InlineSpan> _researchHighlightSpans(
  BuildContext context,
  String text,
  String searchQuery, {
  Iterable<String> additionalTerms = const [],
}) {
  final candidates = <String>{
    searchQuery.trim(),
    ...RegExp(r'[\p{L}\p{N}]+', unicode: true)
        .allMatches(searchQuery)
        .map((match) => match.group(0)!),
    ...additionalTerms.map((term) => term.trim()),
  }..removeWhere((candidate) => candidate.isEmpty);
  final ranges = <(int, int)>[];
  for (final candidate in candidates) {
    final normalizedLanguage = _searchLanguage(candidate);
    if (normalizedLanguage == null) {
      _addTextMatches(ranges, text, candidate);
      continue;
    }

    final normalized = _normalizeWithSourceRanges(text, normalizedLanguage);
    final normalizedCandidate = OriginalLanguageSearchNormalizer.normalize(
      candidate,
      normalizedLanguage,
    );
    _addNormalizedTextMatches(
      ranges,
      normalized.text,
      normalizedCandidate,
      normalized.sourceRanges,
    );
  }

  ranges.sort((left, right) => left.$1.compareTo(right.$1));
  final mergedRanges = <(int, int)>[];
  for (final range in ranges) {
    if (mergedRanges.isNotEmpty && range.$1 <= mergedRanges.last.$2) {
      final previous = mergedRanges.removeLast();
      mergedRanges
          .add((previous.$1, range.$2 > previous.$2 ? range.$2 : previous.$2));
    } else {
      mergedRanges.add(range);
    }
  }

  final theme = Theme.of(context);
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final (start, end) in mergedRanges) {
    if (start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, start)));
    }
    spans.add(
      TextSpan(
        text: text.substring(start, end),
        style: TextStyle(
          backgroundColor: theme.colorScheme.tertiaryContainer,
          color: theme.colorScheme.onTertiaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    cursor = end;
  }
  if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
  return spans.isEmpty ? [TextSpan(text: text)] : spans;
}

void _addTextMatches(List<(int, int)> ranges, String text, String candidate) {
  for (final match in RegExp(
    RegExp.escape(candidate),
    caseSensitive: false,
    unicode: true,
  ).allMatches(text)) {
    ranges.add((match.start, match.end));
  }
}

void _addNormalizedTextMatches(
  List<(int, int)> ranges,
  String text,
  String candidate,
  List<(int, int)> sourceRanges,
) {
  if (candidate.isEmpty) return;
  var start = 0;
  while (true) {
    final match = text.indexOf(candidate, start);
    if (match < 0) return;
    final end = match + candidate.length;
    if (match < sourceRanges.length && end <= sourceRanges.length) {
      ranges.add((sourceRanges[match].$1, sourceRanges[end - 1].$2));
    }
    start = end;
  }
}

({String text, List<(int, int)> sourceRanges}) _normalizeWithSourceRanges(
  String value,
  OriginalLanguage language,
) {
  final normalized = StringBuffer();
  final sourceRanges = <(int, int)>[];
  var sourceOffset = 0;
  for (final rune in value.runes) {
    final sourceCharacter = String.fromCharCode(rune);
    final normalizedCharacter =
        OriginalLanguageSearchNormalizer.normalize(sourceCharacter, language);
    normalized.write(normalizedCharacter);
    for (var index = 0; index < normalizedCharacter.length; index++) {
      sourceRanges.add((sourceOffset, sourceOffset + sourceCharacter.length));
    }
    sourceOffset += sourceCharacter.length;
  }
  return (text: normalized.toString(), sourceRanges: sourceRanges);
}

OriginalLanguage? _searchLanguage(String value) {
  if (RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]').hasMatch(value)) {
    return OriginalLanguage.greek;
  }
  if (RegExp(r'[\u0590-\u05FF]').hasMatch(value)) {
    return OriginalLanguage.hebrew;
  }
  return null;
}

class _ResearchError extends StatelessWidget {
  const _ResearchError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Research could not be completed.'),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
}

String _emptyPrompt(BibleResearchCategory? category) {
  switch (category?.id) {
    case 'cross_references':
      return 'Enter a verse reference, such as John 3:16.';
    case 'strongs':
      return 'Enter a Strong’s number such as H7225, an original word, or a definition term.';
    case 'morphology':
      return 'Enter a Strong’s number, original form, morphology tag, or verse reference.';
    default:
      return 'Search a word, transliteration, or definition.';
  }
}
