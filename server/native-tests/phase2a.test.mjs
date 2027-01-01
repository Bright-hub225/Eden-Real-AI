import assert from 'node:assert/strict';
import test from 'node:test';

import { buildEvidenceLedger, buildReviewMessages } from '../dist/answer_review.js';
import {
  createAuthoritativeConversationState,
  createAuthoritativeRequestUnderstanding,
  createWorkflowPlan,
  buildTaskPlanningMessages,
  planTaskUnderstanding,
} from '../dist/orchestration.js';
import { buildProviderMessages, parseEdenRequest } from '../dist/request.js';
import { rankRelevantSources, retrieveSources } from '../dist/source_retrieval.js';
import { createSemanticTaskPlan } from '../dist/semantic_intelligence.js';
import {
  recordRequestStage,
  RequestPerformanceTelemetry,
  withRequestPerformanceTelemetry,
} from '../dist/performance_telemetry.js';

const signal = new AbortController().signal;

function request(question, options = {}) {
  return parseEdenRequest({
    mode: options.mode ?? 'ask',
    question,
    ...(options.previousMessages ? { previousMessages: options.previousMessages } : {}),
  });
}

function mockConversationState(values = {}) {
  return {
    activeSubject: 'Paul',
    activeEntities: ['Paul'],
    activePassages: [],
    relatedSubjects: [],
    recentSubjects: ['Paul'],
    openQuestions: [],
    relevantConstraints: [],
    establishedClaims: [],
    evidenceReferences: [],
    topicLifecycle: 'continuing',
    ...values,
  };
}

test('straightforward questions stay deterministic; multi-part questions request planning', async () => {
  const direct = request('What does John 3:16 teach?');
  const directPlan = createWorkflowPlan(direct);
  assert.equal(directPlan.requiresTaskPlanning, false);
  assert.equal(createSemanticTaskPlan(direct).requiresModelAssistance, false);

  const multiPart = request(
    'Explain Acts 13:10, identify the important Greek expressions, explain their meaning, and discuss the historical setting.',
  );
  const semantic = createSemanticTaskPlan(multiPart);
  assert.equal(semantic.subTasks.length, 4);
  assert.equal(semantic.requiresModelAssistance, true);
  assert.equal(createWorkflowPlan(multiPart).requiresTaskPlanning, true);

  const complexFollowUp = request(
    'Compare that with what Paul taught earlier, and explain whether the two positions contradict each other.',
    {
      previousMessages: [{ role: 'user', content: 'Tell me about Paul.' }],
    },
  );
  const followUpPlan = createWorkflowPlan(complexFollowUp);
  assert.ok(['complex_follow_up', 'multi_part'].includes(
    createSemanticTaskPlan(complexFollowUp).assistanceReason,
  ));
  assert.equal(followUpPlan.requiresTaskPlanning, true);
  let assistanceCalls = 0;
  const assisted = await planTaskUnderstanding(
    complexFollowUp,
    followUpPlan,
    async () => {
      assistanceCalls += 1;
      return (async function* () {
        yield {
          type: 'token',
          text: JSON.stringify({
            taskCategory: 'comparative_analysis',
            objective: 'Compare the referenced teaching with Paul’s earlier teaching.',
            subject: 'The two teachings',
            deliverable: 'comparison',
            audience: 'general',
            style: 'neutral',
            requiredEvidence: ['comparative_evidence'],
            requiresCurrentInformation: false,
            subQuestions: ['Identify each teaching.', 'Compare their claims.'],
            searchQueries: ['compare the two teachings'],
            confidence: 0.82,
            complexity: followUpPlan.complexity,
          }),
        };
      })();
    },
    { apiKey: 'test', model: 'test', baseUrl: 'https://example.test', timeoutMs: 15000 },
    signal,
    true,
  );
  assert.equal(assisted.status, 'planned');
  assert.equal(assistanceCalls, 1);
});

