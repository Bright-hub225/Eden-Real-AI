import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  createGatewayServer,
  isLowRiskSimpleAsk,
  isLowRiskSimpleFollowUpAsk,
} from './index.js';
import type { GatewayConfig } from './config.js';
import { RuntimeModelConfiguration } from './model_config.js';
import {
  InvestigationRevisionConflictError,
  SupabasePersistenceError,
  type GatewayPersistence,
  type UsageRecord,
} from './persistence.js';
import {
  parseOpenAiStream,
  ProviderIncompleteResponseError,
  ProviderRequestError,
  type ProviderStreamEvent,
} from './provider.js';
import { EDEN_MODE_CONTRACTS, parseEdenRequest } from './request.js';
import { createWorkflowPlan } from './orchestration.js';
import {
  beginInvestigationStage,
  createInvestigation,
  markEvidenceExamined,
  markEvidenceSelected,
  recordDiscoveredEvidence,
  recordInvestigationFindings,
  type InvestigationEvidence,
  type InvestigationState,
} from './investigation.js';

const modes = Object.keys(EDEN_MODE_CONTRACTS) as Array<keyof typeof EDEN_MODE_CONTRACTS>;
const executionSteps: Record<(typeof modes)[number], string> = {
  ask: 'ask_response_path_selected',
  study: 'study_context_unavailable',
  research: 'research_sources_unavailable',
  compare: 'compare_subject_context_unavailable',
};

const config: GatewayConfig = {
  port: 0,
  supabaseUrl: 'https://supabase.example.test',
  supabaseServiceRoleKey: 'service-role-key',
  openRouterApiKey: 'provider-key',
  openRouterModels: {
    ask: 'google/gemini-2.5-flash-lite',
    study: 'openai/gpt-5-mini',
    research: 'deepseek/deepseek-v3.2',
    compare: 'openai/gpt-5-mini',
    review: 'openai/gpt-5-mini-review',
  },
  providerCallLimits: {
    ask: 8,
    study: 14,
    research: 20,
    compare: 6,
  },
  openRouterOutputTokenLimits: {
    planning: 1200,
    review: 3000,
    correction: 5000,
    answer: {
      ask: 4096,
      study: 8192,
      research: 8192,
      compare: 6144,
    },
  },
  edenAllowedOrigin: '*',
};

function verifiedScriptureContext(
  reference: string,
  content: string,
  subject?: string,
  translation = 'KJV',
) {
  const label = `${reference} (${translation})`;
  const source = 'local Bible database';
  return {
    sourceType: 'scripture',
    label,
    content,
    translation,
    verified: true,
    source,
    ...(subject ? { subject } : {}),
    evidence: {
      contractVersion: 1,
      id: `EV1-${reference.replace(/[^a-z0-9]/gi, '')}`,
      category: 'scripture',
      provenance: { sourceIdentity: source, sourceName: source },
      retrieval: { method: 'KJV Bible search', status: 'retrieved' },
      verification: 'locally_verified',
      completeness: 'full_record',
      relatedEntities: subject ? [subject] : [],
      relatedPassages: [reference],
      limitations: [],
      sourceSpecific: {
        translation,
        label,
        ...(subject ? { subject } : {}),
      },
      conflicts: [],
    },
  };
}

