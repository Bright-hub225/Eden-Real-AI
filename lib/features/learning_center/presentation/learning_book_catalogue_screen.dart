import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../data/learning_catalog_api_client.dart';
import '../domain/learning_book.dart';
import '../domain/learning_category.dart';
import 'learning_book_widgets.dart';

class LearningBookCatalogueScreen extends ConsumerStatefulWidget {
  const LearningBookCatalogueScreen({super.key});

  @override
  ConsumerState<LearningBookCatalogueScreen> createState() =>
      _LearningBookCatalogueScreenState();
}

class _LearningBookCatalogueScreenState
    extends ConsumerState<LearningBookCatalogueScreen> {
  LearningBookCardLayout _layout = LearningBookCardLayout.portrait;
  final List<LearningBook> _additionalBooks = [];
  int _currentPage = 1;
  bool _loadingMore = false;
  Object? _loadMoreError;
  late String _filterSignature;

  @override
  void initState() {
    super.initState();
    _filterSignature = _signature(ref.read(learningCatalogQueryProvider));
  }

  String _signature(LearningCatalogQuery query) => [
        query.search,
        query.category,
        query.featured,
        query.language,
        query.sort.apiValue,
      ].join('|');

  void _updateQuery(LearningCatalogQuery query) {
    _additionalBooks.clear();
    _currentPage = 1;
    _loadMoreError = null;
    ref.read(learningCatalogQueryProvider.notifier).state = query;
  }

  Future<void> _loadMore(
    LearningCatalogQuery query,
    int totalPages,
  ) async {
    if (_loadingMore || _currentPage >= totalPages) return;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    final requestedPage = _currentPage + 1;
    final querySignature = _signature(query);
    try {
      final result = await ref.read(learningCatalogRepositoryProvider).load(
            query.copyWith(page: requestedPage),
          );
      if (!mounted ||
          _signature(ref.read(learningCatalogQueryProvider)) !=
              querySignature) {
        return;
      }
      setState(() {
        final firstPageQuery =
            query.page == 1 ? query : query.copyWith(page: 1);
        final existingIds = {
          ...?ref
              .read(learningCatalogueProvider(firstPageQuery))
              .valueOrNull
              ?.books
              .map((book) => book.id),
          ..._additionalBooks.map((book) => book.id),
        };
        _additionalBooks.addAll(
          result.books.where((book) => existingIds.add(book.id)),
        );
        _currentPage = result.pagination.page;
      });
    } catch (error) {
      if (mounted &&
          _signature(ref.read(learningCatalogQueryProvider)) ==
              querySignature) {
        setState(() => _loadMoreError = error);
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<LearningCatalogQuery>(learningCatalogQueryProvider,
        (previous, next) {
      final nextSignature = _signature(next);
      if (_filterSignature == nextSignature) return;
      _filterSignature = nextSignature;
      setState(() {
        _additionalBooks.clear();
        _currentPage = 1;
        _loadingMore = false;
        _loadMoreError = null;
      });
    });

    final query = ref.watch(learningCatalogQueryProvider);
    final pageOneQuery = query.page == 1 ? query : query.copyWith(page: 1);
    final catalogue = ref.watch(learningCatalogueProvider(pageOneQuery));
    final downloaded = ref.watch(downloadedBooksProvider);
    return catalogue.when(
      loading: () => const _CatalogueLoadingView(),
      error: (error, _) => _CatalogueErrorView(
        error: error,
        onRetry: () => ref.invalidate(learningCatalogueProvider(pageOneQuery)),
      ),
      data: (result) {
        final books = _uniqueBooks([...result.books, ..._additionalBooks]);
        final downloadedIds =
            downloaded.valueOrNull?.map((book) => book.id).toSet() ??
                const <int>{};
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.metrics.extentAfter < 360 &&
                notification is ScrollUpdateNotification) {
              unawaited(_loadMore(query, result.pagination.totalPages));
            }
            return false;
          },
          child: ListView(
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
                  Expanded(
                    child: Text(
                      'Available books',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Search books',
                    onPressed: () => context.push('/learning-center/search'),
                    icon: const Icon(Icons.search),
                  ),
                ],
              ),
              const SizedBox(height: EdenSpacing.sm),
              LearningCatalogueStatus(
                source: result.source.name,
                refreshedAt: result.refreshedAt,
                isStale: result.isStale,
                refreshError: result.refreshError?.message,
                onRefresh: () =>
                    ref.invalidate(learningCatalogueProvider(pageOneQuery)),
              ),
              const SizedBox(height: EdenSpacing.md),
              _CatalogueFilters(
                query: query,
                categories: result.categories,
                onChanged: _updateQuery,
              ),
              const SizedBox(height: EdenSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${result.pagination.total} ${result.pagination.total == 1 ? 'book' : 'books'}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  SegmentedButton<LearningBookCardLayout>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: LearningBookCardLayout.portrait,
                        icon: Icon(Icons.grid_view_outlined),
                        tooltip: 'Grid view',
                      ),
                      ButtonSegment(
                        value: LearningBookCardLayout.horizontal,
                        icon: Icon(Icons.view_list_outlined),
                        tooltip: 'List view',
                      ),
                    ],
                    selected: {_layout},
                    onSelectionChanged: (selection) =>
                        setState(() => _layout = selection.first),
                  ),
                ],
              ),
              const SizedBox(height: EdenSpacing.md),
              if (books.isEmpty)
                const LearningSectionEmpty(
                  message: 'No books match the selected filters.',
                  icon: Icons.menu_book_outlined,
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (_layout == LearningBookCardLayout.horizontal) {
                      return Column(
                        children: books
                            .map(
                              (book) => Padding(
                                padding: const EdgeInsets.only(
                                    bottom: EdenSpacing.md),
                                child: LearningBookCard(
                                  book: book,
                                  downloaded: downloadedIds.contains(book.id),
                                  layout: LearningBookCardLayout.horizontal,
                                ),
                              ),
                            )
                            .toList(growable: false),
                      );
                    }
                    final columns = constraints.maxWidth < 560
                        ? 2
                        : constraints.maxWidth < 900
                            ? 3
                            : 4;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: books.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: EdenSpacing.md,
                        mainAxisSpacing: EdenSpacing.md,
                        childAspectRatio: 0.48,
                      ),
                      itemBuilder: (context, index) => LearningBookCard(
                        book: books[index],
                        downloaded: downloadedIds.contains(books[index].id),
                      ),
                    );
                  },
                ),
              if (_loadMoreError != null) ...[
                const SizedBox(height: EdenSpacing.md),
                LearningSectionEmpty(
                  message: _loadMoreError is LearningCatalogException
                      ? (_loadMoreError as LearningCatalogException).message
                      : 'More books could not be loaded.',
                  icon: Icons.cloud_off_outlined,
                ),
                TextButton.icon(
                  onPressed: () =>
                      _loadMore(query, result.pagination.totalPages),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
              if (_loadingMore)
                const Padding(
                  padding: EdgeInsets.all(EdenSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_currentPage < result.pagination.totalPages)
                Padding(
                  padding: const EdgeInsets.only(top: EdenSpacing.md),
                  child: OutlinedButton(
                    onPressed: () =>
                        _loadMore(query, result.pagination.totalPages),
                    child: const Text('Load more books'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  List<LearningBook> _uniqueBooks(List<LearningBook> books) {
    final ids = <int>{};
    return books.where((book) => ids.add(book.id)).toList(growable: false);
  }
}

class _CatalogueFilters extends StatelessWidget {
  const _CatalogueFilters({
    required this.query,
    required this.categories,
    required this.onChanged,
  });

  final LearningCatalogQuery query;
  final List<LearningCategory> categories;
  final ValueChanged<LearningCatalogQuery> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = query.search.isNotEmpty ||
        query.category != null ||
        query.featured == true ||
        query.language != null ||
        query.sort != LearningCatalogSort.publicationDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: EdenSpacing.sm,
          runSpacing: EdenSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              label: const Text('Featured'),
              selected: query.featured == true,
              onSelected: (selected) => onChanged(
                query.copyWith(
                  page: 1,
                  featured: selected ? true : null,
                  clearFeatured: !selected,
                ),
              ),
            ),
            ...categories.map(
              (category) => ChoiceChip(
                label: Text(category.name),
                selected: query.category == category.slug,
                onSelected: (selected) => onChanged(
                  query.copyWith(
                    page: 1,
                    category: selected ? category.slug : null,
                    clearCategory: !selected,
                  ),
                ),
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.language, size: 18),
              label: Text(query.language ?? 'Language'),
              onPressed: () async {
                final value = await showDialog<String>(
                  context: context,
                  builder: (context) =>
                      _LanguageFilterDialog(initialValue: query.language),
                );
                if (value == null) return;
                onChanged(
                  query.copyWith(
                    page: 1,
                    language: value.isEmpty ? null : value,
                    clearLanguage: value.isEmpty,
                  ),
                );
              },
            ),
            DropdownButton<LearningCatalogSort>(
              value: query.sort,
              underline: const SizedBox.shrink(),
              borderRadius: BorderRadius.circular(EdenRadius.large),
              items: const [
                DropdownMenuItem(
                  value: LearningCatalogSort.publicationDate,
                  child: Text('Publication date'),
                ),
                DropdownMenuItem(
                  value: LearningCatalogSort.title,
                  child: Text('Title'),
                ),
                DropdownMenuItem(
                  value: LearningCatalogSort.updated,
                  child: Text('Recently updated'),
                ),
              ],
              onChanged: (sort) {
                if (sort == null) return;
                onChanged(query.copyWith(page: 1, sort: sort));
              },
            ),
          ],
        ),
        if (active)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => onChanged(LearningCatalogQuery()),
              child: const Text('Clear filters'),
            ),
          ),
      ],
    );
  }
}

class _LanguageFilterDialog extends StatefulWidget {
  const _LanguageFilterDialog({required this.initialValue});

  final String? initialValue;

  @override
  State<_LanguageFilterDialog> createState() => _LanguageFilterDialogState();
}

class _LanguageFilterDialogState extends State<_LanguageFilterDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Filter by language'),
        content: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
          decoration: const InputDecoration(hintText: 'For example, English'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          if (widget.initialValue != null)
            TextButton(
              onPressed: () => Navigator.of(context).pop(''),
              child: const Text('Clear'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
            child: const Text('Apply'),
          ),
        ],
      );
}

class _CatalogueLoadingView extends StatelessWidget {
  const _CatalogueLoadingView();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(EdenSpacing.xxxl),
          child: CircularProgressIndicator(
            semanticsLabel: 'Loading book catalogue',
          ),
        ),
      );
}

class _CatalogueErrorView extends StatelessWidget {
  const _CatalogueErrorView({
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LearningSectionEmpty(
                message: error is LearningCatalogException
                    ? (error as LearningCatalogException).message
                    : 'The book catalogue could not be loaded.',
                icon: Icons.cloud_off_outlined,
              ),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
}