test('Ask, Study, and Research retain different planning and retrieval purposes', () => {
  const question = 'Explain John 3:16.';
  const ask = createWorkflowPlan(request(question, { mode: 'ask' }));
  const studyRequest = request(question, { mode: 'study' });
  studyRequest.depth = 'deep';
  const study = createWorkflowPlan(studyRequest);
  const research = createWorkflowPlan(request(question, { mode: 'research' }));
  assert.equal(ask.retrievalStrategy, 'direct');
  assert.equal(ask.requiresTaskPlanning, false);
  assert.equal(study.retrievalStrategy, 'contextual');
  assert.equal(study.requiresTaskPlanning, true);
  assert.equal(research.retrievalStrategy, 'evidence_gathering');
  assert.equal(research.requiresTaskPlanning, true);
});

test('follow-ups resolve a clear person but preserve ambiguous antecedents', () => {
  const clear = request('Where was he born?', {
    previousMessages: [{ role: 'user', content: 'Tell me about Paul.' }],
  });
  const clearPlan = createSemanticTaskPlan(clear);
  assert.equal(clearPlan.followUpTarget, 'Paul');
  assert.match(clearPlan.resolvedQuestion, /Paul/);
  assert.equal(clearPlan.clarificationRequired, false);

  const noAntecedent = createSemanticTaskPlan(
    request('What was his relationship with David?'),
  );
  assert.equal(noAntecedent.clarificationRequired, true);
  assert.equal(noAntecedent.intent, 'clarification');
  const clarificationRequest = request('What was his relationship with David?');
  clarificationRequest.conversationState =
    createAuthoritativeConversationState(clarificationRequest);
  assert.equal(clarificationRequest.conversationState.resolution.clarificationRequired, true);
  clarificationRequest.authoritativeInterpretation = createAuthoritativeRequestUnderstanding(
    clarificationRequest,
    createWorkflowPlan(clarificationRequest),
  );
  assert.match(
    buildProviderMessages(clarificationRequest)[0].content,
    /Clarification required: yes/,
  );

  const ambiguous = request('Why did he do that?');
  const state = mockConversationState({
    activeEntities: ['Paul', 'Peter'],
    resolution: {
      status: 'ambiguous',
      originalExpression: 'he',
      candidates: ['Paul', 'Peter'],
      basis: 'multiple_person_antecedents',
      confidence: 'low',
      clarificationRequired: true,
    },
  });
  const ambiguousPlan = createSemanticTaskPlan(ambiguous, undefined, state);
  assert.equal(ambiguousPlan.followUpTarget, undefined);
  assert.equal(ambiguousPlan.clarificationRequired, true);
  assert.equal(ambiguousPlan.intent, 'clarification');
  assert.deepEqual(ambiguousPlan.followUpCandidates, ['Paul', 'Peter']);
  assert.equal(ambiguousPlan.requiresModelAssistance, false);
  const modelGuessedPlan = createSemanticTaskPlan(
    ambiguous,
    {
      semanticSource: 'model_assisted',
      semanticAssistanceStatus: 'planned',
      resolvedTask: 'Explain why Paul did that.',
      subTasks: ['Explain Paul’s action.'],
      confidence: 0.92,
    },
    state,
  );
  assert.equal(modelGuessedPlan.resolvedTask, 'Why did he do that?');
  assert.deepEqual(modelGuessedPlan.subTasks, []);
  assert.equal(modelGuessedPlan.confidence, 0.45);

  const pluralAmbiguous = createSemanticTaskPlan(
    request('Where did they go?'),
    undefined,
    mockConversationState({
      activeEntities: ['Paul', 'Peter'],
      resolution: {
        status: 'ambiguous',
        originalExpression: 'plural_person_pronoun',
        candidates: ['Paul', 'Peter'],
        basis: 'multiple_person_antecedents',
        confidence: 'low',
        clarificationRequired: true,
      },
    }),
  );
  assert.equal(pluralAmbiguous.clarificationRequired, true);
});