describe('Eden gateway mode streaming', () => {
  let server: ReturnType<typeof createGatewayServer> | undefined;

  it('streams a deterministic provisional Research answer while task planning is pending, then merges planned evidence before review', async () => {
    const clientFetch = globalThis.fetch.bind(globalThis);
    const requestedQueries: string[] = [];
    let planningResolved = false;
    let releasePlanning!: (stream: AsyncIterable<ProviderStreamEvent>) => void;
    const pendingPlanning = new Promise<AsyncIterable<ProviderStreamEvent>>(
      (resolve) => { releasePlanning = resolve; },
    );
    const correctionPrompts: string[] = [];
    const evidenceAwareGenerationPrompts: string[] = [];
    const retrievedExcerpt =
      'The excavation report places the sanctuary in the ancient city context.';
    const taskPlan = JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Investigate the Ark question using biblical and archaeological evidence',
      subject: 'Ark of the Covenant',
      deliverable: 'research_report',
      audience: 'general',
      style: 'neutral',
      requiredEvidence: ['bible_context', 'archaeological_context'],
      requiresCurrentInformation: false,
      subQuestions: ['What does the biblical record say?', 'What can archaeology establish?'],
      searchQueries: ['Ark of the Covenant archaeological evidence'],
      confidence: 0.9,
      complexity: 3,
    });
    const researchConfig: GatewayConfig = {
      ...config,
      tavilyApiKey: 'test-search-key',
      tavilyBaseUrl: 'https://search.example.test',
    };
    vi.stubGlobal('fetch', async (
      input: string | URL | Request,
      init?: RequestInit,
    ) => {
      const url = String(input);
      if (url.endsWith('/search')) {
        requestedQueries.push(
          (JSON.parse(String(init?.body)) as { query: string }).query,
        );
        return new Response(JSON.stringify({
          results: [{
            title: 'Archaeology report',
            url: 'https://archive.example.org/ark-context',
            content: retrievedExcerpt,
          }],
        }), { status: 200 });
      }
      if (url === 'https://archive.example.org/ark-context') {
        return new Response('', { status: 404 });
      }
      return clientFetch(input, init);
    });
    server = createGatewayServer(researchConfig, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => 'research-session-1',
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        const prompt = messages[0]?.content ?? '';
        if (prompt.includes('Classify the request and make a concise execution plan')) {
          return pendingPlanning;
        }
        if (isReviewCall(messages)) {
          return correctionNeededReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          correctionPrompts.push(messages[1]?.content ?? '');
          return providerEvents(
            'correction',
            'The retrieved archaeology report places the sanctuary in the ancient city context [S1].',
          );
        }
        if (prompt.includes('Identify the single best next material')) {
          return providerEvents('action-plan', '{"action":null}');
        }
        if (prompt.includes(retrievedExcerpt)) {
          evidenceAwareGenerationPrompts.push(prompt);
        }
        return providerEvents('answer', 'A preliminary answer pending evidence review.');
      },
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'research',
          question: 'Where is the Ark of the Covenant?',
        }),
      },
    );
    const reader = response.body!.getReader();
    const decoder = new TextDecoder();
    let buffered = '';
    const readEvent = async (): Promise<Record<string, unknown> | null> => {
      while (!buffered.includes('\n')) {
        const chunk = await reader.read();
        if (chunk.done) return null;
        buffered += decoder.decode(chunk.value, { stream: true });
      }
      const lineEnd = buffered.indexOf('\n');
      const line = buffered.slice(0, lineEnd);
      buffered = buffered.slice(lineEnd + 1);
      return JSON.parse(line) as Record<string, unknown>;
    };
    const events: Array<Record<string, unknown>> = [];
    let firstDraft: Record<string, unknown> | null = null;
    while (firstDraft === null) {
      const event = await readEvent();
      if (event === null) break;
      events.push(event);
      if (event.type === 'draft_token' &&
          String(event.text).trim().length > 0) {
        firstDraft = event;
      }
    }

    expect(response.status).toBe(200);
    expect(firstDraft).toMatchObject({
      type: 'draft_token',
      text: 'A preliminary answer pending evidence review.',
    });
    expect(planningResolved).toBe(false);
    planningResolved = true;
    releasePlanning(providerEvents('planning', taskPlan));

    while (true) {
      const event = await readEvent();
      if (event === null) break;
      events.push(event);
      if (event.type === 'completed' || event.type === 'error') break;
    }

    const finalAnswer = events
      .filter((event) => event.type === 'token')
      .map((event) => String(event.text))
      .join('');
    expect(requestedQueries.some((query) =>
      query.includes('Ark of the Covenant archaeological evidence'),
    )).toBe(true);
    expect(evidenceAwareGenerationPrompts).toHaveLength(1);
    expect(correctionPrompts).toHaveLength(1);
    expect(correctionPrompts[0]).toContain(retrievedExcerpt);
    expect(finalAnswer).toContain('The retrieved archaeology report');
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'answer_review_completed',
    }));
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('uses the deterministic Research fallback when task understanding fails', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (messages[0]?.content.includes('Classify the request and make a concise execution plan')) {
          throw new Error('task planning provider failed');
        }
        if (isReviewCall(messages)) return successfulReviewEvents();
        return providerEvents('answer', 'The preliminary Research answer is available.');
      },
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'research',
          question: 'Investigate the history of the Ark of the Covenant.',
        }),
      },
    );
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'task_planning_fallback',
    }));
    expect(events.some((event) =>
      event.type === 'draft_token' && String(event.text).includes('preliminary'),
    )).toBe(true);
    expect(events.filter((event) => event.type === 'token')
      .map((event) => event.text).join(''))
      .toContain('The preliminary Research answer is available.');
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('reports an independent-review HTTP 400 as unavailable, not successful', async () => {
    const usageRecords: UsageRecord[] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => { usageRecords.push(record); },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages, providerConfig) => {
        if (isReviewCall(messages)) {
          expect(providerConfig).not.toHaveProperty('reasoningEffort');
          throw new ProviderRequestError('AI provider returned 400', {
            baseUrl: 'https://openrouter.ai/api/v1',
            model: providerConfig.model,
            hasApiKey: true,
            status: 400,
            errorName: 'invalid_request_error',
            errorMessage: 'Unsupported reasoning_effort value.',
          });
        }
        if (messages[0]?.content.includes('Classify the request and make a concise execution plan')) {
          throw new Error('Use deterministic task planning.');
        }
        return providerEvents('answer', 'A useful but not independently reviewed answer.');
      },
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'research',
          question: 'Research the biblical and historical evidence for the Ark.',
        }),
      },
    );
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'answer_review_unavailable',
      data: expect.objectContaining({ status: 'unavailable' }),
    }));
    expect(events).not.toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'answer_review_completed',
      data: expect.objectContaining({ status: 'pass' }),
    }));
    expect(events.at(-1)).toEqual({ type: 'completed' });
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(usageRecords[0]?.providerCalls).toEqual(expect.arrayContaining([
      expect.objectContaining({
        stage: 'answer_review',
        status: 'failure',
      }),
    ]));
  });

  it('qualifies low-risk ordinary Ask requests for live review bypass', () => {
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question: 'What does patience mean?',
    }))).toBe(true);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question: 'Who was Abraham?',
    }))).toBe(true);

    for (const question of [
      'Explain John 3:16.',
      'What does Psalm 23 mean?',
      'Analyze the Greek word for love.',
      'Explain Strong G26.',
      'What archaeological evidence supports this?',
      'Compare this with an external source.',
      'What is the exact historical date?',
    ]) {
      expect(isLowRiskSimpleAsk(parseEdenRequest({
        mode: 'ask',
        question,
      })), question).toBe(false);
    }
  });

  it('keeps ordinary Bible and theological questions lightweight when context is available', () => {
    const scriptureContext = verifiedScriptureContext(
      'John 3:16',
      'For God so loved the world, that he gave his only begotten Son.',
    );
    const passageQuestion = parseEdenRequest({
      mode: 'ask',
      question: 'What does John 3:16 mean?',
      context: [scriptureContext],
      bibleRetrievalStatus: 'complete',
    });
    const suppliedVerseQuestion = parseEdenRequest({
      mode: 'ask',
      question: 'What does this verse mean?',
      context: [scriptureContext],
      bibleRetrievalStatus: 'complete',
    });
    const graceQuestion = parseEdenRequest({
      mode: 'ask',
      question: 'What is grace?',
    });
    const mercyAndGraceQuestion = parseEdenRequest({
      mode: 'ask',
      question: 'What is the difference between mercy and grace?',
    });
    const forgivenessQuestion = parseEdenRequest({
      mode: 'ask',
      question: 'What does the Bible say about forgiveness?',
      context: [verifiedScriptureContext(
        'Psalm 32:1',
        'Blessed is he whose transgression is forgiven, whose sin is covered.',
        'forgiveness',
      )],
      bibleRetrievalStatus: 'complete',
    });

    for (const request of [
      passageQuestion,
      suppliedVerseQuestion,
      graceQuestion,
      mercyAndGraceQuestion,
      forgivenessQuestion,
    ]) {
      expect(isLowRiskSimpleAsk(request, createWorkflowPlan(request))).toBe(true);
    }
  });

  it('requires complete, relevant, locally verifiable Scripture context before lightweight passage answers', () => {
    const question = 'What does John 3:16 mean?';
    const relevant = verifiedScriptureContext(
      'John 3:16',
      'For God so loved the world, that he gave his only begotten Son.',
    );
    const unrelated = verifiedScriptureContext(
      'Psalm 23:1',
      'The Lord is my shepherd; I shall not want.',
    );
    const truncated = verifiedScriptureContext(
      'John 3:16',
      'For God so loved the world ...',
    );
    truncated.evidence.completeness = 'truncated';

    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question,
      context: [relevant],
      bibleRetrievalStatus: 'complete',
    }))).toBe(true);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question,
      context: [unrelated],
      bibleRetrievalStatus: 'complete',
    }))).toBe(false);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question,
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16 (KJV)',
        content: relevant.content,
        translation: 'KJV',
        verified: true,
      }],
      bibleRetrievalStatus: 'complete',
    }))).toBe(false);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question,
      context: [truncated],
      bibleRetrievalStatus: 'complete',
    }))).toBe(false);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question,
      context: [
        relevant,
        {
          sourceType: 'research',
          label: 'Context selection warning',
          content: 'Unresolved omissions remain in the selected evidence.',
        },
      ],
      bibleRetrievalStatus: 'complete',
    }))).toBe(false);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question,
      context: [relevant],
      bibleRetrievalStatus: 'complete',
      translation: 'NIV',
    }))).toBe(false);
    for (const bibleRetrievalStatus of [
      'empty',
      'unavailable',
      'failed',
    ] as const) {
      expect(isLowRiskSimpleAsk(parseEdenRequest({
        mode: 'ask',
        question,
        context: [relevant],
        bibleRetrievalStatus,
      })), bibleRetrievalStatus).toBe(false);
    }

    const fullChapter = parseEdenRequest({
      mode: 'ask',
      question: 'Explain Psalm 23.',
      context: [verifiedScriptureContext(
        'Psalm 23',
        'The Lord is my shepherd; I shall not want. He maketh me to lie down in green pastures.',
      )],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleAsk(fullChapter, createWorkflowPlan(fullChapter))).toBe(false);

    const rangeQuestion = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16-17.',
      context: [
        verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
        verifiedScriptureContext('John 3:17', 'God sent his Son into the world.'),
      ],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleAsk(rangeQuestion, createWorkflowPlan(rangeQuestion))).toBe(true);

    const partialButCoveredRange = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16-17.',
      context: [
        verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
        verifiedScriptureContext('John 3:17', 'God sent his Son into the world.'),
      ],
      bibleRetrievalStatus: 'partial',
    });
    expect(isLowRiskSimpleAsk(
      partialButCoveredRange,
      createWorkflowPlan(partialButCoveredRange),
    )).toBe(true);

    const partialRangeWithRelevantOmission = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16-17.',
      context: [
        verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
        verifiedScriptureContext('John 3:17', 'God sent his Son into the world.'),
      ],
      bibleRetrievalStatus: 'partial',
      relevantScriptureContextIncomplete: true,
    });
    expect(isLowRiskSimpleAsk(
      partialRangeWithRelevantOmission,
      createWorkflowPlan(partialRangeWithRelevantOmission),
    )).toBe(false);

    const incompleteRange = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16-17.',
      context: [verifiedScriptureContext(
        'John 3:16',
        'For God so loved the world.',
      )],
      bibleRetrievalStatus: 'partial',
    });
    expect(isLowRiskSimpleAsk(
      incompleteRange,
      createWorkflowPlan(incompleteRange),
    )).toBe(false);
  });

  it('does not allow clarification-required follow-ups through the simple Ask predicate', () => {
    const ambiguous = parseEdenRequest({
      mode: 'ask',
      question: 'Does that include suffering?',
      previousMessages: [
        { role: 'user', content: 'Explain Romans 8:28.' },
      ],
      conversationState: {
        activeSubject: 'Romans 8:28',
        activeEntities: [],
        activePassages: ['Romans 8:28'],
        relatedSubjects: [],
        recentSubjects: [],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'continuing',
        resolution: {
          status: 'ambiguous',
          originalExpression: 'that',
          candidates: ['Romans 8:28', 'the preceding explanation'],
          basis: 'conflicting antecedents',
          confidence: 'low',
          clarificationRequired: true,
        },
      },
      context: [verifiedScriptureContext(
        'Romans 8:28',
        'And we know that all things work together for good to them that love God.',
      )],
      bibleRetrievalStatus: 'complete',
    });
    const plan = createWorkflowPlan(ambiguous);

    expect(isLowRiskSimpleAsk(ambiguous, plan)).toBe(false);
    expect(isLowRiskSimpleFollowUpAsk(ambiguous, plan)).toBe(false);

    const conflictingAntecedents = parseEdenRequest({
      mode: 'ask',
      question: 'What did he teach?',
      previousMessages: [
        { role: 'user', content: 'Compare Paul and Peter.' },
      ],
      context: [verifiedScriptureContext(
        'John 3:16',
        'For God so loved the world, that he gave his only begotten Son.',
      )],
    });
    expect(isLowRiskSimpleAsk(
      conflictingAntecedents,
      createWorkflowPlan(conflictingAntecedents),
    )).toBe(false);

    const ambiguousScriptureContext = parseEdenRequest({
      mode: 'ask',
      question: 'What does this mean?',
      context: [
        verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
        verifiedScriptureContext('Romans 8:28', 'All things work together for good.'),
      ],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleAsk(
      ambiguousScriptureContext,
      createWorkflowPlan(ambiguousScriptureContext),
    )).toBe(false);

    const unresolvedActiveSubject = parseEdenRequest({
      mode: 'ask',
      question: 'What does this verse mean?',
      context: [verifiedScriptureContext(
        'John 3:16',
        'For God so loved the world, that he gave his only begotten Son.',
      )],
      bibleRetrievalStatus: 'complete',
      conversationState: {
        activeSubject: 'unknown',
        activeEntities: [],
        activePassages: [],
        relatedSubjects: [],
        recentSubjects: [],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'new',
      },
    });
    expect(isLowRiskSimpleAsk(
      unresolvedActiveSubject,
      createWorkflowPlan(unresolvedActiveSubject),
    )).toBe(true);
  });

  it('blocks ambiguous follow-ups from both lightweight Ask predicates but keeps unique references eligible', () => {
    const competingConversationState = {
      activeSubject: 'John 3:16 and Romans 8:28',
      activeEntities: [],
      activePassages: ['John 3:16', 'Romans 8:28'],
      relatedSubjects: [],
      recentSubjects: [],
      openQuestions: [],
      relevantConstraints: [],
      establishedClaims: [],
      evidenceReferences: [],
      topicLifecycle: 'continuing',
    };
    const ambiguousRequests = [
      parseEdenRequest({
        mode: 'ask',
        question: 'What about the other one?',
        previousMessages: [
          { role: 'user', content: 'Compare John 3:16 and Romans 8:28.' },
        ],
        conversationState: competingConversationState,
        context: [
          verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
          verifiedScriptureContext('Romans 8:28', 'All things work together for good.'),
        ],
        bibleRetrievalStatus: 'complete',
      }),
      parseEdenRequest({
        mode: 'ask',
        question: 'What about that?',
      }),
      parseEdenRequest({
        mode: 'ask',
        question: 'What about that?',
        previousMessages: [
          { role: 'user', content: 'Compare John 3:16 and Romans 8:28.' },
        ],
        conversationState: competingConversationState,
        context: [
          verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
          verifiedScriptureContext('Romans 8:28', 'All things work together for good.'),
        ],
        bibleRetrievalStatus: 'complete',
      }),
      parseEdenRequest({
        mode: 'ask',
        question: 'What about that?',
        previousMessages: [
          { role: 'user', content: 'Compare John 3:16 and Romans 8:28.' },
        ],
        conversationState: {
          ...competingConversationState,
          activeSubject: 'Romans 8:28',
          activePassages: ['Romans 8:28'],
        },
        context: [
          verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
          verifiedScriptureContext('Romans 8:28', 'All things work together for good.'),
        ],
        bibleRetrievalStatus: 'complete',
      }),
    ];

    for (const request of ambiguousRequests) {
      const plan = createWorkflowPlan(request);
      expect(isLowRiskSimpleAsk(request, plan)).toBe(false);
      expect(isLowRiskSimpleFollowUpAsk(request, plan)).toBe(false);
    }

    const clearPassageFollowUp = parseEdenRequest({
      mode: 'ask',
      question: 'Does that include suffering?',
      previousMessages: [
        { role: 'user', content: 'Explain Romans 8:28.' },
      ],
      conversationState: {
        activeSubject: 'Romans 8:28',
        activeEntities: [],
        activePassages: ['Romans 8:28'],
        relatedSubjects: [],
        recentSubjects: [],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'continuing',
      },
      context: [verifiedScriptureContext(
        'Romans 8:28',
        'And we know that all things work together for good to them that love God.',
      )],
      bibleRetrievalStatus: 'complete',
    });
    const clearPlan = createWorkflowPlan(clearPassageFollowUp);
    expect(isLowRiskSimpleAsk(clearPassageFollowUp, clearPlan)).toBe(true);
    expect(isLowRiskSimpleFollowUpAsk(clearPassageFollowUp, clearPlan)).toBe(true);
    expect(isLowRiskSimpleAsk(parseEdenRequest({
      mode: 'ask',
      question: 'What does patience mean?',
    }))).toBe(true);
  });

  it('accepts consistent selected-entity resolutions and rejects conflicting supplied state', () => {
    const resolvedQuestion = 'Does that include suffering?';
    const verseContext = verifiedScriptureContext(
      'Romans 8:28',
      'And we know that all things work together for good to them that love God.',
    );
    const clearWithOlderPassage = parseEdenRequest({
      mode: 'ask',
      question: resolvedQuestion,
      previousMessages: [
        { role: 'user', content: 'Explain John 3:16.' },
        { role: 'assistant', content: 'It describes God’s love.' },
        { role: 'user', content: 'Explain Romans 8:28.' },
      ],
      conversationState: {
        activeSubject: 'Romans 8:28',
        activeEntities: [],
        activePassages: ['John 3:16', 'Romans 8:28'],
        relatedSubjects: [],
        recentSubjects: ['Romans 8:28', 'John 3:16'],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'continuing',
        resolution: {
          status: 'resolved',
          originalExpression: 'that',
          candidates: ['Romans 8:28'],
          selectedEntity: 'Romans 8:28',
          basis: 'active_subject',
          confidence: 'high',
          clarificationRequired: false,
        },
      },
      context: [verseContext],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleAsk(
      clearWithOlderPassage,
      createWorkflowPlan(clearWithOlderPassage),
    )).toBe(true);

    const conflictingResolution = parseEdenRequest({
      mode: 'ask',
      question: resolvedQuestion,
      previousMessages: [
        { role: 'user', content: 'Compare John 3:16 and Romans 8:28.' },
      ],
      conversationState: {
        activeSubject: 'Romans 8:28',
        activeEntities: [],
        activePassages: ['John 3:16', 'Romans 8:28'],
        relatedSubjects: [],
        recentSubjects: ['Romans 8:28', 'John 3:16'],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'continuing',
        resolution: {
          status: 'resolved',
          originalExpression: 'that',
          candidates: ['John 3:16', 'Romans 8:28'],
          selectedEntity: 'Romans 8:28',
          basis: 'active_subject',
          confidence: 'high',
          clarificationRequired: false,
        },
      },
      context: [verseContext],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleAsk(
      conflictingResolution,
      createWorkflowPlan(conflictingResolution),
    )).toBe(false);
    expect(isLowRiskSimpleFollowUpAsk(
      conflictingResolution,
      createWorkflowPlan(conflictingResolution),
    )).toBe(false);

    const explicitOrdinalResolution = parseEdenRequest({
      mode: 'ask',
      question: 'What about the second one?',
      previousMessages: [
        { role: 'user', content: 'Compare parousia and epiphaneia.' },
      ],
      conversationState: {
        activeSubject: 'epiphaneia',
        activeEntities: ['parousia', 'epiphaneia'],
        activePassages: [],
        relatedSubjects: ['parousia'],
        recentSubjects: ['epiphaneia', 'parousia'],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'continuing',
        resolution: {
          status: 'resolved',
          originalExpression: 'second word',
          candidates: ['parousia', 'epiphaneia'],
          selectedEntity: 'epiphaneia',
          basis: 'ordinal_reference',
          confidence: 'high',
          clarificationRequired: false,
        },
      },
    });
    expect(isLowRiskSimpleAsk(
      explicitOrdinalResolution,
      createWorkflowPlan(explicitOrdinalResolution),
    )).toBe(true);
  });

  it('escalates original-language, evidence-based, and complex comparative Ask requests', () => {
    const questions = [
      "Compare Paul's teaching on justification with James.",
      'Compare justification by faith and works.',
      'Explain the relationship between faith and works in salvation.',
      'How are faith and works connected?',
      'Compare the biblical arguments for faith and works.',
      'Compare different interpretations of predestination.',
      'Compare views on predestination.',
      'How do Christians understand grace and human responsibility differently?',
      'Examine the Greek meaning of this word in John 21.',
      "Compare different interpretations of Daniel's prophecy.",
      'Provide historical evidence for the background of this passage.',
      'Evaluate scholarly arguments for a disputed doctrine.',
      'What is the academic consensus?',
      'Analyze scholarly views on this passage.',
      'What do biblical scholars disagree about?',
      'Evaluate the scholarly arguments.',
      'What does historical research say about this claim?',
    ];

    for (const question of questions) {
      const request = parseEdenRequest({ mode: 'ask', question });
      const plan = createWorkflowPlan(request);
      expect(plan.requiresTaskPlanning, question).toBe(true);
      expect(isLowRiskSimpleAsk(request, plan), question).toBe(false);
    }
  });

  it('keeps Study and Research outside the lightweight Ask path', () => {
    const study = parseEdenRequest({
      mode: 'study',
      question: 'Explain Psalm 23.',
      context: [{
        sourceType: 'scripture',
        label: 'Psalm 23 (KJV)',
        content: 'The Lord is my shepherd; I shall not want.',
        translation: 'KJV',
      }],
    });
    const research = parseEdenRequest({
      mode: 'research',
      question: 'What does John 3:16 mean?',
    });

    expect(createWorkflowPlan(study).requiresTaskPlanning).toBe(true);
    expect(createWorkflowPlan(research).requiresTaskPlanning).toBe(true);
    expect(isLowRiskSimpleAsk(study)).toBe(false);
    expect(isLowRiskSimpleAsk(research)).toBe(false);
  });

  it('qualifies only resolved, low-risk conversational Ask follow-ups for local review', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'How does that work?',
      previousMessages: [
        { role: 'user', content: 'What causes rain?' },
        { role: 'assistant', content: 'Rain forms when water vapor cools and condenses.' },
      ],
    });

    expect(isLowRiskSimpleFollowUpAsk(
      request,
      createWorkflowPlan(request),
    )).toBe(true);

    const bibleFollowUp = parseEdenRequest({
      mode: 'ask',
      question: 'How does that work?',
      previousMessages: [
        { role: 'user', content: 'What does John 3:16 mean?' },
      ],
      context: [verifiedScriptureContext(
        'John 3:16',
        'For God so loved the world, that he gave his only begotten Son.',
      )],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleFollowUpAsk(
      bibleFollowUp,
      createWorkflowPlan(bibleFollowUp),
    )).toBe(true);

    const contextAndMemoryFollowUp = parseEdenRequest({
      mode: 'ask',
      question: 'Does that include suffering?',
      previousMessages: [
        { role: 'user', content: 'Explain Romans 8:28.' },
        { role: 'assistant', content: 'Paul speaks of God working in the lives of believers.' },
        { role: 'user', content: 'What does all things mean here?' },
        { role: 'assistant', content: 'It refers to the circumstances described in the passage.' },
      ],
      context: [
        {
          ...verifiedScriptureContext(
            'Romans 8:28',
            'And we know that all things work together for good to them that love God.',
          ),
        },
        {
          sourceType: 'memory',
          label: 'Long-term study note',
          content: 'The user has been studying suffering in Romans 8.',
        },
      ],
      bibleRetrievalStatus: 'complete',
    });
    expect(isLowRiskSimpleFollowUpAsk(
      contextAndMemoryFollowUp,
      createWorkflowPlan(contextAndMemoryFollowUp),
    )).toBe(true);

    const complexFollowUp = parseEdenRequest({
      mode: 'ask',
      question: "Compare different interpretations of Daniel's prophecy.",
      previousMessages: [
        { role: 'user', content: 'Explain Romans 8:28.' },
        { role: 'assistant', content: 'Paul speaks of God working in the lives of believers.' },
      ],
    });
    const complexFollowUpPlan = createWorkflowPlan(complexFollowUp);
    expect(complexFollowUpPlan.requiresTaskPlanning).toBe(true);
    expect(isLowRiskSimpleFollowUpAsk(
      complexFollowUp,
      complexFollowUpPlan,
    )).toBe(false);
  });

  afterEach(async () => {
    if (server) {
      await new Promise<void>((resolve, reject) => server?.close((error) => error ? reject(error) : resolve()));
      server = undefined;
    }
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('skips investigation persistence for an ordinary first-turn Ask', async () => {
    let researchSetupCalls = 0;
    let investigationLoadCalls = 0;
    let investigationSaveCalls = 0;
    let finalizationCalls = 0;
    let providerCalls = 0;
    const savedRoles: string[] = [];
    const persistence: GatewayPersistence = {
      ...createPersistence(),
      startResearch: async () => {
        researchSetupCalls++;
        return 'session-1';
      },
      loadInvestigation: async () => {
        investigationLoadCalls++;
        return null;
      },
      saveInvestigation: async (_userId, _sessionId, _state, _items, revision) => {
        investigationSaveCalls++;
        return revision + 1;
      },
      finalizeResearch: async (_userId, _sessionId, _state, _items, revision) => {
        finalizationCalls++;
        return revision + 1;
      },
      saveMessage: async (_userId, _conversationId, role) => {
        savedRoles.push(role);
        return `message-${savedRoles.length}`;
      },
    };
    server = createGatewayServer(config, {
      persistence,
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        providerCalls++;
        return isReviewCall(messages)
          ? successfulReviewEvents()
          : providerEvents(
            'answer',
            'The sky appears blue because shorter blue wavelengths scatter more strongly.',
          );
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Why does the sky appear blue?',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(providerCalls).toBe(1);
    expect(researchSetupCalls).toBe(0);
    expect(investigationLoadCalls).toBe(0);
    expect(investigationSaveCalls).toBe(0);
    expect(finalizationCalls).toBe(0);
    expect(savedRoles).toEqual(['user', 'assistant']);
    expect(events.some((event) =>
      event.type === 'research_step' &&
      event.step === 'investigation_checkpoint_saved',
    )).toBe(false);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('keeps environment OpenRouter model selection authoritative over database Nemotron settings', async () => {
    const modelConfiguration = new RuntimeModelConfiguration('legacy-model', {
      listModelConfigurations: async () => [{
        mode: 'ask',
        model: 'nvidia/nemotron-3.5-lightning-30b-a3b',
        enabled: true,
        version: 1,
        updated_at: null,
      }],
      getLatestModelConfigurationAudit: async () => null,
      getModelConfigurationHistory: async () => [],
      isAdministrator: async () => false,
      applyModelConfiguration: async () => {
        throw new Error('Unexpected model configuration update');
      },
    });
    await modelConfiguration.refresh();

    const providerModels: string[] = [];
    const usageRecords: UsageRecord[] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => { usageRecords.push(record); },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      modelConfiguration,
      provider: async (messages, providerConfig) => {
        providerModels.push(providerConfig.model);
        return isReviewCall(messages)
          ? successfulReviewEvents()
          : providerEvents(
            'answer',
            'The sky appears blue because shorter blue wavelengths scatter more strongly.',
          );
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Why does the sky appear blue?',
        incognito: true,
      }),
    });
    expect(response.status).toBe(200);
    expect((await response.text()).trim().endsWith('{"type":"completed"}')).toBe(true);
    await new Promise<void>((resolve) => setImmediate(resolve));

    expect(modelConfiguration.snapshot('ask').model).toContain('nvidia/nemotron-');
    expect(providerModels).toEqual([config.openRouterModels.ask]);
    expect(usageRecords[0]).toMatchObject({
      provider: 'openrouter',
      providerCalls: [{
        provider: 'openrouter',
        stage: 'answer_generation',
        model: config.openRouterModels.ask,
        status: 'completed',
      }],
    });
  });

  it('keeps generation on the environment model after an admin model is validated and saved', async () => {
    const adminModel = 'openai/gpt-5-mini-admin-check';
    const modelConfiguration = new RuntimeModelConfiguration(
      config.openRouterModels.ask,
      {
        listModelConfigurations: async () => [],
        getLatestModelConfigurationAudit: async () => null,
        getModelConfigurationHistory: async () => [],
        isAdministrator: async () => true,
        applyModelConfiguration: async (mode, _expectedVersion, change) => ({
          mode,
          model: change.model,
          enabled: change.enabled,
          version: 1,
          updated_at: null,
        }),
      },
      async () => undefined,
    );
    await modelConfiguration.update(
      'ask',
      0,
      { model: adminModel, enabled: true },
      'admin-1',
    );
    const providerModels: string[] = [];
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      modelConfiguration,
      provider: async (_messages, providerConfig) => {
        providerModels.push(providerConfig.model);
        return providerEvents('answer', 'The environment-selected model answered.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Why does the sky appear blue?',
        incognito: true,
      }),
    });

    expect(response.status).toBe(200);
    await response.text();
    expect(modelConfiguration.snapshot('ask').model).toBe(adminModel);
    expect(providerModels).toEqual([config.openRouterModels.ask]);
  });

  it('honors the database disabled flag as a kill switch without calling a provider', async () => {
    const modelConfiguration = new RuntimeModelConfiguration('legacy-model', {
      listModelConfigurations: async () => [{
        mode: 'ask',
        model: 'nvidia/nemotron-3.5-lightning-30b-a3b',
        enabled: false,
        version: 1,
        updated_at: null,
      }],
      getLatestModelConfigurationAudit: async () => null,
      getModelConfigurationHistory: async () => [],
      isAdministrator: async () => false,
      applyModelConfiguration: async () => {
        throw new Error('Unexpected model configuration update');
      },
    });
    await modelConfiguration.refresh();
    const provider = vi.fn(async () => providerEvents('answer', 'Must not be used.'));
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      modelConfiguration,
      provider,
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Why does the sky appear blue?',
        incognito: true,
      }),
    });

    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({
      errorCode: 'model_configuration',
      error: 'AI is disabled for this mode',
    });
    expect(provider).not.toHaveBeenCalled();
  });

  it('retains investigation setup when complete-status Scripture context is unrelated', async () => {
    let researchSetupCalls = 0;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => {
          researchSetupCalls++;
          return 'session-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', "John 3:16 concerns God's love and the giving of the Son."),
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'What does John 3:16 mean?',
          context: [verifiedScriptureContext(
            'Psalm 23:1',
            'The Lord is my shepherd; I shall not want.',
          )],
          bibleRetrievalStatus: 'complete',
        }),
      },
    );

    expect(response.status).toBe(200);
    expect(researchSetupCalls).toBe(1);
  });

  it('retains investigation setup when conversation history requires clarification', async () => {
    let researchSetupCalls = 0;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => {
          researchSetupCalls++;
          return 'session-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', 'Could you clarify which point you mean?'),
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'Does that include suffering?',
          previousMessages: [
            { role: 'user', content: 'Explain Romans 8:28.' },
          ],
          conversationState: {
            activeSubject: 'Romans 8:28',
            activeEntities: [],
            activePassages: ['Romans 8:28'],
            relatedSubjects: [],
            recentSubjects: [],
            openQuestions: [],
            relevantConstraints: [],
            establishedClaims: [],
            evidenceReferences: [],
            topicLifecycle: 'continuing',
            resolution: {
              status: 'ambiguous',
              originalExpression: 'that',
              candidates: ['Romans 8:28', 'the preceding explanation'],
              basis: 'conflicting antecedents',
              confidence: 'low',
              clarificationRequired: true,
            },
          },
          context: [verifiedScriptureContext(
            'Romans 8:28',
            'And we know that all things work together for good to them that love God.',
          )],
          bibleRetrievalStatus: 'complete',
        }),
      },
    );

    expect(response.status).toBe(200);
    expect(researchSetupCalls).toBe(1);
  });

  it('initializes investigation for an unresolved "other one" follow-up despite available Scripture context', async () => {
    let researchSetupCalls = 0;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => {
          researchSetupCalls++;
          return 'session-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', 'Please clarify which passage you mean.'),
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'What about the other one?',
          previousMessages: [
            { role: 'user', content: 'Compare John 3:16 and Romans 8:28.' },
          ],
          conversationState: {
            activeSubject: 'John 3:16 and Romans 8:28',
            activeEntities: [],
            activePassages: ['John 3:16', 'Romans 8:28'],
            relatedSubjects: [],
            recentSubjects: [],
            openQuestions: [],
            relevantConstraints: [],
            establishedClaims: [],
            evidenceReferences: [],
            topicLifecycle: 'continuing',
          },
          context: [
            verifiedScriptureContext('John 3:16', 'For God so loved the world.'),
            verifiedScriptureContext('Romans 8:28', 'All things work together for good.'),
          ],
          bibleRetrievalStatus: 'complete',
        }),
      },
    );

    expect(response.status).toBe(200);
    expect(researchSetupCalls).toBe(1);
  });

  it('retains investigation setup when structured Scripture omissions remain despite exact coverage', async () => {
    let researchSetupCalls = 0;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => {
          researchSetupCalls++;
          return 'session-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', 'John 3:16 describes God’s love.'),
    });

    await listen(server);
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'What does John 3:16 mean?',
          context: [verifiedScriptureContext(
            'John 3:16',
            'For God so loved the world, that he gave his only begotten Son.',
          )],
          bibleRetrievalStatus: 'partial',
          relevantScriptureContextIncomplete: true,
        }),
      },
    );

    expect(response.status).toBe(200);
    expect(researchSetupCalls).toBe(1);
  });

  it('returns an explicit 429 when the configured process-wide request cap is reached', async () => {
    let releaseGeneration: () => void = () => undefined;
    let markProviderStarted: () => void = () => undefined;
    const providerStarted = new Promise<void>((resolve) => {
      markProviderStarted = resolve;
    });
    const generationGate = new Promise<void>((resolve) => {
      releaseGeneration = resolve;
    });
    let providerCalls = 0;
    server = createGatewayServer({
      ...config,
      maxConcurrentRequests: 1,
    }, {
      persistence: createPersistence(),
      authenticate: async (authorization) => ({
        id: authorization?.endsWith('second') ? 'user-2' : 'user-1',
        claims: {},
      }),
      provider: async () => {
        providerCalls += 1;
        markProviderStarted();
        return (async function* (): AsyncIterable<ProviderStreamEvent> {
          await generationGate;
          yield { type: 'token', text: 'The answer is ready.' };
        })();
      },
    });

    await listen(server);
    const firstResponse = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer first',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'Why does the sky appear blue?',
        }),
      },
    );
    await providerStarted;
    const rejectedResponse = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer second',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'Why does the sky appear blue?',
        }),
      },
    );

    expect(rejectedResponse.status).toBe(429);
    expect(await rejectedResponse.json()).toMatchObject({
      error: 'Eden AI request limit reached. Please try again shortly.',
    });
    expect(providerCalls).toBe(1);

    releaseGeneration();
    const firstBody = await firstResponse.text();
    expect(firstBody).toContain('"type":"completed"');
  });

  it('keeps Bible history and memory while avoiding independent review for a simple follow-up', async () => {
    let researchSetupCalls = 0;
    let providerCalls = 0;
    let generationMessages: Array<{ role: string; content: string }> = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => {
          researchSetupCalls++;
          return 'session-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        providerCalls++;
        generationMessages = messages;
        return providerEvents(
          'answer',
          "Suffering can be among the circumstances Paul has in view, while the verse promises God's work toward good rather than calling suffering good in itself.",
        );
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        conversationId: 'conversation-1',
        question: 'Does that include suffering?',
        previousMessages: [
          { role: 'user', content: 'Explain Romans 8:28.' },
          { role: 'assistant', content: 'Paul speaks of God working in the lives of believers.' },
          { role: 'user', content: 'What does all things mean here?' },
          { role: 'assistant', content: 'It refers to the circumstances described in the passage.' },
        ],
        context: [
          {
            sourceType: 'scripture',
            label: 'Romans 8:28 (KJV)',
            content: 'And we know that all things work together for good to them that love God.',
            translation: 'KJV',
          },
          {
            sourceType: 'memory',
            label: 'Long-term study note',
            content: 'The user has been studying suffering in Romans 8.',
          },
        ],
        bibleRetrievalStatus: 'complete',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(providerCalls).toBe(1);
    expect(researchSetupCalls).toBe(0);
    expect(generationMessages.slice(-5)).toEqual([
      { role: 'user', content: 'Explain Romans 8:28.' },
      { role: 'assistant', content: 'Paul speaks of God working in the lives of believers.' },
      { role: 'user', content: 'What does all things mean here?' },
      { role: 'assistant', content: 'It refers to the circumstances described in the passage.' },
      { role: 'user', content: 'Does that include suffering?' },
    ]);
    expect(generationMessages[0]?.content).toContain('Supplied context:');
    expect(generationMessages[0]?.content).toContain('Romans 8:28 (KJV)');
    expect(generationMessages[0]?.content).toContain('Long-term study note');
    expect(events.some((event) => event.type === 'draft_token')).toBe(false);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('retains investigation, planning, and review for a complex Ask', async () => {
    let researchSetupCalls = 0;
    let investigationSaveCalls = 0;
    const providerStages: string[] = [];
    const taskPlan = JSON.stringify({
      taskCategory: 'comparative_analysis',
      objective: 'Compare the requested interpretations',
      subject: 'Forgiveness and personal responsibility',
      deliverable: 'comparison',
      audience: 'general',
      style: 'neutral',
      requiredEvidence: [],
      requiresCurrentInformation: false,
      subQuestions: ['How do the concepts relate to mercy?'],
      searchQueries: [],
      confidence: 0.9,
      complexity: 3,
    });
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => {
          researchSetupCalls++;
          return 'session-1';
        },
        saveInvestigation: async (_userId, _sessionId, _state, _items, revision) => {
          investigationSaveCalls++;
          return revision + 1;
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          providerStages.push('review');
          return successfulReviewEvents();
        }
        if (messages[0]?.content.includes('Classify the request and make a concise execution plan')) {
          providerStages.push('planning');
          return providerEvents('planning', taskPlan);
        }
        providerStages.push('generation');
        return providerEvents('answer', 'Forgiveness and responsibility can coexist with mercy.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'In detail, compare two interpretations of forgiveness and personal responsibility. Explain how they relate to mercy, identify an important tension, and give a concrete example.',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(researchSetupCalls).toBe(1);
    expect(investigationSaveCalls).toBeGreaterThan(0);
    expect(providerStages).toEqual(['planning', 'generation', 'review']);
    expect(events.some((event) =>
      event.type === 'research_step' && event.step === 'answer_review_completed',
    )).toBe(true);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('resumes the saved investigation objective instead of the continuation prompt', async () => {
    const investigationId = '123e4567-e89b-12d3-a456-426614174000';
    const originalQuestion = 'What does the historical record establish?';
    let storedState: InvestigationState = {
      ...createInvestigation({
        id: investigationId,
        originalQuestion,
        mode: 'ask',
      }),
      status: 'interrupted',
      completionRationale: 'The previous request was interrupted.',
    };
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => investigationId,
        loadInvestigation: async () => ({ state: storedState, revision: 3 }),
        saveInvestigation: async (_userId, _sessionId, state, _items, revision) => {
          storedState = state;
          return revision + 1;
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('ask', 'The saved investigation continued.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        conversationId: 'conversation-1',
        question: 'Continue the saved investigation.',
        resumeInvestigationId: investigationId,
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(storedState.originalQuestion).toBe(originalQuestion);
    expect(storedState.stages.at(-1)?.purpose).toContain(originalQuestion);
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'investigation_checkpoint_saved',
    }));
  });

  it('supplies persisted findings to a later provider stage without treating stored evidence as current context', async () => {
    const storedEvidence: InvestigationEvidence = {
      id: 'evidence-prior',
      sourceIdentity: 'https://archive.example.test/record-1',
      sourceName: 'Archive record 1',
      retrievalMethod: 'external_search',
      verification: 'retrieved',
      completeness: 'search_snippet',
      contentReference: 'evidence:evidence-prior',
      content: 'Full stored source excerpt must not be presented as current context.',
      discoveredAtStage: 'stage-prior',
      selectedAtStages: [],
      examinedAtStages: [],
      supportingFindingIds: [],
      limitations: ['search_snippet_only'],
    };
    let storedState = createInvestigation({
      id: 'session-1',
      originalQuestion: 'What did the historical record establish?',
      mode: 'research',
    });
    storedState = beginInvestigationStage(storedState, {
      id: 'stage-prior',
      purpose: 'Initial source assessment',
    });
    storedState = recordDiscoveredEvidence(
      storedState,
      'stage-prior',
      [storedEvidence],
    );
    storedState = markEvidenceSelected(storedState, 'stage-prior', [
      storedEvidence.id,
    ]);
    storedState = markEvidenceExamined(storedState, 'stage-prior', [
      storedEvidence.id,
    ]);
    storedState = recordInvestigationFindings(storedState, 'stage-prior', [{
      id: 'finding-prior',
      statement: 'The record supports a limited claim about the date.',
      evidenceIds: [storedEvidence.id],
      confidence: 'moderate',
      interpretation: false,
      stageId: 'stage-prior',
      supersedesFindingIds: [],
    }]);

    let generationPrompt = '';
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => 'session-1',
        loadInvestigation: async () => ({ state: storedState, revision: 4 }),
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) return successfulReviewEvents();
        if (messages[0]?.content.includes('Selected mode: ask')) {
          generationPrompt = messages[0].content;
        }
        return providerEvents('ask', 'The prior finding is a lead, not a new source.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        conversationId: 'conversation-1',
        question: 'Continue from the earlier historical finding.',
      }),
    });
    await response.text();

    expect(response.status).toBe(200);
    expect(generationPrompt).toContain('Persistent investigation memory');
    expect(generationPrompt).toContain(
      'The record supports a limited claim about the date.',
    );
    expect(generationPrompt).toContain(
      'evidence-prior: Archive record 1 (verification retrieved; completeness search_snippet)',
    );
    expect(generationPrompt).toContain('not source text');
    expect(generationPrompt).not.toContain(storedEvidence.content);
  });

  it('retrieves successive planned actions until the planner finds no further useful action', async () => {
    const realFetch = globalThis.fetch;
    const retrievalQueries: string[] = [];
    const persistedStates: Array<{
      actions: Array<{ status: string }>;
      evidence: InvestigationEvidence[];
      stages: Array<{ examinedEvidenceIds: string[] }>;
    }> = [];
    let actionPlanningCalls = 0;
    let finalPrompt = '';
    vi.stubGlobal('fetch', vi.fn(async (
      input: RequestInfo | URL,
      init?: RequestInit,
    ): Promise<Response> => {
      const url = input instanceof URL
        ? input.toString()
        : typeof input === 'string'
          ? input
          : input.url;
      if (!url.includes('/search')) return realFetch(input, init);
      const requestBody = JSON.parse(String(init?.body)) as { query: string };
      retrievalQueries.push(requestBody.query);
      const additional = requestBody.query.includes('Ephesus archaeological primary evidence');
      return new Response(JSON.stringify({
        results: [{
          title: additional ? 'Ephesus archaeological report' : 'Acts historical account',
          url: additional
            ? 'https://example.test/ephesus-archaeology'
            : 'https://example.test/acts-account',
          content: additional
            ? 'The excavation report describes the city setting and its public buildings.'
            : 'Acts describes Paul teaching in Ephesus during his visit.',
        }],
      }), { status: 200, headers: { 'content-type': 'application/json' } });
    }));

    server = createGatewayServer({
      ...config,
      tavilyApiKey: 'test-search-key',
    }, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => 'session-1',
        saveInvestigation: async (_userId, _sessionId, state, _items, revision) => {
          persistedStates.push({
            actions: state.actions.map((action) => ({ status: action.status })),
            evidence: state.evidence,
            stages: state.stages.map((stage) => ({
              examinedEvidenceIds: stage.examinedEvidenceIds,
            })),
          });
          return revision + 1;
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        const prompt = messages[0]?.content ?? '';
        if (isReviewCall(messages)) {
          return providerEvents('review', JSON.stringify({
            claims: [{
              text: 'The excavation report describes public buildings.',
              category: 'historical',
              sourceIds: ['S2'],
              evidenceQuotes: [{
                sourceId: 'S2',
                quote: 'The excavation report describes the city setting and its public buildings.',
              }],
              status: 'supported',
              explanation: 'The exact supplied excerpt supports this limited claim.',
            }],
            dimensions: [
              { name: 'intent_satisfaction', status: 'met', explanation: 'Addresses the question.' },
              { name: 'completeness', status: 'met', explanation: 'Covers the requested scope.' },
            ],
            deficiencies: [],
            correctiveAction: null,
            retryJustified: false,
            deliverComplete: true,
          }));
        }
        if (prompt.includes('Classify the request and make a concise execution plan')) {
          return providerEvents('task_plan', JSON.stringify({
            taskCategory: 'historical_research',
            objective: 'Establish the historical setting.',
            subject: 'Paul’s visit to Ephesus',
            deliverable: 'answer',
            audience: 'general',
            style: 'academic',
            requiredEvidence: ['historical_sources', 'archaeological_context', 'chronology'],
            requiresCurrentInformation: false,
            subQuestions: ['What does the biblical account establish?'],
            searchQueries: ['Paul visit Ephesus historical context'],
            confidence: 0.9,
            complexity: 3,
          }));
        }
        if (prompt.includes('Identify the single best next material')) {
          actionPlanningCalls += 1;
          if (actionPlanningCalls > 1) return providerEvents('next_action', '{"action":null}');
          return providerEvents('next_action', JSON.stringify({
            action: {
              objective: 'Investigate the city’s archaeological setting.',
              question: 'What archaeological evidence describes Ephesus in this period?',
              searchQuery: 'Ephesus archaeological primary evidence',
              entityOrPassage: 'Ephesus',
              requiredEvidenceCategory: 'archaeological primary evidence',
              rationale: 'The initial source only establishes the visit narrative.',
              relatedFindingIds: [],
              expectedContribution: 'Add material context while keeping the source limitations clear.',
            },
          }));
        }
        if (prompt.includes('Selected mode: research')) {
          finalPrompt = prompt;
        }
        return providerEvents('research', 'The setting requires both the narrative and material evidence.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'research',
        question: 'What can we establish about the historical setting of Paul’s visit to Ephesus?',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(actionPlanningCalls).toBe(2);
    expect(retrievalQueries.some((query) =>
      query.includes('Ephesus archaeological primary evidence'),
    )).toBe(true);
    expect(finalPrompt).toContain('Acts historical account');
    expect(finalPrompt).toContain('Ephesus archaeological report');
    expect(persistedStates.at(-1)?.actions).toEqual([{ status: 'completed' }]);
    expect(persistedStates.at(-1)?.evidence).toHaveLength(2);
    expect(persistedStates.at(-1)?.stages[0]?.examinedEvidenceIds).toContain(
      persistedStates.at(-1)?.evidence[1]?.id,
    );
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'research_action_completed',
    }));
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'research_action_planning_completed',
    }));
  });

  it.each(modes)('%s emits provider tokens through the common gateway pipeline', async (mode) => {
    const contract = EDEN_MODE_CONTRACTS[mode];
    const capturedMessages: Array<{ role: string; content: string }> = [];
    const researchSetupModes: string[] = [];
    const persistence: GatewayPersistence = {
      ...createPersistence(),
      startResearch: async (_userId, request) => {
        researchSetupModes.push(request.mode);
        return null;
      },
    };
    server = createGatewayServer(config, {
      persistence,
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) return successfulReviewEvents();
        if (messages[0]?.content.includes(`Selected mode: ${mode}`)) {
          capturedMessages.push(...messages);
        }
        return providerEvents(mode);
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode,
        ...(mode === 'research' ? { researchOption: 'compare' } : {}),
        question: `Test ${mode}`,
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    const eventTypes = events.map((event) => event.type);
    const firstTokenIndex = eventTypes.indexOf('token');
    const generationCompletedIndex = events.findIndex((event) => event.type === 'research_step' && event.step === 'generation_completed');
    const sourceEvent = events.find((event) => event.type === 'sources');
    const reviewCompletedIndex = events.findIndex((event) =>
      event.type === 'research_step' && event.step === 'answer_review_completed');
    const markerCheckIndex = events.findIndex((event) =>
      event.type === 'research_step' && String(event.step).startsWith('source_markers_'));
    expect(eventTypes[0]).toBe('started');
    expect(sourceEvent).toMatchObject({
      type: 'sources',
      status: mode === 'research' ? 'not_configured' : 'not_requested',
      sources: [],
    });
    expect(events).toContainEqual({
      type: 'research_step',
      step: executionSteps[mode],
    });
    expect(firstTokenIndex).toBeGreaterThanOrEqual(0);
    expect(firstTokenIndex).toBeGreaterThan(reviewCompletedIndex);
    expect(firstTokenIndex).toBeGreaterThan(markerCheckIndex);
    expect(firstTokenIndex).toBeLessThan(generationCompletedIndex);
    expect(eventTypes.at(-2)).toBe('research_step');
    expect(events.at(-1)).toEqual({ type: 'completed' });
    expect(researchSetupModes).toEqual(mode === 'ask' ? [] : [mode]);
    expect(capturedMessages).toHaveLength(2);
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'source_markers_not_used',
    });
    const draftTokenEvents = events.filter((event) => event.type === 'draft_token');
    const shouldStreamDraft = mode !== 'ask';
    expect(draftTokenEvents.length > 0).toBe(shouldStreamDraft);
    if (shouldStreamDraft) {
      expect(draftTokenEvents.map((event) => event.text).join(''))
        .toBe(`response for ${mode}`);
      expect(eventTypes.indexOf('draft_token')).toBeLessThan(reviewCompletedIndex);
    }
    expect(events.filter((event) => event.type === 'token').map((event) => event.text).join('')).toBe(`response for ${mode}`);
    expect(capturedMessages[0]?.content).toContain(`Selected mode: ${mode}`);
    expect(capturedMessages[0]?.content).toContain(`Purpose: ${contract.purpose}`);
    expect(capturedMessages[0]?.content).toContain(`Method: ${contract.method}`);
    expect(capturedMessages[0]?.content).toContain(`Answer structure: ${contract.structure}`);
  });

  it('extracts attached text and includes it in the answer-generation context', async () => {
    const fileText = 'The attached note says the launch is Friday.';
    let generationPrompt = '';
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) return successfulReviewEvents();
        if (messages[0]?.content.includes('Selected mode: ask')) {
          generationPrompt = messages[0].content;
        }
        return providerEvents('ask', 'The note says the launch is Friday.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'What does this note say?',
        attachments: [{
          name: 'notes.txt',
          mimeType: 'text/plain',
          sizeBytes: Buffer.byteLength(fileText),
          base64: Buffer.from(fileText).toString('base64'),
        }],
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(generationPrompt).toContain(
      '[user attachment: notes.txt; extracted successfully]',
    );
    expect(generationPrompt).toContain(fileText);
    expect(generationPrompt).toContain(
      'An attached file was received. Treat the extracted text below as the supplied file content',
    );
    expect(events.filter((event) => event.type === 'token')
      .map((event) => event.text).join('')).toBe('The note says the launch is Friday.');
  });

  it('buffers the draft until answer review completes', async () => {
    let pendingResearchWrites = 0;
    const persistence = {
      ...createPersistence(),
      recordResearchEvent: async () => {
        pendingResearchWrites += 1;
        await new Promise((resolve) => setTimeout(resolve, 25));
        pendingResearchWrites -= 1;
      },
    };
    server = createGatewayServer(config, {
      persistence,
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) return successfulReviewEvents();
        return providerEvents('ask', 'Quick answer');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Answer quickly' }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    const reviewCompletedIndex = events.findIndex((event) =>
      event.type === 'research_step' && event.step === 'answer_review_completed');
    const tokenIndex = events.findIndex((event) => event.type === 'token');
    expect(events[tokenIndex]).toEqual({ type: 'token', text: 'Quick answer' });
    expect(tokenIndex).toBeGreaterThan(reviewCompletedIndex);
    expect(events.at(-1)).toEqual({ type: 'completed' });
    expect(pendingResearchWrites).toBe(0);
  });

  it('uses a bounded planning call for complex requests and accounts for both calls', async () => {
    const calls: Array<Array<{ role: string; content: string }>> = [];
    let studyActionPlanningCalls = 0;
    const providerModels: Array<{
      stage: string;
      model: string;
      maxTokens: number | undefined;
    }> = [];
    const usageRecords: UsageRecord[] = [];
    const taskPlan = JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Explain the doctrine development and compare interpretations',
      subject: 'Historical development of the doctrine',
      deliverable: 'research_report',
      audience: 'academic',
      style: 'academic',
      requiredEvidence: ['historical_sources', 'academic_sources'],
      requiresCurrentInformation: false,
      subQuestions: ['What are the major historical positions?'],
      searchQueries: ['historical development of the doctrine'],
      confidence: 0.9,
      complexity: 4,
    });
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => {
          usageRecords.push(record);
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages, providerConfig) => {
        if (isReviewCall(messages)) {
          calls.push(messages);
          providerModels.push({
            stage: 'answer_review',
            model: providerConfig.model,
            maxTokens: providerConfig.maxTokens,
          });
          return successfulReviewEvents();
        }
        if (messages[0]?.content.includes('Identify the single best next material')) {
          studyActionPlanningCalls += 1;
          return providerEvents('action-plan', '{"action":null}');
        }
        calls.push(messages);
        providerModels.push({
          stage: calls.length === 1 ? 'task_understanding' : 'answer_generation',
          model: providerConfig.model,
          maxTokens: providerConfig.maxTokens,
        });
        return calls.length === 1
          ? providerEvents('planning', taskPlan)
          : providerEvents('answer', 'A structured response.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'study',
        depth: 'standard',
        question: 'Provide a comprehensive analysis of the historical development of this doctrine and compare the major interpretations.',
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(calls).toHaveLength(3);
    expect(calls[0]?.[0]?.content).toContain('make a concise execution plan');
    expect(calls[1]?.[0]?.content).toContain('"taskCategory":"historical_research"');
    expect(calls[2]?.[0]?.content).toContain('Evaluate the draft against the user request');
    expect(providerModels).toEqual([
      {
        stage: 'task_understanding',
        model: config.openRouterModels.study,
        maxTokens: config.openRouterOutputTokenLimits.planning,
      },
      {
        stage: 'answer_generation',
        model: config.openRouterModels.study,
        maxTokens: config.openRouterOutputTokenLimits.answer.study,
      },
      {
        stage: 'answer_review',
        model: config.openRouterModels.review,
        maxTokens: config.openRouterOutputTokenLimits.review,
      },
    ]);
    expect(studyActionPlanningCalls).toBe(0);
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'task_planning_completed',
    });
    expect(events.filter((event) => event.type === 'token').map((event) => event.text).join('')).toBe('A structured response.');
    expect(usageRecords).toContainEqual(expect.objectContaining({
      userId: 'user-1',
      conversationId: 'conversation-1',
      model: config.openRouterModels.research,
      provider: 'openrouter',
      status: 'completed',
      inputTokens: 30,
      inputTokensComplete: true,
      outputTokens: 9,
      outputTokensComplete: true,
    }));
  });

  it('marks aggregate usage incomplete when any provider call omits a token count', async () => {
    const usageRecords: UsageRecord[] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => {
          usageRecords.push(record);
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', 'A concise answer.', 10, null),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'A question.' }),
    });
    await response.text();

    expect(response.status).toBe(200);
    expect(usageRecords).toHaveLength(1);
    expect(usageRecords[0]).toMatchObject({
      status: 'completed',
      inputTokens: 20,
      inputTokensComplete: true,
      outputTokens: null,
      outputTokensComplete: false,
    });
    expect(usageRecords[0]?.providerCalls?.length).toBeGreaterThan(0);
    expect(usageRecords[0]?.providerCalls).toEqual(expect.arrayContaining([
      expect.objectContaining({
        provider: 'openrouter',
        model: config.openRouterModels.ask,
        totalTokens: null,
        costUsd: null,
      }),
    ]));
  });

  it('performs one bounded correction and re-review before streaming the answer', async () => {
    const calls: string[] = [];
    const providerModels: Array<{
      stage: string;
      model: string;
      maxTokens: number | undefined;
    }> = [];
    const reviewedDrafts: string[] = [];
    let storedAnswer = '';
    let assistantSaveCount = 0;
    const usageRecords: UsageRecord[] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => { usageRecords.push(record); },
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') {
            assistantSaveCount += 1;
            storedAnswer = content;
          }
          return 'message-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages, providerConfig) => {
        if (isReviewCall(messages)) {
          calls.push('review');
          providerModels.push({
            stage: 'answer_review',
            model: providerConfig.model,
            maxTokens: providerConfig.maxTokens,
          });
          reviewedDrafts.push(
            (JSON.parse(messages[1]?.content ?? '{}') as { draft: string }).draft,
          );
          return calls.filter((call) => call === 'review').length === 1
            ? providerEvents('review', JSON.stringify({
              claims: [],
              dimensions: [
                { name: 'intent_satisfaction', status: 'missed', explanation: 'A requested comparison is absent.' },
                { name: 'completeness', status: 'missed', explanation: 'The answer omits a requested subject.' },
              ],
              deficiencies: ['The second subject was not discussed.'],
              correctiveAction: 'Add a concise, balanced discussion of the second subject.',
              retryJustified: true,
              deliverComplete: false,
            }))
            : successfulReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          calls.push('correction');
          providerModels.push({
            stage: 'answer_correction',
            model: providerConfig.model,
            maxTokens: providerConfig.maxTokens,
          });
          expect((JSON.parse(messages[1]?.content ?? '{}') as { draft: string }).draft)
            .toBe('An incomplete answer.');
          return providerEvents('correction', 'A corrected, balanced answer.');
        }
        calls.push('generation');
        providerModels.push({
          stage: 'answer_generation',
          model: providerConfig.model,
          maxTokens: providerConfig.maxTokens,
        });
        return providerEvents('answer', 'An incomplete answer.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Compare both subjects and explain their key differences.' }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);
    const tokenIndex = events.findIndex((event) => event.type === 'token');
    const draftTokenEvents = events.filter((event) => event.type === 'draft_token');
    const reviewCompleteIndices = events.flatMap((event, index) =>
      event.type === 'research_step' && event.step === 'answer_review_completed' ? [index] : []);

    expect(calls).toEqual(['generation', 'review', 'correction', 'review']);
    expect(draftTokenEvents.map((event) => event.text).join(''))
      .toBe('An incomplete answer.');
    expect(events.findIndex((event) => event.type === 'draft_token'))
      .toBeLessThan(reviewCompleteIndices[0]!);
    expect(events.filter((event) => event.type === 'token')).toEqual([
      { type: 'token', text: 'A corrected, balanced answer.' },
    ]);
    expect(reviewedDrafts).toEqual([
      'An incomplete answer.',
      'A corrected, balanced answer.',
    ]);
    expect(providerModels).toEqual([
      {
        stage: 'answer_generation',
        model: config.openRouterModels.ask,
        maxTokens: config.openRouterOutputTokenLimits.answer.ask,
      },
      {
        stage: 'answer_review',
        model: config.openRouterModels.review,
        maxTokens: config.openRouterOutputTokenLimits.review,
      },
      {
        stage: 'answer_correction',
        model: config.openRouterModels.review,
        maxTokens: config.openRouterOutputTokenLimits.correction,
      },
      {
        stage: 'answer_review',
        model: config.openRouterModels.review,
        maxTokens: config.openRouterOutputTokenLimits.review,
      },
    ]);
    expect(assistantSaveCount).toBe(1);
    expect(persistedVisibleAnswer(storedAnswer))
      .toBe('A corrected, balanced answer.');
    expect(reviewCompleteIndices).toHaveLength(2);
    expect(tokenIndex).toBeGreaterThan(reviewCompleteIndices[1]!);
    expect(events.at(-1)).toEqual({ type: 'completed' });
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(usageRecords[0]?.providerCalls).toEqual(expect.arrayContaining([
      expect.objectContaining({
        stage: 'answer_generation',
        model: config.openRouterModels.ask,
      }),
      expect.objectContaining({
        stage: 'answer_review',
        model: config.openRouterModels.review,
      }),
      expect.objectContaining({
        stage: 'answer_correction',
        model: config.openRouterModels.review,
      }),
      expect.objectContaining({
        stage: 'answer_re_review',
        model: config.openRouterModels.review,
      }),
    ]));
  });

  it.each(['malformed', 'unavailable', 'incomplete', 'limited'] as const)(
    'retains the original when candidate review is %s',
    async (candidateReviewOutcome) => {
      let reviewCount = 0;
      server = createGatewayServer(config, {
        persistence: createPersistence(),
        authenticate: async () => ({ id: 'user-1', claims: {} }),
        provider: async (messages) => {
          if (isReviewCall(messages)) {
            reviewCount += 1;
            if (reviewCount === 1) return correctionNeededReviewEvents();
            if (candidateReviewOutcome === 'incomplete') {
              return incompleteReviewEvents();
            }
            if (candidateReviewOutcome === 'limited') {
              return limitedReviewEvents();
            }
            if (candidateReviewOutcome === 'unavailable') {
              throw new Error('candidate review unavailable');
            }
            return providerEvents('review', 'not valid review JSON');
          }
          if (isCorrectionCall(messages)) {
            return providerEvents('correction', 'Unverified replacement answer.');
          }
          return providerEvents('answer', 'Original answer remains available.');
        },
      });

      await listen(server);
      const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
        method: 'POST',
        headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
        body: JSON.stringify({
          mode: 'ask',
          question: 'Explain the topic accurately.',
        }),
      });
      const events = (await response.text()).trim().split('\n')
        .map((line) => JSON.parse(line) as Record<string, unknown>);
      const tokenEvents = events.filter((event) => event.type === 'token');
      const finalAnswer = tokenEvents.map((event) => event.text).join('');

      expect(tokenEvents).toHaveLength(1);
      expect(finalAnswer).toContain('Original answer remains available.');
      expect(finalAnswer).not.toContain('Unverified replacement answer.');
      expect(events).toContainEqual(expect.objectContaining({
        type: 'research_step',
        step: 'answer_correction_rejected',
        data: expect.objectContaining({
          reviewAvailable: !['malformed', 'unavailable'].includes(
            candidateReviewOutcome,
          ),
        }),
      }));
      expect(events.at(-1)).toEqual({ type: 'completed' });
    },
  );

  it.each(['empty', 'failure'] as const)(
    'retains the original when the correction provider returns %s output',
    async (correctionOutcome) => {
      server = createGatewayServer(config, {
        persistence: createPersistence(),
        authenticate: async () => ({ id: 'user-1', claims: {} }),
        provider: async (messages) => {
          if (isReviewCall(messages)) return correctionNeededReviewEvents();
          if (isCorrectionCall(messages)) {
            if (correctionOutcome === 'failure') {
              throw new Error('correction provider unavailable');
            }
            return emptyProviderEvents();
          }
          return providerEvents('answer', 'Original answer survives provider failure.');
        },
      });

      await listen(server);
      const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
        method: 'POST',
        headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
        body: JSON.stringify({ mode: 'ask', question: 'Explain the topic accurately.' }),
      });
      const events = (await response.text()).trim().split('\n')
        .map((line) => JSON.parse(line) as Record<string, unknown>);
      const finalAnswer = events.filter((event) => event.type === 'token')
        .map((event) => event.text).join('');

      expect(finalAnswer).toContain('Original answer survives provider failure.');
      expect(finalAnswer).toContain('could not be verified');
      expect(events.at(-1)).toEqual({ type: 'completed' });
    },
  );

  it('does not accept a correction candidate when the request is cancelled during review', async () => {
    let markCandidateReviewStarted: () => void = () => undefined;
    let markCandidateReviewAborted: () => void = () => undefined;
    const candidateReviewStarted = new Promise<void>((resolve) => {
      markCandidateReviewStarted = () => resolve();
    });
    const candidateReviewAborted = new Promise<void>((resolve) => {
      markCandidateReviewAborted = () => resolve();
    });
    let reviewCount = 0;
    let assistantPersisted = false;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role) => {
          if (role === 'assistant') assistantPersisted = true;
          return 'message-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages, _providerConfig, signal) => {
        if (isReviewCall(messages)) {
          reviewCount += 1;
          if (reviewCount === 1) return correctionNeededReviewEvents();
          markCandidateReviewStarted();
          return (async function* () {
            await new Promise<void>((_resolve, reject) => {
              const rejectOnAbort = () => {
                markCandidateReviewAborted();
                reject(signal.reason instanceof Error
                  ? signal.reason
                  : new Error('Review aborted'));
              };
              if (signal.aborted) {
                rejectOnAbort();
              } else {
                signal.addEventListener('abort', rejectOnAbort, { once: true });
              }
            });
          })();
        }
        if (isCorrectionCall(messages)) {
          return providerEvents('correction', 'Unverified answer candidate.');
        }
        return providerEvents('answer', 'Original answer before cancellation.');
      },
    });

    await listen(server);
    const controller = new AbortController();
    const response = await fetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'ask',
          question: 'Explain the topic accurately.',
        }),
        signal: controller.signal,
      },
    );
    const reader = response.body?.getReader();
    expect(reader).toBeDefined();
    const readResponse = (async () => {
      const decoder = new TextDecoder();
      let body = '';
      try {
        while (true) {
          const chunk = await reader!.read();
          if (chunk.done) return body;
          body += decoder.decode(chunk.value, { stream: true });
        }
      } catch {
        return body;
      }
    })();
    await candidateReviewStarted;
    controller.abort();
    const responseBody = await readResponse;
    await candidateReviewAborted;

    expect(responseBody).not.toContain('"type":"token"');
    expect(responseBody).not.toContain('"type":"completed"');
    expect(assistantPersisted).toBe(false);
  });

  it.each(['cancellation', 'timeout'] as const)(
    'does not finalize Research after %s during an active revision',
    async (interruption) => {
      const clientFetch = globalThis.fetch.bind(globalThis);
      const taskPlan = JSON.stringify({
        taskCategory: 'historical_research',
        objective: 'Investigate the historical question using primary evidence',
        subject: 'Historical evidence',
        deliverable: 'research_report',
        audience: 'academic',
        style: 'academic',
        requiredEvidence: ['historical_sources'],
        requiresCurrentInformation: false,
        subQuestions: ['What does the primary evidence establish?'],
        searchQueries: [],
        confidence: 0.9,
        complexity: 3,
      });
      const gapAction = JSON.stringify({
        action: {
          objective: 'Find relevant primary evidence',
          question: 'What does the primary record establish?',
          searchQuery: 'primary-source evidence gap',
          entityOrPassage: 'the historical event',
          requiredEvidenceCategory: 'primary source',
          rationale: 'Resolve the identified evidence gap.',
          relatedFindingIds: [],
          expectedContribution: 'Add evidence for the research question.',
        },
      });
      let markRevisionStarted: () => void = () => undefined;
      let markRevisionAborted: () => void = () => undefined;
      const revisionStarted = new Promise<void>((resolve) => {
        markRevisionStarted = resolve;
      });
      const revisionAborted = new Promise<void>((resolve) => {
        markRevisionAborted = resolve;
      });
      let reviewCount = 0;
      let actionPlanningCount = 0;
      let revisionCallCount = 0;
      let assistantPersisted = false;
      let finalizationCalls = 0;
      const savedCheckpointStatuses: string[] = [];
      let timeoutCallback: (() => void) | undefined;
      let timeoutHandle: ReturnType<typeof setTimeout> | undefined;
      let revisionPrompt = '';
      vi.stubGlobal('fetch', async (
        input: string | URL | Request,
        init?: RequestInit,
      ) => {
        if (String(input).endsWith('/search')) {
          return new Response(JSON.stringify({
            results: [{
              title: 'Primary record',
              url: 'https://archive.example.org/primary-record',
              content: 'The primary record provides evidence about the historical event.',
            }],
          }), { status: 200 });
        }
        return clientFetch(input, init);
      });
      server = createGatewayServer({
        ...config,
        tavilyApiKey: 'search-key',
        tavilyBaseUrl: 'https://search.example.test',
      }, {
        persistence: {
          ...createPersistence(),
          startResearch: async () => 'research-session-1',
          saveMessage: async (_userId, _conversationId, role) => {
            if (role === 'assistant') assistantPersisted = true;
            return 'assistant-message-1';
          },
          saveInvestigation: async (_userId, _sessionId, state, _items, revision) => {
            savedCheckpointStatuses.push(state.status);
            return revision + 1;
          },
          finalizeResearch: async () => {
            finalizationCalls += 1;
            return 1;
          },
        },
        authenticate: async () => ({ id: 'user-1', claims: {} }),
        ...(interruption === 'timeout'
          ? {
            scheduleWorkflowTimeout: (callback: () => void, delayMs: number) => {
              expect(delayMs).toBe(300_000);
              timeoutCallback = callback;
              const handle = setTimeout(() => undefined, 60_000);
              timeoutHandle = handle;
              return handle;
            },
          }
          : {}),
        provider: async (messages, _providerConfig, signal) => {
          const prompt = messages[0]?.content ?? '';
          if (isReviewCall(messages)) {
            reviewCount += 1;
            return incompleteReviewEvents();
          }
          if (isCorrectionCall(messages)) {
            revisionCallCount += 1;
            revisionPrompt = messages[1]?.content ?? '';
            markRevisionStarted();
            return (async function* () {
              await new Promise<void>((_resolve, reject) => {
                const rejectOnAbort = () => {
                  markRevisionAborted();
                  reject(signal.reason instanceof Error
                    ? signal.reason
                    : new Error('Research revision aborted'));
                };
                if (signal.aborted) {
                  rejectOnAbort();
                } else {
                  signal.addEventListener('abort', rejectOnAbort, { once: true });
                }
              });
            })();
          }
          if (prompt.includes('Classify the request and make a concise execution plan')) {
            return providerEvents('planning', taskPlan);
          }
          if (prompt.includes('Identify the single best next material')) {
            actionPlanningCount += 1;
            return actionPlanningCount === 1
              ? providerEvents('action-plan', '{"action":null}')
              : providerEvents('action-plan', gapAction);
          }
          return providerEvents('answer', 'Original accepted Research answer.');
        },
      });

      await listen(server);
      const controller = new AbortController();
      const response = await fetch(
        `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
        {
          method: 'POST',
          headers: {
            authorization: 'Bearer test-token',
            'content-type': 'application/json',
          },
          body: JSON.stringify({
            mode: 'research',
            question: 'Investigate the historical evidence for this event.',
          }),
          ...(interruption === 'cancellation' ? { signal: controller.signal } : {}),
        },
      );
      const reader = response.body?.getReader();
      expect(reader).toBeDefined();
      const readResponse = (async () => {
        const decoder = new TextDecoder();
        let body = '';
        try {
          while (true) {
            const chunk = await reader!.read();
            if (chunk.done) return body;
            body += decoder.decode(chunk.value, { stream: true });
          }
        } catch {
          return body;
        }
      })();
      await revisionStarted;
      if (interruption === 'cancellation') {
        controller.abort();
      } else {
        expect(timeoutCallback).toEqual(expect.any(Function));
        timeoutCallback!();
      }
      const responseBody = await readResponse;
      await revisionAborted;
      if (timeoutHandle) clearTimeout(timeoutHandle);

      expect(revisionCallCount).toBe(1);
      expect(reviewCount).toBe(1);
      expect(actionPlanningCount).toBe(2);
      expect(revisionPrompt).toContain('Original accepted Research answer.');
      expect(assistantPersisted).toBe(false);
      expect(finalizationCalls).toBe(0);
      expect(savedCheckpointStatuses).not.toContain('completed');
      expect(responseBody).not.toContain('"type":"token"');
      expect(responseBody).not.toContain('"type":"completed"');
      expect(responseBody).not.toContain('"step":"generation_completed"');
      if (interruption === 'timeout') {
        expect(responseBody).toContain('"type":"error"');
      }
    },
  );

  it('delivers a validated answer when backend persistence fails', async () => {
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role) => {
          if (role === 'assistant') throw new Error('simulated assistant persistence failure');
          return 'message-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', 'Deliver before persistence completes.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Answer directly.' }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(events.filter((event) => event.type === 'token')
      .map((event) => event.text).join(''))
      .toBe('Deliver before persistence completes.');
    expect(events.some((event) => event.type === 'completed')).toBe(true);
    expect(events.at(-1)).toMatchObject({
      type: 'completed',
      persistenceStatus: 'unknown',
    });
  });

  it('replaces live simple-Ask text when local formatting changes the final answer', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : isCorrectionCall(messages)
          ? providerEvents('correction', 'The answer is 42.')
          : providerEvents('answer', '## Answer\nThe answer is 42.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Answer directly.' }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(events.some((event) => event.type === 'final_answer')).toBe(true);
    expect(events.find((event) => event.type === 'final_answer')).toEqual({
      type: 'final_answer',
      text: 'The answer is 42.',
    });
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it.each(['unsupported', 'contradicted'] as const)(
    'rejects a correction candidate with a %s claim and preserves persistence parity',
    async (claimStatus) => {
      const contextText = 'The supplied passage establishes the relevant context.';
      const candidateAnswer = `Rejected ${claimStatus} correction candidate.`;
      let reviewCount = 0;
      let storedAnswer = '';
      server = createGatewayServer(config, {
        persistence: {
          ...createPersistence(),
          saveMessage: async (_userId, _conversationId, role, content) => {
            if (role === 'assistant') storedAnswer = content;
            return 'message-1';
          },
        },
        authenticate: async () => ({ id: 'user-1', claims: {} }),
        provider: async (messages) => {
          if (isReviewCall(messages)) {
            reviewCount += 1;
            return reviewCount === 1
              ? correctionNeededReviewEvents()
              : claimReviewEvents(claimStatus, 'C1', contextText);
          }
          if (isCorrectionCall(messages)) {
            return providerEvents('correction', candidateAnswer);
          }
          return providerEvents('answer', 'Original answer remains selected.');
        },
      });

      await listen(server);
      const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
        method: 'POST',
        headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
        body: JSON.stringify({
          mode: 'ask',
          question: 'Explain the supplied context accurately.',
          context: [{
            sourceType: 'document',
            label: 'Supplied passage',
            content: contextText,
          }],
        }),
      });
      const events = (await response.text()).trim().split('\n')
        .map((line) => JSON.parse(line) as Record<string, unknown>);
      const tokenEvents = events.filter((event) => event.type === 'token');
      const finalAnswer = tokenEvents.map((event) => event.text).join('');

      expect(tokenEvents).toHaveLength(1);
      expect(finalAnswer).toContain('Original answer remains selected.');
      expect(finalAnswer).not.toContain(candidateAnswer);
      expect(persistedVisibleAnswer(storedAnswer)).toBe(finalAnswer);
      expect(storedAnswer).not.toContain(candidateAnswer);
      expect(events).toContainEqual(expect.objectContaining({
        type: 'research_step',
        step: 'answer_correction_rejected',
        data: expect.objectContaining({ candidateAccepted: false }),
      }));
      expect(events.at(-1)).toEqual({ type: 'completed' });
    },
  );

  it('rejects a correction candidate that introduces an unmatched source marker', async () => {
    const clientFetch = globalThis.fetch.bind(globalThis);
    let reviewCount = 0;
    let storedAnswer = '';
    let assistantSaveCount = 0;
    vi.stubGlobal('fetch', async (
      input: string | URL | Request,
      init?: RequestInit,
    ) => {
      if (String(input).endsWith('/search')) {
        return new Response(JSON.stringify({
          results: [{
            title: 'Historical source',
            url: 'https://archive.example.org/known-source',
            content: 'The historical source provides relevant evidence.',
          }],
        }), { status: 200 });
      }
      return clientFetch(input, init);
    });
    server = createGatewayServer({
      ...config,
      tavilyApiKey: 'search-key',
      tavilyBaseUrl: 'https://search.example.test',
    }, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') {
            assistantSaveCount += 1;
            storedAnswer = content;
          }
          return 'message-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        const prompt = messages[0]?.content ?? '';
        if (isReviewCall(messages)) {
          reviewCount += 1;
          return reviewCount === 1
            ? correctionNeededReviewEvents()
            : successfulReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          return providerEvents('correction', 'Rejected candidate cites [S99].');
        }
        if (prompt.includes('Identify the single best next material')) {
          return providerEvents('action-plan', '{"action":null}');
        }
        return providerEvents('answer', 'Original answer remains valid without source markers.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'According to historical sources, what does the evidence show?',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const tokenEvents = events.filter((event) => event.type === 'token');
    const finalAnswer = tokenEvents.map((event) => event.text).join('');

    expect(assistantSaveCount).toBe(1);
    expect(tokenEvents).toHaveLength(1);
    expect(finalAnswer).toContain('Original answer remains valid without source markers.');
    expect(finalAnswer).not.toContain('Rejected candidate');
    expect(persistedVisibleAnswer(storedAnswer)).toBe(finalAnswer);
    expect(storedAnswer).not.toContain('Rejected candidate');
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'answer_correction_rejected',
      data: expect.objectContaining({
        candidateAccepted: false,
        violationCount: expect.any(Number),
      }),
    }));
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('keeps a saved answer successful when citation persistence fails', async () => {
    let storedAnswer = '';
    let assistantSaveCount = 0;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') {
            assistantSaveCount += 1;
            storedAnswer = content;
          }
          return 'message-1';
        },
        saveCitation: async () => {
          throw new Error('simulated citation persistence failure');
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? supportedContextReviewEvents()
        : providerEvents('answer', 'Answer supported by the supplied passage.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Summarize the supplied passage.',
        context: [{
          sourceType: 'scripture',
          label: 'John 3:16',
          content: 'For God so loved the world, that he gave his only begotten Son.',
        }],
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(assistantSaveCount).toBe(1);
    expect(persistedVisibleAnswer(storedAnswer))
      .toBe('Answer supported by the supplied passage.');
    expect(events.some((event) => event.type === 'token')).toBe(true);
    expect(events.some((event) => event.type === 'completed')).toBe(true);
    expect(events.at(-1)).toMatchObject({
      type: 'completed',
      researchPersistenceStatus: 'failed',
    });
  });

  it('completes the answer when Research finalization fails', async () => {
    let assistantSaved = false;
    let finalizationCalls = 0;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => 'research-session-1',
        saveMessage: async (_userId, _conversationId, role) => {
          if (role === 'assistant') assistantSaved = true;
          return 'message-1';
        },
        finalizeResearch: async () => {
          finalizationCalls += 1;
          throw new Error('simulated Research completion persistence failure');
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents(
          'answer',
          'The sky appears blue because shorter blue wavelengths scatter more strongly.',
        ),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Why does the sky appear blue?' }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(assistantSaved).toBe(true);
    expect(finalizationCalls).toBe(1);
    expect(events.some((event) => event.type === 'token')).toBe(true);
    expect(events.some((event) =>
      event.type === 'research_step' &&
      event.step === 'investigation_persistence_failed',
    )).toBe(true);
    expect(events.at(-1)).toMatchObject({
      type: 'completed',
      researchPersistenceStatus: 'failed',
    });
  });

  it('finalizes the accepted Research answer after assistant and citation persistence', async () => {
    const contextText = 'The supplied passage establishes a limited historical detail.';
    const acceptedAnswer = 'The passage establishes this limited historical detail.';
    const persistenceOrder: string[] = [];
    let storedAnswer = '';
    let finalizedState: InvestigationState | undefined;
    let finalizedItems: Array<{ type: string }> = [];
    let finalizedExpectedRevision: number | undefined;
    let persistedSessionStatus = 'active';
    const persistence: GatewayPersistence = {
      ...createPersistence(),
      startResearch: async () => 'research-session-1',
      saveMessage: async (_userId, _conversationId, role, content) => {
        if (role === 'assistant') {
          persistenceOrder.push('assistant');
          storedAnswer = content;
        }
        return 'assistant-message-1';
      },
      saveCitation: async () => {
        persistenceOrder.push('citation');
      },
      finalizeResearch: async (_userId, _sessionId, state, items, revision) => {
        persistenceOrder.push('finalize');
        finalizedState = state;
        finalizedItems = items;
        finalizedExpectedRevision = revision;
        persistedSessionStatus = 'completed';
        return revision + 1;
      },
    };
    server = createGatewayServer(config, {
      persistence,
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) =>
        completedResearchProvider(messages, contextText, acceptedAnswer),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'research',
        question: 'What does the supplied passage establish?',
        context: [{
          sourceType: 'document',
          label: 'Supplied historical passage',
          content: contextText,
        }],
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const tokenEvents = events.filter((event) => event.type === 'token');
    const tokenIndex = events.findIndex((event) => event.type === 'token');
    const completedCheckpointIndex = events.findIndex((event) =>
      event.type === 'research_step' &&
      event.step === 'investigation_checkpoint_saved' &&
      (event.data as Record<string, unknown>).status === 'completed',
    );
    const generationCompletedIndex = events.findIndex((event) =>
      event.type === 'research_step' && event.step === 'generation_completed',
    );
    const completedIndex = events.findIndex((event) => event.type === 'completed');

    expect(response.status).toBe(200);
    expect(persistenceOrder).toEqual(['assistant', 'citation', 'finalize']);
    expect(finalizedState).toMatchObject({
      id: 'research-session-1',
      status: 'completed',
    });
    expect(finalizedItems).toContainEqual(expect.objectContaining({
      type: 'interpretation',
      key: 'current',
      payload: expect.objectContaining({ status: 'completed' }),
    }));
    expect(finalizedExpectedRevision).toEqual(expect.any(Number));
    expect(persistedSessionStatus).toBe('completed');
    expect(tokenEvents).toEqual([{ type: 'token', text: acceptedAnswer }]);
    expect(persistedVisibleAnswer(storedAnswer)).toBe(acceptedAnswer);
    expect(tokenIndex).toBeGreaterThanOrEqual(0);
    expect(completedCheckpointIndex).toBeGreaterThan(tokenIndex);
    expect(generationCompletedIndex).toBeGreaterThan(tokenIndex);
    expect(completedIndex).toBeGreaterThan(generationCompletedIndex);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it.each(['assistant', 'citation', 'rpc', 'stale-revision'] as const)(
    'delivers the answer without reporting Research completion when %s persistence fails',
    async (failurePoint) => {
      let storedAnswer = '';
      let assistantSaveAttempts = 0;
      let citationSaveAttempts = 0;
      let finalizationCalls = 0;
      let persistedSessionStatus = 'active';
      const savedCheckpointStatuses: string[] = [];
      const persistence: GatewayPersistence = {
        ...createPersistence(),
        startResearch: async () => 'research-session-1',
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') {
            assistantSaveAttempts += 1;
            if (failurePoint === 'assistant') {
              throw new Error('simulated assistant persistence failure');
            }
            storedAnswer = content;
          }
          return 'assistant-message-1';
        },
        saveCitation: async () => {
          citationSaveAttempts += 1;
          if (failurePoint === 'citation') {
            throw new Error('simulated citation persistence failure');
          }
        },
        saveInvestigation: async (_userId, _sessionId, state, _items, revision) => {
          savedCheckpointStatuses.push(state.status);
          return revision + 1;
        },
        finalizeResearch: async () => {
          finalizationCalls += 1;
          if (failurePoint === 'stale-revision') {
            throw new InvestigationRevisionConflictError();
          }
          if (failurePoint === 'rpc') {
            throw new Error('simulated atomic Research finalization failure');
          }
          persistedSessionStatus = 'completed';
          return 1;
        },
      };
      server = createGatewayServer(config, {
        persistence,
        authenticate: async () => ({ id: 'user-1', claims: {} }),
        provider: async (messages) =>
          completedResearchProvider(
            messages,
            'The supplied passage establishes a limited historical detail.',
            'The passage establishes this limited historical detail.',
          ),
      });

      await listen(server);
      const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
        method: 'POST',
        headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
        body: JSON.stringify({
          mode: 'research',
          question: 'What does the supplied passage establish?',
          context: [{
            sourceType: 'document',
            label: 'Supplied historical passage',
            content: 'The supplied passage establishes a limited historical detail.',
          }],
        }),
      });
      const events = (await response.text()).trim().split('\n')
        .map((line) => JSON.parse(line) as Record<string, unknown>);
      const completedCheckpointEvents = events.filter((event) =>
        event.type === 'research_step' &&
        event.step === 'investigation_checkpoint_saved' &&
        (event.data as Record<string, unknown>).status === 'completed',
      );

      expect(response.status).toBe(200);
      expect(assistantSaveAttempts).toBe(1);
      expect(citationSaveAttempts).toBe(failurePoint === 'assistant' ? 0 : 1);
      expect(finalizationCalls).toBe(
        failurePoint === 'assistant' || failurePoint === 'citation' ? 0 : 1,
      );
      expect(persistedSessionStatus).toBe('active');
      expect(savedCheckpointStatuses).not.toContain('completed');
      expect(completedCheckpointEvents).toHaveLength(0);
      expect(events.some((event) => event.type === 'token')).toBe(true);
      expect(events.some((event) => event.type === 'completed')).toBe(true);
      expect(events.some((event) =>
        event.type === 'research_step' && event.step === 'generation_completed',
      )).toBe(true);
      if (failurePoint === 'citation' || failurePoint === 'rpc' || failurePoint === 'stale-revision') {
        expect(persistedVisibleAnswer(storedAnswer)).toBe(
          'The passage establishes this limited historical detail.',
        );
      }
      expect(events.at(-1)).toMatchObject({
        type: 'completed',
        ...(failurePoint === 'assistant'
          ? { persistenceStatus: 'unknown' }
          : { researchPersistenceStatus: 'failed' }),
      });
    },
  );

  it('treats usage recording as best-effort telemetry after required persistence', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    let assistantSaved = false;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role) => {
          if (role === 'assistant') assistantSaved = true;
          return 'message-1';
        },
        recordUsage: async () => {
          throw new SupabasePersistenceError(
            'PGRST204: Could not find the incognito column for person@example.com, +1 415 555 0132 (123e4567-e89b-12d3-a456-426614174000)',
            {
              operation: 'insert',
              table: 'ai_usage_events',
              code: 'PGRST204',
              status: 400,
              details: 'Column detail for person@example.com. password=hunter2',
              hint: 'Check mapping for 123e4567-e89b-12d3-a456-426614174000. access_token=private-token',
            },
          );
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('answer', 'Answer remains deliverable.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Answer directly.' }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const tokenIndex = events.findIndex((event) => event.type === 'token');
    const generationCompletedIndex = events.findIndex((event) =>
      event.type === 'research_step' && event.step === 'generation_completed',
    );

    expect(assistantSaved).toBe(true);
    expect(events[tokenIndex]).toEqual({ type: 'token', text: 'Answer remains deliverable.' });
    expect(generationCompletedIndex).toBeGreaterThan(tokenIndex);
    expect(events.at(-1)).toEqual({ type: 'completed' });
    const diagnostic = error.mock.calls
      .map(([message]) => String(message))
      .map((message) => {
        try {
          return JSON.parse(message) as Record<string, unknown>;
        } catch {
          return null;
        }
      })
      .find((entry) => entry?.type === 'usage_persistence_failure');

    expect(diagnostic).toMatchObject({
      type: 'usage_persistence_failure',
      operation: 'insert',
      table: 'ai_usage_events',
      code: 'PGRST204',
      status: 400,
      errorMessage: 'PGRST204: Could not find the incognito column for [redacted email], [redacted number] ([redacted id])',
      details: 'Column detail for [redacted email]. password=[redacted]',
      hint: 'Check mapping for [redacted id]. access_token=[redacted]',
    });
    expect(JSON.stringify(diagnostic)).not.toContain('person@example.com');
    expect(JSON.stringify(diagnostic)).not.toContain('+1 415 555 0132');
    expect(JSON.stringify(diagnostic)).not.toContain('123e4567-e89b-12d3-a456-426614174000');
    expect(JSON.stringify(diagnostic)).not.toContain('hunter2');
    expect(JSON.stringify(diagnostic)).not.toContain('private-token');
  });

  it('logs safe diagnostics when failed-request usage telemetry also fails', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    let providerInvoked = false;
    let failedUsage: UsageRecord | undefined;
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        resolveConversation: async () => {
          throw new Error('conversation setup failed');
        },
        recordUsage: async (record) => {
          failedUsage = record;
          throw new Error('sensitive usage telemetry details');
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => {
        providerInvoked = true;
        return providerEvents('answer', 'Should not be generated.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Answer directly.' }),
    });
    const body = await response.text();
    const diagnostic = error.mock.calls
      .map(([message]) => String(message))
      .map((message) => {
        try {
          return JSON.parse(message) as Record<string, unknown>;
        } catch {
          return null;
        }
      })
      .find((entry) => entry?.phase === 'failed_request_telemetry');

    expect(providerInvoked).toBe(false);
    expect(failedUsage).toMatchObject({
      userId: 'user-1',
      conversationId: null,
      status: 'failed',
      errorCode: 'request_failed',
      inputTokens: null,
      inputTokensComplete: false,
      outputTokens: null,
      outputTokensComplete: false,
    });
    expect(body).not.toContain('sensitive usage telemetry details');
    expect(diagnostic).toMatchObject({
      type: 'usage_persistence_failure',
      phase: 'failed_request_telemetry',
      errorName: 'Error',
      requestId: expect.any(String),
    });
    expect(diagnostic).not.toHaveProperty('errorMessage');
  });

  it('stops Research revisions at the configured maximum and preserves the accepted answer', async () => {
    const clientFetch = globalThis.fetch.bind(globalThis);
    const requestedQueries: string[] = [];
    const taskPlan = JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Investigate the historical question using primary evidence',
      subject: 'Historical evidence',
      deliverable: 'research_report',
      audience: 'academic',
      style: 'academic',
      requiredEvidence: ['historical_sources'],
      requiresCurrentInformation: false,
      subQuestions: ['What does the primary evidence establish?'],
      searchQueries: [],
      confidence: 0.9,
      complexity: 3,
    });
    let reviewCount = 0;
    let actionPlanningCount = 0;
    let revisionCallCount = 0;
    let storedAnswer = '';
    const originalAnswer = 'The original Research answer remains accepted.';
    vi.stubGlobal('fetch', async (
      input: string | URL | Request,
      init?: RequestInit,
    ) => {
      if (String(input).endsWith('/search')) {
        const query = (JSON.parse(String(init?.body)) as { query: string }).query;
        requestedQueries.push(query);
        const gapNumber = query.match(/primary-source evidence gap (\d+)/)?.[1];
        return new Response(JSON.stringify({
          results: gapNumber
            ? [{
              title: `Primary record ${gapNumber}`,
              url: `https://archive.example.org/primary-record-${gapNumber}`,
              content: `Primary record ${gapNumber} provides distinct historical evidence.`,
            }]
            : [],
        }), { status: 200 });
      }
      return clientFetch(input, init);
    });
    server = createGatewayServer({
      ...config,
      tavilyApiKey: 'search-key',
      tavilyBaseUrl: 'https://search.example.test',
    }, {
      persistence: {
        ...createPersistence(),
        startResearch: async () => 'research-session-1',
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') storedAnswer = content;
          return 'message-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        const prompt = messages[0]?.content ?? '';
        if (isReviewCall(messages)) {
          reviewCount += 1;
          return incompleteReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          revisionCallCount += 1;
          return providerEvents(
            'revision',
            `Unaccepted Research candidate ${revisionCallCount}.`,
          );
        }
        if (prompt.includes('Classify the request and make a concise execution plan')) {
          return providerEvents('planning', taskPlan);
        }
        if (prompt.includes('Identify the single best next material')) {
          actionPlanningCount += 1;
          if (actionPlanningCount === 1) {
            return providerEvents('action-plan', '{"action":null}');
          }
          const gapNumber = actionPlanningCount - 1;
          return providerEvents('action-plan', JSON.stringify({
            action: {
              objective: `Find distinct primary evidence ${gapNumber}`,
              question: `What does primary record ${gapNumber} establish?`,
              searchQuery: `primary-source evidence gap ${gapNumber}`,
              entityOrPassage: `historical record ${gapNumber}`,
              requiredEvidenceCategory: 'primary source',
              rationale: `Resolve evidence gap ${gapNumber}.`,
              relatedFindingIds: [],
              expectedContribution: `Add distinct evidence ${gapNumber}.`,
            },
          }));
        }
        return providerEvents('answer', originalAnswer);
      },
    });

    await listen(server);
    const response = await clientFetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'research',
          question: 'Investigate the historical evidence for this event.',
        }),
      },
    );
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const tokenEvents = events.filter((event) => event.type === 'token');
    const finalAnswer = tokenEvents.map((event) => event.text).join('');

    expect(revisionCallCount).toBe(3);
    expect(reviewCount).toBe(4);
    expect(actionPlanningCount).toBe(4);
    expect(requestedQueries.filter((query) =>
      query.includes('primary-source evidence gap'))).toHaveLength(3);
    expect(finalAnswer).toContain(originalAnswer);
    expect(finalAnswer).not.toContain('Unaccepted Research candidate');
    expect(finalAnswer).not.toContain('This is a preliminary answer');
    expect(tokenEvents).toHaveLength(1);
    expect(persistedVisibleAnswer(storedAnswer)).toBe(finalAnswer);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('preserves a usable Research answer when the provider-call budget blocks optional gap planning', async () => {
    const clientFetch = globalThis.fetch.bind(globalThis);
    const researchConfig: GatewayConfig = {
      ...config,
      tavilyApiKey: 'search-key',
      tavilyBaseUrl: 'https://search.example.test',
      providerCallLimits: { ...config.providerCallLimits, research: 7 },
    };
    const taskPlan = JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Investigate the historical question using primary evidence',
      subject: 'Historical evidence',
      deliverable: 'research_report',
      audience: 'academic',
      style: 'academic',
      requiredEvidence: ['historical_sources'],
      requiresCurrentInformation: false,
      subQuestions: ['What does the primary evidence establish?'],
      searchQueries: [],
      confidence: 0.9,
      complexity: 3,
    });
    const usableAnswer = 'The available evidence supports this preliminary conclusion.';
    const calls: string[] = [];
    const usageRecords: UsageRecord[] = [];
    let storedAnswer = '';
    vi.stubGlobal('fetch', async (
      input: string | URL | Request,
      init?: RequestInit,
    ) => {
      if (String(input).endsWith('/search')) {
        return new Response(JSON.stringify({ results: [] }), { status: 200 });
      }
      return clientFetch(input, init);
    });
    server = createGatewayServer(researchConfig, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => { usageRecords.push(record); },
        startResearch: async () => 'research-session-1',
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') storedAnswer = content;
          return 'message-1';
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        const prompt = messages[0]?.content ?? '';
        if (isReviewCall(messages)) {
          calls.push('review');
          return providerEvents('review', JSON.stringify({
            claims: [],
            dimensions: [
              { name: 'intent_satisfaction', status: 'met', explanation: 'The answer addresses the question.' },
              { name: 'completeness', status: 'missed', explanation: 'Additional evidence could improve confidence.' },
            ],
            deficiencies: ['Further primary evidence would improve confidence.'],
            correctiveAction: null,
            retryJustified: false,
            deliverComplete: false,
          }));
        }
        if (prompt.includes('Classify the request and make a concise execution plan')) {
          calls.push('task_understanding');
          return providerEvents('planning', taskPlan);
        }
        if (prompt.includes('Identify the single best next material')) {
          calls.push('investigation_action_planning');
          return providerEvents('action-plan', '{"action":null}');
        }
        calls.push('answer_generation');
        return providerEvents('answer', usableAnswer);
      },
    });

    await listen(server);
    const response = await clientFetch(
      `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
      {
        method: 'POST',
        headers: {
          authorization: 'Bearer test-token',
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          mode: 'research',
          question: 'Investigate the historical evidence for this event.',
        }),
      },
    );
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const finalAnswer = events.filter((event) => event.type === 'token')
      .map((event) => event.text).join('');

    expect(response.status).toBe(200);
    expect(calls).toEqual([
      'task_understanding',
      'investigation_action_planning',
      'answer_generation',
      'review',
    ]);
    expect(finalAnswer).toContain(usableAnswer);
    expect(persistedVisibleAnswer(storedAnswer)).toBe(finalAnswer);
    expect(events.at(-1)).toEqual({ type: 'completed' });
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(usageRecords[0]?.providerCalls).toHaveLength(4);
  });

  it.each([
    'pass',
    'unsupported',
    'contradicted',
    'failed',
    'unavailable',
    'invalid-marker',
  ] as const)(
    'uses the candidate gate and persists the accepted Research answer (%s)',
    async (candidateReviewOutcome) => {
      const clientFetch = globalThis.fetch.bind(globalThis);
      const requestedQueries: string[] = [];
      const revisionPrompts: string[] = [];
      const researchConfig: GatewayConfig = {
        ...config,
        tavilyApiKey: 'search-key',
        tavilyBaseUrl: 'https://search.example.test',
      };
      const taskPlan = JSON.stringify({
        taskCategory: 'historical_research',
        objective: 'Investigate the historical question using supplied evidence',
        subject: 'Historical evidence',
        deliverable: 'research_report',
        audience: 'academic',
        style: 'academic',
        requiredEvidence: ['historical_sources'],
        requiresCurrentInformation: false,
        subQuestions: ['What does the primary evidence establish?'],
        searchQueries: [],
        confidence: 0.9,
        complexity: 3,
      });
      const gapAction = JSON.stringify({
        action: {
          objective: 'Find relevant primary evidence',
          question: 'What does the primary record establish?',
          searchQuery: 'primary-source evidence gap',
          entityOrPassage: 'the historical event',
          requiredEvidenceCategory: 'primary source',
          rationale: 'The current evidence does not establish this material point.',
          relatedFindingIds: [],
          expectedContribution: 'Resolve the identified evidence gap.',
        },
      });
      let reviewCount = 0;
      let actionPlanningCount = 0;
      let storedAnswer = '';
      let assistantSaveCount = 0;
      let revisionCallCount = 0;
      const providerModels: Array<{ stage: string; model: string }> = [];
      const usageRecords: UsageRecord[] = [];
      const originalAnswer =
        'The original research answer before the evidence-gap revision.';
      const candidateAnswer = candidateReviewOutcome === 'invalid-marker'
        ? 'A revised answer cites an unmatched source [S99].'
        : 'A revised answer incorporating the retrieved primary evidence.';
      const primaryEvidence =
        'The primary record provides evidence about the historical event.';
      vi.stubGlobal('fetch', async (
        input: string | URL | Request,
        init?: RequestInit,
      ) => {
        const requestUrl = String(input);
        if (requestUrl.endsWith('/search')) {
          const query = (JSON.parse(String(init?.body)) as { query: string }).query;
          requestedQueries.push(query);
          return new Response(JSON.stringify({
            results: query.includes('primary-source evidence gap')
              ? [{
                title: 'Primary record',
                url: 'https://archive.example.org/primary-record',
                content: 'The primary record provides evidence about the historical event.',
              }]
              : [],
          }), { status: 200 });
        }
        return clientFetch(input, init);
      });
      server = createGatewayServer(researchConfig, {
        persistence: {
          ...createPersistence(),
          recordUsage: async (record) => { usageRecords.push(record); },
          startResearch: async () => 'research-session-1',
          saveMessage: async (_userId, _conversationId, role, content) => {
            if (role === 'assistant') {
              assistantSaveCount += 1;
              storedAnswer = content;
            }
            return 'message-1';
          },
        },
        authenticate: async () => ({ id: 'user-1', claims: {} }),
        provider: async (messages, providerConfig) => {
          const prompt = messages[0]?.content ?? '';
          if (isReviewCall(messages)) {
            providerModels.push({
              stage: 'answer_review',
              model: providerConfig.model,
            });
            reviewCount += 1;
            if (reviewCount === 1) return incompleteReviewEvents();
            switch (candidateReviewOutcome) {
              case 'pass':
              case 'invalid-marker':
                return successfulReviewEvents();
              case 'unsupported':
                return claimReviewEvents('unsupported', 'S1', primaryEvidence);
              case 'contradicted':
                return claimReviewEvents('contradicted', 'S1', primaryEvidence);
              case 'failed':
                return incompleteReviewEvents();
              case 'unavailable':
                return providerEvents('review', 'malformed candidate review');
            }
          }
          if (isCorrectionCall(messages)) {
            providerModels.push({
              stage: 'answer_correction',
              model: providerConfig.model,
            });
            revisionCallCount += 1;
            revisionPrompts.push(messages[1]?.content ?? '');
            return providerEvents('revision', candidateAnswer);
          }
          if (prompt.includes('Classify the request and make a concise execution plan')) {
            providerModels.push({
              stage: 'task_understanding',
              model: providerConfig.model,
            });
            return providerEvents('planning', taskPlan);
          }
          if (prompt.includes('Identify the single best next material')) {
            actionPlanningCount += 1;
            providerModels.push({
              stage: actionPlanningCount === 1
                ? 'investigation_action_planning'
                : 'review_gap_action_planning',
              model: providerConfig.model,
            });
            return actionPlanningCount === 1
              ? providerEvents('action-plan', '{"action":null}')
              : providerEvents('action-plan', gapAction);
          }
          providerModels.push({
            stage: 'answer_generation',
            model: providerConfig.model,
          });
          return providerEvents(
            'answer',
            originalAnswer,
          );
        },
      });

      await listen(server);
      const response = await clientFetch(
        `http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`,
        {
          method: 'POST',
          headers: {
            authorization: 'Bearer test-token',
            'content-type': 'application/json',
          },
          body: JSON.stringify({
            mode: 'research',
            question: 'Investigate the historical evidence for this event.',
          }),
        },
      );
      const events = (await response.text()).trim().split('\n')
        .map((line) => JSON.parse(line) as Record<string, unknown>);
      const finalAnswer = events.filter((event) => event.type === 'token')
        .map((event) => event.text).join('');

      expect(response.status).toBe(200);
      expect(requestedQueries.some((query) =>
        query.includes('primary-source evidence gap'))).toBe(true);
      expect(events).toContainEqual(expect.objectContaining({
        type: 'research_step',
        step: 'review_gap_retrieval_completed',
      }));
      expect(revisionCallCount).toBe(1);
      expect(reviewCount).toBe(2);
      expect(revisionPrompts[0]).toContain(primaryEvidence);
      expect(providerModels.find((call) => call.stage === 'answer_generation')?.model)
        .toBe(researchConfig.openRouterModels.research);
      expect(providerModels.find((call) => call.stage === 'task_understanding')?.model)
        .toBe(researchConfig.openRouterModels.research);
      expect(providerModels.find((call) =>
        call.stage === 'investigation_action_planning')?.model)
        .toBe(researchConfig.openRouterModels.research);
      expect(providerModels.filter((call) =>
        call.stage === 'answer_review' ||
        call.stage === 'answer_correction' ||
        call.stage === 'review_gap_action_planning',
      ).length).toBeGreaterThan(0);
      expect(providerModels.filter((call) =>
        call.stage === 'answer_review' ||
        call.stage === 'answer_correction' ||
        call.stage === 'review_gap_action_planning',
      ).every((call) => call.model === researchConfig.openRouterModels.review)).toBe(true);
      expect(actionPlanningCount).toBe(
        candidateReviewOutcome === 'pass' ||
            candidateReviewOutcome === 'unavailable'
          ? 2
          : 3,
      );
      const candidateAccepted = candidateReviewOutcome === 'pass';
      expect(finalAnswer).toContain(
        candidateAccepted ? candidateAnswer : originalAnswer,
      );
      expect(finalAnswer).not.toContain(
        candidateAccepted ? originalAnswer : candidateAnswer,
      );
      expect(assistantSaveCount).toBe(1);
      expect(persistedVisibleAnswer(storedAnswer)).toBe(finalAnswer);
      expect(storedAnswer).not.toContain(candidateAccepted ? originalAnswer : candidateAnswer);
      if (!candidateAccepted) {
        expect(events).toContainEqual(expect.objectContaining({
          type: 'research_step',
          step: 'answer_revision_rejected',
          data: expect.objectContaining({
            reviewAvailable: candidateReviewOutcome !== 'unavailable',
          }),
        }));
      }
      expect(events.filter((event) => event.type === 'token')).toHaveLength(1);
      expect(events.at(-1)).toEqual({ type: 'completed' });
      await new Promise<void>((resolve) => setImmediate(resolve));
      expect(usageRecords[0]?.providerCalls).toEqual(expect.arrayContaining([
        expect.objectContaining({
          stage: 'answer_generation',
          model: researchConfig.openRouterModels.research,
        }),
        expect.objectContaining({
          stage: 'task_understanding',
          model: researchConfig.openRouterModels.research,
        }),
        expect.objectContaining({
          stage: 'investigation_action_planning',
          model: researchConfig.openRouterModels.research,
        }),
        expect.objectContaining({
          stage: 'answer_review',
          model: researchConfig.openRouterModels.review,
        }),
        expect.objectContaining({
          stage: 'review_gap_action_planning',
          model: researchConfig.openRouterModels.review,
        }),
        expect.objectContaining({
          stage: 'review_gap_answer_revision',
          model: researchConfig.openRouterModels.review,
        }),
        expect.objectContaining({
          stage: 'answer_re_review',
          model: researchConfig.openRouterModels.review,
        }),
      ]));
    },
  );

  it('corrects an Ask answer that breaks an explicit one-sentence limit even when review passes', async () => {
    const calls: string[] = [];
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          calls.push('review');
          return successfulReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          calls.push('correction');
          expect(messages[0]?.content).toContain(
            'follow the user’s explicit sentence or line limit',
          );
          return providerEvents('correction', 'Trust in Jesus as Lord and Savior.');
        }
        calls.push('generation');
        return providerEvents('answer', 'Trust in Jesus. Confess him as Lord.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'In one sentence, tell me how to receive Jesus.',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(calls).toEqual(['generation', 'review', 'correction', 'review']);
    expect(events.filter((event) => event.type === 'token')).toEqual([
      { type: 'token', text: 'Trust in Jesus as Lord and Savior.' },
    ]);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('suppresses rigid Ask headings even when the correction repeats them', async () => {
    const calls: string[] = [];
    const structuredAnswer = [
      '**ANSWER:** Jesus is the Christ, the Son of God.',
      '',
      '## SCRIPTURE',
      'John 1:1',
      '',
      '**BRIEF EXPLANATION**: The verse identifies Jesus as the Word.',
    ].join('\n');
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          calls.push('review');
          return successfulReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          calls.push('correction');
          return providerEvents('correction', structuredAnswer);
        }
        calls.push('generation');
        return providerEvents('answer', structuredAnswer);
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Who is Jesus?' }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const finalAnswer = events.filter((event) => event.type === 'token')
      .map((event) => event.text).join('');

    expect(response.status).toBe(200);
    expect(calls).toEqual(['generation', 'review', 'correction', 'review']);
    expect(finalAnswer).toBe(
      'Jesus is the Christ, the Son of God.\n\nJohn 1:1\n\nThe verse identifies Jesus as the Word.',
    );
    expect(finalAnswer).not.toMatch(/answer|scripture|brief explanation/i);
  });

  it('removes invented source markers and reports the integrity failure', async () => {
    let reviewCount = 0;
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          reviewCount += 1;
          return reviewCount === 1
            ? providerEvents('review', JSON.stringify({
              claims: [{
                text: 'The event occurred in 1642.',
                category: 'historical',
                sourceIds: ['S99'],
                evidenceQuotes: [{
                  sourceId: 'S99',
                  quote: 'An invented quote that has enough characters.',
                }],
                status: 'supported',
                explanation: 'A marker is present.',
              }],
              dimensions: [
                { name: 'intent_satisfaction', status: 'met', explanation: 'Answers the request.' },
                { name: 'completeness', status: 'met', explanation: 'Provides a date.' },
              ],
              deficiencies: [],
              correctiveAction: null,
              retryJustified: false,
              deliverComplete: true,
            }))
            : successfulReviewEvents();
        }
        if (isCorrectionCall(messages)) {
          return providerEvents('correction', 'The event date could not be verified.');
        }
        return providerEvents('answer', 'The event occurred in 1642 [S99].');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'research', question: 'Research the event date.' }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);
    const answer = events.filter((event) => event.type === 'token').map((event) => event.text).join('');

    expect(answer).toContain('The event date could not be verified.');
    expect(answer).not.toContain('[S99]');
    expect(answer).toContain('Unavailable source markers were removed');
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'source_markers_unmatched',
    });
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('delivers the useful draft without technical review text when review is unavailable', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) throw new Error('review provider unavailable');
        return providerEvents('answer', 'A useful answer based on supplied context.');
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'study',
        question: 'Explain the supplied passage.',
        context: [{
          sourceType: 'scripture',
          label: 'John 3:16',
          content: 'For God so loved the world, that he gave his only begotten Son.',
        }],
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);
    const answer = events.filter((event) => event.type === 'token').map((event) => event.text).join('');

    expect(answer).toContain('A useful answer based on supplied context.');
    expect(answer).not.toContain('Independent source and answer-quality review was unavailable');
    expect(answer).not.toContain('material claims should be treated as unverified');
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'answer_review_unavailable',
    });
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('persists only evidence-backed citations using the retrieved source excerpt', async () => {
    const clientFetch = globalThis.fetch.bind(globalThis);
    let storedAnswer = '';
    const savedCitations: Array<Parameters<GatewayPersistence['saveCitation']>[2]> = [];
    const citationConfig: GatewayConfig = {
      ...config,
      tavilyApiKey: 'search-key',
      tavilyBaseUrl: 'https://search.example.test',
    };
    vi.stubGlobal('fetch', async (input: string | URL | Request, init?: RequestInit) => {
      if (!String(input).endsWith('/search')) throw new Error('Unexpected non-search fetch');
      expect(init?.method).toBe('POST');
      return new Response(JSON.stringify({
        results: [{
          title: 'Archive report',
          url: 'https://archive.example.org/founding',
          content: 'The report states the archive was founded in 1680.',
        }],
      }), { status: 200 });
    });
    server = createGatewayServer(citationConfig, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role, content) => {
          if (role === 'assistant') storedAnswer = content;
          return 'assistant-message-1';
        },
        saveCitation: async (_userId, _messageId, citation) => {
          savedCitations.push(citation);
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          return providerEvents('review', JSON.stringify({
            claims: [{
              text: 'The archive was founded in 1680.',
              category: 'historical',
              sourceIds: ['S1'],
              evidenceQuotes: [{
                sourceId: 'S1',
                quote: 'The report states the archive was founded in 1680.',
              }],
              status: 'supported',
              explanation: 'The excerpt directly states the date.',
            }],
            dimensions: [
              { name: 'intent_satisfaction', status: 'met', explanation: 'Answers the date question.' },
              { name: 'completeness', status: 'met', explanation: 'Provides the requested date.' },
            ],
            deficiencies: [],
            correctiveAction: null,
            retryJustified: false,
            deliverComplete: true,
          }));
        }
        return providerEvents('answer', 'The archive was founded in 1680 [S1].');
      },
    });

    await listen(server);
    const response = await clientFetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'According to research sources, when was the archive founded?',
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(savedCitations).toHaveLength(1);
    expect(savedCitations[0]).toMatchObject({
      citationType: 'external_research',
      sourceType: 'research',
      source: null,
      reference: 'https://archive.example.org/founding',
      metadata: {
        schema_version: 1,
        evidence_kind: 'retrieved_source',
        display_label: 'Archive report',
        evidence_label: 'Archive report (https://archive.example.org/founding)',
        supporting_quote: 'The report states the archive was founded in 1680.',
        original_source_type: 'research',
        original_reference: 'https://archive.example.org/founding',
        external_source: {
          title: 'Archive report',
          url: 'https://archive.example.org/founding',
        },
      },
    });
    const storedBundle = storedAnswer.match(/\[\[EDEN_AI_SOURCE_BUNDLE_V1:([A-Za-z0-9_-]+)\]\]$/)?.[1];
    expect(storedBundle).toBeDefined();
    const bundle = JSON.parse(Buffer.from(storedBundle!, 'base64url').toString('utf8')) as {
      sources: Array<{ id: string; excerpt: string }>;
      review: { status: string; claims: Array<{ status: string; sourceIds: string[] }> };
    };
    expect(bundle.sources[0]).toMatchObject({
      id: 'S1',
      excerpt: 'The report states the archive was founded in 1680.',
    });
    expect(bundle.review).toMatchObject({
      status: 'pass',
      claims: [{ status: 'supported', sourceIds: ['S1'] }],
    });
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('persists Scripture context with distinct citation and source types', async () => {
    const savedCitations: Array<Parameters<GatewayPersistence['saveCitation']>[2]> = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveCitation: async (_userId, _messageId, citation) => {
          savedCitations.push(citation);
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? supportedContextReviewEvents()
        : providerEvents('answer', 'The passage says that God gave his Son.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Summarize John 3:16.',
        context: [{
          sourceType: 'scripture',
          label: 'John 3:16',
          content: 'For God so loved the world, that he gave his only begotten Son.',
          translation: 'KJV',
          source: 'local Bible database',
        }],
      }),
    });

    expect(response.status).toBe(200);
    expect(savedCitations).toHaveLength(1);
    expect(savedCitations[0]).toMatchObject({
      citationType: 'scripture',
      sourceType: 'scripture',
      source: 'local Bible database',
      reference: 'John 3:16',
      metadata: {
        schema_version: 1,
        evidence_kind: 'request_context',
        display_label: 'John 3:16',
        supporting_quote: 'For God so loved the world, that he gave his only begotten Son.',
        original_source_type: 'scripture',
        original_reference: 'John 3:16',
        context_evidence: {
          translation: 'KJV',
          source: 'local Bible database',
        },
      },
    });
  });

  it('runs one gap-directed Research round within provider and search budgets', async () => {
    const calls: Array<Array<{ role: string; content: string }>> = [];
    const requestedQueries: string[] = [];
    const clientFetch = globalThis.fetch.bind(globalThis);
    const researchConfig: GatewayConfig = {
      ...config,
      tavilyApiKey: 'search-key',
      tavilyBaseUrl: 'https://search.example.test',
    };
    vi.stubGlobal('fetch', async (input: string | URL | Request, init?: RequestInit) => {
      const requestUrl = String(input);
      if (!requestUrl.endsWith('/search')) throw new Error('Unexpected non-search fetch');
      const query = (JSON.parse(String(init?.body)) as { query: string }).query;
      requestedQueries.push(query);
      const path = query.includes('modern')
        ? 'modern'
        : query.includes('medieval') ? 'medieval' : 'early';
      return new Response(JSON.stringify({
        results: [{
          title: `${path} history`,
          url: `https://archive.example.org/${path}`,
          content: `Retrieved evidence about the ${path} period.`,
        }],
      }), { status: 200 });
    });
    server = createGatewayServer(researchConfig, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          calls.push(messages);
          return successfulReviewEvents();
        }
        calls.push(messages);
        if (calls.length === 1) {
          return providerEvents('planning', JSON.stringify({
            taskCategory: 'historical_research',
            objective: 'Trace historical development across periods',
            subject: 'Baptism in Christian history',
            deliverable: 'research_report',
            audience: 'academic',
            style: 'academic',
            requiredEvidence: ['historical_sources', 'academic_sources'],
            requiresCurrentInformation: false,
            subQuestions: ['What characterized early practice?', 'How did later practice change?'],
            searchQueries: ['early church baptism history', 'medieval baptism history'],
            confidence: 0.9,
            complexity: 4,
          }));
        }
        if (calls.length === 2) {
          return providerEvents('gap', JSON.stringify({
            searchQueries: ['modern baptism historical development'],
          }));
        }
        return providerEvents('answer', 'The evidence spans the periods [S3].');
      },
    });

    await listen(server);
    const response = await clientFetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'research',
        question: 'Investigate the historical development of baptism across the early church and medieval period.',
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(calls).toHaveLength(4);
    expect(requestedQueries).toHaveLength(4);
    expect(requestedQueries.some((query) => query.includes('modern'))).toBe(true);
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'research_follow_up_search_completed',
    });
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'source_markers_matched',
    });
    expect(events.find((event) => event.type === 'sources')).toMatchObject({
      status: 'available',
      sources: [{ id: 'S1' }, { id: 'S2' }, { id: 'S3' }],
    });
  });

  it('returns a focused Research answer without requiring a References section', async () => {
    const calls: string[] = [];
    const clientFetch = globalThis.fetch.bind(globalThis);
    const researchSources = Array.from({ length: 4 }, (_, index) => ({
      id: `S${index + 1}`,
      title: `Historical source ${index + 1}`,
      url: `https://archive.example.org/source-${index + 1}`,
      excerpt: `Evidence excerpt from source ${index + 1} establishing a distinct historical fact.`,
    }));
    const researchConfig: GatewayConfig = {
      ...config,
      tavilyApiKey: 'search-key',
      tavilyBaseUrl: 'https://search.example.test',
    };
    const taskPlan = JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Summarize the history of the early church',
      subject: 'Early church history',
      deliverable: 'research_report',
      audience: 'academic',
      style: 'academic',
      requiredEvidence: ['historical_sources', 'academic_sources'],
      requiresCurrentInformation: false,
      subQuestions: [],
      searchQueries: [],
      confidence: 0.9,
      complexity: 2,
    });
    const reviewedClaims = researchSources.map((source) => ({
      text: `A historical claim supported by ${source.id}.`,
      category: 'historical',
      sourceIds: [source.id],
      evidenceQuotes: [{
        sourceId: source.id,
        quote: source.excerpt,
      }],
      status: 'supported',
      explanation: 'The exact supplied excerpt supports this claim.',
    }));
    const reviewOutput = JSON.stringify({
      claims: reviewedClaims,
      dimensions: [
        { name: 'intent_satisfaction', status: 'met', explanation: 'Addresses the question.' },
        { name: 'completeness', status: 'met', explanation: 'Covers the requested scope.' },
      ],
      deficiencies: [],
      correctiveAction: null,
      retryJustified: false,
      deliverComplete: true,
    });
    vi.stubGlobal('fetch', async (input: string | URL | Request, init?: RequestInit) => {
      if (!String(input).endsWith('/search')) {
        throw new Error('Unexpected non-search fetch');
      }
      return new Response(JSON.stringify({
        results: researchSources.map((source) => ({
          title: source.title,
          url: source.url,
          content: source.excerpt,
          published_date: '2024-01-02',
        })),
      }), { status: 200 });
    });
    server = createGatewayServer(researchConfig, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        const prompt = messages[0]?.content ?? '';
        if (isReviewCall(messages)) {
          calls.push('review');
          return providerEvents('review', reviewOutput);
        }
        if (isCorrectionCall(messages)) {
          calls.push('correction');
          return providerEvents('correction', 'Unexpected correction call.');
        }
        if (prompt.includes('make a concise execution plan')) {
          calls.push('planning');
          return providerEvents('planning', taskPlan);
        }
        calls.push('generation');
        return providerEvents(
          'answer',
          'The supplied evidence supports this focused conclusion [S1][S3].',
        );
      },
    });

    await listen(server);
    const response = await clientFetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'research',
        depth: 'standard',
        question: 'Research early church history.',
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const answer = events.filter((event) => event.type === 'token')
      .map((event) => event.text)
      .join('');

    expect(response.status).toBe(200);
    expect(calls).toEqual(['planning', 'generation', 'review']);
    expect(answer).toContain('The supplied evidence supports this focused conclusion [S1][S3].');
    expect(answer).not.toContain('## References');
    expect(answer).not.toContain('complete References section');
  });

  it('updates the selected stored turn when an edited question is answered', async () => {
    const savedMessages: string[] = [];
    const replacedTurns: unknown[][] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveMessage: async (_userId, _conversationId, role) => {
          savedMessages.push(role);
          return 'message-1';
        },
        replaceMessageTurn: async (...args) => {
          replacedTurns.push(args);
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => providerEvents('ask', 'Revised answer'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Edited question',
        conversationId: '00000000-0000-4000-8000-000000000001',
        replaceSequenceNumber: 3,
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(savedMessages).toEqual([]);
    expect(replacedTurns).toHaveLength(1);
    expect(replacedTurns[0]?.slice(0, 4)).toEqual([
      'user-1',
      'conversation-1',
      3,
      'Edited question',
    ]);
    expect(replacedTurns[0]?.[4]).toContain('Revised answer');
    expect(replacedTurns[0]?.[4]).toContain('EDEN_AI_SOURCE_BUNDLE_V1:');
    expect(replacedTurns[0]?.slice(5)).toEqual([
      'ask',
      config.openRouterModels.ask,
    ]);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('does not complete when the provider emits no token', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => emptyProviderEvents(),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'No response', incognito: true }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(events.at(-1)).toMatchObject({
      type: 'error',
      outcome: 'failed',
      stage: 'provider_generation',
    });
    expect(events.some((event) => event.type === 'completed')).toBe(false);
    expect(events.some((event) => event.type === 'research_step' && event.step === 'generation_completed')).toBe(false);
  });

  it('delivers and labels a useful partial answer after provider interruption', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => interruptedProviderEvents(),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: '******', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'Interrupted response', incognito: true }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(events.some((event) =>
      ['token', 'draft_token', 'final_answer'].includes(String(event.type)) &&
      String(event.text).includes('partial answer'),
    )).toBe(true);
    expect(events.some((event) =>
      ['token', 'final_answer'].includes(String(event.type)) &&
      String(event.text).includes('This is a partial answer and may be incomplete.'),
    )).toBe(true);
    expect(events.at(-1)).toEqual({ type: 'completed' });
    expect(events.some((event) =>
      event.type === 'research_step' && event.step === 'generation_completed',
    )).toBe(true);
  });

  it('delivers a partial answer when the provider reports truncation', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => (async function* () {
        yield { type: 'token', text: 'Partial answer.' } as const;
        throw new ProviderIncompleteResponseError(
          config.openRouterModels.ask,
          true,
          'length',
        );
      })(),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Why is the answer incomplete?',
        incognito: true,
      }),
    });
    const events = (await response.text()).trim().split('\n')
      .map((line) => JSON.parse(line) as Record<string, unknown>);
    const terminalEvents = events.filter((event) =>
      event.type === 'completed' || event.type === 'error',
    );

    expect(events.some((event) =>
      event.type === 'token' && event.text === 'Partial answer.',
    )).toBe(true);
    expect(events.some((event) =>
      ['token', 'final_answer'].includes(String(event.type)) &&
      String(event.text).includes('This is a partial answer and may be incomplete.'),
    )).toBe(true);
    expect(terminalEvents).toEqual([{ type: 'completed' }]);
  });

  it('redacts provider credentials from logs and terminal errors', async () => {
    const errorLog = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => {
        throw new Error(
          'provider rejected api_key=secret-value Bearer hidden-token',
        );
      },
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'Answer directly.',
        incognito: true,
      }),
    });
    const responseBody = await response.text();
    const logs = errorLog.mock.calls.map(([message]) => String(message)).join('\n');

    expect(responseBody).toContain('"outcome":"failed"');
    expect(responseBody).not.toContain('secret-value');
    expect(responseBody).not.toContain('hidden-token');
    expect(logs).not.toContain('secret-value');
    expect(logs).not.toContain('hidden-token');
  });

  it('does not turn client-claimed verified context into citations', async () => {
    const savedCitations: Array<Parameters<GatewayPersistence['saveCitation']>[2]> = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveCitation: async (_userId, _messageId, citation) => {
          savedCitations.push(citation);
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => providerEvents(
        'ask',
        'John 3:160, John 3:16-18, and John 3:16 are discussed.',
      ),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: '******', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: 'What does John 3:16 mean?',
        context: [
          { sourceType: 'scripture', label: 'John 3:16', content: 'For God so loved...', verified: true },
          { sourceType: 'scripture', label: 'John 3:16', content: 'Duplicate text', verified: true },
          { sourceType: 'scripture', label: 'John 3:1', content: 'There was a man...', verified: true },
          { sourceType: 'scripture', label: 'Romans 8:1', content: 'There is therefore...', verified: true },
          { sourceType: 'scripture', label: 'John 3:17', content: 'Unverified supplied text', verified: false },
          { sourceType: 'note', label: 'John 3:16', content: 'My note', verified: false },
        ],
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(events.filter((event) => event.type === 'citation')).toEqual([]);
    expect(savedCitations).toEqual([]);
  });

  it('does not write account identifiers or request contents to telemetry logs', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const privateQuestion = 'private question content';
    const privateAnswer = 'private assistant content';
    const usageRecords: UsageRecord[] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => {
          usageRecords.push(record);
        },
      },
      authenticate: async () => ({ id: 'private-user-id', claims: {} }),
      provider: async () => providerEvents('ask', privateAnswer),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({
        mode: 'ask',
        question: privateQuestion,
        incognito: true,
      }),
    });
    await response.text();

    expect(info).toHaveBeenCalled();
    expect(usageRecords).toHaveLength(1);
    expect(usageRecords[0]).toMatchObject({
      userId: 'private-user-id',
      conversationId: null,
      status: 'completed',
    });
    const logMessage = info.mock.calls.map(([message]) => message).join('\n');
    expect(logMessage).not.toContain(privateQuestion);
    expect(logMessage).not.toContain(privateAnswer);
    for (const [message] of info.mock.calls) {
      expect(JSON.parse(message)).not.toHaveProperty('userId');
    }
  });

  it('correlates accepted client request IDs with backend telemetry', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const requestId = '123e4567-e89b-42d3-a456-426614174000';
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('ask', 'A concise answer.'),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: {
        authorization: 'Bearer test-token',
        'content-type': 'application/json',
        'x-eden-request-id': requestId,
      },
      body: JSON.stringify({
        mode: 'ask',
        question: 'A question that must not appear in logs.',
        incognito: true,
      }),
    });
    await response.text();
    await new Promise<void>((resolve) => setImmediate(resolve));

    expect(response.headers.get('access-control-allow-headers'))
      .toContain('x-eden-request-id');
    const telemetry = info.mock.calls
      .map(([message]) => JSON.parse(message) as Record<string, unknown>)
      .find((record) => record.type === 'eden_ai_performance');
    expect(telemetry).toMatchObject({
      requestId,
      status: 'completed',
    });
    expect(JSON.stringify(telemetry)).toContain('"clientRequestIdAccepted":true');
    expect(info.mock.calls.map(([message]) => message).join('\n'))
      .not.toContain('A question that must not appear in logs.');
  });
});

