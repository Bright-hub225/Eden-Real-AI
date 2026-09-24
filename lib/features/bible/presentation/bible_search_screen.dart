import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/eden_state_widgets.dart';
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
  String? _lastQuery;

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
    setState(() {
      _lastQuery = query;
      _results = ref.read(bibleSearchRepositoryProvider).search(query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _controller.text.trim();

    return Scaffold(
      appBar: AppBar(title: const Text('Search Scripture')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth > 960 ? 960.0 : constraints.maxWidth;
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
                        border: Border.all(color: theme.colorScheme.outlineVariant),
                      ),
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        decoration: InputDecoration(
                          hintText: 'Search words or references',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: IconButton(
                            tooltip: 'Search',
                            onPressed: _search,
                            icon: const Icon(Icons.arrow_forward_rounded),
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _results == null
                        ? _SearchHint(query: query)
                        : FutureBuilder<List<BibleSearchResult>>(
                            future: _results,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState != ConnectionState.done) {
                                return const EdenLoadingState(
                                  message: 'Searching Scripture…',
                                  icon: Icons.search_rounded,
                                );
                              }
                              if (snapshot.hasError) {
                                return EdenErrorState(
                                  title: 'Search unavailable',
                                  message: 'We could not complete that search. Please try again.',
                                  onRetry: _search,
                                );
                              }

                              final results = snapshot.data ?? const <BibleSearchResult>[];
                              if (results.isEmpty) {
                                return EdenEmptyState(
                                  title: 'No matching verses found',
                                  message: _lastQuery == null || _lastQuery!.isEmpty
                                      ? 'Search the local Bible database by word, phrase, or reference.'
                                      : 'No verses matched “$_lastQuery”. Try a shorter phrase, a different word, or a fuller reference.',
                                  icon: Icons.search_off_rounded,
                                );
                              }

                              return ListView.separated(
                                key: const ValueKey('bible_search_results'),
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                                itemCount: results.length,
                                separatorBuilder: (context, index) => Divider(
                                  height: 1,
                                  indent: 8,
                                  endIndent: 8,
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                itemBuilder: (context, index) {
                                  final result = results[index];
                                  final reference = '${result.verse.book} ${result.verse.chapter}:${result.verse.verse}';
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 10),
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
                                            children: _buildHighlightedSpans(context, result.verse.text, query),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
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

  List<InlineSpan> _buildHighlightedSpans(BuildContext context, String text, String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return [TextSpan(text: text)];
    }

    final theme = Theme.of(context);
    final spans = <InlineSpan>[];
    final lowerText = text.toLowerCase();
    final lowerQuery = trimmed.toLowerCase();
    var index = 0;

    while (index < text.length) {
      final matchIndex = lowerText.indexOf(lowerQuery, index);
      if (matchIndex == -1) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (matchIndex > index) {
        spans.add(TextSpan(text: text.substring(index, matchIndex)));
      }
      final matchEnd = matchIndex + trimmed.length;
      spans.add(
        TextSpan(
          text: text.substring(matchIndex, matchEnd),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
            background: Paint()..color = theme.colorScheme.primary.withValues(alpha: 0.12),
          ),
        ),
      );
      index = matchEnd;
    }

    return spans;
  }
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
      title: 'Search the local Bible database',
      message: 'Use a word, phrase, or reference to find the verse in context.',
      icon: Icons.search_rounded,
    );
  }
}

