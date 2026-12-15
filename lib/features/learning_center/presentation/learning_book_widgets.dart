import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../domain/learning_asset_url.dart';
import '../domain/learning_book.dart';

enum LearningBookCardLayout { portrait, horizontal }

class LearningBookCard extends StatelessWidget {
  const LearningBookCard({
    required this.book,
    required this.downloaded,
    this.layout = LearningBookCardLayout.portrait,
    this.onTap,
    super.key,
  });

  final LearningBook book;
  final bool downloaded;
  final LearningBookCardLayout layout;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? () => context.push('/learning-center/books/${book.id}'),
        borderRadius: BorderRadius.circular(EdenRadius.extraLarge),
        child: layout == LearningBookCardLayout.horizontal
            ? _horizontalContent(theme, colorScheme)
            : _portraitContent(theme, colorScheme),
      ),
    );
  }

  Widget _portraitContent(ThemeData theme, ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            LearningBookCover(
              coverUrl: book.coverUrl,
              title: book.title,
              aspectRatio: 0.9,
            ),
            if (downloaded)
              const Positioned(
                top: EdenSpacing.sm,
                left: EdenSpacing.sm,
                child: _DownloadedBadge(),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(EdenSpacing.md),
          child: _BookText(book: book, theme: theme, colors: colors),
        ),
      ],
    );
  }

  Widget _horizontalContent(ThemeData theme, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.all(EdenSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Stack(
              children: [
                LearningBookCover(
                  coverUrl: book.coverUrl,
                  title: book.title,
                  aspectRatio: 0.7,
                ),
                if (downloaded)
                  const Positioned(
                    top: EdenSpacing.xs,
                    left: EdenSpacing.xs,
                    child: _DownloadedBadge(compact: true),
                  ),
              ],
            ),
          ),
          const SizedBox(width: EdenSpacing.md),
          Expanded(
            child: _BookText(
              book: book,
              theme: theme,
              colors: colors,
              descriptionLines: 2,
            ),
          ),
        ],
      ),
    );
  }
}

class _BookText extends StatelessWidget {
  const _BookText({
    required this.book,
    required this.theme,
    required this.colors,
    this.descriptionLines = 2,
  });

  final LearningBook book;
  final ThemeData theme;
  final ColorScheme colors;
  final int descriptionLines;

  @override
  Widget build(BuildContext context) {
    final description = book.shortDescription ?? book.description;
    final metadata = <String>[
      if (book.categories.isNotEmpty) book.categories.first.name,
      if (book.language != null) book.language!,
      if (book.pageCount != null) '${book.pageCount} pages',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: EdenSpacing.xs),
        Text(
          book.author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (description.isNotEmpty) ...[
          const SizedBox(height: EdenSpacing.sm),
          Text(
            description,
            maxLines: descriptionLines,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
        if (metadata.isNotEmpty) ...[
          const SizedBox(height: EdenSpacing.sm),
          Text(
            metadata.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

class LearningBookCover extends StatelessWidget {
  const LearningBookCover({
    required this.coverUrl,
    required this.title,
    required this.aspectRatio,
    super.key,
  });

  final Uri? coverUrl;
  final String title;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fallback = _fallback(theme);
    Uri? safeUrl;
    if (coverUrl != null) {
      try {
        safeUrl = LearningAssetUrl.parse(
          coverUrl.toString(),
          field: 'cover.url',
        );
      } on FormatException {
        safeUrl = null;
      }
    }

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(EdenRadius.large),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: safeUrl == null
              ? fallback
              : Image.network(
                  safeUrl.toString(),
                  fit: BoxFit.cover,
                  cacheWidth:
                      (MediaQuery.devicePixelRatioOf(context) * 360).round(),
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) {
                    if (wasSynchronouslyLoaded || frame != null) return child;
                    return fallback;
                  },
                  errorBuilder: (context, error, stackTrace) => fallback,
                ),
        ),
      ),
    );
  }

  Widget _fallback(ThemeData theme) => Center(
        child: Semantics(
          label: 'No cover available for $title',
          child: Icon(
            Icons.menu_book_outlined,
            size: 32,
            color: theme.colorScheme.primary,
          ),
        ),
      );
}

class LearningCatalogueStatus extends StatelessWidget {
  const LearningCatalogueStatus({
    required this.source,
    required this.refreshedAt,
    this.isStale = false,
    this.refreshError,
    this.onRefresh,
    super.key,
  });

  final String source;
  final DateTime refreshedAt;
  final bool isStale;
  final String? refreshError;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCached = source == 'cached';
    final updated = MaterialLocalizations.of(context)
        .formatMediumDate(refreshedAt.toLocal());
    final label = isCached
        ? 'Saved catalogue · $updated${isStale ? ' · Stale' : ''}'
        : 'Live catalogue · updated $updated';
    return Container(
      padding: const EdgeInsets.fromLTRB(
        EdenSpacing.md,
        EdenSpacing.xs,
        EdenSpacing.xs,
        EdenSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: isCached
            ? theme.colorScheme.surfaceContainerHighest
            : theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(EdenRadius.pill),
      ),
      child: Row(
        children: [
          Icon(
            isCached ? Icons.offline_pin_outlined : Icons.cloud_done_outlined,
            size: 18,
            color: isCached
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.primary,
          ),
          const SizedBox(width: EdenSpacing.sm),
          Expanded(
            child: Text(
              refreshError == null ? label : '$label · Refresh unavailable',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (onRefresh != null)
            IconButton(
              tooltip: 'Refresh catalogue',
              visualDensity: VisualDensity.compact,
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh, size: 20),
            ),
        ],
      ),
    );
  }
}

class LearningBackButton extends StatelessWidget {
  const LearningBackButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back),
        onPressed: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/learning-center');
          }
        },
      );
}

class LearningSectionHeading extends StatelessWidget {
  const LearningSectionHeading({
    required this.title,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: EdenSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class LearningSectionEmpty extends StatelessWidget {
  const LearningSectionEmpty({
    required this.message,
    this.icon = Icons.menu_book_outlined,
    super.key,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(EdenSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(EdenRadius.large),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: EdenSpacing.md),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadedBadge extends StatelessWidget {
  const _DownloadedBadge({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? EdenSpacing.xs : EdenSpacing.sm,
        vertical: EdenSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(EdenRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.download_done, size: 14, color: colors.primary),
          if (!compact) ...[
            const SizedBox(width: EdenSpacing.xs),
            Text(
              'Downloaded',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