function createPersistence(): GatewayPersistence {
  return {
    resolveConversation: async () => 'conversation-1',
    saveMessage: async () => 'message-1',
    replaceMessageTurn: async () => undefined,
    saveCitation: async () => undefined,
    startResearch: async () => null,
    recordResearchEvent: async () => undefined,
    finalizeResearch: async (_userId, _sessionId, _state, _items, revision) =>
      revision + 1,
    loadInvestigation: async () => null,
    saveInvestigation: async (_userId, _sessionId, _state, _items, revision) =>
      revision + 1,
    recordUsage: async () => undefined,
  };
}

function isReviewCall(
  messages: Array<{ role: string; content: string }>,
): boolean {
  return messages[0]?.content.includes('Evaluate the draft against the user request') ?? false;
}

function isCorrectionCall(
  messages: Array<{ role: string; content: string }>,
): boolean {
  return messages[0]?.content.includes('Improve the draft once') ?? false;
}

function successfulReviewEvents(): AsyncIterable<ProviderStreamEvent> {
  return providerEvents('review', JSON.stringify({
    claims: [],
    dimensions: [
      { name: 'intent_satisfaction', status: 'met', explanation: 'The answer addresses the request.' },
      { name: 'completeness', status: 'met', explanation: 'The requested parts are covered.' },
    ],
    deficiencies: [],
    correctiveAction: null,
    retryJustified: false,
    deliverComplete: true,
  }));
}

