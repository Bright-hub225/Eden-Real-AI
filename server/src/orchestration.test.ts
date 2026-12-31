import { describe, expect, it } from 'vitest';
import {
  createWorkflowPlan,
  buildTaskPlanningMessages,
  ExecutionBudget,
  ProviderCallBudgetExceededError,
  parseTaskUnderstanding,
  planResearchFollowUp,
  planTaskUnderstanding,
  requiresAskSemanticPlanning,
  shouldUseExternalEvidence,
  studyRetrievalQuestion,
  isPassageSummaryRequest,
  createAuthoritativeRequestUnderstanding,
} from './orchestration.js';
import { parseEdenRequest } from './request.js';

const providerConfig = {
  apiKey: 'test-key',
  model: 'test-model',
  baseUrl: 'https://provider.example.test/v1',
};

describe('Eden workflow orchestration', () => {
  it('creates an authoritative request interpretation and preserves explicit constraints', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Explain Romans 8:28 in one sentence, without Bible references.',
      preliminaryInterpretation: {
        primaryIntent: 'passage_study',
        secondaryIntents: [],
        subject: 'Romans 8:28',
        resolvedEntities: ['Romans 8:28'],
        knowledgeDomains: ['biblical'],
        taskCategory: 'passage_study',
        explicitConstraints: ['one_sentence', 'no_bible_references'],
        responseFormat: 'one_sentence',
        requestedDepth: 'standard',
        passageTargets: ['Romans 8:28'],
        followUpStatus: 'none',
        requiredEvidence: ['bible_context'],
        ambiguities: [],
        confidence: 0.9,
        clarificationRequired: false,
        source: 'flutter_preliminary',
      },
    });
    const fallback = createWorkflowPlan(request);
    const interpretation = createAuthoritativeRequestUnderstanding(request, fallback);

    expect(interpretation.source).toBe('backend_authoritative');
    expect(interpretation.explicitConstraints).toContain('one_sentence');
    expect(interpretation.explicitConstraints).toContain('no_bible_references');
    expect(interpretation.responseFormat).toBe('one_sentence');
    expect(interpretation.passageTargets).toContain('Romans 8:28');
  });

  it('preserves explicit general linguistic intent and records missing context ambiguity', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'What does it mean?',
      preliminaryInterpretation: {
        primaryIntent: 'direct_answer',
        secondaryIntents: ['follow_up'],
        subject: 'unknown',
        resolvedEntities: [],
        knowledgeDomains: ['general'],
        taskCategory: 'direct_answer',
        explicitConstraints: [],
        responseFormat: 'natural',
        requestedDepth: 'standard',
        passageTargets: [],
        followUpStatus: 'explicit_follow_up',
        requiredEvidence: [],
        ambiguities: ['pronoun_or_reference_without_history'],
        confidence: 0.55,
        clarificationRequired: false,
        source: 'flutter_preliminary',
      },
    });
    const interpretation =
      createAuthoritativeRequestUnderstanding(request, createWorkflowPlan(request));

    expect(interpretation.ambiguities).toContain(
      'pronoun_or_reference_without_history',
    );
    expect(interpretation.followUpStatus).toBe('explicit_follow_up');
    expect(interpretation.clarificationRequired).toBe(false);
  });

  it('keeps direct requests efficient and routes lexical questions through Research', () => {
    const ask = createWorkflowPlan(parseEdenRequest({
      mode: 'ask',
      question: 'What is photosynthesis?',
    }));
    const lexicalResearch = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Explain Strong’s G26 in context.',
    }));

    expect(ask.requiresTaskPlanning).toBe(false);
    expect(lexicalResearch.requiresLexicalEvidence).toBe(true);
    expect(ask.stages).not.toEqual(lexicalResearch.stages);
  });

  it('escalates substantive doctrinal comparisons but not straightforward definitions', () => {
    for (const question of [
      'Compare justification by faith and works.',
      'How are faith and works related?',
      'How are faith and works connected?',
      'Explain the connection between grace and human responsibility.',
      'Compare the biblical arguments for faith and works.',
      'What are the main interpretations of predestination?',
      'Compare interpretations of predestination.',
      'Compare views on predestination.',
      'Why do Christians disagree about election?',
    ]) {
      const request = parseEdenRequest({ mode: 'ask', question });
      expect(requiresAskSemanticPlanning(request), question).toBe(true);
      expect(createWorkflowPlan(request).requiresTaskPlanning, question).toBe(true);
    }

    const simpleDefinition = parseEdenRequest({
      mode: 'ask',
      question: 'Explain grace.',
    });
    expect(requiresAskSemanticPlanning(simpleDefinition)).toBe(false);
    expect(createWorkflowPlan(simpleDefinition).requiresTaskPlanning).toBe(false);
    for (const question of ['Explain grace.', 'Define faith.', 'What does mercy mean?']) {
      const request = parseEdenRequest({ mode: 'ask', question });
      expect(requiresAskSemanticPlanning(request), question).toBe(false);
      expect(createWorkflowPlan(request).requiresTaskPlanning, question).toBe(false);
    }

    for (const mode of ['study', 'research'] as const) {
      const request = parseEdenRequest({
        mode,
        question: 'How are faith and works related?',
      });
      expect(requiresAskSemanticPlanning(request)).toBe(false);
      expect(createWorkflowPlan(request).requiresTaskPlanning).toBe(true);
    }
  });

  it('selects distinct runtime retrieval and completion decisions for the same topic', () => {
    const question = 'Explain the historical meaning of faith in the New Testament.';
    const plans = (['ask', 'study', 'research', 'compare'] as const).map((mode) =>
      createWorkflowPlan(parseEdenRequest({ mode, question })),
    );

    expect(plans.map((plan) => plan.retrievalStrategy)).toEqual([
      'direct',
      'contextual',
      'evidence_gathering',
      'evidence_gathering',
    ]);
    expect(plans[2]?.requiresTaskPlanning).toBe(true);
    expect(new Set(plans.map((plan) => plan.completionCriteria.join(','))).size).toBe(4);
  });

  it('does not force external search or lexical lookup for ordinary writing and passage summaries', () => {
    const writing = parseEdenRequest({
      mode: 'research',
      question: 'Correct the grammar in this paragraph.',
    });
    const passage = parseEdenRequest({
      mode: 'research',
      question: 'Summarize John 3:16-21.',
    });
    const researchWriting = parseEdenRequest({
      mode: 'research',
      question: 'Write a professional conference welcome speech.',
    });

    expect(createWorkflowPlan(writing).requiresLexicalEvidence).toBe(false);
    expect(createWorkflowPlan(passage).requiresLexicalEvidence).toBe(false);
    expect(isPassageSummaryRequest(passage.question)).toBe(true);
    expect(shouldUseExternalEvidence(
      createWorkflowPlan(researchWriting),
      researchWriting,
    )).toBe(false);
  });

  it('routes writing requests consistently across modes and retains search for evidence-backed writing', () => {
    const writingQuestion = 'Write a professional conference welcome speech.';
    const writingPlans = (['ask', 'study', 'research', 'compare'] as const).map((mode) => {
      const request = parseEdenRequest({ mode, question: writingQuestion });
      return { request, plan: createWorkflowPlan(request) };
    });

    expect(writingPlans.every(({ plan, request }) =>
      (plan.taskCategory === 'writing' || plan.taskCategory === 'editing') &&
      !plan.requiresLexicalEvidence &&
      !shouldUseExternalEvidence(plan, request))).toBe(true);

    const researchRequest = parseEdenRequest({
      mode: 'research',
      question: 'Write a research-backed historical documentary script with citations about the early church.',
    });
    const researchPlan = createWorkflowPlan(researchRequest);
    expect(researchPlan.taskCategory).toBe('writing');
    expect(shouldUseExternalEvidence(researchPlan, researchRequest)).toBe(true);
  });

  it('classifies writing deliverables without assigning irrelevant Research evidence', () => {
    const plan = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Write a Facebook post about my new bakery.',
    }));

    expect(plan).toMatchObject({
      taskCategory: 'writing',
      deliverable: 'social_post',
      source: 'heuristic',
    });
    expect(plan.requiredEvidence).not.toContain('historical_sources');
    expect(plan.requiredEvidence).not.toContain('academic_sources');
    expect(plan.requiredEvidence).not.toContain('bible_context');
  });

  it('classifies English improvement as editing rather than Research evidence work', () => {
    const plan = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Improve my English in this paragraph.',
    }));

    expect(plan.taskCategory).toBe('editing');
    expect(plan.requiredEvidence).not.toContain('historical_sources');
    expect(plan.requiredEvidence).not.toContain('academic_sources');
  });

  it('uses mode-specific guidance in planning instead of one shared plan contract', () => {
    const askRequest = parseEdenRequest({
      mode: 'ask',
      question: 'Provide a comprehensive explanation of a scientific topic and its practical implications.',
    });
    const studyRequest = parseEdenRequest({
      mode: 'study',
      question: 'Provide a comprehensive explanation of a scientific topic and its practical implications.',
    });
    const askPlan = createWorkflowPlan(askRequest);
    const studyPlan = createWorkflowPlan(studyRequest);

    expect(buildTaskPlanningMessages(askRequest, askPlan)[0]?.content).toContain(
      'ASK workflow: preserve conversational intent',
    );
    expect(buildTaskPlanningMessages(studyRequest, studyPlan)[0]?.content).toContain(
      'STUDY workflow: use the current request and conversation',
    );
    expect(studyPlan.requiresTaskPlanning).toBe(true);
    expect(studyPlan.completionCriteria).toContain(
      'avoid_irrelevant_sections_or_a_fixed_template',
    );
    expect(studyPlan.completionCriteria).not.toContain(
      'interpret_relevant_biblical_context',
    );
    expect(studyPlan.requiresTaskPlanning).toBe(true);
  });

  it('plans Study lexical and theological investigation evidence', () => {
    const lexical = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'What does the Greek word agape mean in John 21?',
      depth: 'deep',
    }));
    const historical = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question:
        'Explain the Babylonian exile and Jerusalem geography in chronological context.',
      depth: 'deep',
    }));

    expect(lexical.taskCategory).toBe('lexical_study');
    expect(lexical.requiredEvidence).toContain('original_language');
    expect(lexical.completionCriteria).toContain(
      'use_attested_original_language_records_or_state_limits',
    );
    expect(historical.requiredEvidence).toContain('historical_sources');
    expect(historical.requiredEvidence).toContain('biblical_geography');
    expect(historical.requiredEvidence).toContain('chronology');
  });

  it('plans deep Study requests while keeping concise and writing requests bounded', () => {
    const deepDepthPlan = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'Study John 3:16 in its context.',
      depth: 'deep',
    }));
    const conciseStudy = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'In one sentence, summarize John 3:16.',
      depth: 'standard',
    }));
    const studyWriting = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'Write a short poem about hope.',
      depth: 'deep',
    }));

    expect(deepDepthPlan.requiresTaskPlanning).toBe(true);
    expect(deepDepthPlan.completionCriteria).toContain('distinguish_text_from_inference');
    expect(conciseStudy.requiresTaskPlanning).toBe(false);
    expect(conciseStudy.requiresTaskPlanning).toBe(false);
    expect(studyWriting.requiresTaskPlanning).toBe(false);
  });

  it('keeps focused Study requests direct while planning interdisciplinary evidence', () => {
    const focused = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'Who was Moses?',
      depth: 'standard',
    }));
    const interdisciplinary = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question:
        'Investigate the Exodus through Egyptian history, geography, archaeology and theology.',
      depth: 'deep',
    }));

    expect(focused.complexity).toBe(2);
    expect(focused.requiresTaskPlanning).toBe(false);
    expect(focused.searchQueries).toEqual([]);
    expect(interdisciplinary.complexity).toBe(4);
    expect(interdisciplinary.requiresTaskPlanning).toBe(true);
    expect(interdisciplinary.requiredEvidence.length).toBeGreaterThan(1);
  });

  it('retrieves external evidence for complex Study but keeps Ask routing unchanged', () => {
    const studyRequest = parseEdenRequest({
      mode: 'study',
      question:
        'Compare the mechanisms and implications of two approaches to cellular respiration across biochemical pathways.',
      depth: 'standard',
    });
    const askRequest = parseEdenRequest({
      mode: 'ask',
      question:
        'Compare the mechanisms and implications of two approaches to cellular respiration across biochemical pathways.',
    });

    expect(shouldUseExternalEvidence(
      createWorkflowPlan(studyRequest),
      studyRequest,
    )).toBe(true);
    expect(shouldUseExternalEvidence(
      createWorkflowPlan(askRequest),
      askRequest,
    )).toBe(false);
  });

  it('resolves Study follow-ups for retrieval without carrying history into new topics', () => {
    const history = [
      { role: 'user' as const, content: 'Explain the Babylonian exile.' },
      { role: 'assistant' as const, content: 'Jerusalem was conquered and its people exiled.' },
    ];
    const followUp = parseEdenRequest({
      mode: 'study',
      question: 'What happened after that?',
      previousMessages: history,
    });
    const newTopic = parseEdenRequest({
      mode: 'study',
      question: 'Explain photosynthesis.',
      previousMessages: history,
    });

    expect(studyRetrievalQuestion(followUp)).toContain('Babylonian exile');
    expect(shouldUseExternalEvidence(
      createWorkflowPlan(followUp),
      followUp,
    )).toBe(true);
    expect(studyRetrievalQuestion(newTopic)).toBe('Explain photosynthesis.');
    expect(shouldUseExternalEvidence(
      createWorkflowPlan(newTopic),
      newTopic,
    )).toBe(false);
  });

  it('plans multi-dimensional Research evidence requirements', () => {
    const plan = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question:
        'Investigate Babylonian archaeology, Jerusalem geography and competing textual criticism chronologies.',
      depth: 'deep',
    }));

    expect(plan.requiredEvidence).toContain('archaeological_context');
    expect(plan.requiredEvidence).toContain('biblical_geography');
    expect(plan.requiredEvidence).toContain('chronology');
    expect(plan.requiredEvidence).toContain('academic_sources');
    expect(plan.completionCriteria).toContain(
      'distinguish_established_dates_models_and_uncertainty',
    );
  });

  it('plans complex Research without product-level action or search ceilings', () => {
    const plan = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Compare the historical development of baptism across the early church and medieval period.',
    }));

    expect(plan.complexity).toBe(3);
    expect(plan.requiresTaskPlanning).toBe(true);
    expect(plan.requiresGapAnalysis).toBe(true);
  });

  it('keeps deep Research planning and evidence-gap review for short questions', () => {
    const plan = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Research church history.',
    }));
    const planningMessages = buildTaskPlanningMessages(
      parseEdenRequest({
        mode: 'research',
        question: 'Research church history.',
      }),
      plan,
    );

    expect(plan.requiresTaskPlanning).toBe(true);
    expect(plan.requiresGapAnalysis).toBe(true);
    expect(plan.completionCriteria).toContain(
      'answer_the_question_at_a_depth_proportional_to_its_scope',
    );
    expect(planningMessages[0]?.content).toContain(
      'academic audience by default',
    );
    expect(planningMessages[0]?.content).toContain(
      'distinct useful searches for the relevant dimensions',
    );
  });

  it('honors an explicit deep Ask request while keeping a short direct Ask request efficient', () => {
    const direct = createWorkflowPlan(parseEdenRequest({
      mode: 'ask',
      question: 'What is gravity?',
    }));
    const detailed = createWorkflowPlan(parseEdenRequest({
      mode: 'ask',
      question: 'Compare the major explanations of gravity and their evidence.',
      depth: 'deep',
    }));

    expect(direct.requiresTaskPlanning).toBe(false);
    expect(detailed.requiresTaskPlanning).toBe(true);
  });

  it('plans evidence-sensitive Ask questions but keeps ordinary conversation efficient', () => {
    const historicalAsk = createWorkflowPlan(parseEdenRequest({
      mode: 'ask',
      question: 'What do historians say about Jesus?',
    }));
    const directAsk = createWorkflowPlan(parseEdenRequest({
      mode: 'ask',
      question: 'How are you today?',
    }));
    const historicalStudy = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'What do historians say about Jesus?',
    }));

    expect(historicalAsk.requiresTaskPlanning).toBe(true);
    expect(historicalAsk.requiresTaskPlanning).toBe(true);
    expect(directAsk.requiresTaskPlanning).toBe(false);
    expect(directAsk.requiresTaskPlanning).toBe(false);
    expect(historicalStudy.requiresTaskPlanning).toBe(true);
    expect(historicalStudy.requiresTaskPlanning).toBe(true);
  });

  it('does not increase Ask complexity solely because context or history is present', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Does that include suffering?',
      previousMessages: Array.from({ length: 10 }, (_, index) => ({
        role: index % 2 === 0 ? 'user' : 'assistant',
        content: `Conversation turn ${index + 1}.`,
      })),
      context: Array.from({ length: 8 }, (_, index) => ({
        sourceType: 'memory',
        label: `Memory ${index + 1}`,
        content: `Relevant prior study note ${index + 1}.`,
      })),
    });

    const plan = createWorkflowPlan(request);

    expect(plan.complexity).toBe(1);
    expect(plan.requiresTaskPlanning).toBe(false);
  });

  it('escalates general doctrinal comparisons in Ask without changing other modes', () => {
    for (const question of [
      'Compare justification by faith and works.',
      'Explain the relationship between faith and works in salvation.',
      'Compare different interpretations of predestination.',
      'How do Christians understand grace and human responsibility differently?',
    ]) {
      expect(createWorkflowPlan(parseEdenRequest({
        mode: 'ask',
        question,
      })).requiresTaskPlanning, question).toBe(true);
    }

    expect(createWorkflowPlan(parseEdenRequest({
      mode: 'ask',
      question: 'What is grace?',
    })).requiresTaskPlanning).toBe(false);
    const studyPlan = createWorkflowPlan(parseEdenRequest({
      mode: 'study',
      question: 'Study the Greek meaning of this word.',
    }));
    expect(studyPlan.requiresLexicalEvidence).toBe(true);
    expect(createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Compare justification by faith and works.',
    })).requiresTaskPlanning).toBe(true);
  });

  it('validates model planning fields and never reduces the heuristic complexity', () => {
    const fallback = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Investigate the historical development of Christian baptism across several periods.',
    }));
    const parsed = parseTaskUnderstanding(JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Compare development across periods',
      subject: 'Christian baptism',
      deliverable: 'research_report',
      audience: 'academic',
      style: 'academic',
      requiredEvidence: ['historical_sources', 'academic_sources'],
      requiresCurrentInformation: false,
      subQuestions: ['What changed over time?'],
      searchQueries: ['Christian baptism historical development'],
      confidence: 0.9,
      complexity: 1,
    }), fallback);

    expect(parsed).toMatchObject({
      taskCategory: 'historical_research',
      subject: 'Christian baptism',
      complexity: fallback.complexity,
      source: 'model',
    });
    expect(parseTaskUnderstanding('not json', fallback)).toBeUndefined();
    expect(parseTaskUnderstanding(JSON.stringify({
      taskCategory: 'unknown',
      objective: 'Investigate',
      subject: 'History',
      deliverable: 'answer',
      audience: 'general',
      style: 'neutral',
      requiredEvidence: ['historical_sources', 'not_a_valid_source'],
      requiresCurrentInformation: false,
      subQuestions: [],
      searchQueries: [],
      confidence: 0.9,
      complexity: 3,
    }), fallback)).toBeUndefined();
  });

  it('does not let model planning suppress deterministic current-information needs', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'What is the latest published inflation rate?',
    });
    const fallback = createWorkflowPlan(request);
    const parsed = parseTaskUnderstanding(JSON.stringify({
      taskCategory: 'general_knowledge',
      objective: 'Explain inflation',
      subject: 'Inflation rate',
      deliverable: 'answer',
      audience: 'general',
      style: 'neutral',
      requiredEvidence: ['current_sources'],
      requiresCurrentInformation: false,
      subQuestions: [],
      searchQueries: ['latest published inflation rate'],
      confidence: 0.9,
      complexity: 3,
    }), fallback);

    expect(fallback.requiresCurrentInformation).toBe(true);
    expect(parsed?.requiresCurrentInformation).toBe(true);
  });

  it('uses the one-call path without invoking the planner for direct tasks', async () => {
    const request = parseEdenRequest({ mode: 'ask', question: 'Define gravity.' });
    const plan = createWorkflowPlan(request);
    const result = await planTaskUnderstanding(
      request,
      plan,
      async () => {
        throw new Error('The planner should not run');
      },
      providerConfig,
      new AbortController().signal,
    );

    expect(result.status).toBe('skipped');
    expect(result.understanding.source).toBe('heuristic');
  });

  it('continues with an explicit fallback when the optional planning call fails', async () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Create a comprehensive comparison of the leading explanations and their evidence.',
      depth: 'deep',
    });
    const plan = createWorkflowPlan(request);
    const result = await planTaskUnderstanding(
      request,
      plan,
      async () => { throw new Error('private provider response'); },
      providerConfig,
      new AbortController().signal,
    );

    expect(result).toMatchObject({
      status: 'fallback',
      fallbackReason: 'provider_failure',
      understanding: { source: 'heuristic' },
    });
    expect(JSON.stringify(result)).not.toContain('private provider response');
  });

  it('falls back safely when the planner returns invalid output and enforces the call budget', async () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Provide a comprehensive analysis of the historical development of this doctrine and compare the major interpretations.',
    });
    const plan = createWorkflowPlan(request);
    const result = await planTaskUnderstanding(
      request,
      plan,
      async () => ({
        async *[Symbol.asyncIterator]() {
          yield { type: 'token', text: 'not valid json' } as const;
          yield { type: 'usage', inputTokens: 10, outputTokens: 4 } as const;
        },
      }),
      providerConfig,
      new AbortController().signal,
    );
    const budget = new ExecutionBudget(5);

    expect(result).toMatchObject({
      status: 'fallback',
      fallbackReason: 'invalid_output',
      usage: { inputTokens: 10, outputTokens: 4 },
    });
    budget.claimProviderCall('task_understanding');
    budget.claimProviderCall('answer_generation');
    budget.claimProviderCall('answer_review');
    budget.claimProviderCall('answer_correction');
    budget.claimProviderCall('answer_re_review');
    expect(budget.usage.providerCalls).toBe(5);
    expect(() => budget.claimProviderCall('answer_review'))
      .toThrow(ProviderCallBudgetExceededError);
    expect(budget.usage.providerCalls).toBe(5);
  });

  it('counts every provider attempt, including retries, against one request budget', () => {
    const budget = new ExecutionBudget(5);

    budget.claimProviderCall('answer_generation');
    budget.claimProviderCall('answer_generation');

    expect(budget.usage.providerCalls).toBe(2);
    expect(() => budget.claimProviderCall('answer_generation'))
      .toThrow(ProviderCallBudgetExceededError);
    expect(budget.usage.providerCalls).toBe(2);
  });

  it('enforces concurrent provider claims without exceeding the reserved budget', async () => {
    const budget = new ExecutionBudget(8);
    const attempts = await Promise.allSettled(
      Array.from({ length: 12 }, () =>
        Promise.resolve().then(() =>
          budget.claimProviderCall('investigation_action_planning'),
        ),
      ),
    );
    const admitted = attempts.filter((attempt) => attempt.status === 'fulfilled');

    expect(admitted).toHaveLength(4);
    expect(budget.usage.providerCalls).toBe(4);
    budget.claimProviderCall('answer_generation');
    budget.claimProviderCall('answer_review');
    budget.claimProviderCall('answer_correction');
    budget.claimProviderCall('answer_re_review');
    expect(budget.usage.providerCalls).toBe(8);
  });

  it('tracks retrieval operations without limiting meaningful searches or rounds', () => {
    const plan = createWorkflowPlan(parseEdenRequest({
      mode: 'research',
      question: 'Compare the historical development of baptism across the early church and medieval period.',
    }));
    const budget = new ExecutionBudget(20);

    budget.claimSearchRound(2);
    budget.claimSearchRound(1);
    budget.claimSearchRound(8);
    expect(budget.usage).toMatchObject({ searchRounds: 3, searchQueries: 11 });
  });

  it('accepts a structured next investigation action and falls back on malformed planning', async () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Compare the historical development of baptism across the early church and medieval period.',
    });
    const plan = createWorkflowPlan(request);
    const understanding = {
      ...plan,
      source: 'model' as const,
      subQuestions: ['What changed in early practice?', 'How did later practice develop?'],
    };
    const sources = [{
      id: 'S1',
      title: 'History source',
      url: 'https://example.org/history',
      excerpt: 'A bounded excerpt.',
    }];
    const result = await planResearchFollowUp(
      request,
      understanding,
      sources,
      async () => ({
        async *[Symbol.asyncIterator]() {
          yield {
            type: 'token',
            text: JSON.stringify({
              action: {
                objective: 'Check the later historical period.',
                question: 'How did baptism develop in the medieval period?',
                searchQuery: 'medieval baptism historical development',
                entityOrPassage: 'Medieval church practice',
                requiredEvidenceCategory: 'academic_sources',
                rationale: 'The current sources focus on earlier practice.',
                relatedFindingIds: [],
                expectedContribution: 'Compare the later period with the earlier evidence.',
              },
            }),
          } as const;
          yield { type: 'usage', inputTokens: 12, outputTokens: 5 } as const;
        },
      }),
      providerConfig,
      new AbortController().signal,
    );

    expect(result).toMatchObject({
      status: 'planned',
      action: {
        objective: 'Check the later historical period.',
        question: 'How did baptism develop in the medieval period?',
        searchQuery: 'medieval baptism historical development',
        requiredEvidenceCategory: 'academic_sources',
        relatedFindingIds: [],
      },
      usage: { inputTokens: 12, outputTokens: 5 },
    });
  });
});
