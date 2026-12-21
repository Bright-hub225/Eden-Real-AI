import { createHash } from 'node:crypto';

export type InvestigationStatus =
  | 'pending'
  | 'running'
  | 'paused'
  | 'in_progress'
  | 'awaiting_additional_retrieval'
  | 'awaiting_provider_continuation'
  | 'awaiting_user_clarification'
  | 'waiting_for_provider'
  | 'waiting_for_retry'
  | 'blocked'
  | 'cancelled'
  | 'completed'
  | 'partially_completed'
  | 'interrupted'
  | 'failed';

export type InvestigationEvidence = {
  id: string;
  sourceIdentity: string;
  sourceName: string;
  retrievalMethod: string;
  verification: string;
  completeness: string;
  contentReference: string;
  content: string;
  discoveredAtStage: string;
  selectedAtStages: string[];
  examinedAtStages: string[];
  supportingFindingIds: string[];
  limitations: string[];
  documentIdentity?: string;
  documentCompleteness?: 'complete_document' | 'partial_document' | 'section' | 'abstract' | 'search_snippet' | 'inaccessible';
  sectionReferences?: string[];
  retrievalCheckpoint?: string;
};

export type InvestigationContradiction = {
  id: string;
  kind:
    | 'direct_factual'
    | 'historical_account'
    | 'genuine'
    | 'apparent'
    | 'chronology'
    | 'textual'
    | 'textual_reading'
    | 'interpretive'
    | 'missing_context'
    | 'unsupported'
    | 'unresolved'
    | 'theological'
    | 'translation'
    | 'complementary'
    | 'terminological'
    | 'insufficient_evidence';
  claims: string[];
  evidenceIds: string[];
  sourceIdentities: string[];
  context: string;
  assessment: 'open' | 'apparent_reconciled' | 'unresolved' | 'insufficient_evidence';
  rationale: string;
  resolutionEvidenceNeeded: string[];
  chronology?: string;
  independentSources: boolean;
  stageId: string;
};

export type InvestigationQuestion = {
  id: string;
  text: string;
  status: 'open' | 'investigating' | 'addressed' | 'unresolved';
  introducedByStage: string;
};

export type InvestigationFinding = {
  id: string;
  statement: string;
  evidenceIds: string[];
  confidence: 'high' | 'moderate' | 'low' | 'disputed';
  interpretation: boolean;
  stageId: string;
  supersedesFindingIds: string[];
};

export type InvestigationActionStatus =
  | 'pending'
  | 'executing'
  | 'completed'
  | 'blocked'
  | 'cancelled';

export type InvestigationActionDraft = {
  objective: string;
  question: string;
  searchQuery: string;
  entityOrPassage: string;
  requiredEvidenceCategory: string;
  rationale: string;
  relatedFindingIds: string[];
  expectedContribution: string;
};

export type InvestigationAction = InvestigationActionDraft & {
  id: string;
  status: InvestigationActionStatus;
  introducedByStage: string;
  attemptedInStages: string[];
  outcome?: string;
  createdAt: string;
  updatedAt: string;
};

export type InvestigationStage = {
  id: string;
  sequence: number;
  purpose: string;
  status: 'started' | 'completed' | 'interrupted' | 'failed';
  discoveredEvidenceIds: string[];
  selectedEvidenceIds: string[];
  examinedEvidenceIds: string[];
  findingIds: string[];
  researchQuestionIds: string[];
  startedAt: string;
  completedAt?: string;
};

export type InvestigationSynthesis = {
  id: string;
  level:
    | 'evidence'
    | 'source_finding'
    | 'topic'
    | 'cross_topic'
    | 'final'
    | 'section'
    | 'group';
  parentIds: string[];
  evidenceIds: string[];
  sourceIdentities: string[];
  statement: string;
  limitations: string[];
  unresolvedQuestions: string[];
  stageId: string;
  createdAt: string;
};

export type InvestigationState = {
  schemaVersion: 1;
  id: string;
  originalQuestion: string;
  mode: 'ask' | 'study' | 'research' | 'compare';
  structuredInterpretation: Record<string, unknown>;
  objectives: string[];
  dimensions: string[];
  evidence: InvestigationEvidence[];
  findings: InvestigationFinding[];
  actions: InvestigationAction[];
  competingInterpretations: string[];
  contradictions: InvestigationContradiction[];
  unresolvedQuestions: string[];
  stages: InvestigationStage[];
  synthesis: InvestigationSynthesis[];
  status: InvestigationStatus;
  completionRationale?: string;
  continuationCursor?: string;
  updatedAt: string;
};

export type EvidenceForStage = {
  id: string;
  content: string;
};

export type StageEvidenceSelection = {
  selectedEvidenceIds: string[];
  deferredEvidenceIds: string[];
  usedCharacters: number;
};

export type CompletionAssessment = {
  questionAddressed: boolean;
  requiredDimensionsInvestigated: boolean;
  significantEvidenceGaps: string[];
  competingInterpretationsConsidered: boolean;
  materialClaimsSupported: boolean;
  relevantQuestionsRemain: string[];
  furtherResearchLikelyMaterial: boolean;
  userClarificationRequired?: boolean;
  technicalConstraint?: string;
  outstandingActions?: InvestigationAction[];
};

