import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../data/learning_catalog_api_client.dart';
import 'learning_book_widgets.dart';

class LearningBookSearchScreen extends ConsumerStatefulWidget {
  const LearningBookSearchScreen({super.key});

  @override
  ConsumerState<LearningBookSearchScreen> createState() =>
      _LearningBookSearchScreenState();
}

class _LearningBookSearchScreenState
    extends ConsumerState<LearningBookSearchScreen> {
  static const _debounceDuration = Duration(milliseconds: 350);

  late final TextEditingController _controller;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(learningCatalogQueryProvider).search,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () => _applySearch(value));
  }

  void _applySearch(String value) {
    final current = ref.read(learningCatalogQueryProvider);
    final normalized = value.trim();
    if (normalized == current.search) return;
    ref.read(learningCatalogQueryProvider.notifier).state =
        current.copyWith(search: normalized, page: 1);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _controller.clear();
    _applySearch('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(learningCatalogQueryProvider);
    final hasSearch = query.search.trim().isNotEmpty;
    final results =
        hasSearch ? ref.watch(learningCatalogueProvider(query)) : null;
    final downloaded = ref.watch(downloadedBooksProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        EdenSpacing.xl,
        EdenSpacing.lg,
        EdenSpacing.xl,
        EdenSpacing.xxxl,
      ),
      children: [
        Row(
          children: [
            const LearningBackButton(),
            const SizedBox(width: EdenSpacing.sm),
            Expanded(
              child: Text(
                'Search books',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: EdenSpacing.sm),
        Text(
          'Search book titles, authors, descriptions, and keywords.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: EdenSpacing.lg),
        TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _scheduleSearch,
          onSubmitted: (value) {
            _debounce?.cancel();
            _applySearch(value);
          },
          decoration: InputDecoration(
            hintText: 'Title, author, or keyword',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: _clearSearch,
                    icon: const Icon(Icons.clear),
                  ),
          ),
        ),
        const SizedBox(height: EdenSpacing.xl),
        if (!hasSearch)
          const LearningSectionEmpty(
            message: 'Enter a title or phrase to search the catalogue.',
            icon: Icons.search,
          )
        else
          results!.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(EdenSpacing.xxl),
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Searching educational books',
                ),
              ),
            ),
            error: (error, _) => Column(
              children: [
                LearningSectionEmpty(
                  message: error is LearningCatalogException
                      ? error.message
                      : 'Search results could not be loaded.',
                  icon: Icons.cloud_off_outlined,
                ),
                TextButton.icon(
                  onPressed: () =>
                      ref.invalidate(learningCatalogueProvider(query)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
            data: (result) {
              if (result.books.isEmpty) {
                return const LearningSectionEmpty(
                  message: 'No books matched that search.',
                  icon: Icons.search_off,
                );
              }
              final downloadedIds =
                  downloaded.valueOrNull?.map((book) => book.id).toSet() ??
                      const <int>{};
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LearningCatalogueStatus(
                    source: result.source.name,
                    refreshedAt: result.refreshedAt,
                    isStale: result.isStale,
                    refreshError: result.refreshError?.message,
                    onRefresh: () =>
                        ref.invalidate(learningCatalogueProvider(query)),
                  ),
                  const SizedBox(height: EdenSpacing.md),
                  Text(
                    '${result.pagination.total} ${result.pagination.total == 1 ? 'result' : 'results'}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: EdenSpacing.md),
                  ...result.books.map(
                    (book) => Padding(
                      padding: const EdgeInsets.only(bottom: EdenSpacing.md),
                      child: LearningBookCard(
                        book: book,
                        downloaded: downloadedIds.contains(book.id),
                        layout: LearningBookCardLayout.horizontal,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}
