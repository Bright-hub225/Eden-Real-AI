import { afterEach, describe, expect, it, vi } from 'vitest';
import { createGatewayServer } from './index.js';
import type { GatewayConfig } from './config.js';
import type { GatewayPersistence } from './persistence.js';
import { parseOpenAiStream, type ProviderStreamEvent } from './provider.js';
import { EDEN_MODE_CONTRACTS } from './request.js';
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
  openAiApiKey: 'provider-key',
  openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
  openAiBaseUrl: 'https://openrouter.ai/api/v1',
  edenAllowedOrigin: '*',
};

describe('Eden gateway mode streaming', () => {
  let server: ReturnType<typeof createGatewayServer> | undefined;

  afterEach(async () => {
    if (server) {
      await new Promise<void>((resolve, reject) => server?.close((error) => error ? reject(error) : resolve()));
      server = undefined;
    }
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('persists and completes a defensible conversation-scoped investigation', async () => {
    const savedStates: Array<{ status: string; stageCount: number }> = [];
    let completedSession: string | null = null;
    const persistence: GatewayPersistence = {
      ...createPersistence(),
      startResearch: async () => 'session-1',
      loadInvestigation: async () => null,
      saveInvestigation: async (_userId, _sessionId, state, _items, revision) => {
        savedStates.push({
          status: state.status,
          stageCount: state.stages.length,
        });
        return revision + 1;
      },
      completeResearch: async (_userId, sessionId) => {
        completedSession = sessionId;
      },
    };
    server = createGatewayServer(config, {
      persistence,
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => isReviewCall(messages)
        ? successfulReviewEvents()
        : providerEvents('ask', 'The sky appears blue because shorter blue wavelengths scatter more strongly.'),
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
    expect(savedStates.length).toBeGreaterThan(1);
    expect(savedStates.every((checkpoint) => checkpoint.stageCount === 1)).toBe(true);
    expect(savedStates.at(-1)?.status).toBe('completed');
    expect(completedSession).toBe('session-1');
    expect(events).toContainEqual(expect.objectContaining({
      type: 'research_step',
      step: 'investigation_checkpoint_saved',
    }));
    expect(events.find((event) =>
      event.type === 'research_step' &&
      event.step === 'generation_completed',
    )?.investigationStatus).toBe('completed');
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
    const persistence = createPersistence();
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
    expect(capturedMessages).toHaveLength(2);
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'source_markers_not_used',
    });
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
    const usageRecords: Array<{ inputTokens: number | null; outputTokens: number | null }> = [];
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
      complexity: 4,
    });
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        recordUsage: async (record) => {
          usageRecords.push({
            inputTokens: record.inputTokens,
            outputTokens: record.outputTokens,
          });
        },
      },
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          calls.push(messages);
          return successfulReviewEvents();
        }
        calls.push(messages);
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
        question: 'Provide a comprehensive analysis of the historical development of this doctrine and compare the major interpretations.',
      }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(calls).toHaveLength(3);
    expect(calls[0]?.[0]?.content).toContain('make a concise execution plan');
    expect(calls[1]?.[0]?.content).toContain('"taskCategory":"historical_research"');
    expect(calls[2]?.[0]?.content).toContain('Evaluate the draft against the user request');
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'task_planning_completed',
    });
    expect(events.filter((event) => event.type === 'token').map((event) => event.text).join('')).toBe('A structured response.');
    expect(usageRecords).toContainEqual({ inputTokens: 30, outputTokens: 9 });
  });

  it('performs one bounded correction and re-review before streaming the answer', async () => {
    const calls: string[] = [];
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async (messages) => {
        if (isReviewCall(messages)) {
          calls.push('review');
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
          return providerEvents('correction', 'A corrected, balanced answer.');
        }
        calls.push('generation');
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
    const reviewCompleteIndices = events.flatMap((event, index) =>
      event.type === 'research_step' && event.step === 'answer_review_completed' ? [index] : []);

    expect(calls).toEqual(['generation', 'review', 'correction', 'review']);
    expect(events.filter((event) => event.type === 'token')).toEqual([
      { type: 'token', text: 'A corrected, balanced answer.' },
    ]);
    expect(reviewCompleteIndices).toHaveLength(2);
    expect(tokenIndex).toBeGreaterThan(reviewCompleteIndices[1]!);
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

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

  it('delivers the useful draft with an explicit limitation when review is unavailable', async () => {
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
    expect(answer).toContain('Independent source and answer-quality review was unavailable');
    expect(events).toContainEqual({
      type: 'research_step',
      step: 'answer_review_unavailable',
    });
    expect(events.at(-1)).toEqual({ type: 'completed' });
  });

  it('persists only evidence-backed citations using the retrieved source excerpt', async () => {
    const clientFetch = globalThis.fetch.bind(globalThis);
    let storedAnswer = '';
    const savedCitations: Array<{
      label: string;
      content: string;
      sourceType: string;
      source?: string;
    }> = [];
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
    expect(savedCitations).toEqual([{
      label: 'Archive report (https://archive.example.org/founding)',
      content: 'The report states the archive was founded in 1680.',
      sourceType: 'research',
      source: 'https://archive.example.org/founding',
    }]);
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
      config.openAiModel,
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
    expect(events.at(-1)).toEqual({ type: 'error', message: 'Eden AI generation failed.' });
    expect(events.some((event) => event.type === 'completed')).toBe(false);
    expect(events.some((event) => event.type === 'research_step' && event.step === 'generation_completed')).toBe(false);
  });

  it('does not complete a partially streamed answer after provider interruption', async () => {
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
    expect(events.filter((event) => event.type === 'token')).toEqual([]);
    expect(events.at(-1)).toEqual({ type: 'error', message: 'Eden AI generation failed.' });
    expect(events.some((event) => event.type === 'completed')).toBe(false);
    expect(events.some((event) => event.type === 'research_step' && event.step === 'generation_completed')).toBe(false);
  });

  it('does not turn client-claimed verified context into citations', async () => {
    const savedCitations: string[] = [];
    server = createGatewayServer(config, {
      persistence: {
        ...createPersistence(),
        saveCitation: async (_userId, _messageId, citation) => {
          savedCitations.push(citation.label);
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
    server = createGatewayServer(config, {
      persistence: createPersistence(),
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
    completeResearch: async () => undefined,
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

async function* providerEvents(mode: string, answer = `response for ${mode}`): AsyncIterable<ProviderStreamEvent> {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      const encoder = new TextEncoder();
      controller.enqueue(encoder.encode(`data: ${JSON.stringify({ choices: [{ delta: { content: answer } }] })}\n\n`));
      controller.enqueue(encoder.encode('data: {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":3}}\n\ndata: [DONE]\n\n'));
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

function listen(server: ReturnType<typeof createGatewayServer>): Promise<void> {
  return new Promise((resolve) => server.listen(0, resolve));
}

function getPort(server: ReturnType<typeof createGatewayServer>): number {
  const address = server.address();
  if (!address || typeof address === 'string') throw new Error('Test server did not bind to a TCP port');
  return address.port;
}
