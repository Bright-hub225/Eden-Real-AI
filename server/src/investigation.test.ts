import { describe, expect, it } from 'vitest';
import {
  assessInvestigationCompletion,
  beginInvestigationStage,
  buildHierarchicalSynthesis,
  classifyInvestigationContradiction,
  createInvestigation,
  markEvidenceExamined,
  markEvidenceSelected,
  nextPendingInvestigationAction,
  parseInvestigationState,
  prepareInvestigationForContinuation,
  queueInvestigationAction,
  recordDiscoveredEvidence,
  recordInvestigationContradiction,
  recordInvestigationFindings,
  recordInvestigationSynthesis,
  selectEvidenceForStage,
  updateInvestigationAction,
  type InvestigationEvidence,
} from './investigation.js';

function evidence(
  id: string,
  sourceIdentity = `https://example.test/${id}`,
): InvestigationEvidence {
  return {
    id,
    sourceIdentity,
    sourceName: `Source ${id}`,
    retrievalMethod: 'external_search',
    verification: 'retrieved',
    completeness: 'search_snippet',
    contentReference: `evidence:${id}`,
    content: `Evidence text for ${id}`,
    discoveredAtStage: 'stage-1',
    selectedAtStages: [],
    examinedAtStages: [],
    supportingFindingIds: [],
    limitations: ['search_snippet_only'],
  };
}

