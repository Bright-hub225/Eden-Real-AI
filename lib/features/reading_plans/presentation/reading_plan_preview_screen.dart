import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_theme.dart';
import '../data/reading_plan_providers.dart';
import '../data/reading_plan_repository.dart';
import '../domain/reading_plan_models.dart';

class ReadingPlanPreviewScreen extends ConsumerStatefulWidget {
  const ReadingPlanPreviewScreen({
    required this.duration,
    required this.arrangement,
    super.key,
  });

  final ReadingPlanDuration duration;
  final ReadingArrangement arrangement;

  @override
  ConsumerState<ReadingPlanPreviewScreen> createState() =>
      _ReadingPlanPreviewScreenState();
}

class _ReadingPlanPreviewScreenState
    extends ConsumerState<ReadingPlanPreviewScreen> {
  late DateTime _startDate;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 8, minute: 0);
  bool _dailyReminderEnabled = false;
  bool _adaptiveSchedulingEnabled = false;
  bool _readingAheadEnabled = false;
  bool _isActivating = false;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _startDate = DateTime(today.year, today.month, today.day);
  }

  @override
  Widget build(BuildContext context) {
    final request = (
      duration: widget.duration,
      arrangement: widget.arrangement,
      startDate: _startDate,
    );
    final schedule = ref.watch(readingPlanPreviewProvider(request));
    final activeJourney = ref.watch(activeReadingJourneyProvider);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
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
                IconButton(
                  tooltip: 'Back to reading plans',
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: EdenSpacing.sm),
                Expanded(
                  child: Text(
                    'Review Your Journey',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: EdenSpacing.sm),
            Text(
              '${widget.duration.title} · ${widget.arrangement.title}',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: EdenSpacing.xl),
            _ConfigurationCard(
              startDate: _startDate,
              reminderEnabled: _dailyReminderEnabled,
              reminderTime: _reminderTime,
              adaptiveSchedulingEnabled: _adaptiveSchedulingEnabled,
              readingAheadEnabled: _readingAheadEnabled,
              onChooseStartDate: _chooseStartDate,
              onReminderChanged: (enabled) =>
                  setState(() => _dailyReminderEnabled = enabled),
              onChooseReminderTime: _chooseReminderTime,
              onAdaptiveChanged: (enabled) =>
                  setState(() => _adaptiveSchedulingEnabled = enabled),
              onReadingAheadChanged: (enabled) =>
                  setState(() => _readingAheadEnabled = enabled),
            ),
            const SizedBox(height: EdenSpacing.xl),
            Text(
              'Schedule Preview',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: EdenSpacing.md),
            schedule.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: EdenSpacing.xxl),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _ScheduleError(
                message: '$error',
                onBack: () => context.pop(),
              ),
              data: (generated) => _SchedulePreview(schedule: generated),
            ),
            const SizedBox(height: EdenSpacing.xl),
            activeJourney.when(
              loading: () => const FilledButton(
                onPressed: null,
                child: Text('Checking active journey…'),
              ),
              error: (error, _) => Text(
                'Could not verify whether another journey is active: $error',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              data: (journey) => schedule.when(
                loading: () => const FilledButton(
                  onPressed: null,
                  child: Text('Preparing schedule…'),
                ),
                error: (_, __) => const SizedBox.shrink(),
                data: (generated) => FilledButton.icon(
                  onPressed: _isActivating
                      ? null
                      : journey == null
                          ? () => _activate(generated)
                          : () => context.go('/reading-plans/active'),
                  icon: _isActivating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(journey == null
                          ? Icons.flag_rounded
                          : Icons.auto_stories_rounded),
                  label: Text(
                    _isActivating
                        ? 'Starting…'
                        : journey == null
                            ? 'Start My Reading Journey'
                            : 'View Active Journey',
                  ),
                ),
              ),
            ),
            if (activeJourney.valueOrNull != null) ...[
              const SizedBox(height: EdenSpacing.sm),
              Text(
                'Only one active complete-Bible journey is allowed at a time.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _chooseStartDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: 'Choose the journey start date',
    );
    if (date == null || !mounted) return;
    setState(() => _startDate = DateTime(date.year, date.month, date.day));
  }

  Future<void> _chooseReminderTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      helpText: 'Preferred reminder time',
    );
    if (time == null || !mounted) return;
    setState(() => _reminderTime = time);
  }

  Future<void> _activate(ReadingPlanSchedule schedule) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Start this reading journey?'),
        content: Text(
          '${widget.duration.title} · ${widget.arrangement.title}\n'
          'Start ${_formatDate(_startDate)} · '
          'Target ${_formatDate(schedule.expectedCompletionDate)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Start journey'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isActivating = true);
    try {
      await ref.read(readingPlanScheduleServiceProvider).validate(schedule);
      final configuration = ReadingPlanConfiguration(
        startDate: _startDate,
        preferences: ReadingPlanPreferences(
          dailyReminderEnabled: _dailyReminderEnabled,
          reminderHour: _reminderTime.hour,
          reminderMinute: _reminderTime.minute,
          adaptiveSchedulingEnabled: _adaptiveSchedulingEnabled,
          readingAheadEnabled: _readingAheadEnabled,
        ),
      );
      await ref
          .read(readingPlanRepositoryProvider)
          .activate(schedule, configuration: configuration);
      ref.invalidate(activeReadingJourneyProvider);
      if (mounted) context.go('/reading-plans/active');
    } on ActiveReadingJourneyExistsException {
      ref.invalidate(activeReadingJourneyProvider);
      if (mounted) context.go('/reading-plans/active');
    } catch (error, stackTrace) {
      developer.log(
        'Could not activate the Bible reading journey.',
        name: 'eden.reading_plans',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('The journey could not be started: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isActivating = false);
    }
  }
}