export function parseInvestigationState(value: unknown): InvestigationState | null {
  if (!isRecord(value) ||
      value.schemaVersion !== 1 ||
      typeof value.id !== 'string' ||
      typeof value.originalQuestion !== 'string' ||
      !isMode(value.mode) ||
      !isRecord(value.structuredInterpretation) ||
      !isStringArray(value.objectives) ||
      !isStringArray(value.dimensions) ||
      !Array.isArray(value.evidence) ||
      !value.evidence.every(isInvestigationEvidence) ||
      !Array.isArray(value.findings) ||
      !value.findings.every(isInvestigationFinding) ||
      (value.actions !== undefined &&
        (!Array.isArray(value.actions) ||
          !value.actions.every(isInvestigationAction))) ||
      !isStringArray(value.competingInterpretations) ||
      (value.contradictions !== undefined &&
        (!Array.isArray(value.contradictions) ||
          !value.contradictions.every(isInvestigationContradiction))) ||
      !isStringArray(value.unresolvedQuestions) ||
      !Array.isArray(value.stages) ||
      !value.stages.every(isInvestigationStage) ||
      (value.synthesis !== undefined &&
        (!Array.isArray(value.synthesis) ||
          !value.synthesis.every(isInvestigationSynthesis))) ||
      !isInvestigationStatus(value.status) ||
      typeof value.updatedAt !== 'string' ||
      (value.completionRationale !== undefined &&
        typeof value.completionRationale !== 'string') ||
      (value.continuationCursor !== undefined &&
        typeof value.continuationCursor !== 'string')) {
    return null;
  }
  return {
    ...value,
    actions: Array.isArray(value.actions) ? value.actions : [],
    contradictions: Array.isArray(value.contradictions) ? value.contradictions : [],
    synthesis: Array.isArray(value.synthesis) ? value.synthesis : [],
  } as InvestigationState;
}

export function createInvestigation(input: {
  id: string;
  originalQuestion: string;
  mode: InvestigationState['mode'];
  structuredInterpretation?: Record<string, unknown>;
  objectives?: string[];
  dimensions?: string[];
  now?: string;
}): InvestigationState {
  return {
    schemaVersion: 1,
    id: input.id,
    originalQuestion: input.originalQuestion,
    mode: input.mode,
    structuredInterpretation: input.structuredInterpretation ?? {},
    objectives: input.objectives ?? [],
    dimensions: input.dimensions ?? [],
    evidence: [],
    findings: [],
    actions: [],
    competingInterpretations: [],
    contradictions: [],
    unresolvedQuestions: [],
    stages: [],
    synthesis: [],
    status: 'pending',
    updatedAt: input.now ?? new Date().toISOString(),
  };
}

export function beginInvestigationStage(
  state: InvestigationState,
  input: { id: string; purpose: string; now?: string },
): InvestigationState {
  if (state.stages.some((stage) => stage.id === input.id)) return state;
  const stage: InvestigationStage = {
    id: input.id,
    sequence: state.stages.length + 1,
    purpose: input.purpose,
    status: 'started',
    discoveredEvidenceIds: [],
    selectedEvidenceIds: [],
    examinedEvidenceIds: [],
    findingIds: [],
    researchQuestionIds: [],
    startedAt: input.now ?? new Date().toISOString(),
  };
  return {
    ...state,
    stages: [...state.stages, stage],
    status: 'running',
    completionRationale: undefined,
    updatedAt: input.now ?? new Date().toISOString(),
  };
}

export function prepareInvestigationForContinuation(
  state: InvestigationState,
  now = new Date().toISOString(),
  retryBlocked = false,
): InvestigationState {
  const stages = state.stages.map((stage) => stage.status === 'started'
    ? { ...stage, status: 'interrupted' as const, completedAt: now }
    : stage);
  const actions = state.actions.map((action) => {
    if (action.status !== 'executing' &&
        !(retryBlocked && action.status === 'blocked')) {
      return action;
    }
    return {
      ...action,
      status: 'pending' as const,
      outcome: 'Requeued for retry after a prior execution was interrupted or blocked.',
      updatedAt: now,
    };
  });
  return {
    ...state,
    stages,
    actions,
    status: actions.some((action) => action.status === 'pending')
      ? 'awaiting_additional_retrieval'
      : state.status,
    updatedAt: now,
  };
}

export function nextPendingInvestigationAction(
  state: InvestigationState,
): InvestigationAction | undefined {
  return state.actions.find((action) => action.status === 'pending');
}

export function completeInvestigationStage(
  state: InvestigationState,
  stageId: string,
  now = new Date().toISOString(),
): InvestigationState {
  return finishInvestigationStage(state, stageId, 'completed', now);
}

export function finishInvestigationStage(
  state: InvestigationState,
  stageId: string,
  status: 'completed' | 'interrupted' | 'failed',
  now = new Date().toISOString(),
): InvestigationState {
  const stageIndex = state.stages.findIndex((stage) => stage.id === stageId);
  if (stageIndex < 0) throw new Error(`Unknown investigation stage: ${stageId}`);
  const stages = [...state.stages];
  stages[stageIndex] = {
    ...stages[stageIndex]!,
    status,
    completedAt: now,
  };
  return { ...state, stages, updatedAt: now };
}

