import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../data/learning_catalog_api_client.dart';
import '../data/learning_catalog_repository.dart';
import '../domain/downloaded_book.dart';
import '../domain/learning_book.dart';
import '../domain/learning_category.dart';
import 'learning_book_widgets.dart';

class EdenLearningCenterScreen extends ConsumerWidget {
  const EdenLearningCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(learningCatalogHomeQueryProvider);
    final catalogue = ref.watch(learningCatalogueProvider(query));
    final featuredCatalogue = ref.watch(learningFeaturedCatalogueProvider);
    final downloaded = ref.watch(downloadedBooksProvider);
    return RefreshIndicator(
      onRefresh: () async {
        try {
          await Future.wait([
            ref.refresh(learningCatalogueProvider(query).future),
            ref.refresh(learningFeaturedCatalogueProvider.future),
          ]);
        } on LearningCatalogException {
          // The provider exposes the refresh failure or its cached fallback.
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          EdenSpacing.xl,
          EdenSpacing.lg,
          EdenSpacing.xl,
          EdenSpacing.xxxl,
        ),
        children: [
          _LearningCenterHeader(
            onSearch: () => context.push('/learning-center/search'),
          ),
          const SizedBox(height: EdenSpacing.xxl),
          catalogue.when(
            loading: () => const _CatalogueLoading(),
            error: (error, _) => _CatalogueUnavailable(
              error: error,
              onRetry: () {
                ref.invalidate(learningCatalogueProvider(query));
                ref.invalidate(learningFeaturedCatalogueProvider);
              },
            ),
            data: (result) => _CatalogueHomeContent(
              result: result,
              featuredBooks: featuredCatalogue.valueOrNull?.books ?? const [],
              downloaded: downloaded.valueOrNull ?? const [],
              onRefresh: () {
                ref.invalidate(learningCatalogueProvider(query));
                ref.invalidate(learningFeaturedCatalogueProvider);
              },
              onCategorySelected: (category) {
                ref.read(learningCatalogQueryProvider.notifier).state =
                    LearningCatalogQuery(category: category.slug);
                context.push('/learning-center/catalogue');
              },
            ),
          ),
          const SizedBox(height: EdenSpacing.xxl),
          _DownloadedPreview(
            state: downloaded,
            onSeeAll: () => context.push('/learning-center/downloads'),
          ),
        ],
      ),
    );
  }
}