function completedResearchProvider(
  messages: Array<{ role: string; content: string }>,
  quote: string,
  answer: string,
): AsyncIterable<ProviderStreamEvent> {
  const prompt = messages[0]?.content ?? '';
  if (isReviewCall(messages)) return completedResearchReviewEvents(quote);
  if (prompt.includes('Classify the request and make a concise execution plan')) {
    return providerEvents('planning', JSON.stringify({
      taskCategory: 'historical_research',
      objective: 'Answer the focused question using the supplied passage',
      subject: 'Supplied historical passage',
      deliverable: 'answer',
      audience: 'general',
      style: 'neutral',
      requiredEvidence: ['none'],
      requiresCurrentInformation: false,
      subQuestions: ['What does the supplied passage establish?'],
      searchQueries: [],
      confidence: 0.9,
      complexity: 1,
    }));
  }
  if (prompt.includes('Identify the single best next material')) {
    return providerEvents('action-plan', '{"action":null}');
  }
  return providerEvents('answer', answer);
}

function completedResearchReviewEvents(
  quote: string,
): AsyncIterable<ProviderStreamEvent> {
  return providerEvents('review', JSON.stringify({
    claims: [{
      text: 'The passage supports a limited interpretation.',
      category: 'interpretation',
      sourceIds: ['C1'],
      evidenceQuotes: [{ sourceId: 'C1', quote }],
      status: 'supported',
      explanation: 'The claim stays within the supplied passage.',
    }],
    dimensions: [
      { name: 'intent_satisfaction', status: 'met', explanation: 'Addresses the question.' },
      { name: 'completeness', status: 'met', explanation: 'Covers the requested scope.' },
    ],
    deficiencies: [],
    correctiveAction: null,
    retryJustified: false,
    deliverComplete: true,
  }));
}