export function recordDiscoveredEvidence(
  state: InvestigationState,
  stageId: string,
  evidence: InvestigationEvidence[],
  now = new Date().toISOString(),
): InvestigationState {
  const stageIndex = state.stages.findIndex((stage) => stage.id === stageId);
  if (stageIndex < 0) throw new Error(`Unknown investigation stage: ${stageId}`);
  const existingById = new Map(state.evidence.map((item) => [item.id, item]));
  const addedIds: string[] = [];
  const stageEvidenceIds: string[] = [];
  for (const item of evidence) {
    const existing = existingById.get(item.id);
    if (existing) {
      if (existing.sourceIdentity !== item.sourceIdentity ||
          existing.content !== item.content) {
        throw new Error(`Evidence ID collision would discard distinct evidence: ${item.id}`);
      }
      stageEvidenceIds.push(item.id);
      continue;
    }
    existingById.set(item.id, item);
    addedIds.push(item.id);
    stageEvidenceIds.push(item.id);
  }
  const stages = [...state.stages];
  const stage = stages[stageIndex]!;
  stages[stageIndex] = {
    ...stage,
    discoveredEvidenceIds: appendUnique(stage.discoveredEvidenceIds, stageEvidenceIds),
  };
  return {
    ...state,
    evidence: [...existingById.values()],
    stages,
    status: addedIds.length > 0 ? 'in_progress' : state.status,
    updatedAt: now,
  };
}

export function recordInvestigationContradiction(
  state: InvestigationState,
  contradiction: InvestigationContradiction,
  now = new Date().toISOString(),
): InvestigationState {
  if (!state.stages.some((stage) => stage.id === contradiction.stageId)) {
    throw new Error(`Unknown investigation stage: ${contradiction.stageId}`);
  }
  const evidenceIds = new Set(state.evidence.map((item) => item.id));
  if (contradiction.evidenceIds.some((id) => !evidenceIds.has(id))) {
    throw new Error('Contradiction references undiscovered evidence.');
  }
  const existing = state.contradictions.find((item) => item.id === contradiction.id);
  const contradictions = existing
    ? state.contradictions.map((item) => item.id === contradiction.id ? contradiction : item)
    : [...state.contradictions, contradiction];
  return {
    ...state,
    contradictions,
    competingInterpretations: [...new Set([
      ...state.competingInterpretations,
      ...contradiction.claims,
    ])],
    unresolvedQuestions: contradiction.assessment === 'unresolved' ||
      contradiction.assessment === 'insufficient_evidence'
      ? [...new Set([
        ...state.unresolvedQuestions,
        ...contradiction.resolutionEvidenceNeeded,
      ])]
      : state.unresolvedQuestions,
    status: contradiction.assessment === 'unresolved' ||
      contradiction.assessment === 'insufficient_evidence'
      ? 'awaiting_additional_retrieval'
      : state.status,
    updatedAt: now,
  };
}

export function recordInvestigationSynthesis(
  state: InvestigationState,
  synthesis: InvestigationSynthesis,
  now = new Date().toISOString(),
): InvestigationState {
  if (!state.stages.some((stage) => stage.id === synthesis.stageId)) {
    throw new Error(`Unknown investigation stage: ${synthesis.stageId}`);
  }
  const evidenceIds = new Set(state.evidence.map((item) => item.id));
  if (synthesis.evidenceIds.some((id) => !evidenceIds.has(id))) {
    throw new Error('Synthesis references undiscovered evidence.');
  }
  if (synthesis.level !== 'section' &&
      synthesis.level !== 'evidence' &&
      (synthesis.parentIds.length === 0 ||
        synthesis.parentIds.every((parentId) =>
          !state.synthesis.some((item) => item.id === parentId)))) {
    throw new Error('Higher-level synthesis references unknown intermediate synthesis.');
  }
  const existing = state.synthesis.find((item) => item.id === synthesis.id);
  const hierarchy = existing
    ? state.synthesis.map((item) => item.id === synthesis.id ? synthesis : item)
    : [...state.synthesis, synthesis];
  return {
    ...state,
    synthesis: hierarchy,
    unresolvedQuestions: [
      ...new Set([
        ...state.unresolvedQuestions,
        ...synthesis.unresolvedQuestions,
      ]),
    ],
    updatedAt: now,
  };
}

