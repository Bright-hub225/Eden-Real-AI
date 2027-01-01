import type {
  EdenBibleRetrievalStatus,
  EdenConversationState,
  EdenRequest,
  EdenRequestUnderstanding,
} from './request.js';

export type SemanticIntent =
  | 'definition'
  | 'direct_answer'
  | 'explanation'
  | 'passage_interpretation'
  | 'exegetical_analysis'
  | 'person'
  | 'event'
  | 'location'
  | 'doctrine'
  | 'passage_relationship'
  | 'comparison'
  | 'word_study'
  | 'historical'
  | 'follow_up'
  | 'comprehensive_investigation'
  | 'challenge_previous_answer'
  | 'clarification'
  | 'writing'
  | 'editing';

export type SemanticTaskPlan = {
  intent: SemanticIntent;
  secondaryIntents: SemanticIntent[];
  entities: string[];
  passageTargets: string[];
  subTasks: string[];
  depth: 'minimal' | 'standard' | 'deep';
  clarificationRequired: boolean;
  clarificationPrompt?: string;
  resolvedQuestion: string;
  resolvedTask: string;
  topicContinuity: 'continuing' | 'switched' | 'new';
  confidence: number;
  followUpTarget?: string;
  followUpCandidates: string[];
  correctionApplied: boolean;
  requiresModelAssistance: boolean;
  assistanceReason?: 'multi_part' | 'ambiguous_context' | 'complex_follow_up';
  semanticSource: 'deterministic' | 'model_assisted';
  assistanceStatus: 'not_requested' | 'planned' | 'fallback';
  evidenceRequirements: string[];
};

export type TheologicalReasoningPlan = {
  contractVersion: 1;
  applicable: boolean;
  questionType:
    | 'none'
    | 'interpretation'
    | 'doctrine'
    | 'comparison'
    | 'argument_evaluation'
    | 'canonical_theme'
    | 'application'
    | 'mixed';
  domains: string[];
  interpretiveChecks: string[];
  canonicalThemes: string[];
  namedPositions: string[];
  requestedPerspective?: string;
  comparisonRequested: boolean;
  argumentEvaluationRequired: boolean;
  requiresModelAssistance: boolean;
  distinctions: Array<
    | 'explicit_text'
    | 'reasonable_inference'
    | 'theological_interpretation'
    | 'doctrinal_conclusion'
    | 'application'
  >;
  evidence: {
    scriptureTextCount: number;
    verifiedScriptureTextCount: number;
    bibleRetrievalStatus: EdenBibleRetrievalStatus | 'not_reported';
    externalSourceCount: number;
    sourceLookupStatus: NonNullable<EdenRequest['sourceLookupStatus']> | 'not_reported';
  };
  modeGuidance: string[];
};

const PASSAGE_PATTERN =
  /\b(?:[1-3]\s*)?(?:genesis|exodus|leviticus|numbers|deuteronomy|joshua|judges|ruth|samuel|kings|chronicles|ezra|nehemiah|esther|job|psalms?|proverbs|ecclesiastes|isaiah|jeremiah|lamentations|ezekiel|daniel|hosea|joel|amos|obadiah|jonah|micah|nahum|habakkuk|zephaniah|haggai|zechariah|malachi|matthew|mark|luke|john|acts|romans|corinthians|galatians|ephesians|philippians|colossians|thessalonians|timothy|titus|philemon|hebrews|james|peter|jude|revelation)\b(?:\s+\d{1,3}(?::\d{1,3}(?:[-–]\d{1,3})?)?)?/gi;