function claimReviewEvents(
  status: 'unsupported' | 'contradicted',
  evidenceId: string,
  quote: string,
): AsyncIterable<ProviderStreamEvent> {
  const isContradicted = status === 'contradicted';
  return providerEvents('review', JSON.stringify({
    claims: [{
      text: 'A material historical claim.',
      category: 'historical',
      sourceIds: isContradicted ? [evidenceId] : [],
      evidenceQuotes: isContradicted ? [{ sourceId: evidenceId, quote }] : [],
      status,
      explanation: `The claim is ${status}.`,
    }],
    dimensions: [
      { name: 'intent_satisfaction', status: 'met', explanation: 'Addresses the request.' },
      { name: 'completeness', status: 'met', explanation: 'Covers the requested scope.' },
    ],
    deficiencies: [`The claim is ${status}.`],
    correctiveAction: 'Remove or qualify the material claim.',
    retryJustified: true,
    deliverComplete: true,
  }));
}

function supportedContextReviewEvents(): AsyncIterable<ProviderStreamEvent> {
  const quote = 'For God so loved the world, that he gave his only begotten Son.';
  return providerEvents('review', JSON.stringify({
    claims: [{
      text: 'The passage says that God gave his Son.',
      category: 'direct_quote',
      sourceIds: ['C1'],
      evidenceQuotes: [{ sourceId: 'C1', quote }],
      status: 'supported',
      explanation: 'The supplied passage contains this wording.',
    }],
    dimensions: [
      { name: 'intent_satisfaction', status: 'met', explanation: 'Summarizes the passage.' },
      { name: 'completeness', status: 'met', explanation: 'Covers the requested scope.' },
    ],
    deficiencies: [],
    correctiveAction: null,
    retryJustified: false,
    deliverComplete: true,
  }));
}