export function buildHierarchicalSynthesis(
  state: InvestigationState,
  stageId: string,
  finalStatement: string,
  now = new Date().toISOString(),
): InvestigationState {
  if (!state.stages.some((stage) => stage.id === stageId)) {
    throw new Error(`Unknown investigation stage: ${stageId}`);
  }

  let result = state;
  const evidenceNodes = new Map<string, string>();
  for (const evidence of state.evidence) {
    const id = `SYN-E-${evidence.id}`;
    evidenceNodes.set(evidence.id, id);
    result = recordInvestigationSynthesis(result, {
      id,
      level: 'evidence',
      parentIds: [],
      evidenceIds: [evidence.id],
      sourceIdentities: [evidence.sourceIdentity],
      statement: evidence.content.slice(0, 500),
      limitations: evidence.limitations,
      unresolvedQuestions: [],
      stageId,
      createdAt: now,
    }, now);
  }

  const sourceFindingNodes: string[] = [];
  for (const finding of state.findings) {
    const id = `SYN-SF-${finding.id}`;
    sourceFindingNodes.push(id);
    result = recordInvestigationSynthesis(result, {
      id,
      level: 'source_finding',
      parentIds: finding.evidenceIds
        .map((evidenceId) => evidenceNodes.get(evidenceId))
        .filter((parentId): parentId is string => Boolean(parentId)),
      evidenceIds: finding.evidenceIds,
      sourceIdentities: finding.evidenceIds.map((evidenceId) =>
        state.evidence.find((evidence) => evidence.id === evidenceId)?.sourceIdentity
      ).filter((identity): identity is string => Boolean(identity)),
      statement: finding.statement,
      limitations: finding.confidence === 'low' || finding.confidence === 'disputed'
        ? [`finding_confidence:${finding.confidence}`]
        : [],
      unresolvedQuestions: finding.confidence === 'disputed'
        ? ['The finding is disputed and requires resolution evidence.']
        : [],
      stageId,
      createdAt: now,
    }, now);
  }

  const factualIds = sourceFindingNodes.filter((id) =>
    state.findings.find((finding) => `SYN-SF-${finding.id}` === id)?.interpretation === false,
  );
  const interpretationIds = sourceFindingNodes.filter((id) =>
    state.findings.find((finding) => `SYN-SF-${finding.id}` === id)?.interpretation === true,
  );
  const topicIds: string[] = [];
  if (factualIds.length > 0) {
    const id = `SYN-TOPIC-FACTUAL-${stageId}`;
    topicIds.push(id);
    result = recordInvestigationSynthesis(result, {
      id,
      level: 'topic',
      parentIds: factualIds,
      evidenceIds: [...new Set(factualIds.flatMap((findingId) =>
        state.findings.find((finding) => `SYN-SF-${finding.id}` === findingId)?.evidenceIds ?? [],
      ))],
      sourceIdentities: [...new Set(result.synthesis.find((item) => item.id === factualIds[0])?.sourceIdentities ?? [])],
      statement: 'Established factual findings for the investigation.',
      limitations: [],
      unresolvedQuestions: [],
      stageId,
      createdAt: now,
    }, now);
  }
  if (interpretationIds.length > 0) {
    const id = `SYN-TOPIC-INTERPRETIVE-${stageId}`;
    topicIds.push(id);
    result = recordInvestigationSynthesis(result, {
      id,
      level: 'topic',
      parentIds: interpretationIds,
      evidenceIds: [...new Set(interpretationIds.flatMap((findingId) =>
        state.findings.find((finding) => `SYN-SF-${finding.id}` === findingId)?.evidenceIds ?? [],
      ))],
      sourceIdentities: [...new Set(result.synthesis.find((item) => item.id === interpretationIds[0])?.sourceIdentities ?? [])],
      statement: 'Interpretive and theoretical findings for the investigation.',
      limitations: ['Interpretations are not equivalent to direct factual evidence.'],
      unresolvedQuestions: [],
      stageId,
      createdAt: now,
    }, now);
  }

  if (topicIds.length > 0) {
    const crossTopicId = `SYN-CROSS-TOPIC-${stageId}`;
    result = recordInvestigationSynthesis(result, {
      id: crossTopicId,
      level: 'cross_topic',
      parentIds: topicIds,
      evidenceIds: [...new Set(topicIds.flatMap((topicId) =>
        result.synthesis.find((item) => item.id === topicId)?.evidenceIds ?? [],
      ))],
      sourceIdentities: [...new Set(result.synthesis
        .filter((item) => topicIds.includes(item.id))
        .flatMap((item) => item.sourceIdentities))],
      statement: state.contradictions.length > 0
        ? 'Cross-topic assessment preserves agreements, disagreements, chronology, and unresolved interpretations.'
        : 'Cross-topic assessment identifies relationships and shared support across investigation topics.',
      limitations: state.contradictions.length > 0
        ? ['Some cross-topic relationships remain disputed or unresolved.']
        : [],
      unresolvedQuestions: state.contradictions.flatMap((contradiction) =>
        contradiction.assessment === 'unresolved' ||
        contradiction.assessment === 'insufficient_evidence'
          ? contradiction.resolutionEvidenceNeeded
          : [],
      ),
      stageId,
      createdAt: now,
    }, now);
  }

  const crossTopicIds = result.synthesis
    .filter((item) => item.level === 'cross_topic')
    .map((item) => item.id);
  const finalParentIds = crossTopicIds.length > 0
    ? crossTopicIds
    : topicIds.length > 0
      ? topicIds
      : [...evidenceNodes.values()];
  return recordInvestigationSynthesis(result, {
    id: `SYN-FINAL-${stageId}`,
    level: 'final',
    parentIds: finalParentIds,
    evidenceIds: [...new Set(result.synthesis.flatMap((item) =>
      item.level === 'evidence' ? item.evidenceIds : [],
    ))],
    sourceIdentities: [...new Set(result.synthesis.flatMap((item) =>
      item.level === 'evidence' ? item.sourceIdentities : [],
    ))],
    statement: finalStatement,
    limitations: [
      ...new Set([
        ...state.evidence.flatMap((item) => item.limitations),
        ...state.contradictions
          .filter((item) => item.assessment === 'unresolved' || item.assessment === 'insufficient_evidence')
          .map((item) => `Unresolved contradiction: ${item.rationale}`),
      ]),
    ],
    unresolvedQuestions: [
      ...new Set([
        ...state.unresolvedQuestions,
        ...state.contradictions.flatMap((contradiction) =>
          contradiction.resolutionEvidenceNeeded,
        ),
      ]),
    ],
    stageId,
    createdAt: now,
  }, now);
}