test('topic switches and reference corrections replace stale context', () => {
  const switchRequest = request('Now tell me about the Babylonian exile.');
  const switched = createSemanticTaskPlan(
    switchRequest,
    undefined,
    mockConversationState({ activeSubject: 'Romans 8:28', activeEntities: ['Romans 8:28'] }),
  );
  assert.equal(switched.followUpTarget, undefined);
  assert.equal(switched.passageTargets.length, 0);
  assert.ok(switched.entities.includes('Babylon'));

  const newStandaloneTopic = createSemanticTaskPlan(
    request('What is quantum physics?'),
    undefined,
    mockConversationState(),
  );
  assert.equal(newStandaloneTopic.followUpTarget, undefined);
  const resetState = createAuthoritativeConversationState(request(
    'What is quantum physics?',
    { previousMessages: [{ role: 'user', content: 'Tell me about Paul.' }] },
  ));
  assert.equal(resetState.topicLifecycle, 'switched');
  assert.equal(resetState.activeSubject, 'What is quantum physics?');
  assert.deepEqual(resetState.activeEntities, []);
  assert.deepEqual(resetState.relatedSubjects, []);
  assert.equal(
    createSemanticTaskPlan(request('Where was he born?'), undefined, resetState)
      .followUpTarget,
    undefined,
  );

  const statefulRequest = request('What is quantum physics?');
  statefulRequest.conversationState = mockConversationState({
    establishedClaims: [{
      text: 'Paul visited Rome.',
      origin: 'prior',
      evidenceReferences: ['S1'],
      verificationStatus: 'retrieved',
    }],
    evidenceReferences: ['S1'],
  });
  const normalizedState = createAuthoritativeConversationState(statefulRequest);
  assert.equal(normalizedState.activeSubject, 'What is quantum physics?');
  assert.deepEqual(normalizedState.activeEntities, []);
  assert.deepEqual(normalizedState.establishedClaims, []);
  assert.deepEqual(normalizedState.evidenceReferences, []);

  const relationshipFollowUp = createSemanticTaskPlan(
    request('What was his relationship with David?'),
    undefined,
    mockConversationState(),
  );
  assert.equal(relationshipFollowUp.followUpTarget, 'Paul');
  assert.match(relationshipFollowUp.resolvedQuestion, /Paul's relationship/);

  const correction = createSemanticTaskPlan(
    request('I meant Acts 13:10, not Acts 13:11.'),
    undefined,
    mockConversationState({ activeSubject: 'Acts 13:11', activeEntities: ['Acts 13:11'] }),
  );
  assert.equal(correction.correctionApplied, true);
  assert.deepEqual(correction.passageTargets, ['Acts 13:10']);
  assert.match(correction.resolvedTask, /Acts 13:10/);
  assert.doesNotMatch(correction.resolvedTask, /Acts 13:11/);
});

test('validated planner output becomes semantic task context, with deterministic failure fallback', async () => {
  const current = request(
    'Compare that with what Paul taught earlier, and explain whether the two positions contradict each other.',
    {
      mode: 'research',
      previousMessages: [{ role: 'user', content: 'Explain the earlier teaching.' }],
    },
  );
  const fallback = createWorkflowPlan(current);
  const planningPrompt = buildTaskPlanningMessages(current, fallback)[0].content;
  assert.match(planningPrompt, /confidence/);
  assert.match(planningPrompt, /0\.65/);
  const modelOutput = {
    taskCategory: 'comparative_analysis',
    objective: 'Compare the teachings and assess whether they conflict.',
    subject: 'Paul and the prior teaching',
    deliverable: 'comparison',
    audience: 'academic',
    style: 'academic',
    requiredEvidence: ['comparative_evidence', 'conversation_context'],
    requiresCurrentInformation: false,
    subQuestions: ['Identify the earlier teaching.', 'Compare the two positions.'],
    searchQueries: ['Paul teaching comparison'],
    confidence: 0.86,
    complexity: 3,
  };
  let calls = 0;
  const provider = async (_messages, config) => {
    calls += 1;
    assert.equal(config.timeoutMs, 15000);
    return (async function* () {
      yield { type: 'token', text: JSON.stringify(modelOutput) };
    })();
  };
  const planned = await planTaskUnderstanding(
    current,
    fallback,
    provider,
    { apiKey: 'test', model: 'test', baseUrl: 'https://example.test', timeoutMs: 15000 },
    signal,
    true,
  );
  assert.equal(calls, 1);
  assert.equal(planned.status, 'planned');
  assert.equal(planned.understanding.confidence, 0.86);
  const authoritative = createAuthoritativeRequestUnderstanding(current, planned.understanding);
  current.authoritativeInterpretation = {
    ...authoritative,
    semanticAssistanceStatus: planned.status,
  };
  const semantic = createSemanticTaskPlan(current, current.authoritativeInterpretation);
  assert.equal(semantic.semanticSource, 'model_assisted');
  assert.equal(semantic.resolvedTask, modelOutput.objective);
  assert.deepEqual(semantic.subTasks, [
    'Compare that with what Paul taught earlier',
    'and explain whether the two positions contradict each other',
    ...modelOutput.subQuestions,
  ]);

  const simple = request('What does John 3:16 teach?');
  let unnecessaryCalls = 0;
  const skipped = await planTaskUnderstanding(
    simple,
    createWorkflowPlan(simple),
    async () => {
      unnecessaryCalls += 1;
      throw new Error('must not be called');
    },
    { apiKey: 'test', model: 'test', baseUrl: 'https://example.test' },
    signal,
  );
  assert.equal(skipped.status, 'skipped');
  assert.equal(unnecessaryCalls, 0);

  for (const failingProvider of [
    async () => { throw new Error('provider unavailable'); },
    async () => { const error = new Error('provider timed out'); error.name = 'TimeoutError'; throw error; },
    async () => (async function* () { yield { type: 'token', text: 'not json' }; })(),
    async () => (async function* () {
      yield {
        type: 'token',
        text: JSON.stringify({ ...modelOutput, taskCategory: 'unsupported' }),
      };
    })(),
    async () => (async function* () { yield { type: 'token', text: 'x'.repeat(5001) }; })(),
  ]) {
    const result = await planTaskUnderstanding(
      current,
      fallback,
      failingProvider,
      { apiKey: 'test', model: 'test', baseUrl: 'https://example.test', timeoutMs: 15000 },
      signal,
      true,
    );
    assert.equal(result.status, 'fallback');
    assert.equal(result.understanding.source, 'heuristic');
  }

  const lowConfidence = await planTaskUnderstanding(
    current,
    fallback,
    async () => (async function* () {
      yield {
        type: 'token',
        text: JSON.stringify({ ...modelOutput, confidence: 0.4 }),
      };
    })(),
    { apiKey: 'test', model: 'test', baseUrl: 'https://example.test', timeoutMs: 15000 },
    signal,
    true,
  );
  assert.equal(lowConfidence.status, 'fallback');
  assert.equal(lowConfidence.fallbackReason, 'low_confidence');
});

test('hybrid ranking prioritizes exact references and retains conflicting excerpts', async () => {
  const evidence = [
    {
      id: 'S1',
      title: 'John 3:15 context',
      url: 'https://example.test/john',
      excerpt: 'The surrounding chapter discusses the passage.',
      sourceFormat: 'section',
    },
    {
      id: 'S2',
      title: 'John 3:16',
      url: 'https://example.test/john',
      excerpt: 'The verse is interpreted as emphasizing divine love.',
      sourceFormat: 'full_document',
    },
    {
      id: 'S3',
      title: 'John 3:16 alternative interpretation',
      url: 'https://example.test/john',
      excerpt: 'This account disputes the interpretation in the other excerpt.',
    },
  ];
  const ranked = rankRelevantSources(evidence, 'Explain John 3:16');
  assert.equal(ranked.length, 3);
  assert.equal(ranked[0].id, 'S2');
  assert.ok(ranked[0].relevance.signals.includes('exact_biblical_reference'));
  assert.ok(ranked.find((source) => source.id === 'S1').relevance.signals.includes(
    'related_biblical_passage',
  ));
  assert.equal(new Set(ranked.map((source) => source.excerpt)).size, 3);

  const lookup = await retrieveSources(
    'ask',
    'What is the latest historical evidence for this topic?',
    { tavilyApiKey: 'test', tavilyBaseUrl: 'https://search.example.test' },
    async () => new Response(JSON.stringify({
      results: [
        { title: 'Report', url: 'https://example.test/report', content: 'Evidence supports claim A.' },
        { title: 'Report', url: 'https://example.test/report', content: 'Evidence contradicts claim A.' },
      ],
    }), { status: 200 }),
    undefined,
    { requiresCurrentInformation: true, queries: ['latest historical evidence'] },
  );
  assert.equal(lookup.sources.length, 2);
  assert.deepEqual(
    lookup.sources.map((source) => source.excerpt),
    ['Evidence supports claim A.', 'Evidence contradicts claim A.'],
  );
});

test('answer review receives resolved objectives and every deterministic subtask', () => {
  const current = request(
    'Explain Acts 13:10, identify the important Greek expressions, explain their meaning, and discuss the historical setting.',
  );
  const plan = createWorkflowPlan(current);
  const messages = buildReviewMessages(current, plan, 'A draft answer.', []);
  const payload = JSON.parse(messages[1].content);
  assert.equal(payload.semanticTask.intent, 'word_study');
  assert.equal(payload.semanticTask.subTasks.length, 4);
  assert.match(messages[0].content, /missing subparts/);
});

test('Greek expression analysis is word study while Greek mentions alone can remain historical', () => {
  const expressionAnalysis = createSemanticTaskPlan(request(
    'Explain Acts 13:10, identify the important Greek expressions, explain their meaning, and discuss the historical setting.',
  ));
  assert.equal(expressionAnalysis.intent, 'word_study');
  assert.ok(expressionAnalysis.secondaryIntents.includes('historical'));

  const lexicalAnalysis = createSemanticTaskPlan(request(
    'Explain the Greek word agape and its grammatical use in John 21.',
  ));
  assert.equal(lexicalAnalysis.intent, 'word_study');

  const historicalQuestion = createSemanticTaskPlan(request(
    'Discuss the historical setting of Acts 13:10 and note that Greek expressions were common in that period.',
  ));
  assert.equal(historicalQuestion.intent, 'historical');
});

test('retrieval relevance provenance reaches answer generation and review', () => {
  const current = request('Explain John 3:16.');
  const source = {
    id: 'S1',
    title: 'John 3:16 source',
    url: 'https://example.test/john-3-16',
    excerpt: 'Retrieved evidence.',
    sourceFormat: 'full_document',
    relevance: { score: 107, signals: ['exact_biblical_reference', 'entity_match'] },
  };
  current.externalSources = [source];
  const generated = buildProviderMessages(current)[0].content;
  assert.match(generated, /Deterministic relevance prioritization/);
  assert.match(generated, /completeness: full_record/);
  const ledger = buildEvidenceLedger(current, [source]);
  assert.deepEqual(ledger[0].relevance, source.relevance);
  const reviewMessages = buildReviewMessages(current, createWorkflowPlan(current), 'Answer.', ledger);
  assert.match(reviewMessages[1].content, /exact_biblical_reference/);
});

test('semantic invocation telemetry records safe counts and excludes request text', () => {
  const records = [];
  const telemetry = new RequestPerformanceTelemetry('phase2a-test', (record) => records.push(record));
  withRequestPerformanceTelemetry(telemetry, () => {
    recordRequestStage('semantic_assistance_decision', undefined, {
      mode: 'ask',
      semanticAssistanceStatus: 'invoked',
      invocationCount: 1,
      question: 'private user content',
    });
    recordRequestStage('semantic_assistance_result', undefined, {
      mode: 'ask',
      status: 'fallback',
      semanticAssistanceStatus: 'fallback',
      invocationCount: 1,
    });
    telemetry.finish('completed');
  });
  const result = JSON.parse(records[0]);
  assert.equal(result.stages[0].invocationCount, 1);
  assert.equal(result.stages[1].semanticAssistanceStatus, 'fallback');
  assert.doesNotMatch(records[0], /private user content/);
});