function correctionNeededReviewEvents(): AsyncIterable<ProviderStreamEvent> {
  return providerEvents('review', JSON.stringify({
    claims: [],
    dimensions: [
      { name: 'intent_satisfaction', status: 'missed', explanation: 'A requested detail is missing.' },
      { name: 'completeness', status: 'missed', explanation: 'The answer is incomplete.' },
    ],
    deficiencies: ['A requested detail is missing.'],
    correctiveAction: 'Add the missing requested detail.',
    retryJustified: true,
    deliverComplete: false,
  }));
}

function incompleteReviewEvents(): AsyncIterable<ProviderStreamEvent> {
  return providerEvents('review', JSON.stringify({
    claims: [],
    dimensions: [
      { name: 'intent_satisfaction', status: 'partial', explanation: 'The investigation remains incomplete.' },
      { name: 'completeness', status: 'partial', explanation: 'A material evidence gap remains.' },
    ],
    deficiencies: ['A material evidence gap remains.'],
    correctiveAction: 'Investigate the material evidence gap.',
    retryJustified: false,
    deliverComplete: false,
  }));
}

function limitedReviewEvents(): AsyncIterable<ProviderStreamEvent> {
  return providerEvents('review', JSON.stringify({
    claims: [],
    dimensions: [
      { name: 'intent_satisfaction', status: 'met', explanation: 'Answers the request.' },
      { name: 'completeness', status: 'partial', explanation: 'A limitation remains.' },
    ],
    deficiencies: [],
    correctiveAction: null,
    retryJustified: false,
    deliverComplete: true,
  }));
}