export function selectEvidenceForStage(
  evidence: EvidenceForStage[],
  characterCapacity: number,
): StageEvidenceSelection {
  if (!Number.isSafeInteger(characterCapacity) || characterCapacity < 0) {
    throw new RangeError('Evidence context capacity must be a non-negative integer.');
  }
  const selectedEvidenceIds: string[] = [];
  const deferredEvidenceIds: string[] = [];
  let usedCharacters = 0;
  for (const item of evidence) {
    const itemSize = item.content.length;
    if (usedCharacters + itemSize <= characterCapacity) {
      selectedEvidenceIds.push(item.id);
      usedCharacters += itemSize;
    } else {
      deferredEvidenceIds.push(item.id);
    }
  }
  return { selectedEvidenceIds, deferredEvidenceIds, usedCharacters };
}

export function classifyInvestigationContradiction(
  claims: string[],
  context: string,
  evidenceComplete: boolean,
): {
  kind: InvestigationContradiction['kind'];
  assessment: InvestigationContradiction['assessment'];
  rationale: string;
} {
  const text = [...claims, context].join(' ').toLowerCase();
  if (!evidenceComplete || claims.length < 2) {
    return {
      kind: 'insufficient_evidence',
      assessment: 'insufficient_evidence',
      rationale: 'The competing claims or supporting source context are insufficient for a reliable classification.',
    };
  }
  if (/\b(unverified|unsupported|invented|no (?:source|evidence)|without (?:source|evidence))\b/.test(text)) {
    return {
      kind: 'unsupported',
      assessment: 'insufficient_evidence',
      rationale: 'The claim is not established by the supplied evidence; the disagreement remains unresolved.',
    };
  }
  if (/\b(missing context|out of context|audience|circumstance|scope)\b/.test(text)) {
    return {
      kind: 'missing_context',
      assessment: 'open',
      rationale: 'The apparent contradiction may be resolved by audience, scope, or missing contextual information.',
    };
  }
  if (/\b(same meaning|complement(?:ary|s)|both|not mutually exclusive|consistent with)\b/.test(text)) {
    return {
      kind: 'complementary',
      assessment: 'apparent_reconciled',
      rationale: 'The language or claims may differ while supplying compatible and complementary evidence.',
    };
  }
  if (/\b(manuscript|textual variant|reading|codex|edition)\b/.test(text)) {
    return {
      kind: 'textual_reading',
      assessment: 'open',
      rationale: 'The disagreement appears to concern manuscript or textual readings; no source is presumed authoritative.',
    };
  }
  if (/\b(translate|translation|wording|renders|version)\b/.test(text)) {
    return {
      kind: 'translation',
      assessment: 'open',
      rationale: 'The disagreement may arise from translation choices rather than incompatible underlying claims.',
    };
  }
  if (/\b(theolog|interpretive|doctrine|denomination|tradition)\b/.test(text)) {
    return {
      kind: 'theological',
      assessment: 'open',
      rationale: 'The claims may reflect interpretive or theological frameworks rather than direct factual disagreement.',
    };
  }
  if (/\b(chronic|date|year|century|bce|bc|ce|ad|before|after)\b/.test(text)) {
    return {
      kind: 'chronology',
      assessment: 'open',
      rationale: 'The apparent conflict may involve differing chronological models or historical dating conventions.',
    };
  }
  if (/\b(history|historical account|chronicle|eyewitness|reconstruction)\b/.test(text)) {
    return {
      kind: 'historical_account',
      assessment: 'open',
      rationale: 'The disagreement concerns historical accounts or reconstruction rather than assumed source authority.',
    };
  }
  if (/\b(context|audience|genre|period|circumstance)\b/.test(text)) {
    return {
      kind: 'apparent',
      assessment: 'open',
      rationale: 'The claims may be contextually compatible despite different wording or scope.',
    };
  }
  return {
    kind: 'direct_factual',
    assessment: 'open',
    rationale: 'The supplied claims appear directly incompatible, but this remains a model assessment requiring independent verification.',
  };
}

export function formatInvestigationMemory(state: InvestigationState): string {
  const supersededFindingIds = new Set(
    state.findings.flatMap((finding) => finding.supersedesFindingIds),
  );
  const currentFindings = state.findings.filter(
    (finding) => !supersededFindingIds.has(finding.id),
  );
  const evidenceById = new Map(state.evidence.map((item) => [item.id, item]));
  return currentFindings.map((finding) => {
    const provenance = finding.evidenceIds.map((id) => {
      const evidence = evidenceById.get(id);
      return evidence
        ? `${id}: ${evidence.sourceName} (verification ${evidence.verification}; completeness ${evidence.completeness})`
        : id;
    }).join('; ');
    return `- ${finding.statement} [${finding.confidence}; ${finding.interpretation ? 'interpretation' : 'factual claim'}; prior evidence: ${provenance || 'none recorded'}]`;
  }).join('\n');
}

