import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../../bible/presentation/bible_reference_navigation.dart';
import '../data/reading_plan_providers.dart';
import '../domain/adaptive_reading_schedule.dart';
import '../domain/reading_journey_progress.dart';
import '../domain/reading_plan_models.dart';

class ActiveReadingJourneyScreen extends ConsumerStatefulWidget {
  const ActiveReadingJourneyScreen({super.key});

  @override
  ConsumerState<ActiveReadingJourneyScreen> createState() =>
      _ActiveReadingJourneyScreenState();
}

class _ActiveReadingJourneyScreenState
    extends ConsumerState<ActiveReadingJourneyScreen> {
  DateTime _selectedDate = _dateOnly(DateTime.now());
  DateTime _visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(readingJourneyProgressProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: progress.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Padding(
            padding: const EdgeInsets.all(EdenSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 40),
                const SizedBox(height: EdenSpacing.md),
                Text('Your journey could not be loaded: $error'),
                TextButton(
                  onPressed: _refreshProgress,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
          data: (journeyProgress) => journeyProgress == null
              ? _NoJourney(onChoosePlan: () => context.go('/reading-plans'))
              : _journeyContent(journeyProgress),
        ),
      ),
    );
  }

  Widget _journeyContent(ReadingJourneyProgress progress) {
    final selectedDay = progress.dayForDate(_selectedDate);
    return ListView(
      key: const PageStorageKey<String>('active-reading-journey'),
      padding: const EdgeInsets.fromLTRB(
        EdenSpacing.xl,
        EdenSpacing.lg,
        EdenSpacing.xl,
        EdenSpacing.xxxl,
      ),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back to reading plans',
              onPressed: () => context.go('/reading-plans'),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: EdenSpacing.sm),
            Expanded(
              child: Text(
                'Your Reading Journey',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: EdenSpacing.lg),
        _JourneyOverview(progress: progress),
        const SizedBox(height: EdenSpacing.lg),
        _AdaptiveScheduleCard(journey: progress.journey),
        const SizedBox(height: EdenSpacing.lg),
        _JourneyControls(
          journey: progress.journey,
          onChanged: _refreshProgress,
        ),
        const SizedBox(height: EdenSpacing.lg),
        _ReadingCalendar(
          progress: progress,
          selectedDate: _selectedDate,
          visibleMonth: _visibleMonth,
          onDateSelected: (date) => setState(() => _selectedDate = date),
          onMonthChanged: (month) => setState(() => _visibleMonth = month),
          onDayChanged: (day) => setState(() {
            _selectedDate = day;
            _visibleMonth = DateTime(day.year, day.month);
          }),
        ),
        const SizedBox(height: EdenSpacing.lg),
        _ReadingDayCard(
          selectedDate: _selectedDate,
          day: selectedDay,
          onOpen: (chapter) => _openChapter(progress.journey, chapter),
          onComplete: (chapter) => _completeChapter(progress.journey, chapter),
        ),
        const SizedBox(height: EdenSpacing.lg),
        _BookProgressSection(
          books: progress.books,
          onOpen: (chapter) => _openChapter(progress.journey, chapter),
          onComplete: (chapter) => _completeChapter(progress.journey, chapter),
        ),
      ],
    );
  }

  Future<void> _openChapter(
    ReadingPlanJourney journey,
    ReadingChapterProgress progress,
  ) async {
    final chapter = progress.chapter;
    try {
      await ref.read(readingPlanRepositoryProvider).recordChapterOpened(
            ChapterOpeningRecord(
              journeyId: journey.id,
              bookOrder: chapter.bookOrder,
              chapterNumber: chapter.chapterNumber,
              openedAt: DateTime.now().toUtc(),
            ),
          );
    } catch (error) {
      _showMessage('Could not save this chapter opening: $error');
      return;
    }

    if (!mounted) return;
    _refreshProgress();
    await openBibleReference(
      context,
      book: chapter.bookName,
      chapter: chapter.chapterNumber,
    );
    if (mounted) _refreshProgress();
  }

  Future<void> _completeChapter(
    ReadingPlanJourney journey,
    ReadingChapterProgress progress,
  ) async {
    final chapter = progress.chapter;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark chapter as completed?'),
        content: Text(
          '${chapter.bookName} ${chapter.chapterNumber} will count toward '
          'your reading journey.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark as completed'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(readingPlanRepositoryProvider).confirmChapterCompleted(
            ChapterCompletionRecord(
              journeyId: journey.id,
              bookOrder: chapter.bookOrder,
              chapterNumber: chapter.chapterNumber,
              completedAt: DateTime.now().toUtc(),
            ),
          );
      if (mounted) _refreshProgress();
    } catch (error) {
      _showMessage('Could not save chapter completion: $error');
    }
  }

  void _refreshProgress() {
    ref.invalidate(activeReadingJourneyProvider);
    ref.invalidate(readingJourneyProgressProvider);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _JourneyOverview extends StatelessWidget {
  const _JourneyOverview({required this.progress});

  final ReadingJourneyProgress progress;

  @override
  Widget build(BuildContext context) {
    final journey = progress.journey;
    final theme = Theme.of(context);
    final percent = (progress.completionFraction * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EdenSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${journey.duration.title} · ${journey.arrangement.title}',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.xs),
            Text('Today · ${_formatDate(context, DateTime.now())}'),
            const SizedBox(height: EdenSpacing.md),
            Semantics(
              label: '$percent percent complete',
              child: LinearProgressIndicator(
                value: progress.completionFraction.clamp(0, 1),
                minHeight: 8,
                borderRadius: BorderRadius.circular(EdenRadius.pill),
              ),
            ),
            const SizedBox(height: EdenSpacing.sm),
            Text(
              '$percent% · ${progress.completedChapterCount} completed · '
              '${progress.remainingChapterCount} remaining',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (progress.openedIncompleteChapterCount > 0) ...[
              const SizedBox(height: EdenSpacing.xs),
              Text(
                '${progress.openedIncompleteChapterCount} opened, not completed',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: EdenSpacing.md),
            Wrap(
              spacing: EdenSpacing.xxl,
              runSpacing: EdenSpacing.md,
              children: [
                _JourneyFact(
                  label: 'Journey',
                  value: '${journey.days.length} reading days',
                ),
                _JourneyFact(
                  label: 'Start date',
                  value: _formatDate(context, journey.startDate),
                ),
                _JourneyFact(
                  label: 'Expected completion',
                  value: _formatDate(context, journey.expectedCompletionDate),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneyFact extends StatelessWidget {
  const _JourneyFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 190,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
}

class _ReadingCalendar extends StatelessWidget {
  const _ReadingCalendar({
    required this.progress,
    required this.selectedDate,
    required this.visibleMonth,
    required this.onDateSelected,
    required this.onMonthChanged,
    required this.onDayChanged,
  });

  final ReadingJourneyProgress progress;
  final DateTime selectedDate;
  final DateTime visibleMonth;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDayChanged;

  @override
  Widget build(BuildContext context) {
    if (progress.days.isEmpty) return const SizedBox.shrink();
    final firstDate = _dateOnly(progress.days.first.assignment.date);
    final lastDate = _dateOnly(progress.days.last.assignment.date);
    final firstMonth = DateTime(firstDate.year, firstDate.month);
    final lastMonth = DateTime(lastDate.year, lastDate.month);
    final month = visibleMonth.isBefore(firstMonth)
        ? firstMonth
        : visibleMonth.isAfter(lastMonth)
            ? lastMonth
            : visibleMonth;
    final firstWeekday = DateTime(month.year, month.month, 1).weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final cellCount = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;
    final today = _dateOnly(DateTime.now());
    final selectedIndex = progress.days.indexWhere(
      (day) => _sameDate(day.assignment.date, selectedDate),
    );
    final previousDay = selectedIndex > 0
        ? progress.days[selectedIndex - 1].assignment.date
        : null;
    final nextDay = selectedIndex >= 0
        ? selectedIndex + 1 < progress.days.length
            ? progress.days[selectedIndex + 1].assignment.date
            : null
        : progress.days.first.assignment.date;
    final monthLabel = MaterialLocalizations.of(context).formatMonthYear(month);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EdenSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reading calendar',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.sm),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: month.isAfter(firstMonth)
                      ? () => onMonthChanged(
                            DateTime(month.year, month.month - 1),
                          )
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      monthLabel,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: month.isBefore(lastMonth)
                      ? () => onMonthChanged(
                            DateTime(month.year, month.month + 1),
                          )
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Row(
              children: [
                _DayNavigationButton(
                  label: 'Previous day',
                  icon: Icons.chevron_left_rounded,
                  onPressed: previousDay == null
                      ? null
                      : () => onDayChanged(previousDay),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => onDateSelected(today),
                  child: const Text('Today'),
                ),
                const Spacer(),
                _DayNavigationButton(
                  label: 'Next day',
                  icon: Icons.chevron_right_rounded,
                  onPressed:
                      nextDay == null ? null : () => onDayChanged(nextDay),
                ),
              ],
            ),
            const SizedBox(height: EdenSpacing.sm),
            Row(
              children: const ['M', 'T', 'W', 'T', 'F', 'S', 'S']
                  .map(
                    (day) => Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: EdenSpacing.xs),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cellCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisExtent: 54,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemBuilder: (context, index) {
                final dayNumber = index - firstWeekday + 1;
                if (dayNumber < 1 || dayNumber > daysInMonth) {
                  return const SizedBox.shrink();
                }
                final date = DateTime(month.year, month.month, dayNumber);
                final day = progress.dayForDate(date);
                return _CalendarDay(
                  date: date,
                  progress: day,
                  selected: _sameDate(date, selectedDate),
                  today: _sameDate(date, today),
                  upcoming: date.isAfter(today),
                  onTap: day == null ? null : () => onDateSelected(date),
                );
              },
            ),
            const SizedBox(height: EdenSpacing.md),
            Wrap(
              spacing: EdenSpacing.md,
              runSpacing: EdenSpacing.xs,
              children: const [
                _CalendarLegend(
                  icon: Icons.check_circle_rounded,
                  label: 'Complete',
                ),
                _CalendarLegend(
                  icon: Icons.circle,
                  label: 'Partially complete',
                ),
                _CalendarLegend(
                  icon: Icons.remove_circle_outline_rounded,
                  label: 'No completions',
                ),
                _CalendarLegend(
                  icon: Icons.schedule_rounded,
                  label: 'Upcoming',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.date,
    required this.progress,
    required this.selected,
    required this.today,
    required this.upcoming,
    required this.onTap,
  });

  final DateTime date;
  final ReadingDayProgress? progress;
  final bool selected;
  final bool today;
  final bool upcoming;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final completed = progress?.completedChapterCount ?? 0;
    final total = progress?.totalChapterCount ?? 0;
    final isComplete = total > 0 && completed == total;
    final isPartial = completed > 0 && !isComplete;
    final background = isComplete
        ? colors.primaryContainer
        : isPartial
            ? colors.tertiaryContainer
            : colors.surfaceContainerHigh;
    final foreground = isComplete
        ? colors.onPrimaryContainer
        : isPartial
            ? colors.onTertiaryContainer
            : colors.onSurface;
    final label = MaterialLocalizations.of(context).formatMediumDate(date);
    final details = progress == null
        ? 'No scheduled reading'
        : '$completed of $total chapters completed';
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: '$label, $details${upcoming ? ', upcoming' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(EdenRadius.medium),
        child: Container(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(EdenRadius.medium),
            border: Border.all(
              color: selected || today ? colors.primary : colors.outlineVariant,
              width: selected || today ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: foreground,
                      fontWeight:
                          selected || today ? FontWeight.w800 : FontWeight.w500,
                    ),
              ),
              Icon(
                progress == null
                    ? Icons.remove_rounded
                    : isComplete
                        ? Icons.check_rounded
                        : isPartial
                            ? Icons.circle
                            : upcoming
                                ? Icons.schedule_rounded
                                : Icons.remove_rounded,
                size: 12,
                color: foreground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: EdenSpacing.xs),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      );
}

class _DayNavigationButton extends StatelessWidget {
  const _DayNavigationButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: Icon(icon),
      );
}

class _ReadingDayCard extends StatelessWidget {
  const _ReadingDayCard({
    required this.selectedDate,
    required this.day,
    required this.onOpen,
    required this.onComplete,
  });

  final DateTime selectedDate;
  final ReadingDayProgress? day;
  final ValueChanged<ReadingChapterProgress> onOpen;
  final ValueChanged<ReadingChapterProgress> onComplete;

  @override
  Widget build(BuildContext context) {
    final isToday = _sameDate(selectedDate, DateTime.now());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EdenSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isToday ? 'Today’s reading' : 'Reading for this day',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.xs),
            Text(_formatDate(context, selectedDate)),
            if (day == null) ...[
              const SizedBox(height: EdenSpacing.md),
              const Text('No reading is scheduled for this date.'),
            ] else ...[
              const SizedBox(height: EdenSpacing.sm),
              Text(
                'Day ${day!.assignment.dayNumber} · '
                '${day!.totalChapterCount} chapters · '
                '${day!.completedChapterCount} completed · '
                '${day!.openedIncompleteChapterCount} opened · '
                '${day!.remainingChapterCount} remaining',
              ),
              const SizedBox(height: EdenSpacing.md),
              if (day!.chapters.any(
                (chapter) => chapter.state != ReadingChapterState.completed,
              ))
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => onOpen(
                      day!.chapters.firstWhere(
                        (chapter) =>
                            chapter.state != ReadingChapterState.completed,
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_rounded),
                    label: const Text('Continue reading'),
                  ),
                ),
              if (day!.chapters.isEmpty)
                const Text('No chapters are assigned for this reading day.'),
              for (final chapter in day!.chapters)
                _ChapterProgressTile(
                  progress: chapter,
                  onOpen: () => onOpen(chapter),
                  onComplete: () => onComplete(chapter),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChapterProgressTile extends StatelessWidget {
  const _ChapterProgressTile({
    required this.progress,
    required this.onOpen,
    required this.onComplete,
  });

  final ReadingChapterProgress progress;
  final VoidCallback onOpen;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final chapter = progress.chapter;
    final completed = progress.state == ReadingChapterState.completed;
    final opened = progress.state == ReadingChapterState.opened;
    final status = completed
        ? 'Completed'
        : opened
            ? 'Opened'
            : 'Not started';
    return LayoutBuilder(
      builder: (context, constraints) {
        final chapterLabel = Row(
          children: [
            Icon(
              completed
                  ? Icons.check_circle_outline_rounded
                  : opened
                      ? Icons.menu_book_rounded
                      : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: completed ? Theme.of(context).colorScheme.primary : null,
            ),
            const SizedBox(width: EdenSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${chapter.bookName} ${chapter.chapterNumber}'),
                  Text(status, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        );
        final actions = Wrap(
          alignment: WrapAlignment.end,
          children: [
            TextButton(
              onPressed: onOpen,
              child: Text(completed ? 'Read' : 'Open'),
            ),
            if (!completed)
              TextButton(
                onPressed: onComplete,
                child: const Text('Mark as completed'),
              ),
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: EdenSpacing.xs),
          child: constraints.maxWidth < 560
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    chapterLabel,
                    actions,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: chapterLabel),
                    actions,
                  ],
                ),
        );
      },
    );
  }
}

class _BookProgressSection extends StatelessWidget {
  const _BookProgressSection({
    required this.books,
    required this.onOpen,
    required this.onComplete,
  });

  final List<ReadingBookProgress> books;
  final ValueChanged<ReadingChapterProgress> onOpen;
  final ValueChanged<ReadingChapterProgress> onComplete;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: EdenSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  EdenSpacing.lg,
                  EdenSpacing.md,
                  EdenSpacing.lg,
                  EdenSpacing.sm,
                ),
                child: Text(
                  'Progress by book',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              for (final book in books)
                ExpansionTile(
                  key: PageStorageKey<String>(
                    'reading-plan-book-${book.bookOrder}',
                  ),
                  title: Text(book.bookName),
                  subtitle: Text(
                    '${book.completedChapterCount} of '
                    '${book.totalChapterCount} chapters completed · '
                    '${book.assignedChapterCount} assigned · '
                    '${book.openedIncompleteChapterCount} opened · '
                    '${book.remainingChapterCount} remaining',
                  ),
                  trailing: Text(
                    '${(book.completionFraction * 100).round()}%',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: EdenSpacing.lg,
                      ),
                      child: LinearProgressIndicator(
                        value: book.completionFraction.clamp(0, 1),
                      ),
                    ),
                    for (final chapter in book.chapters)
                      _ChapterProgressTile(
                        progress: chapter,
                        onOpen: () => onOpen(chapter),
                        onComplete: () => onComplete(chapter),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
}

class _AdaptiveScheduleCard extends ConsumerWidget {
  const _AdaptiveScheduleCard({required this.journey});

  final ReadingPlanJourney journey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!journey.preferences.adaptiveSchedulingEnabled) {
      return const SizedBox.shrink();
    }
    final proposal = ref.watch(adaptiveReadingProposalProvider);
    return proposal.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (item) => item == null
          ? const SizedBox.shrink()
          : Card(
              child: Padding(
                padding: const EdgeInsets.all(EdenSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your schedule has some missed readings',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: EdenSpacing.sm),
                    Text(
                      '${item.remainingChapters} chapters remain across '
                      '${item.remainingReadingDays} reading days '
                      '(${item.missedReadingDays} missed reading days).',
                    ),
                    const SizedBox(height: EdenSpacing.xs),
                    Text(
                      'Suggested workload: about '
                      '${item.adjustedWorkloadPerDay} chapters per remaining '
                      'day, instead of ${item.originalWorkloadPerDay}.',
                    ),
                    const SizedBox(height: EdenSpacing.md),
                    Wrap(
                      spacing: EdenSpacing.sm,
                      children: [
                        OutlinedButton(
                          onPressed: () => _showKeepOriginal(context),
                          child: const Text('Keep original schedule'),
                        ),
                        FilledButton(
                          onPressed: () => _showProposal(context, item),
                          child: const Text('Review adjustment'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  void _showKeepOriginal(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Your original schedule remains unchanged.'),
      ),
    );
  }

  void _showProposal(BuildContext context, AdaptiveReadingProposal item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review schedule adjustment'),
        content: Text(
          'The adjustment would spread outstanding work across the remaining '
          '${item.remainingReadingDays} reading days. '
          'Your start date, duration, reading arrangement, completed chapters, '
          'and completion timestamps remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _JourneyControls extends ConsumerWidget {
  const _JourneyControls({
    required this.journey,
    required this.onChanged,
  });

  final ReadingPlanJourney journey;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined),
              title: const Text('Daily reading reminder'),
              subtitle: Text(
                journey.preferences.dailyReminderEnabled
                    ? 'Reminders at ${_timeLabel(context, journey.preferences)}'
                    : 'Reminders are disabled',
              ),
              value: journey.preferences.dailyReminderEnabled,
              onChanged: (enabled) => _updatePreferences(
                context,
                ref,
                journey,
                journey.preferences.copyWith(
                  dailyReminderEnabled: enabled,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.schedule_rounded),
              title: const Text('Reminder time'),
              subtitle: Text(_timeLabel(context, journey.preferences)),
              trailing: const Icon(Icons.edit_rounded),
              onTap: () => _chooseTime(context, ref, journey),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Adaptive scheduling'),
              subtitle: const Text(
                'Offer a workload adjustment after missed reading days.',
              ),
              value: journey.preferences.adaptiveSchedulingEnabled,
              onChanged: (enabled) => _updatePreferences(
                context,
                ref,
                journey,
                journey.preferences.copyWith(
                  adaptiveSchedulingEnabled: enabled,
                ),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.fast_forward_rounded),
              title: const Text('Reading ahead'),
              value: journey.preferences.readingAheadEnabled,
              onChanged: (enabled) => _updatePreferences(
                context,
                ref,
                journey,
                journey.preferences.copyWith(readingAheadEnabled: enabled),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('Journey history'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/reading-plans/history'),
            ),
            if (journey.status == ReadingJourneyStatus.active)
              ListTile(
                leading: const Icon(Icons.pause_circle_outline_rounded),
                title: const Text('Pause journey'),
                onTap: () => _pause(context, ref, journey),
              ),
          ],
        ),
      );

  Future<void> _updatePreferences(
    BuildContext context,
    WidgetRef ref,
    ReadingPlanJourney journey,
    ReadingPlanPreferences preferences,
  ) async {
    try {
      if (preferences.dailyReminderEnabled) {
        final granted = await ref
            .read(readingPlanReminderServiceProvider)
            .requestPermission();
        if (!granted) {
          preferences = preferences.copyWith(dailyReminderEnabled: false);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Notification permission is needed for daily reminders.',
                ),
              ),
            );
          }
        }
      }
      await ref
          .read(readingPlanRepositoryProvider)
          .updateJourneyPreferences(journey.id, preferences);
      await ref.read(readingPlanReminderServiceProvider).synchronize(
          preferences.dailyReminderEnabled
              ? journey.copyWithPreferences(preferences)
              : null);
      onChanged();
      ref.invalidate(readingJourneyHistoryProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update reminder settings: $error')),
        );
      }
    }
  }

  Future<void> _chooseTime(
    BuildContext context,
    WidgetRef ref,
    ReadingPlanJourney journey,
  ) async {
    final chosen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: journey.preferences.reminderHour,
        minute: journey.preferences.reminderMinute,
      ),
    );
    if (chosen == null) return;
    if (!context.mounted) return;
    await _updatePreferences(
      context,
      ref,
      journey,
      journey.preferences.copyWith(
        reminderHour: chosen.hour,
        reminderMinute: chosen.minute,
      ),
    );
  }

  Future<void> _pause(
    BuildContext context,
    WidgetRef ref,
    ReadingPlanJourney journey,
  ) async {
    await ref.read(readingPlanRepositoryProvider).pauseJourney(journey.id);
    await ref
        .read(readingPlanReminderServiceProvider)
        .cancelJourney(journey.id);
    onChanged();
  }

  String _timeLabel(
    BuildContext context,
    ReadingPlanPreferences preferences,
  ) =>
      TimeOfDay(
        hour: preferences.reminderHour,
        minute: preferences.reminderMinute,
      ).format(context);
}

class _NoJourney extends StatelessWidget {
  const _NoJourney({required this.onChoosePlan});

  final VoidCallback onChoosePlan;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EdenSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.menu_book_outlined, size: 48),
              const SizedBox(height: EdenSpacing.md),
              Text(
                'No active reading journey',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: EdenSpacing.md),
              FilledButton(
                onPressed: onChoosePlan,
                child: const Text('Explore reading plans'),
              ),
            ],
          ),
        ),
      );
}

String _formatDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

bool _sameDate(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;