async function* providerEvents(
  mode: string,
  answer = `response for ${mode}`,
  inputTokens: number | null = 10,
  outputTokens: number | null = 3,
): AsyncIterable<ProviderStreamEvent> {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      const encoder = new TextEncoder();
      controller.enqueue(encoder.encode(`data: ${JSON.stringify({ choices: [{ delta: { content: answer } }] })}\n\n`));
      controller.enqueue(encoder.encode(`data: ${JSON.stringify({
        choices: [],
        usage: { prompt_tokens: inputTokens, completion_tokens: outputTokens },
      })}\n\ndata: [DONE]\n\n`));
      controller.close();
    },
  });
  yield* parseOpenAiStream(body);
}

async function* emptyProviderEvents(): AsyncIterable<ProviderStreamEvent> {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(new TextEncoder().encode('data: {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":0}}\n\ndata: [DONE]\n\n'));
      controller.close();
    },
  });
  yield* parseOpenAiStream(body);
}

async function* interruptedProviderEvents(): AsyncIterable<ProviderStreamEvent> {
  yield { type: 'token', text: 'partial answer' };
  throw new Error('AI provider stream ended before [DONE]');
}

function persistedVisibleAnswer(storedAnswer: string): string {
  return storedAnswer.replace(/\n\[\[EDEN_AI_SOURCE_BUNDLE_V1:[A-Za-z0-9_-]+\]\]$/, '');
}

function listen(server: ReturnType<typeof createGatewayServer>): Promise<void> {
  return new Promise((resolve) => server.listen(0, resolve));
}

function getPort(server: ReturnType<typeof createGatewayServer>): number {
  const address = server.address();
  if (!address || typeof address === 'string') throw new Error('Test server did not bind to a TCP port');
  return address.port;
}