export function queueInvestigationAction(
  state: InvestigationState,
  stageId: string,
  draft: InvestigationActionDraft,
  now = new Date().toISOString(),
): { state: InvestigationState; action: InvestigationAction; inserted: boolean } {
  if (!state.stages.some((stage) => stage.id === stageId)) {
    throw new Error(`Unknown investigation stage: ${stageId}`);
  }
  const identity = [
    draft.objective,
    draft.question,
    draft.searchQuery,
    draft.requiredEvidenceCategory,
    ...draft.relatedFindingIds.slice().sort(),
  ].join('\u0000');
  const id = `RA-${createHash('sha256').update(identity).digest('hex').slice(0, 24)}`;
  const existing = state.actions.find((action) => action.id === id);
  if (existing) return { state, action: existing, inserted: false };
  const action: InvestigationAction = {
    ...draft,
    id,
    status: 'pending',
    introducedByStage: stageId,
    attemptedInStages: [],
    createdAt: now,
    updatedAt: now,
  };
  return {
    state: {
      ...state,
      actions: [...state.actions, action],
      status: 'awaiting_additional_retrieval',
      completionRationale: undefined,
      updatedAt: now,
    },
    action,
    inserted: true,
  };
}

export function updateInvestigationAction(
  state: InvestigationState,
  actionId: string,
  stageId: string,
  status: InvestigationActionStatus,
  outcome?: string,
  now = new Date().toISOString(),
): InvestigationState {
  const actionIndex = state.actions.findIndex((action) => action.id === actionId);
  if (actionIndex < 0) throw new Error(`Unknown investigation action: ${actionId}`);
  const actions = [...state.actions];
  const action = actions[actionIndex]!;
  actions[actionIndex] = {
    ...action,
    status,
    attemptedInStages: status === 'executing'
      ? appendUnique(action.attemptedInStages, [stageId])
      : action.attemptedInStages,
    ...(outcome === undefined ? {} : { outcome }),
    updatedAt: now,
  };
  const hasPendingAction = actions.some((item) =>
    item.status === 'pending' || item.status === 'executing',
  );
  return {
    ...state,
    actions,
    status: hasPendingAction
      ? 'awaiting_additional_retrieval'
      : status === 'blocked'
        ? 'partially_completed'
        : status === 'cancelled'
          ? 'interrupted'
          : 'in_progress',
    completionRationale: outcome,
    updatedAt: now,
  };
}

export function markEvidenceSelected(
  state: InvestigationState,
  stageId: string,
  evidenceIds: string[],
  now = new Date().toISOString(),
): InvestigationState {
  return updateStageEvidence(state, stageId, evidenceIds, 'selectedEvidenceIds', now);
}

export function markEvidenceExamined(
  state: InvestigationState,
  stageId: string,
  evidenceIds: string[],
  now = new Date().toISOString(),
): InvestigationState {
  const stage = state.stages.find((item) => item.id === stageId);
  if (!stage) throw new Error(`Unknown investigation stage: ${stageId}`);
  const selected = new Set(stage.selectedEvidenceIds);
  if (evidenceIds.some((id) => !selected.has(id))) {
    throw new Error('Evidence must be selected for a stage before it is marked examined.');
  }
  const updated = updateStageEvidence(state, stageId, evidenceIds, 'examinedEvidenceIds', now);
  const examined = new Set(evidenceIds);
  return {
    ...updated,
    evidence: updated.evidence.map((item) => examined.has(item.id)
      ? { ...item, examinedAtStages: appendUnique(item.examinedAtStages, [stageId]) }
      : item),
  };
}

export function recordInvestigationFindings(
  state: InvestigationState,
  stageId: string,
  findings: InvestigationFinding[],
  now = new Date().toISOString(),
): InvestigationState {
  const stageIndex = state.stages.findIndex((stage) => stage.id === stageId);
  if (stageIndex < 0) throw new Error(`Unknown investigation stage: ${stageId}`);
  const evidenceById = new Set(state.evidence.map((item) => item.id));
  const stage = state.stages[stageIndex]!;
  const examined = new Set(stage.examinedEvidenceIds);
  for (const finding of findings) {
    if (finding.stageId !== stageId) {
      throw new Error(`Finding ${finding.id} belongs to a different stage.`);
    }
    if (finding.evidenceIds.some((id) => !evidenceById.has(id))) {
      throw new Error(`Finding ${finding.id} references undiscovered evidence.`);
    }
    if (finding.evidenceIds.some((id) => !examined.has(id))) {
      throw new Error(`Finding ${finding.id} cites evidence not examined in this stage.`);
    }
  }
  const byId = new Map(state.findings.map((item) => [item.id, item]));
  for (const finding of findings) byId.set(finding.id, finding);
  const newFindingIds = findings.map((finding) => finding.id);
  const stages = [...state.stages];
  stages[stageIndex] = {
    ...stage,
    findingIds: appendUnique(stage.findingIds, newFindingIds),
  };
  const findingsById = [...byId.values()];
  const supportByEvidence = new Map<string, string[]>();
  for (const finding of findingsById) {
    for (const evidenceId of finding.evidenceIds) {
      supportByEvidence.set(
        evidenceId,
        appendUnique(supportByEvidence.get(evidenceId) ?? [], [finding.id]),
      );
    }
  }
  return {
    ...state,
    findings: findingsById,
    evidence: state.evidence.map((item) => ({
      ...item,
      supportingFindingIds: supportByEvidence.get(item.id) ?? item.supportingFindingIds,
    })),
    stages,
    updatedAt: now,
  };
}

