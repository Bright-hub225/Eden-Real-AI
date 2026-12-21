import 'package:flutter/material.dart';

class EdenAiResearchTrailPanel extends StatelessWidget {
  const EdenAiResearchTrailPanel({
    required this.steps,
    required this.isLoading,
    this.investigationStatus,
    this.evidenceCount = 0,
    this.findingCount = 0,
    this.unresolvedQuestionCount = 0,
    this.contradictionCount = 0,
    this.canResume = false,
    this.onResume,
    super.key,
  });

  final List<String> steps;
  final bool isLoading;
  final String? investigationStatus;
  final int evidenceCount;
  final int findingCount;
  final int unresolvedQuestionCount;
  final int contradictionCount;
  final bool canResume;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty && investigationStatus == null) {
      return const SizedBox.shrink();
    }
    return ExpansionTile(
      key: const PageStorageKey<String>('eden-ai-research-trail'),
      leading: const Icon(Icons.manage_search_rounded),
      title: Text(_statusTitle),
      subtitle: Text(
        isLoading
            ? 'Continuing investigation'
            : investigationStatus == null
                ? '${steps.length} investigation steps'
                : '$evidenceCount evidence records, $findingCount findings, $unresolvedQuestionCount unresolved questions, $contradictionCount contradiction assessments',
      ),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.only(left: 20, right: 16, bottom: 8),
      children: [
        if (investigationStatus != null)
          ListTile(
            dense: true,
            leading: Icon(
              _statusIcon,
              size: 18,
            ),
            title: Text(_statusDescription),
          ),
        for (final step in steps)
          ListTile(
            dense: true,
            minLeadingWidth: 20,
            leading: Icon(_iconForStep(step), size: 18),
            title: Text(_displayStep(step)),
          ),
        if (canResume && onResume != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, top: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: isLoading ? null : onResume,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Resume investigation'),
              ),
            ),
          ),
      ],
    );
  }

  String get _statusTitle => switch (investigationStatus) {
        'completed' => 'Investigation complete',
        'pending' || 'running' => 'Investigation in progress',
        'paused' => 'Investigation paused',
        'interrupted' || 'failed' => 'Investigation interrupted',
        'partially_completed' ||
        'blocked' =>
          'Investigation incomplete - blocked',
        'awaiting_user_clarification' =>
          'Investigation waiting for clarification',
        'awaiting_additional_retrieval' => 'Investigation can continue',
        'awaiting_provider_continuation' =>
          'Investigation needs further reasoning',
        _ => 'Evidence and progress',
      };

  String get _statusDescription => switch (investigationStatus) {
        'completed' => 'The saved investigation met its completion criteria.',
        'pending' => 'The investigation is queued for its next checkpoint.',
        'running' => 'The investigation is actively progressing.',
        'paused' => 'The investigation is paused and can be resumed.',
        'interrupted' ||
        'failed' =>
          'Progress is saved and can be resumed from its last checkpoint.',
        'partially_completed' ||
        'blocked' =>
          'The investigation stopped before its completion criteria were met.',
        'awaiting_user_clarification' =>
          'A clarification is required before Eden can continue.',
        'awaiting_additional_retrieval' =>
          'More relevant evidence retrieval remains.',
        'awaiting_provider_continuation' =>
          'Further evidence-based reasoning remains.',
        _ => 'Eden is recording investigation progress.',
      };

  IconData get _statusIcon => switch (investigationStatus) {
        'completed' => Icons.check_circle_outline_rounded,
        'interrupted' ||
        'failed' ||
        'partially_completed' ||
        'blocked' =>
          Icons.warning_amber_rounded,
        _ => Icons.pending_outlined,
      };

  String _displayStep(String step) {
    if (step.startsWith('research_action_planned:')) {
      return 'Planned next: ${step.substring('research_action_planned:'.length).trim()}';
    }
    if (step.startsWith('research_action_started:')) {
      return 'Retrieving evidence for: ${step.substring('research_action_started:'.length).trim()}';
    }
    if (step.startsWith('research_action_completed:')) {
      return 'Retrieved additional evidence for: ${step.substring('research_action_completed:'.length).trim()}';
    }
    if (step.startsWith('research_action_blocked:')) {
      return 'Could not retrieve evidence for: ${step.substring('research_action_blocked:'.length).trim()}';
    }
    if (step.startsWith('Question intent:')) {
      return 'Identified the subject of your request';
    }
    if (step.startsWith('Automatic answer detail:')) {
      return 'Selected an appropriate level of detail';
    }
    if (step.startsWith('Automatically selected local research strategy:')) {
      return 'Planned a focused study strategy';
    }
    if (step.startsWith('Bible passage recognized;')) {
      return 'Passage recognized; checking available Scripture and language records';
    }
    if (step.startsWith('At least one requested local research query')) {
      return 'Some local study evidence could not be retrieved';
    }
    if (step.startsWith('Local Bible retrieval failed')) {
      return 'Bible lookup could not be completed';
    }
    if (step.startsWith('Local Scripture lookup skipped')) {
      return 'Scripture lookup was skipped because no translation was selected';
    }
    if (step.startsWith('No matching local Scripture record')) {
      return 'No matching text was found in the selected translation';
    }
    if (step.startsWith('Local Bible retrieval')) {
      return 'Checked the selected Bible translation';
    }
    if (step.startsWith('Local research record')) {
      return 'Retrieved local study evidence';
    }
    if (step.startsWith('Cross-reference candidates')) {
      return 'Cross-reference evidence has known coverage limits';
    }
    if (step.startsWith('Topic associations')) {
      return 'Topic evidence has known coverage limits';
    }

    return switch (step) {
      'Question received' => 'Request received',
      'request_started' => 'Investigation started',
      'task_planning_started' => 'Planning the task and evidence needs',
      'task_planning_completed' =>
        'Clarified the task and response requirements',
      'task_planning_fallback' => 'Using a bounded fallback plan',
      'investigation_understood' =>
        'Recorded the question and research dimensions',
      'investigation_evidence_stored' =>
        'Stored discovered evidence and its provenance',
      'investigation_checkpoint_saved' => 'Saved investigation progress',
      'investigation_awaiting_additional_retrieval' =>
        'More relevant evidence retrieval remains',
      'investigation_awaiting_provider_continuation' =>
        'Further evidence-based reasoning remains',
      'investigation_awaiting_user_clarification' =>
        'A clarification is needed before continuing',
      'investigation_partially_completed' =>
        'The investigation stopped at a technical constraint',
      'investigation_interrupted' => 'The investigation was interrupted',
      'investigation_failed' => 'The investigation could not be completed',
      'research_gap_analysis_started' =>
        'Checking for unanswered research questions',
      'research_gap_analysis_completed' =>
        'Reviewed the evidence for material gaps',
      'research_gap_analysis_fallback' =>
        'Continuing without follow-up gap analysis',
      'research_action_planning_started' =>
        'Identifying the next relevant investigation action',
      'research_action_planning_completed' =>
        'No further useful retrieval action was identified',
      'research_action_planning_failed' =>
        'Additional investigation planning could not be completed',
      'research_follow_up_search_started' => 'Retrieving additional evidence',
      'research_follow_up_search_completed' => 'Completed the follow-up search',
      'context_processed' => 'Available evidence prepared',
      'generation_started' => 'Preparing the response',
      'generation_completed' || 'Response completed' => 'Response completed',
      'source_markers_matched' =>
        'Source markers match retrieved results; claim support was not verified',
      'source_markers_unmatched' =>
        'Some source markers do not match retrieved results',
      'source_markers_not_used' =>
        'No external source markers were used; source support was not verified',
      _ => 'Reviewed available evidence',
    };
  }

  IconData _iconForStep(String step) {
    if (step.contains('_blocked') ||
        step.contains('_failed') ||
        step.contains('_interrupted') ||
        step.contains('_partially_completed')) {
      return Icons.warning_amber_rounded;
    }
    if (step.contains('_planned') || step.contains('_started')) {
      return Icons.pending_outlined;
    }
    if (step.contains('_completed') ||
        step.contains('_stored') ||
        step.contains('_saved') ||
        step == 'Response completed') {
      return Icons.check_circle_outline_rounded;
    }
    return Icons.info_outline_rounded;
  }
}