class _LearningCenterHeader extends StatelessWidget {
  const _LearningCenterHeader({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(EdenSpacing.xxl),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(EdenRadius.extraLarge),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EDEN LEARNING CENTER',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: EdenSpacing.sm),
          Text(
            'Eden Learning Center',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: EdenSpacing.sm),
          Text(
            'Grow deeper in the Word with trusted books and study resources for a richer understanding of Scripture.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onPrimaryContainer,
              height: 1.4,
            ),
          ),
          const SizedBox(height: EdenSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: onSearch,
              icon: const Icon(Icons.search),
              label: const Align(
                alignment: Alignment.centerLeft,
                child: Text('Search books and resources'),
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                alignment: Alignment.centerLeft,
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogueHomeContent extends StatelessWidget {
  const _CatalogueHomeContent({
    required this.result,
    required this.featuredBooks,
    required this.downloaded,
    required this.onRefresh,
    required this.onCategorySelected,
  });

  final LearningCatalogueResult result;
  final List<LearningBook> featuredBooks;
  final List<DownloadedBook> downloaded;
  final VoidCallback onRefresh;
  final ValueChanged<LearningCategory> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    final downloadedIds = downloaded.map((book) => book.id).toSet();
    final releases = result.books
        .where((book) => book.publicationDate != null)
        .toList()
      ..sort((a, b) => b.publicationDate!.compareTo(a.publicationDate!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LearningCatalogueStatus(
          source: result.source.name,
          refreshedAt: result.refreshedAt,
          isStale: result.isStale,
          refreshError: result.refreshError?.message,
          onRefresh: onRefresh,
        ),
        const SizedBox(height: EdenSpacing.xl),
        if (featuredBooks.isNotEmpty) ...[
          const LearningSectionHeading(title: 'Featured books'),
          SizedBox(
            height: 256,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: featuredBooks.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(width: EdenSpacing.md),
              itemBuilder: (context, index) => SizedBox(
                width: 252,
                child: LearningBookCard(
                  book: featuredBooks[index],
                  downloaded: downloadedIds.contains(featuredBooks[index].id),
                  layout: LearningBookCardLayout.horizontal,
                ),
              ),
            ),
          ),
          const SizedBox(height: EdenSpacing.xl),
        ],
        LearningSectionHeading(
          title: 'New releases',
          actionLabel: releases.isEmpty ? null : 'See all',
          onAction: releases.isEmpty
              ? null
              : () => context.push('/learning-center/catalogue'),
        ),
        if (releases.isEmpty)
          const LearningSectionEmpty(
            message:
                'Publication dates are not available yet, so new releases cannot be identified.',
            icon: Icons.event_note_outlined,
          )
        else
          ...releases.take(4).map(
                (book) => Padding(
                  padding: const EdgeInsets.only(bottom: EdenSpacing.md),
                  child: LearningBookCard(
                    book: book,
                    downloaded: downloadedIds.contains(book.id),
                    layout: LearningBookCardLayout.horizontal,
                  ),
                ),
              ),
        const SizedBox(height: EdenSpacing.md),
        const LearningSectionHeading(title: 'Browse categories'),
        if (result.categories.isEmpty)
          const LearningSectionEmpty(
            message:
                'Categories will appear here when the catalogue provides them.',
            icon: Icons.category_outlined,
          )
        else
          Wrap(
            spacing: EdenSpacing.sm,
            runSpacing: EdenSpacing.sm,
            children: result.categories
                .map(
                  (category) => ActionChip(
                    label: Text(category.name),
                    onPressed: () => onCategorySelected(category),
                    avatar: const Icon(Icons.arrow_forward, size: 16),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        const SizedBox(height: EdenSpacing.xl),
        LearningSectionHeading(
          title: 'Available books',
          actionLabel: 'View catalogue',
          onAction: () => context.push('/learning-center/catalogue'),
        ),
        if (result.books.isEmpty)
          const LearningSectionEmpty(
            message: 'No books are currently available in the catalogue.',
          )
        else
          ...result.books.take(4).map(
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
  }
}

class _CatalogueLoading extends StatelessWidget {
  const _CatalogueLoading();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: EdenSpacing.xxxl),
        child: Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Loading educational book catalogue',
          ),
        ),
      );
}

class _CatalogueUnavailable extends StatelessWidget {
  const _CatalogueUnavailable({
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          LearningSectionEmpty(
            message: error is LearningCatalogException
                ? (error as LearningCatalogException).message
                : 'The catalogue could not be loaded.',
            icon: Icons.cloud_off_outlined,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ),
        ],
      );
}

class _DownloadedPreview extends StatelessWidget {
  const _DownloadedPreview({
    required this.state,
    required this.onSeeAll,
  });

  final AsyncValue<List<DownloadedBook>> state;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) => state.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Loading downloaded books',
          ),
        ),
        error: (error, stackTrace) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LearningSectionHeading(title: 'My downloaded books'),
            LearningSectionEmpty(
              message: 'Local book details could not be loaded: $error',
              icon: Icons.error_outline,
            ),
          ],
        ),
        data: (books) {
          final preview = books.take(3).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LearningSectionHeading(
                title: 'My downloaded books',
                actionLabel: 'View library',
                onAction: onSeeAll,
              ),
              if (preview.isEmpty)
                const LearningSectionEmpty(
                  message: 'Books saved on this device will appear here.',
                  icon: Icons.download_for_offline_outlined,
                )
              else
                ...preview.map(
                  (book) => Padding(
                    padding: const EdgeInsets.only(bottom: EdenSpacing.md),
                    child: _DownloadedBookTile(book: book),
                  ),
                ),
            ],
          );
        },
      );
}

class _DownloadedBookTile extends StatelessWidget {
  const _DownloadedBookTile({required this.book});

  final DownloadedBook book;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: () => context.push(book.localFileAvailable
            ? '/learning-center/reader/${book.id}'
            : '/learning-center/downloads/${book.id}'),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.md),
          child: Row(
            children: [
            SizedBox(
              width: 54,
              child: LearningBookCover(
                coverUrl: book.coverUrl,
                title: book.title,
                aspectRatio: 0.72,
              ),
            ),
            const SizedBox(width: EdenSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: EdenSpacing.xs),
                  Text(
                    book.localFileAvailable
                        ? book.author
                        : '${book.author} · PDF missing on this device',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            Icon(
              book.localFileAvailable
                  ? Icons.download_done
                  : Icons.error_outline,
              color: book.localFileAvailable ? colors.primary : colors.error,
            ),
            ],
          ),
        ),
      ),
    );
  }
}