export function assessInvestigationCompletion(
  state: InvestigationState,
  assessment: CompletionAssessment,
  now = new Date().toISOString(),
): InvestigationState {
  const outstandingActions = assessment.outstandingActions ?? state.actions;
  const activeActions = outstandingActions.filter((action) =>
    action.status === 'pending' || action.status === 'executing',
  );
  const blockedActions = outstandingActions.filter(
    (action) => action.status === 'blocked',
  );
  if (assessment.userClarificationRequired) {
    return withStatus(state, 'awaiting_user_clarification', 'A material ambiguity requires user clarification.', now);
  }
  if (assessment.technicalConstraint) {
    return withStatus(
      state,
      'partially_completed',
      `Further investigation was interrupted by a technical constraint: ${assessment.technicalConstraint}`,
      now,
    );
  }
  if (activeActions.length > 0) {
    return withStatus(
      state,
      'awaiting_additional_retrieval',
      `${activeActions.length} planned investigation action(s) remain outstanding.`,
      now,
    );
  }
  if (blockedActions.length > 0) {
    return withStatus(
      state,
      'partially_completed',
      `${blockedActions.length} investigation action(s) were blocked: ${blockedActions.map((action) => action.outcome ?? action.question).join('; ')}`,
      now,
    );
  }
  if (assessment.relevantQuestionsRemain.length > 0 || assessment.furtherResearchLikelyMaterial) {
    return withStatus(
      state,
      'awaiting_additional_retrieval',
      assessment.relevantQuestionsRemain.length > 0
        ? `Relevant questions remain unresolved: ${assessment.relevantQuestionsRemain.join('; ')}`
        : 'Further investigation is likely to materially improve the answer.',
      now,
    );
  }
  const complete = assessment.questionAddressed &&
    assessment.requiredDimensionsInvestigated &&
    assessment.significantEvidenceGaps.length === 0 &&
    assessment.competingInterpretationsConsidered &&
    assessment.materialClaimsSupported;
  if (complete) {
    return withStatus(state, 'completed', 'The question and required dimensions were addressed, material claims are supported, and no significant evidence gaps or relevant follow-up questions remain.', now);
  }
  const outstanding = [
    !assessment.questionAddressed ? 'the original question is not yet addressed' : '',
    !assessment.requiredDimensionsInvestigated ? 'required research dimensions remain' : '',
    ...assessment.significantEvidenceGaps,
    !assessment.competingInterpretationsConsidered ? 'competing interpretations have not been assessed' : '',
    !assessment.materialClaimsSupported ? 'material claims lack adequate support' : '',
  ].filter(Boolean);
  return withStatus(
    state,
    'awaiting_provider_continuation',
    `Completion criteria are not yet met: ${outstanding.join('; ')}.`,
    now,
  );
}

function updateStageEvidence(
  state: InvestigationState,
  stageId: string,
  evidenceIds: string[],
  field: 'selectedEvidenceIds' | 'examinedEvidenceIds',
  now: string,
): InvestigationState {
  const knownEvidence = new Set(state.evidence.map((item) => item.id));
  if (evidenceIds.some((id) => !knownEvidence.has(id))) {
    throw new Error('Investigation stage references undiscovered evidence.');
  }
  const stageIndex = state.stages.findIndex((item) => item.id === stageId);
  if (stageIndex < 0) throw new Error(`Unknown investigation stage: ${stageId}`);
  const stages = [...state.stages];
  const stage = stages[stageIndex]!;
  stages[stageIndex] = {
    ...stage,
    [field]: appendUnique(stage[field], evidenceIds),
  };
  return {
    ...state,
    evidence: state.evidence.map((item) => evidenceIds.includes(item.id)
      ? {
          ...item,
          ...(field === 'selectedEvidenceIds'
            ? { selectedAtStages: appendUnique(item.selectedAtStages, [stageId]) }
            : {}),
        }
      : item),
    stages,
    updatedAt: now,
  };
}

function withStatus(
  state: InvestigationState,
  status: InvestigationStatus,
  completionRationale: string,
  now: string,
): InvestigationState {
  return { ...state, status, completionRationale, updatedAt: now };
}