class _ConfigurationCard extends StatelessWidget {
  const _ConfigurationCard({
    required this.startDate,
    required this.reminderEnabled,
    required this.reminderTime,
    required this.adaptiveSchedulingEnabled,
    required this.readingAheadEnabled,
    required this.onChooseStartDate,
    required this.onReminderChanged,
    required this.onChooseReminderTime,
    required this.onAdaptiveChanged,
    required this.onReadingAheadChanged,
  });

  final DateTime startDate;
  final bool reminderEnabled;
  final TimeOfDay reminderTime;
  final bool adaptiveSchedulingEnabled;
  final bool readingAheadEnabled;
  final VoidCallback onChooseStartDate;
  final ValueChanged<bool> onReminderChanged;
  final VoidCallback onChooseReminderTime;
  final ValueChanged<bool> onAdaptiveChanged;
  final ValueChanged<bool> onReadingAheadChanged;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: EdenSpacing.sm),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.calendar_month_rounded),
                title: const Text('Start date'),
                subtitle: Text(_formatDate(startDate)),
                trailing: const Icon(Icons.edit_calendar_rounded),
                onTap: onChooseStartDate,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: const Text('Daily reminder'),
                value: reminderEnabled,
                onChanged: onReminderChanged,
              ),
              ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: const Text('Preferred reminder time'),
                subtitle: Text(reminderTime.format(context)),
                trailing: const Icon(Icons.edit_rounded),
                onTap: onChooseReminderTime,
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Adaptive scheduling'),
                subtitle: const Text(
                  'Preference saved; rescheduling behavior will be added '
                  'in a later phase.',
                ),
                value: adaptiveSchedulingEnabled,
                onChanged: onAdaptiveChanged,
              ),
              SwitchListTile(
                title: const Text('Allow reading ahead'),
                subtitle: const Text(
                  'Preference saved; reading-ahead behavior will be added '
                  'in a later phase.',
                ),
                value: readingAheadEnabled,
                onChanged: onReadingAheadChanged,
              ),
            ],
          ),
        ),
      );
}

class _SchedulePreview extends StatelessWidget {
  const _SchedulePreview({required this.schedule});

  final ReadingPlanSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(EdenSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SummaryLine(
                  label: 'Selected plan',
                  value:
                      '${schedule.duration.title} · ${schedule.arrangement.title}',
                ),
                _SummaryLine(
                  label: 'Start date',
                  value: _formatDate(schedule.startDate),
                ),
                _SummaryLine(
                  label: 'Expected completion',
                  value: _formatDate(schedule.expectedCompletionDate),
                ),
                const _SummaryLine(label: 'Total chapters', value: '1,189'),
                _SummaryLine(
                  label: 'Estimated daily workload',
                  value:
                      'About ${schedule.estimatedVersesPerDay.toStringAsFixed(0)} verses per day on average',
                ),
                const SizedBox(height: EdenSpacing.xs),
                Text(
                  'This is an estimate, not a guaranteed daily assignment. '
                  'The actual readings below are generated from the Bible '
                  'chapter structure and are workload-balanced.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: EdenSpacing.lg),
        Text(
          'First Seven Days',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: EdenSpacing.sm),
        for (final day in schedule.firstSevenDays)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(EdenSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Day ${day.dayNumber} · ${_formatDate(day.date)}',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: EdenSpacing.xs),
                  Text(
                    day.chapters
                        .map((chapter) =>
                            '${chapter.bookName} ${chapter.chapterNumber}')
                        .join(', '),
                  ),
                  const SizedBox(height: EdenSpacing.xs),
                  Text(
                    'Estimated ${day.estimatedVerses} verses',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: EdenSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: EdenSpacing.md),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
}

class _ScheduleError extends StatelessWidget {
  const _ScheduleError({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(EdenSpacing.lg),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(EdenRadius.medium),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('A schedule could not be generated.'),
            const SizedBox(height: EdenSpacing.sm),
            Text(message),
            const SizedBox(height: EdenSpacing.sm),
            TextButton(
              onPressed: onBack,
              child: const Text('Choose another arrangement'),
            ),
          ],
        ),
      );
}

String _formatDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