describe('progressive investigation state', () => {
  it('classifies translation, complementary, and insufficient evidence conservatively', () => {
    expect(classifyInvestigationContradiction(
      ['One translation says servant', 'Another says child'],
      'Different English word choices',
      true,
    ).kind).toBe('translation');
    expect(classifyInvestigationContradiction(
      ['The texts both describe the same event'],
      'The accounts are complementary and consistent in their scope',
      true,
    ).kind).toBe('complementary');
    expect(classifyInvestigationContradiction(
      ['Only one claim is preserved'],
      'No competing source text is available',
      false,
    ).kind).toBe('insufficient_evidence');
  });

  it('continues across stages without a fixed stage ceiling', () => {
    let state = createInvestigation({
      id: 'investigation-1',
      originalQuestion: 'How did the interpretation develop?',
      mode: 'research',
      now: '2026-01-01T00:00:00.000Z',
    });

    for (let index = 1; index <= 25; index++) {
      state = beginInvestigationStage(state, {
        id: `stage-${index}`,
        purpose: `Research dimension ${index}`,
        now: `2026-01-${String(Math.min(index, 9)).padStart(2, '0')}T00:00:00.000Z`,
      });
    }

    expect(state.stages).toHaveLength(25);
    expect(state.stages.at(-1)?.sequence).toBe(25);
  });

  it('preserves distinct evidence and provenance while making exact retries idempotent', () => {
    let state = createInvestigation({
      id: 'investigation-1',
      originalQuestion: 'Compare the historical records.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Initial retrieval' });
    state = recordDiscoveredEvidence(state, 'stage-1', [
      evidence('record-a', 'archive-a'),
      evidence('record-b', 'archive-b'),
    ]);
    state = recordDiscoveredEvidence(state, 'stage-1', [
      evidence('record-a', 'archive-a'),
    ]);

    expect(state.evidence.map((item) => item.sourceIdentity)).toEqual([
      'archive-a',
      'archive-b',
    ]);
    expect(state.stages[0]?.discoveredEvidenceIds).toEqual(['record-a', 'record-b']);
    expect(() => recordDiscoveredEvidence(
      state,
      'stage-1',
      [evidence('record-a', 'different-source')],
    )).toThrow('collision would discard distinct evidence');
  });

  it('distinguishes stored, selected, examined, and finding-support evidence', () => {
    let state = createInvestigation({
      id: 'investigation-1',
      originalQuestion: 'What does the source establish?',
      mode: 'study',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Examine sources' });
    state = recordDiscoveredEvidence(state, 'stage-1', [evidence('evidence-1')]);

    expect(state.evidence[0]?.selectedAtStages).toEqual([]);
    expect(state.evidence[0]?.examinedAtStages).toEqual([]);
    expect(state.evidence[0]?.supportingFindingIds).toEqual([]);

    state = markEvidenceSelected(state, 'stage-1', ['evidence-1']);
    expect(state.evidence[0]?.selectedAtStages).toEqual(['stage-1']);
    expect(state.evidence[0]?.examinedAtStages).toEqual([]);

    state = markEvidenceExamined(state, 'stage-1', ['evidence-1']);
    state = recordInvestigationFindings(state, 'stage-1', [{
      id: 'finding-1',
      statement: 'The available record supports this limited claim.',
      evidenceIds: ['evidence-1'],
      confidence: 'moderate',
      interpretation: false,
      stageId: 'stage-1',
      supersedesFindingIds: [],
    }]);

    expect(state.evidence[0]?.examinedAtStages).toEqual(['stage-1']);
    expect(state.evidence[0]?.supportingFindingIds).toEqual(['finding-1']);
    expect(() => markEvidenceExamined(state, 'stage-1', ['unknown'])).toThrow();
  });

  it('defers unselected evidence without deleting it from the investigation', () => {
    const selection = selectEvidenceForStage([
      { id: 'a', content: '12345' },
      { id: 'b', content: '1234' },
      { id: 'c', content: '123' },
    ], 8);

    expect(selection).toEqual({
      selectedEvidenceIds: ['a', 'c'],
      deferredEvidenceIds: ['b'],
      usedCharacters: 8,
    });
  });

  it('queues a structured action idempotently and requeues interrupted execution', () => {
    let state = createInvestigation({
      id: 'investigation-actions',
      originalQuestion: 'Establish the historical setting.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, {
      id: 'stage-1',
      purpose: 'Initial investigation',
    });
    const action = {
      objective: 'Check the city chronology.',
      question: 'What chronology is supported for the visit?',
      searchQuery: 'Ephesus chronology Paul visit primary sources',
      entityOrPassage: 'Ephesus',
      requiredEvidenceCategory: 'primary historical sources',
      rationale: 'The current account does not establish a date.',
      relatedFindingIds: [],
      expectedContribution: 'Narrow the plausible historical setting.',
    };
    const first = queueInvestigationAction(state, 'stage-1', action);
    state = first.state;
    const retry = queueInvestigationAction(state, 'stage-1', action);

    expect(first.inserted).toBe(true);
    expect(retry.inserted).toBe(false);
    expect(state.actions).toHaveLength(1);
    expect(nextPendingInvestigationAction(state)?.id).toBe(first.action.id);

    state = updateInvestigationAction(
      state,
      first.action.id,
      'stage-1',
      'executing',
    );
    const resumed = prepareInvestigationForContinuation(state, undefined, true);
    expect(resumed.actions[0]?.status).toBe('pending');
    expect(resumed.actions[0]?.attemptedInStages).toEqual(['stage-1']);
    expect(nextPendingInvestigationAction(resumed)?.id).toBe(first.action.id);
  });

  it('keeps an investigation partial when a research action is blocked', () => {
    let state = createInvestigation({
      id: 'investigation-blocked-action',
      originalQuestion: 'Check the historical evidence.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Research' });
    const queued = queueInvestigationAction(state, 'stage-1', {
      objective: 'Find a primary record.',
      question: 'Is there a primary record for this claim?',
      searchQuery: 'primary source historical claim archive',
      entityOrPassage: 'The claim',
      requiredEvidenceCategory: 'primary source',
      rationale: 'The existing source is only a snippet.',
      relatedFindingIds: [],
      expectedContribution: 'Confirm or qualify the claim.',
    });
    state = updateInvestigationAction(
      queued.state,
      queued.action.id,
      'stage-1',
      'blocked',
      'The retrieval service is not configured.',
    );
    const assessed = assessInvestigationCompletion(state, {
      questionAddressed: true,
      requiredDimensionsInvestigated: true,
      significantEvidenceGaps: [],
      competingInterpretationsConsidered: true,
      materialClaimsSupported: true,
      relevantQuestionsRemain: [],
      furtherResearchLikelyMaterial: false,
    });

    expect(assessed.status).toBe('partially_completed');
    expect(assessed.completionRationale).toContain('retrieval service is not configured');
    const resumed = prepareInvestigationForContinuation(state, undefined, true);
    expect(resumed.actions[0]?.status).toBe('pending');
    expect(nextPendingInvestigationAction(resumed)?.id).toBe(queued.action.id);
  });

  it('does not implicitly retry a blocked action but resumes it explicitly', () => {
    let state = createInvestigation({
      id: 'investigation-explicit-retry',
      originalQuestion: 'Check a disputed historical date.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Initial retrieval' });
    const queued = queueInvestigationAction(state, 'stage-1', {
      objective: 'Retrieve the disputed record.',
      question: 'Which date does the primary record support?',
      searchQuery: 'primary record disputed date',
      entityOrPassage: 'The record',
      requiredEvidenceCategory: 'primary record',
      rationale: 'The existing excerpt is insufficient.',
      relatedFindingIds: [],
      expectedContribution: 'Resolve the chronology.',
    });
    state = updateInvestigationAction(
      queued.state,
      queued.action.id,
      'stage-1',
      'blocked',
      'The source provider returned no usable result.',
    );

    const automatic = prepareInvestigationForContinuation(state);
    expect(automatic.actions[0]?.status).toBe('blocked');

    const explicit = prepareInvestigationForContinuation(state, undefined, true);
    expect(explicit.actions[0]?.status).toBe('pending');
  });

  it('persists hierarchical synthesis with traceable section and group references', () => {
    let state = createInvestigation({
      id: 'investigation-synthesis',
      originalQuestion: 'Synthesize the full evidence archive.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Synthesize sections' });
    state = recordDiscoveredEvidence(state, 'stage-1', [
      evidence('document-a-section-1'),
      evidence('document-a-section-2'),
      evidence('document-b-section-1'),
    ]);
    state = recordInvestigationSynthesis(state, {
      id: 'summary-a-1',
      level: 'section',
      parentIds: [],
      evidenceIds: ['document-a-section-1'],
      sourceIdentities: ['https://example.test/document-a-section-1'],
      statement: 'The first section establishes the initial context.',
      limitations: ['section_only'],
      unresolvedQuestions: [],
      stageId: 'stage-1',
      createdAt: '2026-01-01T00:00:00.000Z',
    });
    state = recordInvestigationSynthesis(state, {
      id: 'summary-a-2',
      level: 'section',
      parentIds: [],
      evidenceIds: ['document-a-section-2'],
      sourceIdentities: ['https://example.test/document-a-section-2'],
      statement: 'The second section adds chronological detail.',
      limitations: ['section_only'],
      unresolvedQuestions: ['Does the chronology span the next period?'],
      stageId: 'stage-1',
      createdAt: '2026-01-01T00:01:00.000Z',
    });
    state = recordInvestigationSynthesis(state, {
      id: 'group-a',
      level: 'group',
      parentIds: ['summary-a-1', 'summary-a-2'],
      evidenceIds: ['document-a-section-1', 'document-a-section-2'],
      sourceIdentities: [
        'https://example.test/document-a-section-1',
        'https://example.test/document-a-section-2',
      ],
      statement: 'Document A supports a preliminary chronological interpretation.',
      limitations: ['not_independently_verified'],
      unresolvedQuestions: ['Does Document B agree?'],
      stageId: 'stage-1',
      createdAt: '2026-01-01T00:02:00.000Z',
    });

    expect(state.synthesis).toHaveLength(3);
    expect(state.synthesis[2]?.parentIds).toEqual(['summary-a-1', 'summary-a-2']);
    expect(state.synthesis[2]?.evidenceIds).toHaveLength(2);
    expect(parseInvestigationState(JSON.parse(JSON.stringify(state)))?.synthesis).toHaveLength(3);
  });

  it('builds provenance-preserving evidence, finding, topic, cross-topic and final synthesis checkpoints', () => {
    let state = createInvestigation({
      id: 'investigation-hierarchy',
      originalQuestion: 'Synthesize factual and interpretive evidence.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, {
      id: 'stage-hierarchy',
      purpose: 'Build hierarchical synthesis',
    });
    state = recordDiscoveredEvidence(state, 'stage-hierarchy', [
      evidence('primary-evidence'),
    ]);
    state = markEvidenceSelected(state, 'stage-hierarchy', ['primary-evidence']);
    state = markEvidenceExamined(state, 'stage-hierarchy', ['primary-evidence']);
    state = recordInvestigationFindings(state, 'stage-hierarchy', [{
      id: 'finding-hierarchy',
      statement: 'The primary evidence supports a limited factual conclusion.',
      evidenceIds: ['primary-evidence'],
      confidence: 'moderate',
      interpretation: false,
      stageId: 'stage-hierarchy',
      supersedesFindingIds: [],
    }]);
    state = buildHierarchicalSynthesis(
      state,
      'stage-hierarchy',
      'A coherent final conclusion with primary-evidence provenance.',
    );

    expect(state.synthesis.map((item) => item.level)).toEqual([
      'evidence',
      'source_finding',
      'topic',
      'cross_topic',
      'final',
    ]);
    expect(state.synthesis.find((item) => item.level === 'final')?.evidenceIds)
      .toEqual(['primary-evidence']);
    expect(parseInvestigationState(JSON.parse(JSON.stringify(state)))?.synthesis)
      .toHaveLength(5);
  });

  it('retains a structured contradiction and unresolved resolution evidence', () => {
    let state = createInvestigation({
      id: 'investigation-contradiction',
      originalQuestion: 'Compare the competing chronological accounts.',
      mode: 'research',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Assess disagreement' });
    state = recordDiscoveredEvidence(state, 'stage-1', [
      evidence('source-a', 'https://archive.example/a'),
      evidence('source-b', 'https://archive.example/b'),
    ]);
    state = recordInvestigationContradiction(state, {
      id: 'contradiction-1',
      kind: 'chronology',
      claims: ['The event occurred in 20 BCE.', 'The event occurred in 18 BCE.'],
      evidenceIds: ['source-a', 'source-b'],
      sourceIdentities: [
        'https://archive.example/a',
        'https://archive.example/b',
      ],
      context: 'The sources use different regnal chronologies.',
      assessment: 'unresolved',
      rationale: 'The evidence does not establish which chronology is correct.',
      resolutionEvidenceNeeded: ['Independent dating evidence'],
      chronology: '20 BCE versus 18 BCE',
      independentSources: true,
      stageId: 'stage-1',
    });

    expect(state.contradictions).toHaveLength(1);
    expect(state.contradictions[0]?.independentSources).toBe(true);
    expect(state.unresolvedQuestions).toContain('Independent dating evidence');
    expect(parseInvestigationState(JSON.parse(JSON.stringify(state)))?.contradictions).toHaveLength(1);
  });

  it('does not mark an answer complete while material gaps remain', () => {
    const state = createInvestigation({
      id: 'investigation-1',
      originalQuestion: 'Assess the claim.',
      mode: 'research',
    });
    const partial = assessInvestigationCompletion(state, {
      questionAddressed: true,
      requiredDimensionsInvestigated: true,
      significantEvidenceGaps: ['No primary source has been examined.'],
      competingInterpretationsConsidered: true,
      materialClaimsSupported: true,
      relevantQuestionsRemain: [],
      furtherResearchLikelyMaterial: false,
    });
    expect(partial.status).toBe('awaiting_provider_continuation');
    expect(partial.completionRationale).toContain('primary source');

    const complete = assessInvestigationCompletion(state, {
      questionAddressed: true,
      requiredDimensionsInvestigated: true,
      significantEvidenceGaps: [],
      competingInterpretationsConsidered: true,
      materialClaimsSupported: true,
      relevantQuestionsRemain: [],
      furtherResearchLikelyMaterial: false,
    });
    expect(complete.status).toBe('completed');
    expect(complete.completionRationale).toContain('no significant evidence gaps');
  });

  it('round-trips durable findings and records a revised conclusion explicitly', () => {
    let state = createInvestigation({
      id: 'investigation-1',
      originalQuestion: 'Which chronology is better supported?',
      mode: 'research',
    });
    state = beginInvestigationStage(state, { id: 'stage-1', purpose: 'Initial assessment' });
    state = recordDiscoveredEvidence(state, 'stage-1', [evidence('evidence-1')]);
    state = markEvidenceSelected(state, 'stage-1', ['evidence-1']);
    state = markEvidenceExamined(state, 'stage-1', ['evidence-1']);
    state = recordInvestigationFindings(state, 'stage-1', [{
      id: 'finding-1',
      statement: 'The date is probably 27 BCE.',
      evidenceIds: ['evidence-1'],
      confidence: 'moderate',
      interpretation: true,
      stageId: 'stage-1',
      supersedesFindingIds: [],
    }]);
    state = beginInvestigationStage(state, { id: 'stage-2', purpose: 'Reassess with new evidence' });
    state = recordDiscoveredEvidence(state, 'stage-2', [evidence('evidence-2')]);
    state = markEvidenceSelected(state, 'stage-2', ['evidence-2']);
    state = markEvidenceExamined(state, 'stage-2', ['evidence-2']);
    state = recordInvestigationFindings(state, 'stage-2', [{
      id: 'finding-2',
      statement: 'The date is 26 BCE under the newly examined chronology.',
      evidenceIds: ['evidence-2'],
      confidence: 'moderate',
      interpretation: true,
      stageId: 'stage-2',
      supersedesFindingIds: ['finding-1'],
    }]);

    const restored = parseInvestigationState(JSON.parse(JSON.stringify(state)));

    expect(restored?.evidence).toHaveLength(2);
    expect(restored?.findings[1]?.supersedesFindingIds).toEqual(['finding-1']);
    expect(parseInvestigationState({ schemaVersion: 1, id: 'broken' })).toBeNull();
  });

  it('keeps technical interruption explicit and partial', () => {
    const state = createInvestigation({
      id: 'investigation-1',
      originalQuestion: 'Investigate this topic.',
      mode: 'ask',
    });
    const interrupted = assessInvestigationCompletion(state, {
      questionAddressed: false,
      requiredDimensionsInvestigated: false,
      significantEvidenceGaps: [],
      competingInterpretationsConsidered: false,
      materialClaimsSupported: false,
      relevantQuestionsRemain: ['Find and examine primary evidence.'],
      furtherResearchLikelyMaterial: true,
      technicalConstraint: 'provider request timed out',
    });
    expect(interrupted.status).toBe('partially_completed');
    expect(interrupted.completionRationale).toContain('provider request timed out');
  });
});