function appendUnique<T>(current: T[], additions: T[]): T[] {
  const values = new Set(current);
  for (const item of additions) values.add(item);
  return [...values];
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function isStringArray(value: unknown): value is string[] {
  return Array.isArray(value) && value.every((item) => typeof item === 'string');
}

function isMode(value: unknown): value is InvestigationState['mode'] {
  return value === 'ask' ||
    value === 'study' ||
    value === 'research' ||
    value === 'compare';
}

function isInvestigationStatus(value: unknown): value is InvestigationStatus {
  return value === 'pending' ||
    value === 'running' ||
    value === 'paused' ||
    value === 'in_progress' ||
    value === 'awaiting_additional_retrieval' ||
    value === 'awaiting_provider_continuation' ||
    value === 'awaiting_user_clarification' ||
    value === 'waiting_for_provider' ||
    value === 'waiting_for_retry' ||
    value === 'blocked' ||
    value === 'cancelled' ||
    value === 'completed' ||
    value === 'partially_completed' ||
    value === 'interrupted' ||
    value === 'failed';
}

function isInvestigationEvidence(value: unknown): value is InvestigationEvidence {
  return isRecord(value) &&
    typeof value.id === 'string' &&
    typeof value.sourceIdentity === 'string' &&
    typeof value.sourceName === 'string' &&
    typeof value.retrievalMethod === 'string' &&
    typeof value.verification === 'string' &&
    typeof value.completeness === 'string' &&
    typeof value.contentReference === 'string' &&
    typeof value.content === 'string' &&
    typeof value.discoveredAtStage === 'string' &&
    isStringArray(value.selectedAtStages) &&
    isStringArray(value.examinedAtStages) &&
    isStringArray(value.supportingFindingIds) &&
    isStringArray(value.limitations) &&
    (value.documentIdentity === undefined || typeof value.documentIdentity === 'string') &&
    (value.documentCompleteness === undefined ||
      ['complete_document', 'partial_document', 'section', 'abstract', 'search_snippet', 'inaccessible'].includes(String(value.documentCompleteness))) &&
    (value.sectionReferences === undefined || isStringArray(value.sectionReferences)) &&
    (value.retrievalCheckpoint === undefined || typeof value.retrievalCheckpoint === 'string');
}

function isInvestigationContradiction(value: unknown): value is InvestigationContradiction {
  if (!isRecord(value)) return false;
  return typeof value.id === 'string' &&
    ['direct_factual', 'historical_account', 'genuine', 'apparent', 'chronology', 'textual', 'textual_reading', 'interpretive', 'missing_context', 'unsupported', 'unresolved', 'theological', 'translation', 'complementary', 'terminological', 'insufficient_evidence'].includes(String(value.kind)) &&
    isStringArray(value.claims) &&
    isStringArray(value.evidenceIds) &&
    isStringArray(value.sourceIdentities) &&
    typeof value.context === 'string' &&
    ['open', 'apparent_reconciled', 'unresolved', 'insufficient_evidence'].includes(String(value.assessment)) &&
    typeof value.rationale === 'string' &&
    isStringArray(value.resolutionEvidenceNeeded) &&
    (value.chronology === undefined || typeof value.chronology === 'string') &&
    typeof value.independentSources === 'boolean' &&
    typeof value.stageId === 'string';
}

function isInvestigationSynthesis(value: unknown): value is InvestigationSynthesis {
  return isRecord(value) &&
    typeof value.id === 'string' &&
    ['evidence', 'source_finding', 'topic', 'cross_topic', 'final', 'section', 'group'].includes(String(value.level)) &&
    isStringArray(value.parentIds) &&
    isStringArray(value.evidenceIds) &&
    isStringArray(value.sourceIdentities) &&
    typeof value.statement === 'string' &&
    isStringArray(value.limitations) &&
    isStringArray(value.unresolvedQuestions) &&
    typeof value.stageId === 'string' &&
    typeof value.createdAt === 'string';
}

function isInvestigationFinding(value: unknown): value is InvestigationFinding {
  return isRecord(value) &&
    typeof value.id === 'string' &&
    typeof value.statement === 'string' &&
    isStringArray(value.evidenceIds) &&
    (value.confidence === 'high' ||
      value.confidence === 'moderate' ||
      value.confidence === 'low' ||
      value.confidence === 'disputed') &&
    typeof value.interpretation === 'boolean' &&
    typeof value.stageId === 'string' &&
    isStringArray(value.supersedesFindingIds);
}

function isInvestigationStage(value: unknown): value is InvestigationStage {
  return isRecord(value) &&
    typeof value.id === 'string' &&
    Number.isSafeInteger(value.sequence) &&
    typeof value.purpose === 'string' &&
    (value.status === 'started' ||
      value.status === 'completed' ||
      value.status === 'interrupted' ||
      value.status === 'failed') &&
    isStringArray(value.discoveredEvidenceIds) &&
    isStringArray(value.selectedEvidenceIds) &&
    isStringArray(value.examinedEvidenceIds) &&
    isStringArray(value.findingIds) &&
    isStringArray(value.researchQuestionIds) &&
    typeof value.startedAt === 'string' &&
    (value.completedAt === undefined || typeof value.completedAt === 'string');
}

function isInvestigationActionStatus(
  value: unknown,
): value is InvestigationActionStatus {
  return value === 'pending' ||
    value === 'executing' ||
    value === 'completed' ||
    value === 'blocked' ||
    value === 'cancelled';
}

function isInvestigationAction(value: unknown): value is InvestigationAction {
  return isRecord(value) &&
    typeof value.id === 'string' &&
    typeof value.objective === 'string' &&
    typeof value.question === 'string' &&
    typeof value.searchQuery === 'string' &&
    typeof value.entityOrPassage === 'string' &&
    typeof value.requiredEvidenceCategory === 'string' &&
    typeof value.rationale === 'string' &&
    isStringArray(value.relatedFindingIds) &&
    typeof value.expectedContribution === 'string' &&
    isInvestigationActionStatus(value.status) &&
    typeof value.introducedByStage === 'string' &&
    isStringArray(value.attemptedInStages) &&
    (value.outcome === undefined || typeof value.outcome === 'string') &&
    typeof value.createdAt === 'string' &&
    typeof value.updatedAt === 'string';
}