export function createSemanticTaskPlan(
  request: EdenRequest,
  authoritative?: EdenRequestUnderstanding,
  conversationState?: EdenConversationState,
): SemanticTaskPlan {
  const requestInterpretation = authoritative ?? request.authoritativeInterpretation;
  const activeConversationState = conversationState ?? request.conversationState;
  const question = normalize(request.question);
  const correctionApplied = /\b(?:i meant|correction|to clarify|not\s+.+\s+but)\b/i.test(question);
  const passageTargets = extractPassageTargets(question, correctionApplied);
  const followUp = resolveFollowUpTarget(request, activeConversationState, passageTargets);
  const followUpTarget = followUp.target;
  const taskQuestion = correctionApplied
    ? question.replace(/,\s*(?:not|rather than)\b[\s\S]*$/i, '').trim()
    : question;
  const resolvedQuestion = followUpTarget
    ? resolveEllipticalQuestion(taskQuestion, followUpTarget)
    : taskQuestion;
  const resolvedLower = resolvedQuestion.toLowerCase();
  const hasExplicitCorrection =
    /\b(?:that is wrong|you are wrong|correct (?:that|your answer)|no,? (?:that|the)|challenge|contradiction)\b/i.test(resolvedLower);
  const hasClarification =
    /\b(?:what do you mean|i do not understand|clarify|ambiguous)\b/i.test(resolvedLower);
  const hasComprehensive =
    /\b(?:comprehensive|in-depth|literature review|thorough|systematic|investigate deeply)\b/i.test(resolvedLower);
  const hasWordStudy = request.mode === 'ask'
    ? /\b(?:strong(?:'s)?\s*(?:#?\s*[gh]\d+\b|number\b|identifier\b|concordance\b|reference\b|definition\b)|lemma|morphology|lexical|word study|original language)\b/i.test(resolvedLower) ||
      /\b(?:greek|hebrew|aramaic)\s+(?:word|meaning|term|lemma|language|lexicon|morphology)\b/i.test(resolvedLower) ||
      /\b(?:greek|hebrew|aramaic)\s+(?:expressions?|phrases?)\b.{0,80}\b(?:mean(?:ing)?|define|definition|lexical|grammar|grammatical|morphology|translation|usage|significance|analy[sz]e|interpret)\b|\b(?:mean(?:ing)?|define|definition|lexical|grammar|grammatical|morphology|translation|usage|significance|analy[sz]e|interpret)\b.{0,80}\b(?:greek|hebrew|aramaic)\s+(?:expressions?|phrases?)\b/i.test(resolvedLower) ||
      /\b(?:word|term|lemma)\b.{0,60}\b(?:greek|hebrew|aramaic)\b/i.test(resolvedLower)
    : /\b(?:strong'?s?|greek|hebrew|aramaic|lemma|morphology|lexical|word (?:meaning|study)|original language)\b/i.test(resolvedLower);
  const hasComparison =
    /\b(?:compare|contrast|difference between|similarities|versus|\bvs\.?\b|relationship between|relation between|connection between|how (?:are|do|does) .{1,100}\b(?:related|relate|connected)|(?:main|major|various|competing|different)\s+interpretations?|disagree(?:ment)? about|debate over)\b/i.test(resolvedLower);
  const hasInterpretation =
    /\b(?:interpret|meaning of|what does .* (?:passage|verse|chapter)|exeget(?:e|ical)|context)\b/i.test(resolvedLower);
  const hasDefinition =
    /\b(?:what (?:is|does) (?:the )?(?:biblical )?.+ mean|define|definition)\b/i.test(resolvedLower) &&
    !hasWordStudy;
  const hasHistorical =
    /\b(?:history|historical|chronology|archaeology|empire|kingdom|dynasty|when did|when was|who was|year|date)\b/i.test(resolvedLower);
  const hasLocation =
    /\b(?:where (?:is|was|did)|location|geography|map|route|border|city|territory)\b/i.test(resolvedLower);
  const hasPerson =
    /\b(?:who (?:is|was)|biography|life of|family of)\b/i.test(resolvedLower);
  const hasDoctrine =
    /\b(?:doctrine|theology|theological|faith|salvation|trinity|atonement|covenant|eschatology)\b/i.test(resolvedLower);
  const hasEditing =
    /\b(?:edit|proofread|rewrite|polish|revise|improve|grammar|spelling)\b/i.test(resolvedLower);
  const hasWriting =
    /\b(?:write|draft|compose|create|prepare|caption|post|article|essay)\b/i.test(resolvedLower);

  const secondaryIntents: SemanticIntent[] = [];
  if (followUpTarget) secondaryIntents.push('follow_up');
  if (hasComparison) secondaryIntents.push('comparison');
  if (hasHistorical) secondaryIntents.push('historical');
  if (passageTargets.length > 0) secondaryIntents.push('passage_interpretation');

  let intent: SemanticIntent;
  if (hasExplicitCorrection) intent = 'challenge_previous_answer';
  else if (hasClarification) intent = 'clarification';
  else if (hasComprehensive) intent = 'comprehensive_investigation';
  else if (hasEditing) intent = 'editing';
  else if (hasWriting) intent = 'writing';
  else if (hasWordStudy) intent = 'word_study';
  else if (hasComparison) intent = 'comparison';
  else if (hasInterpretation) intent = 'exegetical_analysis';
  else if (hasDefinition) intent = 'definition';
  else if (followUpTarget && !hasHistorical && !hasLocation && !hasPerson) intent = 'follow_up';
  else if (hasHistorical) intent = 'historical';
  else if (hasLocation) intent = 'location';
  else if (hasPerson) intent = 'person';
  else if (hasDoctrine) intent = 'doctrine';
  else if (passageTargets.length > 0) intent = 'passage_interpretation';
  else if (followUpTarget) intent = 'follow_up';
  else intent = 'direct_answer';

  const wordCount = resolvedQuestion.split(/\s+/).filter(Boolean).length;
  const explicitBrief =
    /\b(?:brief(?:ly)?|short answer|one sentence|one line|concise)\b/i.test(resolvedLower);
  const explicitDeep =
    /\b(?:in detail|deeply|comprehensive|thorough|exegetical|full analysis)\b/i.test(resolvedLower);
  const depth: SemanticTaskPlan['depth'] =
    explicitBrief ? 'minimal'
      : explicitDeep || wordCount >= 45 || intent === 'comprehensive_investigation'
        ? 'deep'
        : 'standard';

  const evidenceRequirements = inferEvidenceRequirements({
    request,
    intent,
    passageTargets,
  });
  const ambiguity =
    /\b(?:it|that|this|the first|the second|he|she|him|her|his|hers|they|them|their)\b/i.test(resolvedLower) &&
    !followUpTarget &&
    !passageTargets.length;
  const ambiguousPronoun = followUp.ambiguous &&
    /\b(?:he|she|him|her|his|hers|they|them|their)\b/i.test(question);
  const ambiguousAskFollowUp = request.mode === 'ask' &&
    hasAskFollowUpCue(question) &&
    followUp.ambiguous;
  const clarificationRequired =
    (intent === 'challenge_previous_answer' && !activeConversationState) ||
    ambiguity ||
    ambiguousPronoun ||
    ambiguousAskFollowUp ||
    Boolean(requestInterpretation?.clarificationRequired) ||
    Boolean(activeConversationState?.resolution?.clarificationRequired);
  const resolvedIntent: SemanticIntent = clarificationRequired
    ? 'clarification'
    : intent;
  const deterministicSubTasks = extractSubTasks(question);
  const subTasks = [...new Set([
    ...deterministicSubTasks,
    ...(!correctionApplied &&
      !clarificationRequired &&
      requestInterpretation?.semanticSource === 'model_assisted'
      ? requestInterpretation.subTasks ?? []
      : []),
  ])].slice(0, 12);
  const assistanceReason = deterministicSubTasks.length > 1
    ? 'multi_part'
    : ambiguousPronoun
      ? 'ambiguous_context'
      : followUpTarget && /\b(?:compare|contrast|whether|contradict|relationship)\b/i.test(question)
        ? 'complex_follow_up'
        : undefined;
  const requiresModelAssistance = Boolean(assistanceReason) &&
    !clarificationRequired;
  const confidence = clarificationRequired
    ? 0.45
    : requestInterpretation?.semanticSource === 'model_assisted'
      ? requestInterpretation.confidence
    : passageTargets.length > 0 || followUpTarget
      ? 0.9
      : requestInterpretation?.confidence ?? 0.75;

  return {
    intent: resolvedIntent,
    secondaryIntents: [...new Set(secondaryIntents)].slice(0, 12),
    entities: inferEntities(resolvedQuestion, followUpTarget),
    passageTargets,
    subTasks,
    depth,
    clarificationRequired,
    ...(clarificationRequired
      ? { clarificationPrompt: 'Which subject or previous point do you mean?' }
      : {}),
    resolvedQuestion,
    resolvedTask: correctionApplied ||
        followUp.topicSwitch ||
        clarificationRequired
      ? resolvedQuestion
      : requestInterpretation?.resolvedTask?.trim() || resolvedQuestion,
    topicContinuity: followUp.topicSwitch
      ? 'switched'
      : followUpTarget
        ? 'continuing'
        : 'new',
    confidence,
    ...(followUpTarget ? { followUpTarget } : {}),
    followUpCandidates: followUp.candidates,
    correctionApplied,
    requiresModelAssistance,
    ...(assistanceReason ? { assistanceReason } : {}),
    semanticSource: requestInterpretation?.semanticSource ?? 'deterministic',
    assistanceStatus: requestInterpretation?.semanticAssistanceStatus ?? 'not_requested',
    evidenceRequirements,
  };
}

export function createTheologicalReasoningPlan(
  request: EdenRequest,
  semantic: SemanticTaskPlan = createSemanticTaskPlan(
    request,
    request.authoritativeInterpretation,
    request.conversationState,
  ),
): TheologicalReasoningPlan {
  const question = `${semantic.resolvedQuestion}\n${request.question}`.toLowerCase();
  const scriptureContexts = (request.context ?? []).filter((item) =>
    item.sourceType === 'scripture' && item.content.trim().length > 0,
  );
  const hasExplicitTheologySignal =
    THEOLOGICAL_REQUEST_PATTERN.test(question) ||
    scriptureContexts.length > 0 ||
    semantic.passageTargets.length > 0 ||
    semantic.intent === 'doctrine' && request.mode === 'study' ||
    detectNamedPositions(question).length > 0;
  if (!hasExplicitTheologySignal) {
    return {
      contractVersion: 1,
      applicable: false,
      questionType: 'none',
      domains: [],
      interpretiveChecks: [],
      canonicalThemes: [],
      namedPositions: [],
      comparisonRequested: false,
      argumentEvaluationRequired: false,
      requiresModelAssistance: false,
      distinctions: [],
      evidence: {
        scriptureTextCount: 0,
        verifiedScriptureTextCount: 0,
        bibleRetrievalStatus: request.bibleRetrievalStatus ?? 'not_reported',
        externalSourceCount: request.externalSources?.length ?? 0,
        sourceLookupStatus: request.sourceLookupStatus ?? 'not_reported',
      },
      modeGuidance: [],
    };
  }

  const domains = THEOLOGICAL_DOMAINS
    .filter(([, pattern]) => pattern.test(question))
    .map(([domain]) => domain);
  const canonicalThemes = CANONICAL_THEMES
    .filter(([, pattern]) => pattern.test(question))
    .map(([theme]) => theme);
  const namedPositions = detectNamedPositions(question);
  const comparisonRequested = namedPositions.length > 1 ||
    /\b(?:compare|contrast|versus|vs\.?|different positions|competing interpretations?|disagree(?:ment|s)?)\b/i.test(question);
  const argumentEvaluationRequired =
    /\b(?:argument|claim|prove|proof[- ]text(?:ing)?|counterargument|fallacy|circular reasoning|out of context|false equivalence|unsupported doctrinal claim|contradict(?:ion|ory)?|does .{1,100} establish|is .{1,100} biblically supported)\b/i.test(question);
  const canonicalThemeRequested = canonicalThemes.length > 0 &&
    /\b(?:theme|throughout|trace|develop(?:ment)?|canonical|across scripture|across the bible|relationship between)\b/i.test(question);
  const applicationRequested =
    /\b(?:apply|application|today|for christians|should (?:we|i|a christian|christians)|contemporary|modern practice)\b/i.test(question);
  const interpretationRequested = semantic.passageTargets.length > 0 ||
    /\b(?:interpret|interpretation|meaning of|exeg(?:esis|etical)|context|genre|what does .{1,100} teach)\b/i.test(question);

  const interpretiveChecks = new Set<string>();
  if (semantic.passageTargets.length > 0 || interpretationRequested) {
    interpretiveChecks.add('immediate_literary_context');
    interpretiveChecks.add('identify_genre_before_applying_genre_specific_methods');
  }
  if (/\b(?:historical context|original audience|authorial purpose|historical setting|when .* written|to whom)\b/i.test(question)) {
    interpretiveChecks.add('historical_setting_author_audience');
  }
  if (semantic.intent === 'word_study' ||
      /\b(?:grammar|grammatical|syntax|translation difference|wording)\b/i.test(question)) {
    interpretiveChecks.add('grammatical_context_using_supplied_records');
  }
  if (canonicalThemeRequested ||
      /\b(?:cross[- ]references?|parallel passages?|canonical context|relationship between .* passages?)\b/i.test(question)) {
    interpretiveChecks.add('canonical_links_with_relationships_distinguished');
  }
  if (/\b(?:symbol|symbolic|figurative|metaphor|literal|vision|apocalyptic|poetry|poetic|parable|imagery)\b/i.test(question)) {
    interpretiveChecks.add('literal_and_figurative_language_in_context');
  }
  if (applicationRequested ||
      /\b(?:command|commanded|prescriptive|descriptive|should christians|apply this passage)\b/i.test(question)) {
    interpretiveChecks.add('descriptive_and_prescriptive_use');
    interpretiveChecks.add('original_situation_before_contemporary_application');
  }
  if (argumentEvaluationRequired) {
    interpretiveChecks.add('evaluate_claims_and_counterarguments_from_context');
  }

  const typeSignals = [
    interpretationRequested,
    domains.length > 0,
    comparisonRequested,
    argumentEvaluationRequired,
    canonicalThemeRequested,
    applicationRequested,
  ].filter(Boolean).length;
  const requestedPerspective = detectRequestedPerspective(question);
  const questionType: TheologicalReasoningPlan['questionType'] =
    typeSignals > 1 || domains.length > 1
      ? 'mixed'
      : comparisonRequested
        ? 'comparison'
        : argumentEvaluationRequired
          ? 'argument_evaluation'
          : canonicalThemeRequested
            ? 'canonical_theme'
            : applicationRequested
              ? 'application'
              : interpretationRequested
                ? 'interpretation'
                : 'doctrine';

  const modeGuidance: Record<EdenRequest['mode'], string[]> = {
    ask: [
      'Answer the actual question directly and conversationally; keep a simple theological question simple and do not impose headings or a denominational position.',
      'Explain only the material distinction or uncertainty needed for an accurate answer.',
    ],
    study: [
      'Develop the relevant textual and theological context at the requested depth; select only interpretive checks that materially affect this passage or doctrine.',
      'Explain relevant alternatives and implications without turning the plan into a fixed answer outline.',
    ],
    research: [
      'For a substantial theological investigation, identify significant positions, their textual arguments and assumptions, counterarguments, agreements, and unresolved disputes.',
      'Distinguish primary biblical evidence from secondary theological interpretation and describe source limitations honestly.',
    ],
    compare: [
      'Compare each requested position against its own stated arguments and evidence before evaluating similarities or differences.',
      'Represent disagreements fairly; do not manufacture consensus or imply that the available evidence settles a genuinely disputed question.',
    ],
  };

  return {
    contractVersion: 1,
    applicable: true,
    questionType,
    domains,
    interpretiveChecks: [...interpretiveChecks],
    canonicalThemes,
    namedPositions,
    ...(requestedPerspective
      ? { requestedPerspective }
      : {}),
    comparisonRequested,
    argumentEvaluationRequired,
    requiresModelAssistance: comparisonRequested && namedPositions.length > 1,
    distinctions: [
      'explicit_text',
      'reasonable_inference',
      'theological_interpretation',
      'doctrinal_conclusion',
      'application',
    ],
    evidence: {
      scriptureTextCount: scriptureContexts.length,
      verifiedScriptureTextCount: scriptureContexts.filter((item) =>
        item.verified === true,
      ).length,
      bibleRetrievalStatus: request.bibleRetrievalStatus ?? 'not_reported',
      externalSourceCount: request.externalSources?.length ?? 0,
      sourceLookupStatus: request.sourceLookupStatus ?? 'not_reported',
    },
    modeGuidance: modeGuidance[request.mode],
  };
}

export function buildTheologicalReasoningGuidance(
  plan: TheologicalReasoningPlan,
): string {
  if (!plan.applicable) return '';
  return [
    'Theological reasoning plan (internal coverage guidance, not answer headings or evidence):',
    `Question type: ${plan.questionType}.`,
    `Relevant domains: ${plan.domains.join(', ') || 'not specifically classified'}.`,
    `Interpretive checks selected for this request: ${plan.interpretiveChecks.join('; ') || 'none beyond the requested question'}.`,
    `Canonical themes identified: ${plan.canonicalThemes.join(', ') || 'none'}.`,
    `Named positions in the request: ${plan.namedPositions.join(', ') || 'none'}.`,
    `Requested perspective: ${plan.requestedPerspective ?? 'none specified'}.`,
    `Comparison requested: ${plan.comparisonRequested ? 'yes' : 'no'}.`,
    `Argument evaluation requested: ${plan.argumentEvaluationRequired ? 'yes' : 'no'}.`,
    `Evidence available: Scripture text supplied=${plan.evidence.scriptureTextCount}; locally marked verified=${plan.evidence.verifiedScriptureTextCount}; Bible retrieval=${plan.evidence.bibleRetrievalStatus}; external sources=${plan.evidence.externalSourceCount}; source lookup=${plan.evidence.sourceLookupStatus}.`,
    'Distinguish what the biblical text explicitly states, reasonable inference, theological interpretation, doctrinal conclusion, and application. Treat the plan as guidance only, not as evidence or proof.',
    ...plan.modeGuidance,
    'Represent each position in terms its informed proponents would recognize; do not caricature or manufacture consensus. Never invent biblical quotations or references, historical attributions, publications, or source support. Do not present an assumption or tradition-specific conclusion as an explicit biblical statement or universal consensus. State material uncertainty and evidence gaps. Do not expose private chain-of-thought; provide conclusions with concise, evidence-linked reasons.',
  ].join('\n');
}

export function extractPassageTargets(
  question: string,
  correctionApplied = /\b(?:i meant|correction|to clarify)\b/i.test(question),
): string[] {
  const matches = [...question.matchAll(PASSAGE_PATTERN)]
    .map((match) => normalize(match[0]))
    .filter(Boolean);
  if (!correctionApplied) return [...new Set(matches)].slice(0, 12);
  const correctionStart = question.search(/\b(?:i meant|correction|to clarify)\b/i);
  const correctedReferences = [...question.slice(correctionStart).matchAll(PASSAGE_PATTERN)]
    .map((match) => normalize(match[0]))
    .filter(Boolean);
  return [...new Set(correctedReferences.slice(0, 1))];
}

export function hasAskFollowUpCue(question: string): boolean {
  return /\b(?:it|that|this|its|they|them|their|he|she|him|her|his|those|these|continue|expand|elaborate|another example|the other one|another one|the first one|the second one|first verse|second verse|what about|how about|explain further|go deeper|give me (?:the )?(?:original language|greek|hebrew)|compare the two|what happened next|tell me more)\b/i.test(question) ||
    /\bhere\b/i.test(question);
}

function sameConversationTarget(left: string, right: string): boolean {
  const leftPassages = extractPassageTargets(left);
  const rightPassages = extractPassageTargets(right);
  if (leftPassages.length > 0 || rightPassages.length > 0) {
    return leftPassages.some((leftPassage) =>
      rightPassages.some((rightPassage) =>
        normalizeKey(leftPassage) === normalizeKey(rightPassage),
      ),
    );
  }
  return normalizeKey(left) === normalizeKey(right);
}

function isConsistentResolvedAskTarget(
  request: EdenRequest,
  conversationState: EdenConversationState,
  selectedEntity: string,
): boolean {
  const resolution = conversationState.resolution;
  if (!resolution || resolution.confidence.toLowerCase() !== 'high') {
    return false;
  }

  const candidates = resolution.candidates;
  if (
    candidates.length === 0 ||
    !candidates.some((candidate) =>
      sameConversationTarget(candidate, selectedEntity),
    )
  ) {
    return false;
  }

  const explicitOrdinalResolution =
    resolution.basis === 'ordinal_reference' &&
    /\b(?:first|second|third)\b/i.test(
      `${request.question} ${resolution.originalExpression}`,
    );
  if (candidates.length > 1 && !explicitOrdinalResolution) return false;

  const activeTargets = [
    conversationState.activeSubject,
    ...conversationState.activeEntities,
    ...conversationState.relatedSubjects,
  ].filter(Boolean);
  if (
    !activeTargets.some((target) =>
      sameConversationTarget(target, selectedEntity),
    )
  ) {
    return false;
  }

  const selectedPassages = extractPassageTargets(selectedEntity);
  if (selectedPassages.length > 0) {
    const latestUserMessage = (request.previousMessages ?? [])
      .filter((message) => message.role === 'user')
      .at(-1);
    const recentPassages = latestUserMessage
      ? extractPassageTargets(latestUserMessage.content)
      : [];
    const activePassages = conversationState.activePassages;
    const selectedMatches = (passages: string[]) =>
      passages.some((passage) =>
        sameConversationTarget(passage, selectedEntity),
      );
    if (
      recentPassages.length > 0 &&
      (!selectedMatches(recentPassages) ||
        recentPassages.length > 1 && !explicitOrdinalResolution)
    ) {
      return false;
    }
    if (
      activePassages.length > 0 &&
      !selectedMatches(activePassages)
    ) {
      return false;
    }
  }

  return true;
}

function resolveFollowUpTarget(
  request: EdenRequest,
  conversationState: EdenConversationState | undefined,
  passageTargets: string[],
): {
  target?: string;
  candidates: string[];
  ambiguous: boolean;
  topicSwitch: boolean;
} {
  const question = normalize(request.question);
  const currentEntities = inferEntities(question);
  const askFollowUpCue = request.mode === 'ask' &&
    hasAskFollowUpCue(question);
  const pronounFollowUp = askFollowUpCue ||
    /\b(?:it|that|this|its|they|them|their|he|she|him|her|his|those|these|conditions|meaning|continue|expand|elaborate|another example|the other one)\b/i.test(question) ||
    request.mode === 'ask' && /\bhere\b/i.test(question) ||
    /\b(?:what about|explain further|go deeper|give me (?:the )?(?:original language|greek|hebrew)|compare the two|what happened next)\b/i.test(question);
  const explicitTopicSwitch =
    /\b(?:new topic|switch(?:ing)? topics?|separately|different question|unrelated)\b/i.test(question) ||
    /\bnow\b/i.test(question) && (passageTargets.length > 0 || currentEntities.length > 0);
  const activeTargets = [
    ...(conversationState?.activeEntities ?? []),
    ...(conversationState?.relatedSubjects ?? []),
    ...(conversationState?.activeSubject ? [conversationState.activeSubject] : []),
  ].map(normalize).filter(Boolean);
  const currentTargetKeys = new Set([...passageTargets, ...currentEntities].map(normalizeKey));
  const namesNewTopic = currentTargetKeys.size > 0 &&
    !activeTargets.some((target) => currentTargetKeys.has(normalizeKey(target)));
  const hasPriorContext = (request.previousMessages ?? []).some((message) =>
    message.role === 'user',
  ) || Boolean(conversationState?.activeSubject.trim() &&
    conversationState.activeSubject.toLowerCase() !== 'unknown');
  const hasKnownActiveSubject = Boolean(conversationState?.activeSubject.trim() &&
    conversationState.activeSubject.toLowerCase() !== 'unknown');
  const standaloneNewTopic = hasPriorContext &&
    !pronounFollowUp &&
    currentTargetKeys.size === 0;
  const topicSwitch = explicitTopicSwitch ||
    namesNewTopic && !pronounFollowUp ||
    standaloneNewTopic;
  if (topicSwitch || passageTargets.length > 0) {
    return { candidates: [], ambiguous: false, topicSwitch };
  }

  if (
    askFollowUpCue &&
    conversationState?.resolution?.status === 'resolved' &&
    !conversationState.resolution.clarificationRequired &&
    conversationState.resolution.selectedEntity?.trim()
  ) {
    const target = conversationState.resolution.selectedEntity.trim();
    if (isConsistentResolvedAskTarget(request, conversationState, target)) {
      return { target, candidates: [target], ambiguous: false, topicSwitch: false };
    }
    return {
      candidates: [
        ...conversationState.resolution.candidates,
        ...conversationState.activePassages,
        ...extractPassageTargets(conversationState.activeSubject),
      ],
      ambiguous: true,
      topicSwitch: false,
    };
  }
  if (
    conversationState?.resolution?.clarificationRequired ||
    pronounFollowUp &&
      ['ambiguous', 'unresolved', 'partiallyResolved'].includes(
        conversationState?.resolution?.status ?? '',
      )
  ) {
    return {
      candidates: [...(conversationState?.resolution?.candidates ?? [])],
      ambiguous: true,
      topicSwitch: false,
    };
  }
  const activePassageCandidates = [...new Set(
    (conversationState?.activePassages ?? []).map(normalize).filter(Boolean),
  )];
  const latestUserMessage = (request.previousMessages ?? [])
    .filter((message) => message.role === 'user')
    .at(-1);
  const latestHistoryPassages = latestUserMessage
    ? extractPassageTargets(latestUserMessage.content)
    : [];
  if (
    askFollowUpCue &&
    /\b(?:the\s+)?(?:other|first|second|another)\s+one\b/i.test(question)
  ) {
    const candidates = [...new Set([
      ...activePassageCandidates,
      ...(conversationState?.resolution?.candidates ?? []).map(normalize),
    ].filter(Boolean))];
    return { candidates, ambiguous: true, topicSwitch: false };
  }
  if (askFollowUpCue && activePassageCandidates.length > 1) {
    return {
      candidates: activePassageCandidates,
      ambiguous: true,
      topicSwitch: false,
    };
  }
  if (askFollowUpCue && activePassageCandidates.length === 1) {
    const activeSubjectPassages = extractPassageTargets(
      conversationState?.activeSubject ?? '',
    );
    const conflictingHistoryPassages =
      latestHistoryPassages.length > 1 ||
      latestHistoryPassages.length === 1 &&
        normalizeKey(latestHistoryPassages[0]!) !==
          normalizeKey(activePassageCandidates[0]!);
    if (
      conflictingHistoryPassages ||
      activeSubjectPassages.length > 0 &&
        !activeSubjectPassages.includes(activePassageCandidates[0]!)
    ) {
      return {
        candidates: [
          ...activeSubjectPassages,
          ...latestHistoryPassages,
          ...activePassageCandidates,
        ],
        ambiguous: true,
        topicSwitch: false,
      };
    }
    const target = activePassageCandidates[0]!;
    return { target, candidates: [target], ambiguous: false, topicSwitch: false };
  }
  if (askFollowUpCue) {
    const contextPassages = (request.context ?? [])
      .filter((item) => item.sourceType.toLowerCase() === 'scripture')
      .flatMap((item) => [
        ...extractPassageTargets(item.label),
        ...extractPassageTargets(item.subject ?? ''),
      ]);
    const activeSubjectPassages = extractPassageTargets(
      conversationState?.activeSubject ?? '',
    );
    const referenceCandidates = [...new Set([
      ...contextPassages,
      ...latestHistoryPassages,
      ...activeSubjectPassages,
    ])];
    if (referenceCandidates.length > 1) {
      return {
        candidates: referenceCandidates,
        ambiguous: true,
        topicSwitch: false,
      };
    }
  }
  const people = [...new Set(activeTargets.flatMap((target) =>
    ['Abraham', 'Moses', 'David', 'Solomon', 'Jesus', 'Paul', 'Peter',
      'John', 'Mary', 'Elijah', 'Isaac', 'Jacob']
      .filter((person) => new RegExp(`\\b${person}\\b`, 'i').test(target)),
  ))];
  const usesPersonPronoun = /\b(?:he|she|him|her|his|hers|they|them|their)\b/i.test(question);
  if (usesPersonPronoun && people.length > 1) {
    return { candidates: people, ambiguous: true, topicSwitch: false };
  }
  if (usesPersonPronoun && people.length === 0 && conversationState) {
    return { candidates: [], ambiguous: true, topicSwitch: false };
  }
  if (/\b(?:compare|contrast)\s+(?:the\s+)?two\b/i.test(question) && people.length === 2) {
    return {
      target: people.join(' and '),
      candidates: people,
      ambiguous: false,
      topicSwitch: false,
    };
  }
  if (
    conversationState?.activeSubject?.trim() &&
    conversationState.activeSubject.toLowerCase() !== 'unknown' &&
    pronounFollowUp
  ) {
    return {
      target: conversationState.activeSubject.trim(),
      candidates: [conversationState.activeSubject.trim()],
      ambiguous: false,
      topicSwitch: false,
    };
  }
  const recentUsers = (request.previousMessages ?? [])
    .filter((message) => message.role === 'user')
    .map((message) => normalize(message.content))
    .filter(Boolean);
  const latest = recentUsers.at(-1);
  if (latest && pronounFollowUp) {
    const priorPassages = extractPassageTargets(latest);
    if (request.mode === 'ask' && priorPassages.length > 1) {
      return { candidates: priorPassages, ambiguous: true, topicSwitch: false };
    }
    const priorEntities = inferEntities(latest);
    if (usesPersonPronoun && priorEntities.length === 0) {
      return { candidates: [], ambiguous: true, topicSwitch: false };
    }
    if (usesPersonPronoun && priorEntities.length > 1) {
      return { candidates: priorEntities, ambiguous: true, topicSwitch: false };
    }
    const target =
      (request.mode === 'ask' ? priorPassages[0] : undefined) ??
      priorEntities[0] ??
      latest.slice(0, 240);
    return { target, candidates: [target], ambiguous: false, topicSwitch: false };
  }

  if (
    request.mode === 'ask' &&
    !latest &&
    !hasKnownActiveSubject &&
    pronounFollowUp &&
    /\b(?:this|that|here|above|same)\b/i.test(question)
  ) {
    const scriptureTargets = new Map<string, string>();
    for (const item of request.context ?? []) {
      if (item.sourceType.toLowerCase() !== 'scripture' || !item.content.trim()) {
        continue;
      }
      const references = [
        ...extractPassageTargets(item.label),
        ...extractPassageTargets(item.subject ?? ''),
        ...(item.evidence?.relatedPassages ?? [])
          .flatMap((reference) => extractPassageTargets(reference)),
      ];
      for (const reference of references) {
        scriptureTargets.set(normalizeKey(reference), reference);
      }
    }
    if (scriptureTargets.size === 1) {
      const target = [...scriptureTargets.values()][0]!;
      return { target, candidates: [target], ambiguous: false, topicSwitch: false };
    }
    if (scriptureTargets.size > 1) {
      const candidates = [...scriptureTargets.values()];
      return { candidates, ambiguous: true, topicSwitch: false };
    }
  }
  return { candidates: [], ambiguous: false, topicSwitch: false };
}

function resolveEllipticalQuestion(question: string, target: string): string {
  if (!/\b(?:it|that|this|its|they|them|their|he|she|him|her|his|those|these)\b/i.test(question)) {
    return `${target}\n\nFollow-up: ${question}`;
  }
  return question
    .replace(/\b(?:his|their|its)\b/gi, `${target}'s`)
    .replace(/\bher(?=\s+(?:relationship|family|mother|father|brother|sister|teaching|teachings|words|role|life|position|actions|work|story|birth|death)\b)/gi, `${target}'s`)
    .replace(/\b(?:him|her|them)\b/gi, target)
    .replace(/\bits\b/gi, `the ${target}`)
    .replace(/\bthis\b/gi, target)
    .replace(/\bthat\b/gi, target)
    .replace(/\bthey\b/gi, target)
    .replace(/\bhe\b/gi, target)
    .replace(/\bshe\b/gi, target)
    .replace(/\bthose\b/gi, target)
    .replace(/\bthese\b/gi, target)
    .replace(/\bit\b/gi, target);
}

function inferEntities(question: string, followUpTarget?: string): string[] {
  const entities = new Set<string>();
  if (followUpTarget) entities.add(followUpTarget);
  for (const match of question.matchAll(/\b(?:Abraham|Moses|David|Solomon|Jesus|Paul|Peter|John|Mary|Elijah|Isaac|Jacob|Nineveh|Jerusalem|Babylon(?:ian)?|Rome|Antioch)\b/gi)) {
    entities.add(/^babylonian$/i.test(match[0]) ? 'Babylon' : normalize(match[0]));
  }
  return [...entities].slice(0, 12);
}

function extractSubTasks(question: string): string[] {
  const taskPattern = /(?:identify|explain|discuss|compare|contrast|describe|analy[sz]e|trace|assess|evaluate|locate|summari[sz]e|give|show|determine|account for|examine)\b/i;
  const parts = question
    .replace(/[?!.]+$/g, '')
    .split(/,\s*(?=(?:and\s+)?(?:identify|explain|discuss|compare|contrast|describe|analy[sz]e|trace|assess|evaluate|locate|summari[sz]e|give|show|determine|account for|examine)\b)|\s+\band\s+(?=(?:identify|explain|discuss|compare|contrast|describe|analy[sz]e|trace|assess|evaluate|locate|summari[sz]e|give|show|determine|account for|examine)\b)/i)
    .map((part) => normalize(part))
    .filter((part) => taskPattern.test(part) || part.length > 0);
  return parts.length > 1 ? parts.slice(0, 12) : [];
}

function normalizeKey(value: string): string {
  return value.toLowerCase().replace(/[^a-z0-9]/g, '');
}

function inferEvidenceRequirements(input: {
  request: EdenRequest;
  intent: SemanticIntent;
  passageTargets: string[];
}): string[] {
  const requirements = new Set<string>();
  if (input.passageTargets.length > 0 || input.request.mode === 'study') {
    requirements.add('bible_context');
  }
  if (input.intent === 'word_study') requirements.add('original_language');
  if (input.intent === 'historical') requirements.add('historical_sources');
  if (input.intent === 'location') requirements.add('biblical_geography');
  if (input.intent === 'doctrine') requirements.add('theological_context');
  if (input.intent === 'comparison' || input.intent === 'passage_relationship') {
    requirements.add('comparative_evidence');
  }
  if (input.intent === 'comprehensive_investigation') {
    requirements.add('historical_sources');
    requirements.add('academic_sources');
  }
  if (input.request.previousMessages?.length) requirements.add('conversation_context');
  if (input.request.context?.length) requirements.add('user_supplied_text');
  return [...requirements];
}

function normalize(value: string): string {
  return value.replace(/\u0000/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 4000);
}

const THEOLOGICAL_REQUEST_PATTERN =
  /\b(?:theolog(?:y|ical|ian|ians)|doctrin(?:e|al)|biblical|scriptur(?:e|al)|bible|christians?|christ|jesus|holy spirit|trinity|image of god|imago dei|human nature|salvation|sin|atonement|covenant|eschatolog(?:y|ical)|resurrection|church|baptis(?:m|t)|communion|lord'?s supper|sacrament|gospel|angel(?:s|ology)?|satan|kingdom of god|justification|grace|faith and works|faith alone|catholic|orthodox|lutheran|baptist|pentecostal|reformed|arminian|calvinis(?:m|t)|dispensational(?:ism|ist)?)\b/i;

const THEOLOGICAL_DOMAINS: Array<[string, RegExp]> = [
  ['theology_proper', /\b(?:theology proper|trinity|divine attributes|nature of god|god's nature)\b/i],
  ['christology', /\b(?:christology|jesus|christ|messiah|incarnation|resurrection of jesus)\b/i],
  ['pneumatology', /\b(?:pneumatology|holy spirit|gifts of the spirit|work of the spirit)\b/i],
  ['bibliology', /\b(?:bibliology|biblical canon|canon of scripture|inspiration of scripture|authority of scripture)\b/i],
  ['anthropology', /\b(?:christian anthropology|image of god|human nature|body and soul|imago dei)\b/i],
  ['hamartiology', /\b(?:hamartiology|original sin|fall of humanity|nature of sin)\b/i],
  ['soteriology', /\b(?:soteriology|salvation|justification|justification by faith|faith alone|atonement|redemption|election|predestination|grace and works|faith and works)\b/i],
  ['ecclesiology', /\b(?:ecclesiology|church|baptism|communion|lord'?s supper|ordinance|sacrament)\b/i],
  ['eschatology', /\b(?:eschatology|second coming|return of christ|(?:a|pre|post)millennial(?:ism|ist)?|millennium|rapture|tribulation|end times|eschatological)\b/i],
  ['angelology', /\b(?:angelology|angels?|demons?|satan)\b/i],
  ['covenant_theology', /\b(?:covenant theology|covenant(?:s)?|new covenant|old covenant)\b/i],
  ['biblical_theology', /\b(?:biblical theology|biblical[- ]theological|canonical theme|canonical theology)\b/i],
  ['systematic_theology', /\b(?:systematic theology|systematic doctrine)\b/i],
  ['law_grace_faith_works', /\b(?:law.{0,30}grace|grace.{0,30}faith|faith.{0,30}works|works of the law)\b/i],
  ['kingdom_of_god', /\b(?:kingdom of god|kingdom of heaven|reign of god)\b/i],
  ['sacramental_theology', /\b(?:sacramental theology|sacraments?|ordinances?)\b/i],
];

const CANONICAL_THEMES: Array<[string, RegExp]> = [
  ['creation_and_new_creation', /\b(?:creation and new creation|new creation|new heavens and new earth)\b/i],
  ['covenant', /\bcovenant(?:s)?\b/i],
  ['kingdom', /\bkingdom of (?:god|heaven)\b/i],
  ['temple_and_presence', /\b(?:temple|divine presence|presence of god)\b/i],
  ['sacrifice_and_atonement', /\b(?:sacrifice|atonement|blood of christ)\b/i],
  ['priesthood', /\bpriesthood\b/i],
  ['exile_and_restoration', /\b(?:exile|restoration)\b/i],
  ['promise_and_fulfillment', /\b(?:promise and fulfillment|promise|fulfillment)\b/i],
  ['messiah', /\b(?:messiah|messianic)\b/i],
  ['resurrection', /\bresurrection\b/i],
  ['holy_spirit', /\bholy spirit\b/i],
  ['people_of_god', /\bpeople of god\b/i],
  ['judgment_and_salvation', /\b(?:judgment and salvation|judgement and salvation)\b/i],
];

const THEOLOGICAL_POSITION_PATTERNS: Array<[string, RegExp]> = [
  ['Reformed/Calvinist tradition', /\b(?:calvinis(?:m|t)|reformed(?: theology| tradition| view)?)\b/i],
  ['Arminian/Wesleyan tradition', /\b(?:arminian(?:ism)?|wesleyan(?:ism)?)\b/i],
  ['Covenant theology', /\bcovenant theology\b/i],
  ['Dispensationalism', /\bdispensational(?:ism|ist)?\b/i],
  ['Amillennialism', /\bamillennial(?:ism|ist)?\b/i],
  ['Premillennialism', /\bpremillennial(?:ism|ist)?\b/i],
  ['Postmillennialism', /\bpostmillennial(?:ism|ist)?\b/i],
  ['Continuationism', /\bcontinuationis(?:m|t)\b/i],
  ['Cessationism', /\bcessationis(?:m|t)\b/i],
  ['Infant baptism', /\b(?:infant baptism|paedobaptism)\b/i],
  ['Believer baptism', /\b(?:believer'?s baptism|credobaptism)\b/i],
  ['Catholic tradition', /\b(?:roman catholic|catholic (?:tradition|view|teaching|theology))\b/i],
  ['Eastern Orthodox tradition', /\b(?:eastern orthodox|orthodox (?:tradition|view|teaching|theology))\b/i],
  ['Lutheran tradition', /\blutheran(?:ism)?\b/i],
  ['Baptist tradition', /\bbaptist(?: tradition| view| theology)?\b/i],
  ['Pentecostal tradition', /\bpentecostal(?: tradition| view| theology)?\b/i],
  ['Protestant traditions', /\bprotestant(?: traditions?| views?)?\b/i],
];

const REQUESTED_PERSPECTIVES: Array<[string, RegExp]> = [
  ['Reformed/Calvinist', /\b(?:reformed|calvinist|calvinism)\b/i],
  ['Arminian/Wesleyan', /\b(?:arminian|wesleyan)\b/i],
  ['Catholic', /\b(?:roman catholic|catholic)\b/i],
  ['Eastern Orthodox', /\b(?:eastern orthodox|orthodox)\b/i],
  ['Lutheran', /\blutheran\b/i],
  ['Baptist', /\bbaptist\b/i],
  ['Pentecostal', /\bpentecostal\b/i],
  ['Dispensationalist', /\bdispensationalist\b/i],
  ['Covenant theology', /\bcovenant theology\b/i],
];

function detectNamedPositions(question: string): string[] {
  return THEOLOGICAL_POSITION_PATTERNS
    .filter(([, pattern]) => pattern.test(question))
    .map(([position]) => position);
}

function detectRequestedPerspective(question: string): string | undefined {
  const requestPattern =
    /\b(?:from|within|according to|on the basis of)\s+(?:a\s+)?(?<perspective>[\w-]+(?:\s+[\w-]+){0,2})\s+(?:perspective|tradition|view|teaching|theology)\b/i;
  const requested = question.match(requestPattern)?.groups?.perspective;
  if (!requested) return undefined;
  return REQUESTED_PERSPECTIVES.find(([, pattern]) =>
    pattern.test(requested),
  )?.[0];
}
