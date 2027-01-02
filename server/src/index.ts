import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { createHash } from 'node:crypto';
import { performance } from 'node:perf_hooks';
import { AuthenticationError, verifySupabaseToken } from './auth.js';
import { OPENROUTER_BASE_URL, type GatewayConfig } from './config.js';
import { ProviderEmptyResponseError, ProviderIncompleteResponseError, ProviderRequestError, streamProviderAnswer, type ProviderStreamEvent } from './provider.js';
import { handleAdminModelConfigurationRequest } from './admin_model_config.js';
import {
  ModelConfigurationDisabledError,
  RuntimeModelConfiguration,
} from './model_config.js';
import { buildProviderMessages, parseEdenRequest, RequestValidationError, type EdenMode, type EdenRequest } from './request.js';
import { extractUploadedDocuments } from './document_extraction.js';
import { AccessDeniedError, createRequestId, InvestigationRevisionConflictError, isPostgresInteger, SupabasePersistenceError, type GatewayPersistence, type InvestigationItem, type ProviderCallUsage, type RequestLifecycleStatus, type UsageErrorCode, type UsageRecord } from './persistence.js';
import {
  findUnmatchedSourceMarkers,
  mergeSourceLookups,
  planSearchQueries,
  retrieveSources,
  shouldRetrieveSources,
  type RetrievedSource,
} from './source_retrieval.js';
import {
  createWorkflowPlan,
  ExecutionBudget,
  planResearchFollowUp,
  planTaskUnderstanding,
  requiresAskSemanticPlanning,
  shouldUseExternalEvidence,
  studyRetrievalQuestion,
  createAuthoritativeRequestUnderstanding,
  createAuthoritativeConversationState,
  ProviderCallBudgetExceededError,
  type WorkflowPlan,
} from './orchestration.js';
import {
  buildCorrectionMessages,
  buildEvidenceLedger,
  buildReviewMessages,
  findAskFormatViolations,
  findResearchEvidenceIntegrityViolations,
  findResearchFormatViolations,
  findStudyFormatViolations,
  parseAnswerReview,
  unavailableAnswerReview,
  type AnswerReview,
  type EvidenceRecord,
} from './answer_review.js';
import {
  assessInvestigationCompletion,
  beginInvestigationStage,
  buildHierarchicalSynthesis,
  completeInvestigationStage,
  createInvestigation,
  finishInvestigationStage,
  formatInvestigationMemory,
  markEvidenceExamined,
  markEvidenceSelected,
  nextPendingInvestigationAction,
  prepareInvestigationForContinuation,
  queueInvestigationAction,
  recordDiscoveredEvidence,
  recordInvestigationContradiction,
  recordInvestigationFindings,
  updateInvestigationAction,
  type InvestigationEvidence,
  type InvestigationFinding,
  type InvestigationContradiction,
  type InvestigationState,
} from './investigation.js';
import {
  instrumentPersistence,
  measureRequestStage,
  recordRequestStage,
  RequestPerformanceTelemetry,
  withProviderStage,
  withRequestPerformanceTelemetry,
} from './performance_telemetry.js';
import {
  createSemanticTaskPlan,
  extractPassageTargets,
  hasAskFollowUpCue,
  type SemanticTaskPlan,
} from './semantic_intelligence.js';

const MAX_BODY_BYTES = 15 * 1024 * 1024;
const MAX_WORKFLOW_DURATION_MS = 300_000;
const RESEARCH_ANSWER_TIMEOUT_MS = 60_000;
const RESEARCH_ACTION_PLANNING_TIMEOUT_MS = 30_000;
const MAX_STUDY_FOLLOW_UP_ACTIONS = 2;
// Permit several evidence-driven revisions without letting the gap loop dominate a request.
const MAX_RESEARCH_REVISION_ITERATIONS = 3;

type ProviderStage =
  | 'task_understanding'
  | 'investigation_action_planning'
  | 'answer_generation'
  | 'answer_review'
  | 'answer_correction'
  | 'answer_re_review'
  | 'review_gap_action_planning'
  | 'review_gap_answer_revision';

function outputTokenLimitFor(
  stage: ProviderStage,
  mode: EdenMode,
  limits: GatewayConfig['openRouterOutputTokenLimits'],
): number {
  switch (stage) {
    case 'task_understanding':
    case 'investigation_action_planning':
    case 'review_gap_action_planning':
      return limits.planning;
    case 'answer_review':
    case 'answer_re_review':
      return limits.review;
    case 'answer_correction':
    case 'review_gap_answer_revision':
      return limits.correction;
    case 'answer_generation':
      return limits.answer[mode];
  }
}

export type GatewayDependencies = {
  persistence: GatewayPersistence;
  provider?: typeof streamProviderAnswer;
  authenticate?: typeof verifySupabaseToken;
  modelConfiguration?: RuntimeModelConfiguration;
  scheduleWorkflowTimeout?: (
    callback: () => void,
    delayMs: number,
  ) => ReturnType<typeof setTimeout>;
};

export function createGatewayServer(config: GatewayConfig, gatewayDependencies: GatewayDependencies) {
  const provider = gatewayDependencies.provider ?? streamProviderAnswer;
  const authenticate = gatewayDependencies.authenticate ?? verifySupabaseToken;
  const modelConfiguration = gatewayDependencies.modelConfiguration ??
    new RuntimeModelConfiguration(config.openRouterModels);
  const dependencies: GatewayDependencies = {
    ...gatewayDependencies,
    persistence: instrumentPersistence(gatewayDependencies.persistence),
  };
  const limiter = new InMemoryRateLimiter({
    maxConcurrentRequests: config.maxConcurrentRequests,
    maxConcurrentRequestsPerUser: config.maxConcurrentRequestsPerUser ?? 2,
    requestsPerMinutePerUser: config.requestsPerMinutePerUser ?? 20,
  });
  return createServer((request, response) => {
    setCors(response, config.edenAllowedOrigin);
    if (request.method === 'OPTIONS') return response.end();
    if (request.method === 'GET' && request.url === '/health') return writeJson(response, 200, { status: 'ok' });
    if (request.url?.startsWith('/api/admin/ai-config')) {
      void handleAdminModelConfigurationRequest(request, response, {
        authenticate: (authorization) => authenticate(authorization, config),
        modelConfiguration,
      }).then((handled) => {
        if (!handled && !response.headersSent && !response.writableEnded) {
          writeJson(response, 404, { error: 'Not found' });
        }
      }).catch((error) => {
        console.error(JSON.stringify({
          type: 'admin_model_configuration_handler_failed',
          errorName: error instanceof Error ? error.name : 'UnknownError',
        }));
        if (!response.headersSent && !response.writableEnded) {
          writeJson(response, 502, { error: 'Model configuration service unavailable' });
        }
      });
      return;
    }
    if (request.method !== 'POST' || request.url !== '/api/eden-ai/stream') return writeJson(response, 404, { error: 'Not found' });

    const clientRequestId = getClientRequestId(request);
    if (hasMalformedClientRequestId(request)) {
      writeJson(response, 400, {
        error: 'Invalid x-eden-request-id',
        errorCode: 'invalid_request_id',
      });
      return;
    }
    const requestId = clientRequestId ?? createRequestId();
    const telemetry = new RequestPerformanceTelemetry(requestId);
    const requestUsage = new RequestUsageAccumulator();
    const requestStatus = { value: 'failed' };
    const startedAt = Date.now();
    const requestMonotonicStartedAt = performance.now();
    let userId: string | undefined;
    let edenRequest: EdenRequest | undefined;
    let requestModel = config.openRouterModels.ask;
    let conversationId: string | null = null;
    let researchSessionId: string | null = null;
    let investigation: InvestigationState | undefined;
    let investigationRevision = 0;
    let investigationStageId: string | undefined;
    let currentStageEvidenceIds: string[] = [];
    let investigationPlannerFailed = false;
    let investigationPlannerCompleted = false;
    let researchRevisionLimitReached = false;
    let tokenCount = 0;
    let acquired = false;
    const abort = new AbortController();
    let workflowTimedOut = false;
    let workflowTimeout: ReturnType<typeof setTimeout> | undefined;
    let persistenceSetupMs: number | null = null;
    let sourceLookupMs: number | null = null;
    let preProviderMs: number | null = null;
    let providerSetupMs: number | null = null;
    let reviewStatus: string | undefined;
    let firstTokenMs: number | null = null;
    let firstMeaningfulTextMs: number | null = null;
    let visibleTextLength = 0;
    let heartbeat: ReturnType<typeof setInterval> | undefined;
    let failureStage = 'authentication';
    let terminalEventSent = false;
    let acceptedAnswer: string | undefined;
    let finalAnswerDelivered = false;
    let answerPersistenceStatus = 'unknown';
    let answerStatus: 'complete' | 'partial' | 'fallback' | 'failed' = 'complete';
    let requestLifecycleClaimed = false;
    let requestLifecycleStatus: RequestLifecycleStatus = 'in_progress';
    let requestLifecycleCompletionFailed = false;
    let providerLifecycleMarked = false;
    let researchPersistenceStatus = 'not_required';
    let citationPersistenceFailed = false;
    const sendTerminalEvent = (event: Record<string, unknown>): boolean => {
      if (terminalEventSent || response.destroyed || response.writableEnded) {
        return false;
      }
      writeEvent(response, event);
      terminalEventSent = true;
      response.end();
      return true;
    };
    const writeAnswerText = (
      eventType: 'token' | 'draft_token',
      text: string,
    ): boolean => {
      const responseWritable = !response.destroyed && !response.writableEnded;
      const shouldRecordFirstToken =
        responseWritable && firstTokenMs === null && text.trim().length > 0;
      const needsDrain = writeEvent(response, { type: eventType, text });
      if (shouldRecordFirstToken) {
        firstTokenMs = Math.round(
          performance.now() - requestMonotonicStartedAt,
        );
        recordRequestStage('backend_first_answer_token_emitted', undefined, {
          mode: edenRequest?.mode,
          stage: eventType,
        });
      }
      if (responseWritable &&
          firstMeaningfulTextMs === null &&
          text.trim().length > 0) {
        visibleTextLength += text.length;
        if (visibleTextLength >= 24 ||
            /[.!?][\s"'”’)\]]*$/.test(text)) {
          firstMeaningfulTextMs = Math.round(
            performance.now() - requestMonotonicStartedAt,
          );
          recordRequestStage('backend_first_meaningful_text_emitted', undefined, {
            mode: edenRequest?.mode,
            stage: eventType,
          });
        }
      }
      return needsDrain;
    };
    const updateRequestLifecycle = async (
      status: RequestLifecycleStatus,
      answerStatusValue: string,
      answerMessageId: string | null,
      answerText: string | null,
    ): Promise<void> => {
      if (!requestLifecycleClaimed ||
          !dependencies.persistence.completeRequestLifecycle) return;
      let lastError: unknown;
      for (let attempt = 0; attempt < 2; attempt += 1) {
        try {
          await dependencies.persistence.completeRequestLifecycle(
            userId!,
            requestId,
            status,
            answerStatusValue,
            answerMessageId,
            answerText,
          );
          requestLifecycleStatus = status;
          return;
        } catch (error) {
          lastError = error;
          if (attempt === 0) {
            await new Promise((resolve) => setTimeout(resolve, 25));
          }
        }
      }
      console.error(JSON.stringify({
        type: 'request_lifecycle_update_failed',
        requestId,
        status,
        errorName: lastError instanceof Error
          ? lastError.name
          : 'UnknownError',
      }));
      requestLifecycleCompletionFailed = true;
      throw lastError instanceof Error
        ? lastError
        : new Error('Request lifecycle completion failed');
    };

    return withRequestPerformanceTelemetry(telemetry, async () => {
    recordRequestStage('request_received', undefined, {
      clientRequestIdAccepted: clientRequestId !== null,
    });
    try {
      const user = await measureRequestStage(
        'authentication_completed',
        () => authenticate(request.headers.authorization ?? null, config),
      );
      userId = user.id;
      if (!limiter.acquire(userId)) {
        recordRequestStage('request_admission_rejected', undefined, {
          activeRequestCount: limiter.activeRequestCount,
        });
        throw new RateLimitError();
      }
      acquired = true;
      recordRequestStage('request_admission_acquired', undefined, {
        activeRequestCount: limiter.activeRequestCount,
      });
      failureStage = 'request_validation';
      edenRequest = await measureRequestStage(
        'request_validation_completed',
        async () => parseEdenRequest(await readJson(request)),
      );
      if (!edenRequest) throw new Error('Request validation did not produce an Eden request');
      const requestModelConfiguration = modelConfiguration.snapshot(edenRequest.mode);
      if (!requestModelConfiguration.enabled) {
        throw new ModelConfigurationDisabledError();
      }
      requestModel = config.openRouterModels[edenRequest.mode];
      answerPersistenceStatus = edenRequest.incognito ? 'not_required' : 'unknown';
      const deterministicPlanningStartedAt = performance.now();
      let workflowPlan = createWorkflowPlan(edenRequest);
      recordRequestStage(
        'deterministic_semantic_planning_completed',
        performance.now() - deterministicPlanningStartedAt,
        { mode: workflowPlan.mode, complexity: workflowPlan.complexity },
      );
      let workflowBudget = new ExecutionBudget(config.providerCallLimits[edenRequest.mode]);
      const providerForStage = (
        stage: ProviderStage,
        usage: RequestUsageAccumulator,
      ): typeof streamProviderAnswer =>
        (messages, providerConfig, signal) =>
          withProviderStage(stage, async () => {
            if (requestLifecycleClaimed &&
                !providerLifecycleMarked &&
                dependencies.persistence.markRequestLifecycleProviderStarted) {
              await dependencies.persistence.markRequestLifecycleProviderStarted(
                userId!,
                requestId,
              );
              providerLifecycleMarked = true;
            }
            try {
              workflowBudget.claimProviderCall(stage);
            } catch (error) {
              if (error instanceof ProviderCallBudgetExceededError) {
                recordRequestStage('provider_call_budget_rejected', undefined, {
                  providerStage: stage,
                  maximumCalls: error.maximumCalls,
                });
              }
              throw error;
            }
            const stageTokenLimit = outputTokenLimitFor(
              stage,
              edenRequest!.mode,
              config.openRouterOutputTokenLimits,
            );
            const boundedProviderConfig = {
              ...providerConfig,
              maxTokens: Math.min(providerConfig.maxTokens ?? stageTokenLimit, stageTokenLimit),
            };
            const usageCall = usage.beginCall(stage, boundedProviderConfig.model);
            let stream: AsyncIterable<ProviderStreamEvent>;
            try {
              stream = await provider(messages, boundedProviderConfig, signal);
            } catch (error) {
              const timedOut = error instanceof ProviderRequestError &&
                (error.errorName === 'TimeoutError' ||
                  error.errorName === 'AbortError');
              usageCall.finish(false, timedOut ? 'timeout' : 'failure');
              recordRequestStage('provider_model_call_failed', undefined, {
                provider: 'openrouter',
                providerStage: stage,
                providerModel: boundedProviderConfig.model,
                stageStatus: timedOut ? 'timed_out' : 'failed',
                ...(error instanceof ProviderRequestError && error.status
                  ? { providerHttpStatus: error.status }
                  : {}),
              });
              throw error;
            }
            return (async function* (): AsyncIterable<ProviderStreamEvent> {
              let completed = false;
              try {
                for await (const event of stream) {
                  if (event.type === 'usage') {
                    usageCall.add(
                      event.inputTokens,
                      event.outputTokens,
                      event.totalTokens,
                      event.costUsd,
                    );
                  }
                  yield event;
                }
                completed = true;
              } finally {
                usageCall.finish(completed, completed ? 'success' : 'failure');
                recordRequestStage(
                  completed
                    ? 'provider_model_call_succeeded'
                    : 'provider_model_call_failed',
                  undefined,
                  {
                    provider: 'openrouter',
                    providerStage: stage,
                    providerModel: boundedProviderConfig.model,
                    stageStatus: completed ? 'succeeded' : 'failed',
                  },
                );
              }
            })();
          });
      workflowTimeout = (gatewayDependencies.scheduleWorkflowTimeout ?? setTimeout)(() => {
        workflowTimedOut = true;
        abort.abort(new Error('Eden AI workflow time budget exceeded'));
        if (edenRequest?.mode === 'research' &&
            researchSessionId &&
            userId &&
            dependencies.persistence.enqueueInvestigationJob) {
          void dependencies.persistence.enqueueInvestigationJob(
            userId,
            researchSessionId,
            {
              objective: edenRequest.question,
              mode: edenRequest.mode,
              interruptedBy: 'workflow_timeout',
              requestedAt: new Date().toISOString(),
            },
          ).catch((error) => console.error(JSON.stringify({
            type: 'investigation_timeout_job_enqueue_failed',
            error: error instanceof Error ? error.message : 'unknown',
          })));
        }
      }, MAX_WORKFLOW_DURATION_MS);
      const requestForWorkflow = edenRequest;
      response.on('close', () => {
        if (!response.writableEnded &&
            edenRequest?.mode !== 'research') {
          abort.abort();
        }
        if (!response.writableEnded &&
            edenRequest?.mode === 'research' &&
            researchSessionId &&
            userId &&
            dependencies.persistence.enqueueInvestigationJob) {
          void dependencies.persistence.enqueueInvestigationJob(
            userId,
            researchSessionId,
            {
              objective: edenRequest.question,
              mode: edenRequest.mode,
              interruptedBy: 'client_disconnect',
              requestedAt: new Date().toISOString(),
            },
          ).catch((error) => console.error(JSON.stringify({
            type: 'investigation_disconnect_job_enqueue_failed',
            error: error instanceof Error ? error.message : 'unknown',
          })));
        }
      });
      request.on('aborted', () => abort.abort());
      response.writeHead(200, {
        'content-type': 'application/x-ndjson; charset=utf-8',
        'cache-control': 'no-cache',
        connection: 'keep-alive',
      });
      writeEvent(response, { type: 'started' });
      recordRequestStage('first_response_event_emitted', undefined, {
        eventType: 'started',
      });
      heartbeat = setInterval(() => {
        if (!abort.signal.aborted && !response.destroyed && !response.writableEnded) {
          writeEvent(response, { type: 'heartbeat' });
        }
      }, 15000);
      if (edenRequest.attachments?.length) {
        const attachments = edenRequest.attachments;
        edenRequest.documents = await measureRequestStage(
          'document_extraction',
          () => extractUploadedDocuments(attachments),
          {
            mode: edenRequest.mode,
            attachmentPresent: true,
            attachmentCount: attachments.length,
          },
        );
        delete edenRequest.attachments;
      }
      failureStage = 'conversation_setup';

      const lowRiskDirectAsk = isLowRiskSimpleAsk(edenRequest, workflowPlan) ||
        isLowRiskSimpleFollowUpAsk(edenRequest, workflowPlan);
      let sourceLookupStartedAt: number | undefined;
      let sourceLookupPromise: ReturnType<typeof retrieveSources> | undefined;
      const startSourceLookup = (
        searchPlan?: { requiresCurrentInformation?: boolean; queries?: string[] },
      ) => {
        if (!config.tavilyApiKey) {
          recordRequestStage('external_source_lookup_bypassed', 0, {
            mode: requestForWorkflow.mode,
            status: 'not_configured',
            reason: 'provider_not_configured',
          });
          return Promise.resolve<Awaited<ReturnType<typeof retrieveSources>>>({
            status: 'not_configured',
            sources: [],
          });
        }
        sourceLookupStartedAt = Date.now();
        const requiresCurrentInformation = searchPlan?.requiresCurrentInformation ?? false;
        const searchQuestion = studyRetrievalQuestion(requestForWorkflow);
        const searchQueries = planSearchQueries(
          requestForWorkflow.mode,
          searchQuestion,
          searchPlan?.queries,
        );
        if (shouldUseExternalEvidence(workflowPlan, requestForWorkflow, requiresCurrentInformation) &&
            searchQueries.length > 0) {
          workflowBudget.claimSearchRound(searchQueries.length);
        }
        const lookup = () => retrieveSources(
          requestForWorkflow.mode,
          searchQuestion,
          {
            tavilyApiKey: config.tavilyApiKey,
            tavilyBaseUrl: config.tavilyBaseUrl ?? 'https://api.tavily.com',
          },
          fetch,
          abort.signal,
          { requiresCurrentInformation, queries: searchQueries },
        );
        const shouldRunLookup = shouldUseExternalEvidence(
          workflowPlan,
          requestForWorkflow,
          requiresCurrentInformation,
        ) && searchQueries.length > 0;
        if (!shouldRunLookup) return lookup();
        return measureRequestStage(
          'external_source_lookup_pipeline',
          async () => {
            const result = await lookup();
            recordRequestStage('external_source_lookup_results', undefined, {
              mode: requestForWorkflow.mode,
              queryCount: searchQueries.length,
              sourceCount: result.sources.length,
              status: result.status,
            });
            return result;
          },
          {
            mode: requestForWorkflow.mode,
            queryCount: searchQueries.length,
          },
        );
      };
      if (!lowRiskDirectAsk &&
          (!workflowPlan.requiresTaskPlanning ||
           edenRequest.mode === 'study') &&
          !edenRequest.resumeInvestigationId) {
        failureStage = 'source_retrieval';
        sourceLookupPromise = startSourceLookup();
        failureStage = 'conversation_setup';
      } else if (lowRiskDirectAsk) {
        sourceLookupPromise = Promise.resolve<Awaited<ReturnType<typeof retrieveSources>>>({
          status: 'not_requested',
          sources: [],
        });
        recordRequestStage('low_risk_ask_fast_path_selected', undefined, {
          mode: edenRequest.mode,
          status: 'source_planning_skipped',
        });
      }
      const setupStartedAt = performance.now();
      const persistenceStartedAt = Date.now();
      const canSkipInvestigationSetup =
        edenRequest.mode === 'ask' &&
        !edenRequest.resumeInvestigationId &&
        lowRiskDirectAsk;
      const shouldInitializeInvestigation = !canSkipInvestigationSetup;
      if (dependencies.persistence.claimRequestLifecycle) {
        const lifecycleClaim = await dependencies.persistence.claimRequestLifecycle(
          userId,
          requestId,
          edenRequest.mode,
        );
        requestLifecycleClaimed = lifecycleClaim.claimed;
        requestLifecycleStatus = lifecycleClaim.status;
        if (!lifecycleClaim.claimed) {
          if (edenRequest.conversationId &&
              lifecycleClaim.conversationId &&
              edenRequest.conversationId !== lifecycleClaim.conversationId) {
            sendTerminalEvent({
              type: 'error',
              answerStatus: 'failed',
              outcome: 'failed',
              message: 'This request ID is already bound to a different conversation.',
              stage: 'request_idempotency_conflict',
            });
            return;
          }
          if (lifecycleClaim.status === 'completed' ||
              lifecycleClaim.status === 'partial' ||
              lifecycleClaim.status === 'fallback') {
            const replayText = lifecycleClaim.answerText?.trim();
            if (!replayText) {
              sendTerminalEvent({
                type: 'error',
                answerStatus: 'failed',
                outcome: 'failed',
                message: 'The previous Eden AI request has no replayable answer.',
                stage: 'request_idempotency',
              });
              return;
            }
            if (lifecycleClaim.conversationId) {
              writeEvent(response, {
                type: 'conversation',
                id: lifecycleClaim.conversationId,
              });
            }
            writeEvent(response, {
              type: edenRequest.mode === 'ask' ? 'token' : 'final_answer',
              text: replayText,
            });
            sendTerminalEvent({
              type: 'completed',
              answerStatus: lifecycleClaim.status === 'fallback'
                ? 'fallback'
                : lifecycleClaim.status === 'partial'
                  ? 'partial'
                  : lifecycleClaim.answerStatus ?? 'complete',
              persistenceStatus: 'saved',
            });
            return;
          }
          const alreadyProcessing = lifecycleClaim.status === 'in_progress';
          sendTerminalEvent({
            type: 'error',
            answerStatus: 'failed',
            outcome: alreadyProcessing ? 'failed' : 'incomplete',
            message: alreadyProcessing
              ? 'Eden AI is already processing this request.'
              : 'Eden AI cannot safely retry this interrupted request.',
            stage: 'request_idempotency',
          });
          return;
        }
      }
      conversationId = await dependencies.persistence.resolveConversation(
        userId,
        edenRequest,
      );
      if (conversationId &&
          requestLifecycleClaimed &&
          dependencies.persistence.bindRequestLifecycleConversation) {
        await dependencies.persistence.bindRequestLifecycleConversation(
          userId,
          requestId,
          conversationId,
        );
      }
      if (!lowRiskDirectAsk) {
        researchSessionId = shouldInitializeInvestigation
          ? await dependencies.persistence.startResearch(
            userId,
            edenRequest,
            conversationId,
          )
          : null;
        researchPersistenceStatus = researchSessionId ? 'saved' : 'not_required';
        if (researchSessionId) {
          const checkpoint = await dependencies.persistence.loadInvestigation(
            userId,
            researchSessionId,
          );
          if (edenRequest.resumeInvestigationId) {
            if (!checkpoint ||
                checkpoint.state.id !== edenRequest.resumeInvestigationId) {
              throw new AccessDeniedError();
            }
            if (checkpoint.state.mode !== edenRequest.mode) {
              throw new RequestValidationError(
                'Resume requests must match the saved investigation mode.',
              );
            }
            edenRequest.question = checkpoint.state.originalQuestion;
            workflowPlan = createWorkflowPlan(edenRequest);
            workflowBudget = new ExecutionBudget(
              config.providerCallLimits[edenRequest.mode],
            );
          }
          investigationRevision = checkpoint?.revision ?? 0;
          investigation = prepareInvestigationForContinuation(
            checkpoint?.state ?? createInvestigation({
            id: researchSessionId,
            originalQuestion: edenRequest.question,
            mode: edenRequest.mode,
            now: new Date().toISOString(),
            }),
            new Date().toISOString(),
            Boolean(edenRequest.resumeInvestigationId),
          );
          investigationStageId = requestId;
          investigation = beginInvestigationStage(investigation, {
            id: investigationStageId,
            purpose: `${edenRequest.mode} request: ${edenRequest.question}`,
          });
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
        }
      }
      if (conversationId && edenRequest.replaceSequenceNumber === undefined) {
        try {
          await dependencies.persistence.saveMessage(
            userId,
            conversationId,
            'user',
            edenRequest!.question,
            { mode: edenRequest.mode, requestId },
          );
        } catch (error) {
          if (!edenRequest.conversationId &&
              dependencies.persistence.deleteConversationIfEmpty) {
            try {
              await dependencies.persistence.deleteConversationIfEmpty(
                userId,
                conversationId,
              );
            } catch (cleanupError) {
              console.error(JSON.stringify({
                type: 'conversation_cleanup_failed',
                requestId,
                errorName: cleanupError instanceof Error
                  ? cleanupError.name
                  : 'UnknownError',
              }));
            }
          }
          throw error;
        }
      }
      persistenceSetupMs = Date.now() - persistenceStartedAt;
      recordRequestStage(
        'conversation_research_setup_completed',
        performance.now() - setupStartedAt,
        {
          mode: edenRequest.mode,
          investigationSetupSkipped: !shouldInitializeInvestigation,
          conversationType: edenRequest.incognito
            ? 'incognito'
            : conversationId
              ? 'existing'
              : 'new',
        },
      );
      recordRequestStage(
        'backend_persistence_setup_completed',
        persistenceSetupMs,
      );

      const planningEventWrites: Promise<void>[] = [];
      let taskUnderstanding: Awaited<ReturnType<typeof planTaskUnderstanding>>['understanding'] | undefined;
      let provisionalGenerationPromise: Promise<string> | undefined;
      let liveAnswerStreamed = false;
      let providerStreamInterrupted = false;
      let semanticAssistanceStatus: 'not_requested' | 'planned' | 'fallback' = 'not_requested';
      const startProvisionalGeneration = (
        understanding: Awaited<ReturnType<typeof planTaskUnderstanding>>['understanding'],
      ): Promise<string> => (async (): Promise<string> => {
        recordRequestStage('answer_generation_started', undefined, {
          mode: edenRequest!.mode,
          providerStage: 'answer_generation',
        });
        let answer = '';
        try {
          const stream = await providerForStage('answer_generation', requestUsage)(
            buildProviderMessages(
              edenRequest!,
              understanding,
              investigation
                ? formatInvestigationMemory(investigation)
                : undefined,
            ),
            {
              apiKey: config.openRouterApiKey,
              model: requestModel,
              timeoutMs: edenRequest!.mode === 'research'
                ? RESEARCH_ANSWER_TIMEOUT_MS
                : undefined,
            },
            abort.signal,
          );
          for await (const event of stream) {
            if (event.type !== 'token') continue;
            answer += event.text;
            if (event.text.length > 0) liveAnswerStreamed = true;
            if (!writeAnswerText(
              'draft_token',
              event.text,
            )) {
              await waitForResponseDrain(response, abort.signal);
            }
          }
        } catch (error) {
          if (abort.signal.aborted || response.destroyed || response.writableEnded) {
            throw error;
          }
          providerStreamInterrupted = true;
          if (answer.trim().length > 0) {
            answerStatus = 'partial';
          } else if (edenRequest!.mode === 'research') {
            answerStatus = 'fallback';
            answer = buildDeterministicResearchFallback(
              edenRequest!,
              { status: 'not_configured', sources: [] },
              investigation,
            );
          } else {
            throw error;
          }
        }
        return answer;
      })();
      recordRequestStage('semantic_assistance_decision', undefined, {
        mode: workflowPlan.mode,
        semanticAssistanceStatus: workflowPlan.requiresTaskPlanning
          ? 'invoked'
          : 'deterministic_only',
        invocationCount: workflowPlan.requiresTaskPlanning ? 1 : 0,
      });
      if (workflowPlan.requiresTaskPlanning) {
        failureStage = 'task_understanding';
        planningEventWrites.push(emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'task_planning_started',
          {
            mode: workflowPlan.mode,
            complexity: workflowPlan.complexity,
            ...(workflowPlan.mode === 'research'
              ? { strategy: 'deterministic_fallback' }
              : {}),
          },
          requestId,
        ));
        const planningPromise = workflowPlan.mode === 'research'
          ? Promise.resolve({
              understanding: workflowPlan,
              status: 'fallback' as const,
              fallbackReason: 'deterministic_fallback',
            })
          : measureRequestStage(
              'task_understanding_planning',
              () => planTaskUnderstanding(
                edenRequest!,
                workflowPlan,
                providerForStage('task_understanding', requestUsage),
                {
                  apiKey: config.openRouterApiKey,
                  model: requestModel,
                  timeoutMs: 15000,
                },
                abort.signal,
                true,
              ),
              { mode: workflowPlan.mode, providerStage: 'task_understanding' },
            );
        if (workflowPlan.mode === 'research') {
          recordRequestStage('task_understanding_planning_bypassed', 0, {
            mode: workflowPlan.mode,
            strategy: 'deterministic_fallback',
          });
        }
        if (workflowPlan.mode === 'research') {
          edenRequest.conversationState =
            edenRequest.conversationState ??
            createAuthoritativeConversationState(edenRequest);
          provisionalGenerationPromise = startProvisionalGeneration(workflowPlan);
        }
        const planning = await planningPromise;
        taskUnderstanding = planning.understanding;
        semanticAssistanceStatus = planning.status === 'planned'
          ? 'planned'
          : planning.status === 'fallback'
            ? 'fallback'
            : 'not_requested';
        recordRequestStage('semantic_assistance_result', undefined, {
          mode: workflowPlan.mode,
          status: planning.status,
          semanticAssistanceStatus,
          invocationCount: 1,
        });
        if (workflowPlan.mode === 'research') {
          edenRequest.researchPlanningStatus = planning.status === 'planned'
            ? 'planned'
            : 'fallback';
        }
        const planningStep = planning.status === 'planned'
          ? 'task_planning_completed'
          : 'task_planning_fallback';
        planningEventWrites.push(emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          planningStep,
          planning.status === 'fallback'
            ? { reason: planning.fallbackReason ?? 'provider_failure' }
            : { taskCategory: planning.understanding.taskCategory },
          requestId,
        ));
        if (planning.status === 'fallback') {
          console.warn(JSON.stringify({
            type: 'task_planning_fallback',
            requestId,
            mode: workflowPlan.mode,
            reason: planning.fallbackReason ?? 'provider_failure',
          }));
        }
      }
      edenRequest.conversationState =
        edenRequest.conversationState ??
        createAuthoritativeConversationState(edenRequest);
      const theologicalPlanningStartedAt = performance.now();
      const requestUnderstanding = createAuthoritativeRequestUnderstanding(
        edenRequest,
        taskUnderstanding ?? workflowPlan,
      );
      const authoritativeInterpretation = {
        ...requestUnderstanding,
        semanticAssistanceStatus,
      };
      const theologicalReasoning = authoritativeInterpretation.theologicalReasoning;
      recordRequestStage(
        'theological_reasoning_plan_created',
        performance.now() - theologicalPlanningStartedAt,
        {
          mode: workflowPlan.mode,
          theologicalApplicable: theologicalReasoning?.applicable ?? false,
          theologicalQuestionType: theologicalReasoning?.questionType ?? 'none',
          theologicalPositionCount: theologicalReasoning?.namedPositions.length ?? 0,
          theologicalCheckCount: theologicalReasoning?.interpretiveChecks.length ?? 0,
        },
      );
      edenRequest.authoritativeInterpretation = authoritativeInterpretation;
      if (investigation && investigationStageId) {
        investigation = {
          ...investigation,
          structuredInterpretation: {
            ...authoritativeInterpretation,
          },
          objectives: [
            ...new Set([
              ...investigation.objectives,
              authoritativeInterpretation.primaryIntent,
            ]),
          ],
          dimensions: [
            ...new Set([
              ...investigation.dimensions,
              ...authoritativeInterpretation.knowledgeDomains,
              ...(taskUnderstanding?.requiredEvidence ?? []),
            ]),
          ],
          unresolvedQuestions: [
            ...new Set([
              ...investigation.unresolvedQuestions,
              ...(taskUnderstanding?.subQuestions ?? []),
            ]),
          ],
          updatedAt: new Date().toISOString(),
        };
        investigationRevision = await persistInvestigation(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationRevision,
        );
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'investigation_understood',
          {
            investigationId: investigation.id,
            dimensions: investigation.dimensions,
            revision: investigationRevision,
          },
          requestId,
        );
      }
      failureStage = 'source_retrieval';
      const sourcePipelineStartedAt = performance.now();
      const sourceLookupRequest = sourceLookupPromise ?? startSourceLookup({
        requiresCurrentInformation: taskUnderstanding?.requiresCurrentInformation,
        queries: taskUnderstanding?.searchQueries,
      });
      let generatedAnswer = '';
      const streamSimpleAskLive = lowRiskDirectAsk;
      if (edenRequest.mode === 'ask') {
        provisionalGenerationPromise = Promise.resolve('');
      } else if (!provisionalGenerationPromise) {
        provisionalGenerationPromise = startProvisionalGeneration(
          taskUnderstanding ?? workflowPlan,
        );
      }
      let sourceLookup = await sourceLookupRequest;
      if (abort.signal.aborted) {
        requestStatus.value = workflowTimedOut ? 'timeout' : 'cancelled';
        sendTerminalEvent({
          type: 'error',
          answerStatus: 'failed',
          outcome: workflowTimedOut ? 'incomplete' : 'cancelled',
          message: workflowTimedOut
            ? 'Eden AI stopped before completing the answer.'
            : 'Eden AI request was cancelled.',
          stage: failureStage,
        });
        await checkpointInvestigationInterruption(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationStageId,
          investigationRevision,
          workflowTimedOut ? 'partially_completed' : 'interrupted',
          workflowTimedOut
            ? 'The gateway workflow deadline elapsed before retrieval completed.'
            : 'The request was cancelled before retrieval completed.',
        );
        return;
      }
      const taskCategory = taskUnderstanding?.taskCategory ??
        workflowPlan.taskCategory;
      const isWritingTask = taskCategory === 'writing' ||
        taskCategory === 'editing';
      const effectiveStudyComplexity =
        taskUnderstanding?.complexity ?? workflowPlan.complexity;
      const shouldPlanProgressively =
        !isWritingTask && (
        (edenRequest.mode === 'research' &&
          sourceLookup.status !== 'not_configured' &&
          sourceLookup.status !== 'failed' &&
          sourceLookup.status !== 'no_results') ||
        (edenRequest.mode === 'ask' &&
          shouldRetrieveSources(
            'ask',
            edenRequest.question,
            taskUnderstanding?.requiresCurrentInformation,
          ))
      );
      if (!shouldPlanProgressively) investigationPlannerCompleted = true;
      if (investigation && investigationStageId) {
        const stageId = investigationStageId;
        const initialEvidence = [
          ...(edenRequest.context ?? []).map((item) =>
            investigationEvidenceFromContext(item, stageId)),
          ...sourceLookup.sources.map((source) =>
            investigationEvidenceFromSource(source, stageId)),
        ];
        currentStageEvidenceIds = initialEvidence.map((item) => item.id);
        investigation = recordDiscoveredEvidence(
          investigation,
          investigationStageId,
          initialEvidence,
        );
        investigationRevision = await persistInvestigation(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationRevision,
        );
      }

      edenRequest.externalSources = sourceLookup.sources;
      edenRequest.sourceLookupStatus = sourceLookup.status;
      edenRequest.sourcesCheckedAt = sourceLookup.checkedAt;
      let studyFollowUpActionCount = 0;

      while (
        shouldPlanProgressively &&
        investigation &&
        investigationStageId &&
        !abort.signal.aborted
      ) {
        const stageId = investigationStageId;
        if (
          edenRequest.mode === 'study' &&
          studyFollowUpActionCount >= MAX_STUDY_FOLLOW_UP_ACTIONS
        ) {
          investigationPlannerCompleted = true;
          break;
        }
        let action = nextPendingInvestigationAction(investigation);
        if (!action) {
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'research_action_planning_started',
            {
              evidenceCount: investigation.evidence.length,
              findingCount: investigation.findings.length,
            },
            requestId,
          );
          const actionPlan = await measureRequestStage(
            'investigation_action_planning',
            () => planResearchFollowUp(
              edenRequest!,
              taskUnderstanding ?? workflowPlan,
              sourceLookup.sources,
              providerForStage('investigation_action_planning', requestUsage),
              {
                apiKey: config.openRouterApiKey,
                model: requestModel,
                timeoutMs: edenRequest!.mode === 'research'
                  ? RESEARCH_ACTION_PLANNING_TIMEOUT_MS
                  : undefined,
              },
              abort.signal,
              investigation,
            ),
            { mode: edenRequest.mode, providerStage: 'investigation_action_planning' },
          );
          if (actionPlan.status === 'fallback') {
            investigationPlannerFailed = true;
            edenRequest.researchGapAnalysisStatus = 'fallback';
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              'research_action_planning_failed',
              { reason: actionPlan.fallbackReason ?? 'provider_failure' },
              requestId,
            );
            break;
          }
          if (!actionPlan.action) {
            investigationPlannerCompleted = true;
            edenRequest.researchGapAnalysisStatus = 'completed';
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              'research_action_planning_completed',
              { nextAction: 'none' },
              requestId,
            );
            break;
          }
          const queued = queueInvestigationAction(
            investigation,
            stageId,
            actionPlan.action,
          );
          investigation = queued.state;
          if (!queued.inserted) {
            investigationPlannerCompleted = queued.action.status === 'completed';
            break;
          }
          action = queued.action;
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'research_action_planned',
            {
              actionId: action.id,
              objective: action.objective,
              question: action.question,
              entityOrPassage: action.entityOrPassage,
              requiredEvidenceCategory: action.requiredEvidenceCategory,
              rationale: action.rationale,
              expectedContribution: action.expectedContribution,
            },
            requestId,
          );
        }

        if (!action || action.status !== 'pending') break;
        investigation = updateInvestigationAction(
          investigation,
          action.id,
          stageId,
          'executing',
        );
        investigationRevision = await persistInvestigation(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationRevision,
        );
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'research_action_started',
          { actionId: action.id, question: action.question },
          requestId,
        );
        if (edenRequest.mode === 'study') {
          studyFollowUpActionCount += 1;
        }
        const followUpLookup = await retrieveSources(
          edenRequest.mode,
          action.searchQuery,
          {
            tavilyApiKey: config.tavilyApiKey,
            tavilyBaseUrl: config.tavilyBaseUrl ?? 'https://api.tavily.com',
          },
          fetch,
          abort.signal,
          {
            requiresCurrentInformation: true,
            queries: [action.searchQuery],
          },
        );
        if (abort.signal.aborted) {
          investigation = updateInvestigationAction(
            investigation,
            action.id,
            stageId,
            workflowTimedOut ? 'blocked' : 'cancelled',
            workflowTimedOut
              ? 'The gateway workflow deadline elapsed during retrieval.'
              : 'The request was cancelled during retrieval.',
          );
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
          break;
        }
        const knownSourceIds = new Set(
          sourceLookup.sources.map((source) =>
            `${source.url}\u0000${source.excerpt}`,
          ),
        );
        const newlyRetrievedSources = followUpLookup.sources.filter(
          (source) => !knownSourceIds.has(
            `${source.url}\u0000${source.excerpt}`,
          ),
        );
        sourceLookup = mergeSourceLookups(sourceLookup, followUpLookup);
        if (newlyRetrievedSources.length > 0) {
          const newlyDiscoveredEvidence = newlyRetrievedSources.map((source) =>
            investigationEvidenceFromSource(source, stageId));
          currentStageEvidenceIds = [
            ...new Set([
              ...currentStageEvidenceIds,
              ...newlyDiscoveredEvidence.map((item) => item.id),
            ]),
          ];
          investigation = recordDiscoveredEvidence(
            investigation,
            stageId,
            newlyDiscoveredEvidence,
          );
        }
        const actionBlocked = followUpLookup.status === 'failed' ||
          followUpLookup.status === 'not_configured' ||
          followUpLookup.status === 'no_results';
        const outcome = actionBlocked
          ? followUpLookup.status === 'no_results'
            ? 'The retrieval completed but returned no usable source.'
            : `The retrieval was blocked: ${followUpLookup.status}.`
          : newlyRetrievedSources.length > 0
            ? `Retrieved ${newlyRetrievedSources.length} additional source(s).`
            : 'Retrieval returned no source not already present in the investigation.';
        investigation = updateInvestigationAction(
          investigation,
          action.id,
          stageId,
          actionBlocked ? 'blocked' : 'completed',
          outcome,
        );
        investigationRevision = await persistInvestigation(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationRevision,
        );
        edenRequest.externalSources = sourceLookup.sources;
        edenRequest.sourceLookupStatus = sourceLookup.status;
        edenRequest.sourcesCheckedAt = sourceLookup.checkedAt;
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          actionBlocked ? 'research_action_blocked' : 'research_action_completed',
          {
            actionId: action.id,
            question: action.question,
            retrievalStatus: followUpLookup.status,
            discoveredCount: newlyRetrievedSources.length,
            outcome,
            revision: investigationRevision,
          },
          requestId,
        );
        if (followUpLookup.status === 'failed' ||
            followUpLookup.status === 'not_configured') {
          break;
        }
      }
      if (edenRequest.mode === 'study' && config.tavilyApiKey) {
        const seenQueries = new Set<string>();
        const studyFollowUpQueries = [
          ...(taskUnderstanding?.searchQueries ?? []),
          ...workflowPlan.searchQueries,
        ].map((query) => query.trim()).filter((query) => {
          const key = query.toLowerCase();
          if (!query || seenQueries.has(key)) return false;
          seenQueries.add(key);
          return true;
        }).slice(0, 2);
        if (
          (edenRequest.depth === 'deep' || effectiveStudyComplexity >= 3) &&
          studyFollowUpQueries.length > 0
        ) {
          const followUps = await Promise.all(
            studyFollowUpQueries.map((query) =>
              retrieveSources(
                'study',
                edenRequest!.question,
                {
                  tavilyApiKey: config.tavilyApiKey,
                  tavilyBaseUrl: config.tavilyBaseUrl ?? 'https://api.tavily.com',
                },
                fetch,
                abort.signal,
                {
                  requiresCurrentInformation:
                    taskUnderstanding?.requiresCurrentInformation,
                  queries: [query],
                },
              ),
            ),
          );
          for (const followUp of followUps) {
            sourceLookup = mergeSourceLookups(sourceLookup, followUp);
          }
          edenRequest.externalSources = sourceLookup.sources;
          edenRequest.sourceLookupStatus = sourceLookup.status;
          edenRequest.sourcesCheckedAt = sourceLookup.checkedAt;
        }
      }
      sourceLookupMs = Date.now() - (sourceLookupStartedAt ?? Date.now());
      recordRequestStage(
        'source_retrieval_pipeline_completed',
        performance.now() - sourcePipelineStartedAt,
        {
          mode: edenRequest.mode,
          sourceCount: sourceLookup.sources.length,
          status: sourceLookup.status,
        },
      );
      if (abort.signal.aborted) {
        requestStatus.value = workflowTimedOut ? 'timeout' : 'cancelled';
        sendTerminalEvent({
          type: 'error',
          answerStatus: 'failed',
          outcome: workflowTimedOut ? 'incomplete' : 'cancelled',
          message: workflowTimedOut
            ? 'Eden AI stopped before completing the answer.'
            : 'Eden AI request was cancelled.',
          stage: failureStage,
        });
        await checkpointInvestigationInterruption(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationStageId,
          investigationRevision,
          workflowTimedOut ? 'partially_completed' : 'interrupted',
          workflowTimedOut
            ? 'The gateway workflow deadline elapsed during retrieval.'
            : 'The request was cancelled during retrieval.',
        );
        return;
      }
      if (investigation && investigationStageId) {
        const stageId = investigationStageId;
        const discoveredEvidence = [
          ...(edenRequest.context ?? []).map((item) =>
            investigationEvidenceFromContext(item, stageId)),
          ...sourceLookup.sources.map((source) =>
            investigationEvidenceFromSource(source, stageId)),
        ];
        currentStageEvidenceIds = discoveredEvidence.map((item) => item.id);
        investigation = recordDiscoveredEvidence(
          investigation,
          investigationStageId,
          discoveredEvidence,
        );
        investigationRevision = await persistInvestigation(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationRevision,
        );
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'investigation_evidence_stored',
          {
            discoveredCount: discoveredEvidence.length,
            storedCount: investigation.evidence.length,
            revision: investigationRevision,
          },
          requestId,
        );
      }
      edenRequest.externalSources = sourceLookup.sources;
      edenRequest.sourceLookupStatus = sourceLookup.status;
      edenRequest.sourcesCheckedAt = sourceLookup.checkedAt;
      writeEvent(response, {
        type: 'sources',
        status: sourceLookup.status,
        ...(sourceLookup.checkedAt ? { checkedAt: sourceLookup.checkedAt } : {}),
        sources: sourceLookup.sources.map(({ excerpt: _excerpt, ...source }) => source),
      });
      const requestContextCount = edenRequest.context?.length ?? 0;
      const lexicalRecordCount = edenRequest.context?.filter(
        (item) => item.sourceType === 'database',
      ).length ?? 0;
      const workflowProgress = workflowProgressFor(
        workflowPlan,
        requestContextCount,
        lexicalRecordCount,
        sourceLookup.sources.length,
      );
      planningEventWrites.push(emitResearch(
        response,
        dependencies.persistence,
        userId,
        researchSessionId,
        workflowProgress.step,
        workflowProgress.data,
        requestId,
      ));
      if (sourceLookup.status === 'failed' ||
          sourceLookup.status === 'not_configured' ||
          sourceLookup.status === 'partial') {
        console.warn(JSON.stringify({
          type: 'external_source_lookup',
          requestId,
          status: sourceLookup.status,
          mode: edenRequest.mode,
        }));
      }
      const generationStartedAt = Date.now();
      preProviderMs = generationStartedAt - startedAt;
      recordRequestStage(
        'pre_provider_work_completed',
        performance.now() - requestMonotonicStartedAt,
        {
          mode: edenRequest.mode,
          contextItemCount: edenRequest.context?.length ?? 0,
          contextSizeBytes: Buffer.byteLength(
            JSON.stringify(edenRequest.context ?? []),
            'utf8',
          ),
        },
      );
      failureStage = 'provider_generation';
      const researchEventWrites = [
        ...planningEventWrites,
        emitResearch(response, dependencies.persistence, userId, researchSessionId, 'request_started', {}, requestId),
        emitResearch(response, dependencies.persistence, userId, researchSessionId, 'context_processed', { count: edenRequest.context?.length ?? 0 }, requestId),
        emitResearch(response, dependencies.persistence, userId, researchSessionId, 'generation_started', {}, requestId),
      ];
      if (investigation && investigationStageId) {
        investigation = markEvidenceSelected(
          investigation,
          investigationStageId,
          currentStageEvidenceIds,
        );
        investigationRevision = await persistInvestigation(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationRevision,
        );
      }
      if (edenRequest.mode === 'ask') {
        const stream = await providerForStage('answer_generation', requestUsage)(
          buildProviderMessages(
            edenRequest!,
            taskUnderstanding,
            investigation
              ? formatInvestigationMemory(investigation)
              : undefined,
          ),
          {
            apiKey: config.openRouterApiKey,
            model: requestModel,
          },
          abort.signal,
        );
        try {
          for await (const event of stream) {
            if (event.type === 'token') {
              generatedAnswer += event.text;
              if (!writeAnswerText('token', event.text)) {
                await waitForResponseDrain(response, abort.signal);
              }
              if (event.text.length > 0) liveAnswerStreamed = true;
            }
          }
        } catch (error) {
          throw error;
        }
      } else {
        if (edenRequest.mode === 'research') {
          await provisionalGenerationPromise!;
          providerStreamInterrupted = false;
          const stream = await providerForStage('answer_generation', requestUsage)(
            buildProviderMessages(
              edenRequest!,
              taskUnderstanding ?? workflowPlan,
              investigation
                ? formatInvestigationMemory(investigation)
                : undefined,
            ),
            {
              apiKey: config.openRouterApiKey,
              model: requestModel,
              timeoutMs: RESEARCH_ANSWER_TIMEOUT_MS,
            },
            abort.signal,
          );
          try {
            for await (const event of stream) {
              if (event.type === 'token') {
                generatedAnswer += event.text;
              }
            }
          } catch (error) {
            if (abort.signal.aborted || response.destroyed || response.writableEnded) {
              throw error;
            }
            providerStreamInterrupted = true;
            if (generatedAnswer.trim().length > 0) {
              answerStatus = 'partial';
            } else {
              throw error;
            }
          }
        } else {
          generatedAnswer = await provisionalGenerationPromise!;
        }
      }

      const originalAnswer = generatedAnswer;
      let currentAcceptedAnswer = originalAnswer;
      if (originalAnswer.trim().length === 0) {
        throw new ProviderEmptyResponseError(requestModel, config.openRouterApiKey.trim().length > 0);
      }
      let evidence = buildEvidenceLedger(edenRequest!, sourceLookup.sources);
      const answerReviewPlan = taskUnderstanding
        ? { ...workflowPlan, ...taskUnderstanding }
        : workflowPlan;
      const unknownMarkers = findUnmatchedSourceMarkers(
        currentAcceptedAnswer,
        sourceLookup.sources,
      );
      const askFormatViolations = findAskFormatViolations(
        edenRequest!,
        currentAcceptedAnswer,
      );
      const researchEvidenceIntegrityViolations =
        findResearchEvidenceIntegrityViolations(edenRequest!, currentAcceptedAnswer);
      const researchFormatViolations =
        findResearchFormatViolations(edenRequest!, currentAcceptedAnswer);
      const studyFormatViolations =
        findStudyFormatViolations(edenRequest!, currentAcceptedAnswer);
      failureStage = 'answer_review';
      recordRequestStage('initial_answer_review_started');
      const optionalProviderReviewBypassed =
        edenRequest.mode === 'study' || edenRequest.mode === 'research';
      if (!lowRiskDirectAsk &&
          !optionalProviderReviewBypassed &&
          !(edenRequest.mode === 'research' && providerStreamInterrupted)) {
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'answer_review_started',
          { evidenceCount: evidence.length },
          requestId,
        );
      }
      let review: Awaited<ReturnType<typeof runAnswerReview>>;
      if (edenRequest.mode === 'research' && providerStreamInterrupted) {
        review = {
          result: {
            available: false,
            status: 'unavailable',
            claims: [],
            dimensions: [],
            deficiencies: ['The provider answer stream was interrupted, so independent review was not possible.'],
            retryJustified: false,
            deliverComplete: false,
          },
          usage: { inputTokens: null, outputTokens: null },
        };
        recordRequestStage('initial_answer_review_completed', 0, {
          mode: edenRequest.mode,
          providerStage: 'answer_review',
          success: false,
          status: 'skipped_provider_stream_interrupted',
        });
      } else if (lowRiskDirectAsk) {
        review = {
          result: {
            available: false,
            status: 'unavailable',
            claims: [],
            dimensions: [{ name: 'intent_satisfaction', status: 'met', explanation: 'Local simple-Ask checks found no evidence-sensitive gap.' }],
            deficiencies: ['Independent provider review was bypassed for a low-risk simple Ask request.'],
            retryJustified: false,
            deliverComplete: false,
          },
          usage: { inputTokens: null, outputTokens: null },
        };
        recordRequestStage('initial_answer_review_completed', 0, {
          mode: edenRequest.mode,
          providerStage: 'answer_review',
          success: true,
          status: 'local_bounded_review',
        });
      } else if (optionalProviderReviewBypassed) {
        review = {
          result: {
            ...unavailableAnswerReview(),
            deficiencies: [
              'Independent provider review was bypassed in the normal V1 Study/Research execution path.',
            ],
          },
          usage: { inputTokens: null, outputTokens: null },
        };
        recordRequestStage('initial_answer_review_completed', 0, {
          mode: edenRequest.mode,
          providerStage: 'answer_review',
          success: false,
          status: 'skipped_optional_provider_review',
        });
      } else {
        review = await measureRequestStage(
          'initial_answer_review_completed',
          () => runAnswerReview(
            providerForStage('answer_review', requestUsage),
            buildReviewMessages(
              edenRequest!,
              answerReviewPlan,
              currentAcceptedAnswer,
              evidence,
            ),
            evidence,
            currentAcceptedAnswer,
            {
              apiKey: config.openRouterApiKey,
              model: config.openRouterModels.review,
              timeoutMs: config.openRouterReviewTimeoutMs,
            },
            abort.signal,
            requestId,
          ),
          {
            mode: edenRequest.mode,
            providerStage: 'answer_review',
          },
        );
      }
      reviewStatus = review.result.status;
      if (!lowRiskDirectAsk) {
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          review.result.available ? 'answer_review_completed' : 'answer_review_unavailable',
          { status: review.result.status, claimCount: review.result.claims.length },
          requestId,
        );
      }
      const shouldCorrect = review.result.retryJustified ||
        unknownMarkers.length > 0 ||
        askFormatViolations.length > 0 ||
        researchEvidenceIntegrityViolations.length > 0 ||
        researchFormatViolations.length > 0 ||
        studyFormatViolations.length > 0;
      let candidateNotAccepted = false;
      if (shouldCorrect &&
          !(edenRequest.mode === 'research' && providerStreamInterrupted)) {
        failureStage = 'answer_correction';
        const correctionReview = withCorrectionIssue(
          review.result,
          unknownMarkers,
          askFormatViolations,
          researchEvidenceIntegrityViolations,
          researchFormatViolations,
          studyFormatViolations,
        );
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'answer_correction_started',
          { deficiencyCount: correctionReview.deficiencies.length },
          requestId,
        );
        recordRequestStage('answer_correction_started');
        const corrected = await measureRequestStage(
          'answer_correction_completed',
          () => runAnswerCorrection(
            providerForStage('answer_correction', requestUsage),
            buildCorrectionMessages(
              edenRequest!,
              currentAcceptedAnswer,
              correctionReview,
              evidence,
            ),
            {
              apiKey: config.openRouterApiKey,
              model: config.openRouterModels.review,
            },
            abort.signal,
            requestId,
          ),
          { mode: edenRequest.mode, providerStage: 'answer_correction' },
        );
        if (corrected.answer?.trim()) {
          const candidateAnswer = corrected.answer.trim();
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'answer_correction_completed',
            {},
            requestId,
          );
          failureStage = 'answer_re_review';
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            optionalProviderReviewBypassed
              ? 'answer_review_unavailable'
              : 'answer_review_started',
            {
              evidenceCount: evidence.length,
              correctionReview: true,
              ...(optionalProviderReviewBypassed
                ? { status: 'unavailable' }
                : {}),
            },
            requestId,
          );
          const candidateReview = optionalProviderReviewBypassed
            ? review
            : await measureRequestStage(
                'answer_re_review_completed',
                () => runAnswerReview(
                  providerForStage('answer_re_review', requestUsage),
                  buildReviewMessages(
                    edenRequest!,
                    answerReviewPlan,
                    candidateAnswer,
                    evidence,
                  ),
                  evidence,
                  candidateAnswer,
                  {
                    apiKey: config.openRouterApiKey,
                    model: config.openRouterModels.review,
                  },
                  abort.signal,
                  requestId,
                ),
                { mode: edenRequest.mode, providerStage: 'answer_re_review' },
              );
          const candidateViolations = findCandidateAcceptanceViolations(
            edenRequest!,
            candidateAnswer,
            sourceLookup.sources,
          );
          const selectedCandidate = optionalProviderReviewBypassed
            ? candidateViolations.length === 0
              ? { answer: candidateAnswer, accepted: true }
              : { answer: currentAcceptedAnswer, accepted: false }
            : selectAcceptedAnswer(
                currentAcceptedAnswer,
                candidateAnswer,
                candidateReview.result,
                candidateViolations,
              );
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            candidateReview.result.available
              ? 'answer_review_completed'
              : 'answer_review_unavailable',
            {
              status: candidateReview.result.status,
              claimCount: candidateReview.result.claims.length,
              correctionReview: true,
              candidateAccepted: selectedCandidate.accepted,
            },
            requestId,
          );
          if (selectedCandidate.accepted) {
            currentAcceptedAnswer = selectedCandidate.answer;
            review = candidateReview;
            candidateNotAccepted = false;
          } else {
            candidateNotAccepted = true;
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              'answer_correction_rejected',
              {
                reviewStatus: candidateReview.result.status,
                reviewAvailable: candidateReview.result.available,
                violationCount: candidateViolations.length,
              },
              requestId,
            );
          }
        } else {
          candidateNotAccepted = true;
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'answer_correction_failed',
            { reason: corrected.reason ?? 'empty_response' },
            requestId,
          );
        }
      }

      if (shouldPlanProgressively &&
          investigation &&
          investigationStageId &&
          edenRequest.mode === 'research') {
        const stageId = investigationStageId;
        const seenReviewGapActionIds = new Set<string>();
        let previousEvidenceCount = sourceLookup.sources.length;
        let researchRevisionIterations = 0;
        while (
          !providerStreamInterrupted &&
          !abort.signal.aborted &&
          review.result.available &&
          (!review.result.deliverComplete ||
            review.result.deficiencies.length > 0 ||
            review.result.claims.some((claim) =>
              claim.status === 'unsupported' ||
              claim.status === 'contradicted'))
        ) {
          if (researchRevisionIterations >= MAX_RESEARCH_REVISION_ITERATIONS) {
            researchRevisionLimitReached = true;
            break;
          }
          const reviewDeficiencies = [
            ...review.result.deficiencies,
            ...review.result.claims
              .filter((claim) =>
                claim.status === 'unsupported' ||
                claim.status === 'contradicted' ||
                claim.status === 'partially_supported')
              .map((claim) => `Unsupported or unresolved claim: ${claim.text}`),
          ];
          const gapPlan = await measureRequestStage(
            'review_gap_action_planning',
            () => planResearchFollowUp(
              edenRequest!,
              taskUnderstanding ?? workflowPlan,
              sourceLookup.sources,
              providerForStage('review_gap_action_planning', requestUsage),
              {
                apiKey: config.openRouterApiKey,
                model: config.openRouterModels.review,
                timeoutMs: edenRequest!.mode === 'research'
                  ? RESEARCH_ACTION_PLANNING_TIMEOUT_MS
                  : undefined,
              },
              abort.signal,
              investigation,
              reviewDeficiencies,
            ),
            { mode: edenRequest.mode, providerStage: 'review_gap_action_planning' },
          );
          if (gapPlan.status !== 'planned' || !gapPlan.action) break;
          const queued = queueInvestigationAction(
            investigation,
            stageId,
            gapPlan.action,
          );
          if (!queued.inserted || seenReviewGapActionIds.has(queued.action.id)) break;
          seenReviewGapActionIds.add(queued.action.id);
          investigation = queued.state;
          let action = queued.action;
          investigation = updateInvestigationAction(
            investigation,
            action.id,
            stageId,
            'executing',
          );
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'review_gap_retrieval_started',
            {
              actionId: action.id,
              deficiencies: reviewDeficiencies,
            },
            requestId,
          );
          const gapLookup = await retrieveSources(
            edenRequest.mode,
            action.searchQuery,
            {
              tavilyApiKey: config.tavilyApiKey,
              tavilyBaseUrl: config.tavilyBaseUrl ?? 'https://api.tavily.com',
            },
            fetch,
            abort.signal,
            {
              requiresCurrentInformation: true,
              queries: [action.searchQuery],
            },
          );
          const knownSources = new Set(
            sourceLookup.sources.map((source) =>
              `${source.url}\u0000${source.excerpt}`,
            ),
          );
          const newGapSources = gapLookup.sources.filter((source) =>
            !knownSources.has(`${source.url}\u0000${source.excerpt}`),
          );
          sourceLookup = mergeSourceLookups(sourceLookup, gapLookup);
          if (newGapSources.length > 0) {
            const gapEvidence = newGapSources.map((source) =>
              investigationEvidenceFromSource(source, stageId));
            investigation = recordDiscoveredEvidence(
              investigation,
              stageId,
              gapEvidence,
            );
          }
          investigation = updateInvestigationAction(
            investigation,
            action.id,
            stageId,
            newGapSources.length > 0 ? 'completed' : 'blocked',
            newGapSources.length > 0
              ? `Review-gap retrieval added ${newGapSources.length} source(s).`
              : `Review-gap retrieval returned no new evidence: ${gapLookup.status}.`,
          );
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
          edenRequest.externalSources = sourceLookup.sources;
          edenRequest.sourceLookupStatus = sourceLookup.status;
          edenRequest.sourcesCheckedAt = sourceLookup.checkedAt;
          evidence = buildEvidenceLedger(edenRequest!, sourceLookup.sources);
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            newGapSources.length > 0
              ? 'review_gap_retrieval_completed'
              : 'review_gap_retrieval_blocked',
            {
              actionId: action.id,
              discoveredCount: newGapSources.length,
              evidenceCount: evidence.length,
            },
            requestId,
          );
          if (newGapSources.length === 0 ||
              sourceLookup.sources.length === previousEvidenceCount) {
            break;
          }
          previousEvidenceCount = sourceLookup.sources.length;
          researchRevisionIterations += 1;
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'answer_review_started',
            { evidenceCount: evidence.length, reviewGapRetrieval: true },
            requestId,
          );
          const revisionReview = withCorrectionIssue(
            review.result,
            [],
            [],
            [],
            [],
            [],
          );
          recordRequestStage('review_gap_answer_revision_started');
          const revision = await measureRequestStage(
            'review_gap_answer_revision_completed',
            () => runAnswerCorrection(
              providerForStage('review_gap_answer_revision', requestUsage),
              buildCorrectionMessages(
                edenRequest!,
                currentAcceptedAnswer,
                revisionReview,
                evidence,
              ),
              {
                apiKey: config.openRouterApiKey,
                model: config.openRouterModels.review,
              },
              abort.signal,
              requestId,
            ),
            { mode: edenRequest.mode, providerStage: 'review_gap_answer_revision' },
          );
          const candidateAnswer = revision.answer?.trim();
          if (candidateAnswer) {
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              'answer_correction_completed',
              { source: 'review_gap_retrieval', evidenceCount: evidence.length },
              requestId,
            );
            recordRequestStage('answer_re_review_started');
            const candidateReview = await measureRequestStage(
              'answer_re_review_completed',
              () => runAnswerReview(
                providerForStage('answer_re_review', requestUsage),
                buildReviewMessages(
                  edenRequest!,
                  answerReviewPlan,
                  candidateAnswer,
                  evidence,
                ),
                evidence,
                candidateAnswer,
                {
                  apiKey: config.openRouterApiKey,
                  model: config.openRouterModels.review,
                },
                abort.signal,
                requestId,
              ),
              { mode: edenRequest.mode, providerStage: 'answer_re_review' },
            );
            const candidateViolations = findCandidateAcceptanceViolations(
              edenRequest!,
              candidateAnswer,
              sourceLookup.sources,
            );
            const selectedCandidate = selectAcceptedAnswer(
              currentAcceptedAnswer,
              candidateAnswer,
              candidateReview.result,
              candidateViolations,
            );
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              candidateReview.result.available
                ? 'answer_review_completed'
                : 'answer_review_unavailable',
              {
                status: candidateReview.result.status,
                claimCount: candidateReview.result.claims.length,
                reviewGapRetrieval: true,
                candidateAccepted: selectedCandidate.accepted,
              },
              requestId,
            );
            if (selectedCandidate.accepted) {
              currentAcceptedAnswer = selectedCandidate.answer;
              review = candidateReview;
              candidateNotAccepted = false;
            } else {
              candidateNotAccepted = true;
              await emitResearch(
                response,
                dependencies.persistence,
                userId,
                researchSessionId,
                'answer_revision_rejected',
                {
                  reviewStatus: candidateReview.result.status,
                  reviewAvailable: candidateReview.result.available,
                  violationCount: candidateViolations.length,
                },
                requestId,
              );
              if (!candidateReview.result.available) break;
            }
          } else {
            candidateNotAccepted = true;
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              'answer_correction_failed',
              { reason: revision.reason ?? 'empty_response' },
              requestId,
            );
            recordRequestStage('answer_re_review_started');
            const reassessment = await measureRequestStage(
              'answer_re_review_completed',
              () => runAnswerReview(
                providerForStage('answer_re_review', requestUsage),
                buildReviewMessages(
                  edenRequest!,
                  answerReviewPlan,
                  currentAcceptedAnswer,
                  evidence,
                ),
                evidence,
                currentAcceptedAnswer,
                {
                  apiKey: config.openRouterApiKey,
                  model: config.openRouterModels.review,
                },
                abort.signal,
                requestId,
              ),
              { mode: edenRequest.mode, providerStage: 'answer_re_review' },
            );
            review = reassessment;
            await emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              review.result.available
                ? 'answer_review_completed'
                : 'answer_review_unavailable',
              {
                status: review.result.status,
                claimCount: review.result.claims.length,
                reviewGapRetrieval: true,
              },
              requestId,
            );
          }
        }
      }

      const finalResearchEvidenceIntegrityViolations =
        findResearchEvidenceIntegrityViolations(
          edenRequest!,
          currentAcceptedAnswer,
        );
      const finalResearchFormatViolations =
        findResearchFormatViolations(edenRequest!, currentAcceptedAnswer);
      const finalStudyFormatViolations =
        findStudyFormatViolations(edenRequest!, currentAcceptedAnswer);
      if (
        finalResearchEvidenceIntegrityViolations.length > 0 ||
        finalResearchFormatViolations.length > 0 ||
        finalStudyFormatViolations.length > 0
      ) {
        review = {
          ...review,
          result: withCorrectionIssue(
            review.result,
            [],
            [],
            finalResearchEvidenceIntegrityViolations,
            finalResearchFormatViolations,
            finalStudyFormatViolations,
          ),
        };
      }
      if (finalResearchFormatViolations.length > 0) {
        currentAcceptedAnswer = removeResearchFormatHeadings(
          currentAcceptedAnswer,
        );
      }
      if (finalStudyFormatViolations.length > 0) {
        currentAcceptedAnswer = removeStudyFormatHeadings(
          currentAcceptedAnswer,
        );
      }

      const unmatchedSourceMarkers = findUnmatchedSourceMarkers(
        currentAcceptedAnswer,
        sourceLookup.sources,
      );
      if (unmatchedSourceMarkers.length > 0) {
        currentAcceptedAnswer = removeUnmatchedSourceMarkers(
          currentAcceptedAnswer,
          sourceLookup.sources,
        );
      }
      currentAcceptedAnswer = appendReviewDisclosure(
        currentAcceptedAnswer,
        review.result,
        workflowPlan,
        candidateNotAccepted,
        unmatchedSourceMarkers.length > 0,
      );
      const unreadableAttachmentCount = edenRequest.documents?.filter(
        (document) => document.status === 'unreadable',
      ).length ?? 0;
      const partialAttachmentCount = edenRequest.documents?.filter(
        (document) => document.status === 'partial' || document.truncated,
      ).length ?? 0;
      if (unreadableAttachmentCount > 0 || partialAttachmentCount > 0) {
        const notices = [
          unreadableAttachmentCount > 0
            ? `I could not read ${unreadableAttachmentCount} attached file${unreadableAttachmentCount === 1 ? '' : 's'}, so I did not use its contents.`
            : '',
          partialAttachmentCount > 0
            ? `Only part of ${partialAttachmentCount} attached file${partialAttachmentCount === 1 ? ' was' : 's were'} processed; information from omitted content may be missing.`
            : '',
        ].filter(Boolean);
        currentAcceptedAnswer += `\n\n**Attachment note:** ${notices.join(' ')}`;
      }
      if (providerStreamInterrupted) {
        currentAcceptedAnswer +=
          '\n\n**Response note:** The AI provider stream was interrupted. ' +
          'This is a partial answer and may be incomplete.';
      }
      const sourceMarkerCheckStep = unmatchedSourceMarkers.length > 0
        ? 'source_markers_unmatched'
        : /\[S\d+\]/.test(currentAcceptedAnswer)
          ? 'source_markers_matched'
          : 'source_markers_not_used';
      await emitResearch(
        response,
        dependencies.persistence,
        userId,
        researchSessionId,
        sourceMarkerCheckStep,
        {
          suppliedSourceCount: sourceLookup.sources.length,
          unmatchedMarkers: unmatchedSourceMarkers,
        },
        requestId,
      );
      let investigationStatus: InvestigationState['status'] | undefined;
      if (investigation && investigationStageId) {
        const stageId = investigationStageId;
        const evidenceIdsByReviewId = investigationEvidenceIdsByReviewId(
          edenRequest,
          sourceLookup.sources,
        );
        const examinedEvidenceIds = [...new Set(
          review.result.claims.flatMap((claim) =>
            claim.evidenceQuotes
              .map((quote) => evidenceIdsByReviewId.get(quote.sourceId))
              .filter((id): id is string => id !== undefined),
          ),
        )];
        if (examinedEvidenceIds.length > 0) {
          investigation = markEvidenceExamined(
            investigation,
            stageId,
            examinedEvidenceIds,
          );
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
        }
        const priorInvestigationFindings = investigation.findings;
        const supportedClaims = review.result.claims.filter((claim) =>
          claim.verificationStrength === 'exact_excerpt_checked' &&
          claim.evidenceQuotes.length > 0 &&
          claim.sourceIds.length > 0 &&
          claim.status !== 'unsupported' &&
          claim.status !== 'not_independently_verifiable',
        );
        const findings: InvestigationFinding[] = supportedClaims.flatMap(
          (claim, index) => {
            const evidenceIds = [...new Set(
              claim.evidenceQuotes
                .map((quote) => evidenceIdsByReviewId.get(quote.sourceId))
                .filter((id): id is string => id !== undefined),
            )];
            if (evidenceIds.length === 0) return [];
            const priorFindings = priorInvestigationFindings.filter(
              (finding) =>
                normalizeFindingStatement(finding.statement) ===
                normalizeFindingStatement(claim.text),
            );
            const finding: InvestigationFinding = {
              id: `${stageId}:claim:${index}`,
              statement: claim.text,
              evidenceIds,
              confidence: claim.status === 'supported'
                ? 'high'
                : claim.status === 'contradicted'
                  ? 'disputed'
                  : 'moderate',
              interpretation: claim.category === 'interpretation' ||
                claim.category === 'theological_inference',
              stageId,
              supersedesFindingIds: priorFindings.map((finding) => finding.id),
            };
            return [finding];
          },
        );
        if (findings.length > 0) {
          investigation = recordInvestigationFindings(
            investigation,
            stageId,
            findings,
          );
        }
        const sourceIdentityByEvidenceId = new Map(
          investigation.evidence.map((item) =>
            [item.id, item.sourceIdentity] as const),
        );
        investigation = {
          ...investigation,
          competingInterpretations: [
            ...new Set([
              ...investigation.competingInterpretations,
              ...review.result.claims
                .filter((claim) =>
                  claim.status === 'contradicted' ||
                  claim.status === 'partially_supported',
                )
                .map((claim) => claim.text),
            ]),
          ],
        };
        for (const claim of review.result.claims) {
          if (claim.status !== 'contradicted' &&
              claim.status !== 'partially_supported') {
            continue;
          }
          const evidenceIds = [...new Set(
            claim.evidenceQuotes
              .map((quote) => evidenceIdsByReviewId.get(quote.sourceId))
              .filter((id): id is string => id !== undefined),
          )];
          if (evidenceIds.length === 0) continue;
          const sourceIdentities = [...new Set(
            evidenceIds
              .map((id) => sourceIdentityByEvidenceId.get(id))
              .filter((identity): identity is string => Boolean(identity)),
          )];
          const kind: InvestigationContradiction['kind'] =
            claim.category === 'interpretation' ||
            claim.category === 'theological_inference'
              ? 'interpretive'
              : claim.category === 'historical'
                ? 'historical_account'
                : claim.category === 'academic'
                  ? 'unresolved'
                  : 'direct_factual';
          const identity = [
            claim.text,
            claim.explanation,
            ...evidenceIds.slice().sort(),
          ].join('\u0000');
          const contradiction: InvestigationContradiction = {
            id: `IC-${createHash('sha256').update(identity).digest('hex').slice(0, 24)}`,
            kind,
            claims: [claim.text],
            evidenceIds,
            sourceIdentities,
            context: claim.explanation,
            assessment: claim.status === 'contradicted'
              ? 'unresolved'
              : 'insufficient_evidence',
            rationale: claim.explanation,
            resolutionEvidenceNeeded: [
              `Independent evidence sufficient to assess: ${claim.text}`,
            ],
            independentSources: sourceIdentities.length > 1,
            stageId,
          };
          investigation = recordInvestigationContradiction(
            investigation,
            contradiction,
          );
        }
        investigation = buildHierarchicalSynthesis(
          investigation,
          stageId,
          currentAcceptedAnswer,
        );
        const reviewGaps = [
          ...review.result.deficiencies,
          ...review.result.claims
            .filter((claim) =>
              claim.status === 'unsupported' ||
              claim.status === 'partially_supported' ||
              claim.status === 'contradicted',
            )
            .map((claim) => `Claim needs further review: ${claim.text}`),
        ];
        const requiredEvidenceUnavailable =
          taskUnderstanding?.requiredEvidence.some((need) =>
            need === 'historical_sources' ||
            need === 'academic_sources' ||
            need === 'current_sources',
          ) === true &&
          (sourceLookup.status === 'failed' ||
            sourceLookup.status === 'not_configured' ||
            sourceLookup.status === 'partial');
        const currentQuestions = taskUnderstanding?.subQuestions ?? [];
        const currentQuestionKeys = new Set(
          currentQuestions.map(normalizeFindingStatement),
        );
        const previousQuestions = investigation.unresolvedQuestions.filter(
          (question) =>
            !currentQuestionKeys.has(normalizeFindingStatement(question)),
        );
        const remainingQuestions = [
          ...previousQuestions,
          ...(review.result.deliverComplete ? [] : currentQuestions),
          ...reviewGaps.map((gap) => `Review gap: ${gap}`),
          ...(providerStreamInterrupted
            ? ['The provider response was interrupted; the answer may be incomplete.']
            : []),
        ];
        investigation = {
          ...investigation,
          unresolvedQuestions: [...new Set(remainingQuestions)],
        };
        const likelyMaterialContinuation =
          !investigationPlannerCompleted &&
          ((edenRequest.mode === 'research' &&
              (taskUnderstanding?.complexity ?? workflowPlan.complexity) >= 3) ||
            (edenRequest.mode === 'study' &&
              workflowPlan.requiresGapAnalysis &&
              sourceLookup.status === 'partial'));
        investigation = completeInvestigationStage(
          investigation,
          stageId,
        );
        investigation = assessInvestigationCompletion(investigation, {
          questionAddressed:
            review.result.deliverComplete && !providerStreamInterrupted,
          requiredDimensionsInvestigated:
            !workflowPlan.requiresTaskPlanning ||
            (taskUnderstanding !== undefined &&
              taskUnderstanding.source !== 'heuristic'),
          significantEvidenceGaps: [
            ...reviewGaps,
            ...(providerStreamInterrupted
              ? ['The provider response was interrupted; the answer may be incomplete.']
              : []),
            ...(requiredEvidenceUnavailable
              ? ['Required external evidence was unavailable or only partially retrieved.']
              : []),
          ],
          competingInterpretationsConsidered:
            !workflowPlan.completionCriteria.some((criterion) =>
              criterion.includes('disagreement') ||
              criterion.includes('interpretations'),
            ) ||
            review.result.claims.some((claim) =>
              claim.category === 'interpretation' ||
              claim.category === 'theological_inference',
            ),
          materialClaimsSupported:
            review.result.available &&
            (review.result.claims.length > 0 || !shouldPlanProgressively) &&
            review.result.claims.every((claim) =>
              claim.status === 'supported' ||
              claim.category === 'writing',
            ),
          relevantQuestionsRemain: remainingQuestions,
          furtherResearchLikelyMaterial:
            likelyMaterialContinuation || researchRevisionLimitReached,
          outstandingActions: investigation.actions,
          userClarificationRequired:
            authoritativeInterpretation.clarificationRequired,
          ...(investigationPlannerFailed
            ? {
              technicalConstraint:
                'Autonomous investigation planning could not be completed.',
            }
            : {}),
        });
        investigationStatus = investigation.status;
        if (investigationStatus !== 'completed') {
          investigationRevision = await persistInvestigation(
            dependencies.persistence,
            userId,
            researchSessionId,
            investigation,
            investigationRevision,
          );
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            'investigation_checkpoint_saved',
            {
              investigationId: investigation.id,
              status: investigation.status,
              stageCount: investigation.stages.length,
              evidenceCount: investigation.evidence.length,
              findingCount: investigation.findings.length,
              unresolvedQuestionCount: investigation.unresolvedQuestions.length,
              completionRationale: investigation.completionRationale,
              revision: investigationRevision,
            },
            requestId,
          );
          await emitResearch(
            response,
            dependencies.persistence,
            userId,
            researchSessionId,
            `investigation_${investigationStatus}`,
            {
              investigationId: investigation.id,
              completionRationale: investigation.completionRationale,
              revision: investigationRevision,
            },
            requestId,
          );
        }
      }
      if (edenRequest!.mode === 'ask') {
        currentAcceptedAnswer = removeAskFormatHeadings(currentAcceptedAnswer);
        if (currentAcceptedAnswer.length === 0) {
          failureStage = 'provider_generation';
          throw new ProviderEmptyResponseError(
            requestModel,
            config.openRouterApiKey.trim().length > 0,
          );
        }
      }
      const selectedFinalAnswer = currentAcceptedAnswer;
      acceptedAnswer = selectedFinalAnswer;
      failureStage = 'response_delivery';
      if (conversationId) writeEvent(response, { type: 'conversation', id: conversationId });

      const finalAnswerEvent = streamSimpleAskLive &&
          selectedFinalAnswer === generatedAnswer &&
          liveAnswerStreamed
        ? null
        : streamSimpleAskLive
          ? 'final_answer'
          : 'token';
      if (finalAnswerEvent) {
        writeEvent(response, {
          type: finalAnswerEvent,
          text: selectedFinalAnswer,
        });
      }
      finalAnswerDelivered = finalAnswerEvent !== null || liveAnswerStreamed;
      recordRequestStage('backend_final_answer_emitted', undefined, {
        eventType: finalAnswerEvent ?? 'token',
      });
      failureStage = 'response_persistence';

      if (conversationId) {
        const storedAnswer = attachSourceBundle(
          selectedFinalAnswer,
          sourceLookup,
          review.result,
          answerStatus,
        );
        let assistantMessageId: string | null = null;
        if (edenRequest.replaceSequenceNumber !== undefined) {
          await dependencies.persistence.replaceMessageTurn(
            userId,
            conversationId,
            edenRequest.replaceSequenceNumber,
            edenRequest.question,
            storedAnswer,
            edenRequest.mode,
            requestModel,
          );
          answerPersistenceStatus = 'saved';
        } else {
          assistantMessageId = await dependencies.persistence.saveMessage(
            userId,
            conversationId,
            'assistant',
            storedAnswer,
            {
              model: requestModel,
              sources: sourceLookup.sources.map(({ excerpt: _excerpt, ...source }) => source),
              sourceLookupStatus: sourceLookup.status,
              answerStatus,
              ...(sourceLookup.checkedAt ? { sourcesCheckedAt: sourceLookup.checkedAt } : {}),
            },
          );
          answerPersistenceStatus = 'saved';
          try {
            await persistReviewedCitations(
              dependencies.persistence,
              userId,
              assistantMessageId,
              review.result,
              evidence,
            );
          } catch (error) {
            citationPersistenceFailed = true;
            researchPersistenceStatus = 'failed';
            console.error(JSON.stringify({
              type: 'persistence_failure',
              requestId,
              stage: 'citation_persistence',
              errorName: error instanceof Error ? error.name : 'UnknownError',
            }));
          }
        }
        await updateRequestLifecycle(
          answerStatus === 'fallback'
            ? 'fallback'
            : answerStatus === 'partial'
              ? 'partial'
              : 'completed',
          answerStatus,
          assistantMessageId,
          edenRequest.replaceSequenceNumber !== undefined
            ? storedAnswer
            : null,
        );
      } else if (requestLifecycleClaimed) {
        await updateRequestLifecycle(
          answerStatus === 'fallback'
            ? 'fallback'
            : answerStatus === 'partial'
              ? 'partial'
              : 'completed',
          answerStatus,
          null,
          selectedFinalAnswer,
        );
      }
      try {
        await Promise.all(researchEventWrites);
      } catch (error) {
        researchPersistenceStatus = 'failed';
        console.error(JSON.stringify({
          type: 'research_event_persistence_failure',
          requestId,
          errorName: error instanceof Error ? error.name : 'UnknownError',
        }));
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'investigation_persistence_failed',
          {
            ...(investigation ? { investigationId: investigation.id } : {}),
            status: 'partially_completed',
          },
          requestId,
        );
      }
      const investigationToFinalize = investigation;
      if (investigationStatus === 'completed' &&
          investigationToFinalize &&
          !citationPersistenceFailed) {
        if (abort.signal.aborted) {
          throw abort.signal.reason instanceof Error
            ? abort.signal.reason
            : new Error('Research finalization was cancelled');
        }
        failureStage = 'research_persistence';
        try {
          investigationRevision = await dependencies.persistence.finalizeResearch(
            userId,
            researchSessionId,
            investigationToFinalize,
            investigationItems(investigationToFinalize),
            investigationRevision,
          );
          researchPersistenceStatus = 'saved';
        } catch (error) {
          researchPersistenceStatus = 'failed';
          console.error(JSON.stringify({
            type: 'persistence_failure',
            requestId,
            stage: 'research_finalization',
            errorName: error instanceof Error ? error.name : 'UnknownError',
          }));
        }
      }
      recordRequestStage('backend_answer_persistence_completed', undefined, {
        mode: edenRequest.mode,
        status: answerPersistenceStatus,
      });
      // Usage events are telemetry, not part of answer or Research-state durability.
      // They are explicitly caught so a slow or failed telemetry insert cannot
      // delay the terminal completion event or create an unhandled promise.
      await withUsageWriteTimeout(
        recordUsage(dependencies.persistence, {
          userId,
          requestId,
          conversationId,
          model: requestModel,
          provider: 'openrouter',
          status: answerStatus === 'complete'
            ? 'completed'
            : answerStatus,
          latencyMs: Date.now() - startedAt,
          inputTokens: requestUsage.inputTokens,
          inputTokensComplete: requestUsage.inputTokensComplete,
          outputTokens: requestUsage.outputTokens,
          outputTokensComplete: requestUsage.outputTokensComplete,
          providerCalls: requestUsage.providerCalls,
        }),
      ).catch((error) => {
        const details = error instanceof SupabasePersistenceError
          ? persistenceErrorLogFields(error)
          : { errorName: error instanceof Error ? error.name : 'UnknownError' };
        console.error(JSON.stringify({
          type: 'usage_persistence_failure',
          requestId,
          phase: 'completed_request_telemetry',
          ...details,
        }));
      });
      failureStage = 'response_delivery';
      tokenCount = 1;
      console.info(JSON.stringify({ requestId, mode: edenRequest.mode, provider: 'openrouter', model: requestModel, providerReturnedContent: true, tokenCount, status: 'completed', latencyMs: Date.now() - startedAt, persistenceSetupMs, sourceLookupMs, preProviderMs, providerSetupMs, firstTokenMs, firstMeaningfulTextMs }));
      if (investigationStatus === 'completed' &&
          investigationToFinalize &&
          researchPersistenceStatus === 'saved' &&
          !citationPersistenceFailed) {
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'investigation_checkpoint_saved',
          {
            investigationId: investigationToFinalize.id,
            status: investigationToFinalize.status,
            stageCount: investigationToFinalize.stages.length,
            evidenceCount: investigationToFinalize.evidence.length,
            findingCount: investigationToFinalize.findings.length,
            unresolvedQuestionCount: investigationToFinalize.unresolvedQuestions.length,
            completionRationale: investigationToFinalize.completionRationale,
            revision: investigationRevision,
          },
          requestId,
        );
      }
      if (!lowRiskDirectAsk) {
        await emitResearch(
          response,
          dependencies.persistence,
          userId,
          researchSessionId,
          'generation_completed',
          {
            answerStatus,
            status: researchPersistenceStatus === 'failed'
              ? 'partially_completed'
              : investigationStatus ?? 'in_progress',
            investigationStatus: researchPersistenceStatus === 'failed'
              ? 'partially_completed'
              : investigationStatus ?? 'in_progress',
            answerGenerationIsNotInvestigationCompletion: true,
          },
          requestId,
        );
      }
      requestStatus.value = answerPersistenceStatus === 'unknown'
        ? 'completed_with_persistence_warning'
        : 'completed';
      const terminalDelivered = sendTerminalEvent({
        type: 'completed',
        answerStatus,
        ...(answerPersistenceStatus !== 'saved' &&
                answerPersistenceStatus !== 'not_required'
            ? {'persistenceStatus': answerPersistenceStatus}
            : {}),
        ...(researchPersistenceStatus === 'failed'
            ? {'researchPersistenceStatus': 'failed'}
            : {}),
      });
      if (terminalDelivered) {
        recordRequestStage('backend_completion_event_emitted', undefined, {
          eventType: 'completed',
        });
      } else {
        requestStatus.value = 'disconnected';
        recordRequestStage('backend_terminal_event_not_delivered', undefined, {
          outcome: 'disconnected',
        });
      }
    } catch (error) {
      const completeAnswerAvailable = acceptedAnswer !== undefined &&
        finalAnswerDelivered;
      if (requestLifecycleCompletionFailed && completeAnswerAvailable) {
        requestLifecycleStatus = 'interrupted';
        if (userId) {
          await safeRecordFailure(
            dependencies.persistence,
            userId,
            requestId,
            conversationId,
            requestModel,
            Date.now() - startedAt,
            error,
            failureStage,
            requestUsage,
            'interrupted',
          );
        }
        if (!response.destroyed && !response.writableEnded) {
          sendTerminalEvent({
            type: 'completed',
            answerStatus,
            persistenceStatus: 'not_saved',
            stage: 'request_idempotency',
          });
        }
        requestStatus.value = 'completed_with_persistence_warning';
        recordRequestStage('request_lifecycle_completion_failed', undefined, {
          status: requestLifecycleStatus,
        });
        return;
      }
      if (requestLifecycleClaimed &&
          requestLifecycleStatus === 'in_progress') {
        await updateRequestLifecycle(
          'interrupted',
          answerStatus,
          null,
          acceptedAnswer ?? null,
        );
      }
      if (completeAnswerAvailable &&
          failureStage === 'response_persistence') {
        requestLifecycleStatus = 'interrupted';
        if (userId) {
          await safeRecordFailure(
            dependencies.persistence,
            userId,
            requestId,
            conversationId,
            requestModel,
            Date.now() - startedAt,
            error,
            failureStage,
            requestUsage,
            'interrupted',
          );
        }
        if (!response.destroyed && !response.writableEnded) {
          sendTerminalEvent({
            type: 'completed',
            answerStatus,
            persistenceStatus: 'not_saved',
            stage: failureStage,
          });
        }
        requestStatus.value = 'completed_with_persistence_warning';
        recordRequestStage('post_answer_persistence_failed', undefined, {
          status: 'interrupted',
        });
        return;
      }
      if (completeAnswerAvailable &&
          !response.destroyed &&
          !response.writableEnded) {
        if (userId) {
          await safeRecordFailure(
            dependencies.persistence,
            userId,
            requestId,
            conversationId,
            requestModel,
            Date.now() - startedAt,
            error,
            failureStage,
            requestUsage,
            'interrupted',
          );
        }
        requestStatus.value = answerPersistenceStatus === 'unknown'
          ? 'completed_with_persistence_warning'
          : 'completed';
        console.error(JSON.stringify({
          type: 'post_answer_processing_failure',
          requestId,
          stage: failureStage,
          errorName: error instanceof Error ? error.name : 'UnknownError',
        }));
        if (userId) {
          try {
            void emitResearch(
              response,
              dependencies.persistence,
              userId,
              researchSessionId,
              'generation_completed',
              {
                answerStatus,
                status: 'partially_completed',
                investigationStatus: 'partially_completed',
                answerGenerationIsNotInvestigationCompletion: true,
              },
              requestId,
            );
          } catch (eventError) {
            console.error(JSON.stringify({
              type: 'response_completion_event_failure',
              requestId,
              errorName: eventError instanceof Error
                ? eventError.name
                : 'UnknownError',
            }));
          }
        }
        const terminalDelivered = sendTerminalEvent({
          type: 'completed',
          answerStatus,
          ...(answerPersistenceStatus !== 'saved' &&
                  answerPersistenceStatus !== 'not_required'
              ? {'persistenceStatus': answerPersistenceStatus}
              : {}),
          ...(researchPersistenceStatus === 'failed'
              ? {'researchPersistenceStatus': 'failed'}
              : {}),
        });
        if (terminalDelivered) {
          recordRequestStage('backend_completion_event_emitted', undefined, {
            eventType: 'completed',
            persistenceStatus: answerPersistenceStatus,
          });
        } else {
          requestStatus.value = 'disconnected';
          recordRequestStage('backend_terminal_event_not_delivered', undefined, {
            outcome: 'disconnected',
          });
        }
        return;
      }

      if ((!workflowTimedOut && abort.signal.aborted) ||
          workflowTimedOut ||
          response.destroyed ||
          response.writableEnded) {
        requestStatus.value = workflowTimedOut
          ? 'timeout'
          : abort.signal.aborted
            ? 'cancelled'
            : 'disconnected';
        await updateRequestLifecycle(
          workflowTimedOut
            ? 'timed_out'
            : abort.signal.aborted
              ? 'cancelled'
              : 'interrupted',
          'failed',
          null,
          null,
        );
        if (userId) {
          await safeRecordFailure(
            dependencies.persistence,
            userId,
            requestId,
            conversationId,
            requestModel,
            Date.now() - startedAt,
            error,
            failureStage,
            requestUsage,
            workflowTimedOut
              ? 'timed_out'
              : abort.signal.aborted
                ? 'cancelled'
                : 'interrupted',
          );
        }
        if (!response.destroyed && !response.writableEnded) {
          sendTerminalEvent({
            type: 'error',
            answerStatus: 'failed',
            outcome: workflowTimedOut ? 'incomplete' : 'cancelled',
            message: workflowTimedOut
              ? 'Eden AI stopped before completing the answer.'
              : 'Eden AI request was cancelled.',
            stage: failureStage,
          });
        }
        recordRequestStage('request_cancelled', undefined, {
          status: requestStatus.value,
        });
        await checkpointInvestigationInterruption(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationStageId,
          investigationRevision,
          workflowTimedOut
            ? 'partially_completed'
            : abort.signal.aborted
              ? 'interrupted'
              : 'failed',
          workflowTimedOut
            ? 'The gateway workflow deadline elapsed.'
            : abort.signal.aborted
              ? 'The request was cancelled.'
              : `The request ended at ${failureStage}.`,
        );
        return;
      }
      if (error instanceof ModelConfigurationDisabledError) {
        requestStatus.value = 'failed';
        failureStage = 'model_configuration';
        recordRequestStage('request_failed', undefined, {
          errorCategory: failureStage,
          outcome: 'failed',
        });
        writeJson(response, statusForError(error), {
          error: publicError(error),
          errorCode: failureStage,
        });
        return;
      }
      const providerTimedOut = error instanceof Error &&
        (error.name === 'AbortError' || error.name === 'TimeoutError');
      const wrappedProviderTimeout = error instanceof ProviderRequestError &&
        (error.errorName === 'AbortError' ||
          error.errorName === 'TimeoutError');
      const incomplete = error instanceof ProviderIncompleteResponseError ||
        workflowTimedOut ||
        (failureStage === 'provider_generation' &&
          (providerTimedOut || wrappedProviderTimeout));
      requestStatus.value = incomplete ? 'incomplete' : 'failed';
      recordRequestStage(incomplete ? 'request_incomplete' : 'request_failed', undefined, {
        errorCategory: failureStage,
        outcome: incomplete ? 'incomplete' : 'failed',
        attemptedModelCalls: requestUsage.attemptedModelCalls,
        successfulModelCalls: requestUsage.successfulModelCalls,
        failedModelCalls: requestUsage.failedModelCalls,
        timedOutModelCalls: requestUsage.timedOutModelCalls,
        retriedModelCalls: requestUsage.retriedModelCalls,
        stageStatus: incomplete ? 'incomplete' : 'failed',
      });
      const safeMessage = incomplete
        ? 'Eden AI stopped before completing the answer. Any text shown may be incomplete.'
        : 'Eden AI generation failed.';
      logProviderFailure(error, requestId, config, failureStage, requestModel);
      if (response.headersSent) {
        sendTerminalEvent({
          type: 'error',
          answerStatus: 'failed',
          outcome: incomplete ? 'incomplete' : 'failed',
          message: safeMessage,
          stage: failureStage,
        });
      } else {
        writeJson(response, statusForError(error), {
          error: publicError(error),
          errorCode: failureStage,
        });
      }
      if (userId) {
        await updateRequestLifecycle(
          workflowTimedOut
            ? 'timed_out'
            : abort.signal.aborted
              ? 'cancelled'
              : 'failed',
          'failed',
          null,
          null,
        );
        await safeRecordFailure(
          dependencies.persistence,
          userId!,
          requestId,
          conversationId,
          requestModel,
          Date.now() - startedAt,
          error,
          failureStage,
          requestUsage,
          workflowTimedOut
            ? 'timed_out'
            : abort.signal.aborted
              ? 'cancelled'
              : 'interrupted',
        );
        await checkpointInvestigationInterruption(
          dependencies.persistence,
          userId,
          researchSessionId,
          investigation,
          investigationStageId,
          investigationRevision,
          workflowTimedOut ? 'partially_completed' : 'failed',
          workflowTimedOut
            ? 'The gateway workflow deadline elapsed.'
            : `The request failed during ${failureStage}.`,
        );
      }
    } finally {
      if (heartbeat) clearInterval(heartbeat);
      if (workflowTimeout) clearTimeout(workflowTimeout);
      if (acquired && userId) limiter.release(userId);
      if (requestStatus.value === 'failed' &&
          !terminalEventSent &&
          abort.signal.aborted) {
        requestStatus.value = workflowTimedOut ? 'timeout' : 'cancelled';
        recordRequestStage('request_cancelled', undefined, {
          status: requestStatus.value,
        });
      }
      recordRequestStage(
        'request_completed',
        performance.now() - requestMonotonicStartedAt,
        {
          success: requestStatus.value === 'completed' ||
            requestStatus.value === 'completed_with_persistence_warning',
          status: requestStatus.value,
          providerCallCount: requestUsage.providerCallCount,
          attemptedModelCalls: requestUsage.attemptedModelCalls,
          successfulModelCalls: requestUsage.successfulModelCalls,
          failedModelCalls: requestUsage.failedModelCalls,
          timedOutModelCalls: requestUsage.timedOutModelCalls,
          retriedModelCalls: requestUsage.retriedModelCalls,
          model: requestModel,
          ...(reviewStatus ? { reviewStatus } : {}),
        },
      );
      telemetry.finish(requestStatus.value);
    }
    });
  });
}

export function statusForError(error: unknown): number {
  if (error instanceof AuthenticationError) return 401;
  if (error instanceof RequestValidationError) return 400;
  if (error instanceof BodySizeError) return 413;
  if (error instanceof ModelConfigurationDisabledError) return 503;
  if (error instanceof AccessDeniedError) return 403;
  if (error instanceof RateLimitError) return 429;
  if (error instanceof ProviderCallBudgetExceededError) return 503;
  return 502;
}

function publicError(error: unknown): string {
  if (error instanceof AuthenticationError || error instanceof RequestValidationError || error instanceof AccessDeniedError) return error.message;
  if (error instanceof BodySizeError) return 'Request body is too large';
  if (error instanceof ModelConfigurationDisabledError) return error.message;
  if (error instanceof RateLimitError) return error.message;
  if (error instanceof ProviderCallBudgetExceededError) {
    return 'Eden AI reached its provider-call limit before generating an answer.';
  }
  return 'AI provider unavailable';
}

function logProviderFailure(
  error: unknown,
  requestId: string,
  config: GatewayConfig,
  stage: string,
  model: string,
): void {
  const persistenceError = underlyingPersistenceError(error);
  const details = error instanceof ProviderRequestError
    ? {
        requestId,
        stage,
        provider: error.provider,
        baseUrl: redactPersistenceErrorMessage(error.baseUrl),
        model: error.model,
        hasApiKey: error.hasApiKey,
        status: error.status,
        errorName: error.errorName,
        errorMessage: redactPersistenceErrorMessage(
          error.errorMessage ?? error.message,
        ),
      }
    : error instanceof ProviderIncompleteResponseError
      ? {
          requestId,
          stage,
          provider: error.provider,
          baseUrl: redactPersistenceErrorMessage(error.baseUrl),
          model: error.model,
          hasApiKey: error.hasApiKey,
          outcome: 'incomplete',
          reason: error.reason,
        }
    : persistenceError
      ? {
          requestId,
          stage,
          ...persistenceErrorLogFields(persistenceError),
          ...(error !== persistenceError && error instanceof Error
            ? { failureName: error.name }
            : {}),
        }
      : {
          requestId,
          stage,
          provider: 'openrouter',
          baseUrl: OPENROUTER_BASE_URL,
          model,
          hasApiKey: config.openRouterApiKey.trim().length > 0,
          errorName: error instanceof Error ? error.name : 'UnknownError',
          errorMessage: redactPersistenceErrorMessage(
            error instanceof Error ? error.message : 'Unknown provider failure',
          ),
        };

  const logType = persistenceError
    ? 'persistence_failure'
    : error instanceof ProviderRequestError
      ? 'provider_failure'
      : error instanceof ProviderIncompleteResponseError
        ? 'provider_incomplete'
      : 'request_failure';

  console.error(JSON.stringify({
    type: logType,
    ...details,
  }));
}

function underlyingPersistenceError(
  error: unknown,
): SupabasePersistenceError | undefined {
  if (error instanceof SupabasePersistenceError) return error;
  if (
    error instanceof AccessDeniedError ||
    error instanceof InvestigationRevisionConflictError
  ) {
    return error.persistenceError;
  }
  return undefined;
}

function persistenceErrorLogFields(error: SupabasePersistenceError): Record<string, string | number> {
  return {
    errorName: error.name,
    operation: error.operation,
    table: error.table,
    ...(error.routine ? { routine: error.routine } : {}),
    ...(error.status ? { status: error.status } : {}),
    ...(error.code ? { code: error.code } : {}),
    errorMessage: redactPersistenceErrorMessage(error.errorMessage ?? error.message),
    ...(error.details
      ? { details: redactPersistenceErrorMessage(error.details) }
      : {}),
    ...(error.hint ? { hint: redactPersistenceErrorMessage(error.hint) } : {}),
  };
}

function redactPersistenceErrorMessage(message: string): string {
  return message
    .replace(/\bBearer\s+[^\s,;]+/gi, 'Bearer [redacted]')
    .replace(/\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b/g, '[redacted token]')
    .replace(/\b(?:sk|pk|sb_secret|sb_publishable)[-_][A-Za-z0-9_-]{8,}\b/gi, '[redacted key]')
    .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '[redacted email]')
    .replace(/\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b/gi, '[redacted id]')
    .replace(/\+?\d[\d ().-]{8,}\d/g, '[redacted number]')
    .replace(/(["']?\b(?:password|passphrase|access[_-]?token|refresh[_-]?token|api[_-]?key|authorization|secret)["']?\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;}\]]+)/gi, '$1[redacted]')
    .replace(/\bKey\s+(\([^)]*\)=)\([^)]*\)/gi, 'Key $1([redacted])')
    .slice(0, 500);
}

function emitResearch(response: ServerResponse, persistence: GatewayPersistence, userId: string, sessionId: string | null, type: string, data: Record<string, unknown> = {}, requestId = 'unknown'): Promise<void> {
  writeEvent(response, {
    type: 'research_step',
    step: type,
    data,
  });
  return persistence.recordResearchEvent(userId, sessionId, { type, data }).catch((error: unknown) => {
    console.error(JSON.stringify({
      type: 'research_event_persistence_failure',
      requestId,
      eventType: type,
      errorName: error instanceof Error ? error.name : 'UnknownError',
    }));
  });
}

function workflowProgressFor(
  plan: WorkflowPlan,
  contextCount: number,
  lexicalRecordCount: number,
  sourceCount: number,
): { step: string; data: Record<string, unknown> } {
  switch (plan.mode) {
    case 'ask':
      return {
        step: 'ask_response_path_selected',
        data: {
          path: sourceCount > 0
            ? 'retrieved_evidence'
            : contextCount > 0
              ? 'request_context'
              : 'direct',
          contextCount,
          sourceCount,
        },
      };
    case 'study':
      return {
        step: contextCount > 0 ? 'study_context_supplied' : 'study_context_unavailable',
        data: { contextCount },
      };
    case 'research':
      if (plan.requiresLexicalEvidence) {
        return {
          step: lexicalRecordCount > 0
            ? 'research_lexical_records_supplied'
            : 'research_lexical_evidence_unavailable',
          data: { lexicalRecordCount, sourceCount },
        };
      }
      return {
        step: sourceCount > 0 ? 'research_sources_retrieved' : 'research_sources_unavailable',
        data: { sourceCount },
      };
    case 'compare':
      return {
        step: contextCount > 0
          ? 'compare_subject_context_supplied'
          : 'compare_subject_context_unavailable',
        data: { contextCount, sourceCount },
      };
  }
}

function isSafeAskFollowUpReference(
  request: EdenRequest,
  semantic: SemanticTaskPlan,
): boolean {
  if (!hasAskFollowUpCue(request.question) && !semantic.followUpTarget) {
    return !semantic.clarificationRequired;
  }
  return !semantic.clarificationRequired &&
    semantic.topicContinuity === 'continuing' &&
    Boolean(semantic.followUpTarget) &&
    semantic.followUpCandidates.length === 1;
}

export function isLowRiskSimpleAsk(
  request: EdenRequest,
  workflowPlan?: WorkflowPlan,
): boolean {
  if (workflowPlan?.requiresTaskPlanning) return false;
  if (request.mode !== 'ask') return false;
  if (request.resumeInvestigationId) return false;
  if (
    request.attachments?.length ||
    request.externalSources?.length ||
    request.bibleRetrievalFailed ||
    request.researchRetrievalFailed ||
    (request.bibleRetrievalStatus !== undefined &&
      request.bibleRetrievalStatus !== 'not_requested' &&
      request.bibleRetrievalStatus !== 'complete' &&
      request.bibleRetrievalStatus !== 'partial')
  ) {
    return false;
  }
  const question = request.question.trim();
  const wordCount = question.split(/\s+/).filter(Boolean).length;
  if (wordCount > 40) return false;
  if (/\b(?:one sentence|one-sentence|exactly \d+ (?:lines?|sentences?|words?)|bullet|bullets|format|respond in|answer in)\b/i.test(question)) {
    return false;
  }
  const semantic = createSemanticTaskPlan(
    request,
    request.authoritativeInterpretation,
    request.conversationState,
  );
  if (
    !isSafeAskFollowUpReference(request, semantic) ||
    semantic.clarificationRequired ||
    requiresAskSemanticPlanning(request, semantic) ||
    shouldRetrieveSources(
      'ask',
      semantic.resolvedQuestion,
      workflowPlan?.requiresCurrentInformation,
    )
  ) return false;
  if (
    request.bibleRetrievalStatus === 'partial' &&
    getRequiredAskPassages(request, semantic).length === 0
  ) return false;
  if (!hasSufficientAskScriptureContext(request, semantic)) return false;
  return true;
}

function getRequiredAskPassages(
  request: EdenRequest,
  semantic: SemanticTaskPlan,
): string[] {
  const followUpPassages = semantic.followUpTarget
    ? request.conversationState?.activePassages ?? []
    : [];
  const historyPassages: string[] = [];
  if (semantic.followUpTarget && followUpPassages.length === 0) {
    const priorUserMessages = (request.previousMessages ?? [])
      .filter((message) => message.role === 'user');
    for (let index = priorUserMessages.length - 1; index >= 0; index--) {
      const message = priorUserMessages[index]!.content;
      const references = extractPassageTargets(message);
      if (references.length > 0) {
        historyPassages.push(...references);
        break;
      }
      if (!/\b(?:this|that|here|above|same|it|they|them|those|these)\b/i.test(message)) {
        break;
      }
    }
  }
  return [...new Set([
    ...semantic.passageTargets,
    ...extractPassageTargets(semantic.resolvedQuestion),
    ...extractPassageTargets(semantic.followUpTarget ?? ''),
    ...followUpPassages,
    ...historyPassages,
  ])];
}

function hasSufficientAskScriptureContext(
  request: EdenRequest,
  semantic: SemanticTaskPlan,
): boolean {
  const requiredPassages = getRequiredAskPassages(request, semantic);
  const question = `${request.question}\n${semantic.resolvedQuestion}`;
  const context = request.context ?? [];
  const contextSelectionIncomplete = context.some((item) =>
    /\bcontext selection\b/i.test(item.label) &&
    /\b(?:omitted|omission(?:s)?|partial|unresolved|coverage may be partial)\b/i.test(
      `${item.label}\n${item.content}`,
    ),
  );
  if (
    contextSelectionIncomplete ||
    request.relevantScriptureContextIncomplete
  ) return false;

  const scriptureRequired = semantic.evidenceRequirements.includes('bible_context') ||
    requiredPassages.length > 0 ||
    /\b(?:bible|scripture|biblical|verse|passage|chapter)\b/i.test(question);
  if (!scriptureRequired) return true;

  const expectedTranslation = normalizeTranslation(request.translation ?? 'KJV');
  const scriptureItems = context.filter((item) => {
    if (
      item.sourceType.toLowerCase() !== 'scripture' ||
      !item.content.trim() ||
      item.verified !== true ||
      normalizeTranslation(item.translation ?? '') !== expectedTranslation
    ) return false;
    const evidence = item.evidence;
    const sourceSpecific = evidence?.sourceSpecific;
    return Boolean(
      evidence &&
      evidence.category === 'scripture' &&
      evidence.retrieval.status === 'retrieved' &&
      evidence.verification === 'locally_verified' &&
      evidence.completeness === 'full_record' &&
      evidence.provenance.sourceIdentity.trim() &&
      evidence.provenance.sourceName.trim() &&
      evidence.provenance.sourceIdentity === item.source &&
      evidence.sourceSpecific.translation &&
      normalizeTranslation(String(evidence.sourceSpecific.translation)) ===
        expectedTranslation &&
      sourceSpecific?.label === item.label &&
      evidence.relatedPassages.length > 0 &&
      evidence.limitations.length === 0 &&
      evidence.conflicts.length === 0 &&
      !/\b(?:content truncated|truncated excerpt|incomplete passage|partial passage)\b|\[\s*content omitted\s*\]|(?:\.{3}|…)\s*$/i.test(item.content)
    );
  });
  if (scriptureItems.length === 0) return false;

  if (requiredPassages.length > 0) {
    return requiredPassages.every((target) =>
      isPassageCovered(target, scriptureItems),
    );
  }

  const topic = question.match(
    /\b(?:about|concerning|regarding|on)\s+([^?.!]+)/i,
  )?.[1] ?? question;
  const stopWords = new Set([
    'about', 'after', 'also', 'and', 'are', 'biblical', 'bible', 'does',
    'from', 'have', 'into', 'just', 'scripture', 'should', 'that', 'their',
    'there', 'these', 'they', 'this', 'those', 'through', 'what', 'when',
    'where', 'which', 'while', 'with', 'would', 'your',
  ]);
  const topicTerms = topic.toLowerCase()
    .match(/[a-z]+/g)
    ?.map(normalizeTopicTerm)
    .filter((term) => (term.length >= 4 || term === 'sin') && !stopWords.has(term)) ?? [];
  if (topicTerms.length === 0) return false;
  const suppliedText = scriptureItems.flatMap((item) => [
    item.label,
    item.subject ?? '',
    item.content,
    ...(item.evidence?.relatedEntities ?? []),
  ]).join(' ').toLowerCase();
  const suppliedTerms = new Set(
    suppliedText.match(/[a-z]+/g)?.map(normalizeTopicTerm) ?? [],
  );
  return topicTerms.every((term) => suppliedTerms.has(term));
}

function normalizeTranslation(value: string): string {
  const normalized = value.toLowerCase().replace(/[^a-z0-9]/g, '');
  return ['kjv', 'kingjamesversion', 'authorizedversion'].includes(normalized)
    ? 'kjv'
    : normalized;
}

function normalizeTopicTerm(value: string): string {
  if (value.length > 7 && value.endsWith('ness')) return value.slice(0, -4);
  if (value.length > 6 && value.endsWith('ing')) return value.slice(0, -3);
  if (value.length > 5 && value.endsWith('ies')) return `${value.slice(0, -3)}y`;
  if (value.length > 4 && value.endsWith('s')) return value.slice(0, -1);
  return value;
}

function isPassageCovered(
  target: string,
  scriptureItems: NonNullable<EdenRequest['context']>,
): boolean {
  const targetReference = parsePassageReference(target);
  if (!targetReference) return false;
  const coverage = scriptureItems
    .flatMap((item) => item.evidence?.relatedPassages ?? [])
    .flatMap((reference) => extractPassageTargets(reference))
    .map(parsePassageReference)
    .filter((reference) =>
      reference !== undefined &&
      reference.book === targetReference.book &&
      reference.chapter === targetReference.chapter,
    );
  if (targetReference.startVerse === undefined) return false;
  let nextVerse = targetReference.startVerse;
  const targetEnd = targetReference.endVerse ?? targetReference.startVerse;
  for (const reference of coverage
    .filter((item): item is NonNullable<typeof item> =>
      item !== undefined && item.startVerse !== undefined,
    )
    .sort((left, right) => left.startVerse! - right.startVerse!)) {
    if (reference.endVerse! < nextVerse) continue;
    if (reference.startVerse! > nextVerse) return false;
    nextVerse = Math.max(nextVerse, reference.endVerse! + 1);
    if (nextVerse > targetEnd) return true;
  }
  return false;
}

function parsePassageReference(value: string): {
  book: string;
  chapter: number;
  startVerse?: number;
  endVerse?: number;
} | undefined {
  const match = value.trim().match(
    /^(.+?)\s+(\d{1,3})(?::(\d{1,3})(?:[-–](\d{1,3}))?)?$/,
  );
  if (!match) return undefined;
  return {
    book: match[1]!.toLowerCase().replace(/[^a-z0-9]/g, ''),
    chapter: Number(match[2]),
    ...(match[3]
      ? {
          startVerse: Number(match[3]),
          endVerse: Number(match[4] ?? match[3]),
        }
      : {}),
  };
}

export function isLowRiskSimpleFollowUpAsk(
  request: EdenRequest,
  workflowPlan: WorkflowPlan,
): boolean {
  if (
    request.mode !== 'ask' ||
    workflowPlan.requiresTaskPlanning ||
    request.depth === 'deep' ||
    request.resumeInvestigationId ||
    request.replaceSequenceNumber !== undefined ||
    request.attachments?.length ||
    request.externalSources?.length ||
    request.bibleRetrievalFailed ||
    request.researchRetrievalFailed ||
    (request.bibleRetrievalStatus !== undefined &&
      request.bibleRetrievalStatus !== 'not_requested' &&
      request.bibleRetrievalStatus !== 'complete')
  ) {
    return false;
  }

  const previousUserMessages = (request.previousMessages ?? [])
    .filter((message) => message.role === 'user');
  if (previousUserMessages.length === 0) return false;

  const semantic = createSemanticTaskPlan(
    request,
    request.authoritativeInterpretation,
    request.conversationState,
  );
  if (
    !isSafeAskFollowUpReference(request, semantic) ||
    !semantic.followUpTarget ||
    semantic.clarificationRequired ||
    semantic.requiresModelAssistance ||
    semantic.depth === 'deep' ||
    requiresAskSemanticPlanning(request, semantic) ||
    semantic.topicContinuity !== 'continuing' ||
    shouldRetrieveSources(
      'ask',
      semantic.resolvedQuestion,
      workflowPlan.requiresCurrentInformation,
    )
  ) {
    return false;
  }
  return isLowRiskSimpleAsk(request, workflowPlan);
}

async function runAnswerReview(
  provider: NonNullable<GatewayDependencies['provider']>,
  messages: Array<{ role: 'system' | 'user' | 'assistant'; content: string }>,
  evidence: EvidenceRecord[],
  answer: string,
  providerConfig: { apiKey: string; model: string; timeoutMs?: number; maxTokens?: number },
  signal: AbortSignal,
  requestId: string,
): Promise<{
  result: AnswerReview;
  usage: { inputTokens: number | null; outputTokens: number | null };
}> {
  try {
    const boundedProviderConfig = {
      ...providerConfig,
      timeoutMs: providerConfig.timeoutMs ?? 30000,
    };
    const collected = await collectProviderText(
      provider,
      messages,
      boundedProviderConfig,
      signal,
      12000,
    );
    let retryCollected = collected;
    let result = collected.overflow
      ? unavailableAnswerReview()
      : parseAnswerReview(collected.text, evidence, answer) ?? unavailableAnswerReview();
    if (!result.available) {
      try {
        retryCollected = await collectProviderText(
          provider,
          [
            ...messages,
            {
              role: 'system',
              content: 'Retry once. Return only valid JSON matching the exact review schema. Use only exact supplied evidence excerpts, and do not add markdown or prose.',
            },
          ],
          boundedProviderConfig,
          signal,
          12000,
        );
        result = retryCollected.overflow
          ? unavailableAnswerReview()
          : parseAnswerReview(retryCollected.text, evidence, answer) ??
            unavailableAnswerReview();
      } catch {
        result = unavailableAnswerReview();
      }
    }
    if (!result.available) {
      console.warn(JSON.stringify({
        type: 'answer_review_unavailable',
        requestId,
        reason: collected.overflow ? 'output_limit_or_invalid_output' : 'invalid_output',
      }));
    }
    return { result, usage: collected.usage };
  } catch (error) {
    if (signal.aborted) {
      throw signal.reason instanceof Error
        ? signal.reason
        : new Error('Answer review was cancelled');
    }
    const callBudgetExhausted = error instanceof ProviderCallBudgetExceededError;
    console.warn(JSON.stringify({
      type: 'answer_review_unavailable',
      requestId,
      reason: callBudgetExhausted ? 'call_budget_exhausted' : 'provider_failure',
      errorName: error instanceof Error ? error.name : 'UnknownError',
    }));
    return {
      result: unavailableAnswerReview(),
      usage: { inputTokens: null, outputTokens: null },
    };
  }
}

async function runAnswerCorrection(
  provider: NonNullable<GatewayDependencies['provider']>,
  messages: Array<{ role: 'system' | 'user' | 'assistant'; content: string }>,
  providerConfig: { apiKey: string; model: string; timeoutMs?: number; maxTokens?: number },
  signal: AbortSignal,
  requestId: string,
): Promise<{
  answer?: string;
  reason?: string;
  usage: { inputTokens: number | null; outputTokens: number | null };
}> {
  try {
    const boundedProviderConfig = {
      ...providerConfig,
      timeoutMs: providerConfig.timeoutMs ?? 30000,
    };
    const collected = await collectProviderText(
      provider,
      messages,
      boundedProviderConfig,
      signal,
      Number.MAX_SAFE_INTEGER,
    );
    if (collected.overflow) {
      return { reason: 'output_limit', usage: collected.usage };
    }
    if (!collected.text.trim()) {
      return { reason: 'empty_response', usage: collected.usage };
    }
    return { answer: collected.text, usage: collected.usage };
  } catch (error) {
    if (signal.aborted) {
      throw signal.reason instanceof Error
        ? signal.reason
        : new Error('Answer correction was cancelled');
    }
    const callBudgetExhausted = error instanceof ProviderCallBudgetExceededError;
    console.warn(JSON.stringify({
      type: 'answer_correction_unavailable',
      requestId,
      reason: callBudgetExhausted ? 'call_budget_exhausted' : 'provider_failure',
      errorName: error instanceof Error ? error.name : 'UnknownError',
    }));
    return {
      reason: callBudgetExhausted ? 'call_budget_exhausted' : 'provider_failure',
      usage: { inputTokens: null, outputTokens: null },
    };
  }
}

async function collectProviderText(
  provider: NonNullable<GatewayDependencies['provider']>,
  messages: Array<{ role: 'system' | 'user' | 'assistant'; content: string }>,
  providerConfig: { apiKey: string; model: string; timeoutMs?: number; maxTokens?: number },
  signal: AbortSignal,
  maximumCharacters: number,
): Promise<{
  text: string;
  overflow: boolean;
  usage: { inputTokens: number | null; outputTokens: number | null };
}> {
  const stream = await provider(messages, providerConfig, signal);
  let text = '';
  let overflow = false;
  let inputTokens: number | null = null;
  let outputTokens: number | null = null;
  for await (const event of stream) {
    if (event.type === 'usage') {
      inputTokens = addUsage(inputTokens, event.inputTokens);
      outputTokens = addUsage(outputTokens, event.outputTokens);
    } else if (text.length + event.text.length > maximumCharacters) {
      overflow = true;
    } else if (!overflow) {
      text += event.text;
    }
  }
  return {
    text,
    overflow,
    usage: { inputTokens, outputTokens },
  };
}

async function persistInvestigation(
  persistence: GatewayPersistence,
  userId: string,
  sessionId: string | null,
  state: InvestigationState,
  expectedRevision: number,
): Promise<number> {
  return persistence.saveInvestigation(
    userId,
    sessionId,
    state,
    investigationItems(state),
    expectedRevision,
  );
}

function investigationItems(state: InvestigationState): InvestigationItem[] {
  return [
    {
      type: 'interpretation',
      key: 'current',
      payload: {
        question: state.originalQuestion,
        mode: state.mode,
        structuredInterpretation: state.structuredInterpretation,
        objectives: state.objectives,
        dimensions: state.dimensions,
        unresolvedQuestions: state.unresolvedQuestions,
        competingInterpretations: state.competingInterpretations,
        contradictions: state.contradictions,
        actions: state.actions,
        status: state.status,
        completionRationale: state.completionRationale,
      },
    },
    ...state.actions.map((item) => ({
      type: 'action' as const,
      key: item.id,
      payload: { ...item },
    })),
    ...state.evidence.map((item) => ({
      type: 'evidence' as const,
      key: item.id,
      payload: { ...item },
    })),
    ...state.findings.map((item) => ({
      type: 'finding' as const,
      key: item.id,
      payload: { ...item },
    })),
    ...state.stages.map((item) => ({
      type: 'stage' as const,
      key: item.id,
      payload: { ...item },
    })),
    ...state.contradictions.map((item) => ({
      type: 'contradiction' as const,
      key: item.id,
      payload: { ...item },
    })),
    ...state.synthesis.map((item) => ({
      type: 'synthesis' as const,
      key: item.id,
      payload: { ...item },
    })),
  ];
}

function usageFailureDiagnostics(error: unknown): {
  errorCode: UsageErrorCode;
  diagnosticCode?: string;
} {
  if (error instanceof ProviderCallBudgetExceededError) {
    return { errorCode: 'provider_call_budget_exhausted' };
  }
  const persistenceError = underlyingPersistenceError(error);
  if (persistenceError) {
    return {
      errorCode: 'database_persistence_error',
      ...(persistenceError.code && /^[A-Z0-9_]{1,32}$/.test(persistenceError.code)
        ? { diagnosticCode: persistenceError.code }
        : {}),
    };
  }
  if (error instanceof ProviderIncompleteResponseError) {
    return {
        errorCode: 'provider_request_failed',
        diagnosticCode: `INCOMPLETE_${error.reason.replace(/-/g, '_').toUpperCase()}`,
    };
  }
  if (error instanceof ProviderEmptyResponseError) {
    return { errorCode: 'provider_empty_response' };
  }
  if (error instanceof ProviderRequestError) {
    if (error.status !== undefined && Number.isInteger(error.status)) {
      return {
        errorCode: error.status >= 500 ? 'provider_http_5xx' : 'provider_http_4xx',
        diagnosticCode: `HTTP_${error.status}`,
      };
    }
    if (error.errorName === 'ConfigurationError') {
      return { errorCode: 'provider_configuration' };
    }
    if (error.errorName === 'AbortError' || error.errorName === 'TimeoutError') {
      return { errorCode: 'provider_timeout' };
    }
    return { errorCode: 'provider_request_failed' };
  }
  if (error instanceof RequestValidationError) {
    return { errorCode: 'request_validation_error' };
  }
  if (error instanceof AccessDeniedError) {
    return { errorCode: 'access_denied' };
  }
  return { errorCode: 'request_failed' };
}

class RequestUsageAccumulator {
  private calls = 0;
  private pendingCalls = 0;
  private attempted = 0;
  private successful = 0;
  private failed = 0;
  private timedOut = 0;
  private retried = 0;
  private inputTotal = 0;
  private outputTotal = 0;
  private inputComplete = true;
  private outputComplete = true;
  private readonly callsByProvider: ProviderCallUsage[] = [];

  beginCall(stage: string, model: string): {
    add(
      inputTokens: number | null,
      outputTokens: number | null,
      totalTokens?: number | null,
      costUsd?: number | null,
    ): void;
    finish(completed: boolean, outcome?: 'success' | 'failure' | 'timeout'): void;
  } {
    this.calls += 1;
    this.attempted += 1;
    this.pendingCalls += 1;
    let finished = false;
    let inputSeen = false;
    let outputSeen = false;
    let inputCallTotal = 0;
    let outputCallTotal = 0;
    let inputCallComplete = true;
    let outputCallComplete = true;
    let totalCallTokens: number | null = null;
    let totalCallComplete = false;
    let totalSeen = false;
    let costCallUsd: number | null = null;
    let costSeen = false;

    return {
      add: (inputTokens, outputTokens, totalTokens, costUsd) => {
        if (finished) throw new Error('Provider usage call already finished');
        inputSeen = true;
        outputSeen = true;
        if (isPostgresInteger(inputTokens)) {
          inputCallComplete = true;
          inputCallTotal = inputTokens;
        } else {
          inputCallComplete = false;
          inputCallTotal = 0;
        }
        if (isPostgresInteger(outputTokens)) {
          outputCallComplete = true;
          outputCallTotal = outputTokens;
        } else {
          outputCallComplete = false;
          outputCallTotal = 0;
        }
        totalSeen = true;
        if (typeof totalTokens === 'number' &&
            isPostgresInteger(totalTokens)) {
          totalCallComplete = true;
          totalCallTokens = totalTokens;
        } else {
          totalCallComplete = false;
          totalCallTokens = null;
        }
        costSeen = true;
        costCallUsd = typeof costUsd === 'number' &&
            Number.isFinite(costUsd) &&
            costUsd >= 0
          ? costUsd
          : null;
      },
      finish: (completed, outcome = completed ? 'success' : 'failure') => {
        if (finished) return;
        finished = true;
        this.pendingCalls -= 1;
        if (outcome === 'success') this.successful += 1;
        else if (outcome === 'timeout') this.timedOut += 1;
        else this.failed += 1;
        this.callsByProvider.push({
          provider: 'openrouter',
          stage,
          model,
          status: outcome === 'timeout'
            ? 'timed_out'
            : completed
              ? 'completed'
              : 'failed',
          inputTokens: inputSeen && inputCallComplete ? inputCallTotal : null,
          outputTokens: outputSeen && outputCallComplete ? outputCallTotal : null,
          totalTokens: totalSeen && totalCallComplete ? totalCallTokens : null,
          costUsd: costSeen ? costCallUsd : null,
        });
        if (!completed || !inputSeen || !inputCallComplete) {
          this.inputComplete = false;
        } else if (this.inputComplete) {
          const next = this.inputTotal + inputCallTotal;
          if (isPostgresInteger(next)) this.inputTotal = next;
          else this.inputComplete = false;
        }
        if (!completed || !outputSeen || !outputCallComplete) {
          this.outputComplete = false;
        } else if (this.outputComplete) {
          const next = this.outputTotal + outputCallTotal;
          if (isPostgresInteger(next)) this.outputTotal = next;
          else this.outputComplete = false;
        }
      },
    };
  }

  get inputTokensComplete(): boolean {
    return this.calls > 0 && this.pendingCalls === 0 && this.inputComplete;
  }

  get outputTokensComplete(): boolean {
    return this.calls > 0 && this.pendingCalls === 0 && this.outputComplete;
  }

  get inputTokens(): number | null {
    return this.inputTokensComplete ? this.inputTotal : null;
  }

  get outputTokens(): number | null {
    return this.outputTokensComplete ? this.outputTotal : null;
  }
  get providerCallCount(): number {
    return this.calls;
  }
  get attemptedModelCalls(): number {
    return this.attempted;
  }
  get successfulModelCalls(): number {
    return this.successful;
  }
  get failedModelCalls(): number {
    return this.failed;
  }
  get timedOutModelCalls(): number {
    return this.timedOut;
  }
  get retriedModelCalls(): number {
    return this.retried;
  }
  get providerCalls(): ProviderCallUsage[] {
    return this.callsByProvider.map((call) => ({ ...call }));
  }
}

async function checkpointInvestigationInterruption(
  persistence: GatewayPersistence,
  userId: string | undefined,
  sessionId: string | null,
  state: InvestigationState | undefined,
  stageId: string | undefined,
  revision: number,
  status: 'partially_completed' | 'interrupted' | 'failed',
  reason: string,
): Promise<void> {
  if (!userId || !sessionId || !state || !stageId || state.status === 'completed') {
    return;
  }
  const updatedAt = new Date().toISOString();
  const checkpoint = {
    ...finishInvestigationStage(
      state,
      stageId,
      status === 'interrupted' ? 'interrupted' : 'failed',
      updatedAt,
    ),
    status,
    completionRationale: reason,
    updatedAt,
  };
  try {
    await persistInvestigation(
      persistence,
      userId,
      sessionId,
      checkpoint,
      revision,
    );
    if (persistence.enqueueInvestigationJob) {
      await persistence.enqueueInvestigationJob(
        userId,
        sessionId,
        {
          objective: checkpoint.originalQuestion,
          mode: checkpoint.mode,
          interruptedBy: status,
          requestedAt: updatedAt,
        },
      );
    }
    await persistence.recordResearchEvent(userId, sessionId, {
      type: `investigation_${status}`,
      data: {
        investigationId: checkpoint.id,
        stageId,
        completionRationale: reason,
      },
    });
  } catch (error) {
    console.error(JSON.stringify({
      type: 'investigation_interruption_checkpoint_failure',
      sessionId,
      status,
      errorName: error instanceof Error ? error.name : 'UnknownError',
    }));
  }
}

function investigationEvidenceFromContext(
  item: NonNullable<EdenRequest['context']>[number],
  stageId: string,
): InvestigationEvidence {
  const envelope = item.evidence;
  const sourceIdentity = envelope?.provenance.sourceIdentity ??
    item.source ??
    'unknown_source';
  const id = envelope?.id ?? evidenceDigest(
    [item.sourceType, sourceIdentity, item.label, item.content],
  );
  return {
    id,
    sourceIdentity,
    sourceName: envelope?.provenance.sourceName ?? item.label,
    retrievalMethod: envelope?.retrieval.method ??
      item.retrievalMethod ??
      'request_context',
    verification: envelope?.verification ?? 'retrieved',
    completeness: envelope?.completeness ?? 'unknown',
    contentReference: `request_context:${item.sourceType}:${item.label}`,
    content: item.content,
    discoveredAtStage: stageId,
    selectedAtStages: [],
    examinedAtStages: [],
    supportingFindingIds: [],
    limitations: envelope?.limitations ?? [],
  };
}

function investigationEvidenceFromSource(
  source: RetrievedSource,
  stageId: string,
): InvestigationEvidence {
  const id = evidenceDigest([source.url, source.excerpt]);
  const completeness = source.sourceFormat === 'search_snippet'
    ? 'search_snippet'
    : source.sourceFormat === 'full_document'
      ? 'complete_document'
      : source.sourceFormat === 'partial_document'
        ? 'partial_document'
        : source.sourceFormat === 'section'
          ? 'section'
          : source.sourceFormat === 'abstract'
            ? 'abstract'
            : source.sourceFormat === 'inaccessible'
              ? 'inaccessible'
              : 'unknown';
  return {
    id,
    sourceIdentity: source.url,
    sourceName: source.title,
    retrievalMethod: 'external_search',
    verification: 'retrieved',
    completeness,
    contentReference: `external_source:${source.url}`,
    content: source.excerpt,
    discoveredAtStage: stageId,
    selectedAtStages: [],
    examinedAtStages: [],
    supportingFindingIds: [],
    limitations: source.sourceFormat === 'search_snippet'
      ? ['search_snippet_only']
      : source.sourceFormat === 'partial_document'
        ? ['partial_document']
        : source.sourceFormat === 'inaccessible'
          ? ['source_inaccessible']
          : [],
    documentIdentity: source.url,
    sectionReferences: source.section ? [source.section] : undefined,
    documentCompleteness: completeness === 'complete_document' ||
      completeness === 'partial_document' ||
      completeness === 'section' ||
      completeness === 'abstract' ||
      completeness === 'search_snippet' ||
      completeness === 'inaccessible'
      ? completeness
      : undefined,
    retrievalCheckpoint: source.retrievalCheckpoint ??
      (source.sourceFormat === 'full_document'
      ? `url:${source.url}:complete`
      : source.sourceFormat === 'search_snippet'
        ? `url:${source.url}:snippet`
        : undefined),
  };
}

function investigationEvidenceIdsByReviewId(
  request: EdenRequest,
  sources: RetrievedSource[],
): Map<string, string> {
  const ids = new Map<string, string>();
  (request.context ?? []).forEach((item, index) => {
    ids.set(
      `C${index + 1}`,
      investigationEvidenceFromContext(item, 'review').id,
    );
  });
  sources.forEach((source) => {
    ids.set(
      source.id,
      investigationEvidenceFromSource(source, 'review').id,
    );
  });
  return ids;
}

function evidenceDigest(parts: string[]): string {
  return `EV1-${createHash('sha256')
    .update(parts.join('\u0000'))
    .digest('hex')
    .slice(0, 24)}`;
}

function normalizeFindingStatement(statement: string): string {
  return statement.toLowerCase().replace(/\s+/g, ' ').trim();
}

function withCorrectionIssue(
  review: AnswerReview,
  unmatchedMarkers: string[],
  askFormatViolations: string[] = [],
  researchEvidenceIntegrityViolations: string[] = [],
  researchFormatViolations: string[] = [],
  studyFormatViolations: string[] = [],
): AnswerReview {
  if (
    unmatchedMarkers.length === 0 &&
    askFormatViolations.length === 0 &&
    researchEvidenceIntegrityViolations.length === 0 &&
    researchFormatViolations.length === 0 &&
    studyFormatViolations.length === 0
  ) {
    return review;
  }
  const deficiencies = [
    ...(unmatchedMarkers.length > 0
      ? [`The draft cited source identifiers not present in the evidence set: ${unmatchedMarkers.join(', ')}.`]
      : []),
    ...askFormatViolations,
    ...researchEvidenceIntegrityViolations,
    ...researchFormatViolations,
    ...studyFormatViolations,
  ];
  const correctiveActions = [
    ...(unmatchedMarkers.length > 0
      ? ['Remove unavailable source markers and qualify any claims that lack supplied evidence.']
      : []),
    ...(askFormatViolations.length > 0
      ? ['Rewrite the Ask response naturally and follow any explicit sentence or line limit. Remove rigid Answer / Scripture / Brief Explanation-style sections and redundant explanations unless the user requested that format.']
      : []),
    ...(researchEvidenceIntegrityViolations.length > 0
      ? ['Remove unsupported full-text, manuscript, archaeological or scholarly-consensus claims and qualify only what the supplied evidence establishes.']
      : []),
    ...(researchFormatViolations.length > 0
      ? ['Rewrite the Research answer naturally around the actual question. Remove fixed report headings and the repeated Research Question / Relevant Scriptures / Findings / Interpretation / Supporting Evidence / Uncertainty-Limitations formula; retain only academically useful depth and evidence.']
      : []),
    ...(studyFormatViolations.length > 0
      ? ['Rewrite the Study answer around the actual question. Remove the repeated Summary / Observation / Biblical Meaning / Key Scriptures / Application skeleton and any standard translation note; retain relevant exegesis, context, alternatives, evidence, and application only when genuinely useful.']
      : []),
  ];
  return {
    ...review,
    status: 'needs_improvement',
    deficiencies: [
      ...review.deficiencies.slice(0, Math.max(0, 8 - deficiencies.length)),
      ...deficiencies,
    ],
    correctiveAction: correctiveActions.join(' '),
    retryJustified: true,
    deliverComplete: false,
  };
}

function removeResearchFormatHeadings(answer: string): string {
  return answer
    .replace(
      /^\s*(?:#{1,6}\s*)?(?:\d+[.)]\s*)?(?:[-*]\s*)?(?:\*\*|__)?(?:research\s+question|relevant\s+scriptures?|findings?|interpretation|supporting\s+evidence|uncertainty\s*(?:\/|&|\band\b)\s*limitations?)\s*:?\s*(?:\*\*|__)?\s*(?:\r?\n|$)/gim,
      '',
    )
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function removeStudyFormatHeadings(answer: string): string {
  return answer
    .replace(
      /^\s*(?:#{1,6}\s*)?(?:\d+[.)]\s*)?(?:[-*]\s*)?(?:\*\*|__)?(?:summary|observation|biblical\s+meaning|key\s+scriptures?|application)\s*:?\s*(?:\*\*|__)?\s*(?:\r?\n|$)/gim,
      '',
    )
    .replace(/^\s*(?:\*+)?Note:\s*No Bible translation was selected[^\r\n]*\*?\s*$/gim, '')
    .replace(/^\s*\*?The citations above reference standard canonical locations\.\*?\s*$/gim, '')
    .replace(/^\s*\*?The citations reference standard canonical locations\.\*?\s*$/gim, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

const ASK_SECTION_HEADING_PATTERN =
  /^\s*(?:#{1,6}\s*)?(?:(?:\d+[.)]|[-*])\s*)?(?:\*\*|__)?(?:answer|scripture|brief\s+explanation)(?:(?:\*\*|__)\s*:|:\s*(?:\*\*|__)?)?(?:\*\*|__)?\s*:?\s*$/i;
const ASK_SECTION_PREFIX_PATTERN =
  /^\s*(?:#{1,6}\s*)?(?:(?:\d+[.)]|[-*])\s*)?(?:\*\*|__)?(?:answer|scripture|brief\s+explanation)(?:(?:\*\*|__)\s*:|:\s*(?:\*\*|__)?)\s*/i;

function removeAskFormatHeadings(answer: string): string {
  return answer
    .split(/\r?\n/)
    .map((line) => {
      if (ASK_SECTION_HEADING_PATTERN.test(line)) return '';
      return line.replace(ASK_SECTION_PREFIX_PATTERN, '');
    })
    .join('\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function removeUnmatchedSourceMarkers(answer: string, sources: RetrievedSource[]): string {
  const sourceIds = new Set(sources.map((source) => source.id));
  return answer.replace(/\[(S\d+)\]/g, (marker, sourceId: string) =>
    sourceIds.has(sourceId) ? marker : '');
}

export function findCandidateAcceptanceViolations(
  request: EdenRequest,
  candidateAnswer: string,
  sources: RetrievedSource[],
): string[] {
  return [
    ...findUnmatchedSourceMarkers(candidateAnswer, sources).map((marker) =>
      `The candidate contains an unmatched source marker: ${marker}.`,
    ),
    ...findAskFormatViolations(request, candidateAnswer),
    ...findResearchEvidenceIntegrityViolations(request, candidateAnswer),
    ...findResearchFormatViolations(request, candidateAnswer),
    ...findStudyFormatViolations(request, candidateAnswer),
  ];
}

export function canAcceptAnswerCandidate(
  review: AnswerReview,
  violations: string[],
): boolean {
  return review.available &&
    review.deliverComplete &&
    !review.retryJustified &&
    review.status === 'pass' &&
    !review.claims.some((claim) =>
      claim.status === 'unsupported' || claim.status === 'contradicted') &&
    violations.length === 0;
}

export function selectAcceptedAnswer(
  originalAnswer: string,
  candidateAnswer: string,
  review: AnswerReview,
  violations: string[],
): { answer: string; accepted: boolean } {
  if (!canAcceptAnswerCandidate(review, violations)) {
    return { answer: originalAnswer, accepted: false };
  }
  return { answer: candidateAnswer, accepted: true };
}

function appendReviewDisclosure(
  answer: string,
  review: AnswerReview,
  plan: WorkflowPlan,
  candidateNotAccepted: boolean,
  unmatchedMarkersRemoved: boolean,
): string {
  answer = removeLegacyReviewDisclosure(answer);
  const notes: string[] = [];
  const evidenceSensitive = plan.mode === 'research' ||
    plan.requiresLexicalEvidence ||
    plan.complexity >= 3 ||
    plan.requiredEvidence.some((item) => item !== 'none');
  if (!review.available && evidenceSensitive) {
    // The compact review status is stored in the source bundle and shown in evidence details.
  } else if (review.status === 'failed' || review.status === 'needs_improvement') {
    notes.push('Some requested details or material claims could not be fully supported by the available evidence.');
  } else if (review.status === 'pass_with_limitations' && evidenceSensitive) {
    notes.push('Some material claims could not be independently verified against the supplied evidence.');
  }
  if (candidateNotAccepted) {
    notes.push('A proposed answer correction or revision could not be verified, so the previously accepted answer was retained.');
  }
  if (unmatchedMarkersRemoved) {
    notes.push('Unavailable source markers were removed because they did not match retrieved evidence.');
  }
  if (notes.length === 0) return answer;
  const disclosure = `Note: ${[...new Set(notes)].join(' ')}`;
  return `${answer.trim()}\n\n${disclosure}`;
}

function removeLegacyReviewDisclosure(answer: string): string {
  return answer
    .replace(
      /\n*\s*(?:Note:\s*)?Independent source and answer(?: quality|-quality) review was unavailable;?\s*material claims should be treated as unverified\.?/gi,
      '',
    )
    .replace(
      /\n*\s*Independent source and answer-quality review was unavailable\.?/gi,
      '',
    )
    .trim();
}

async function persistReviewedCitations(
  persistence: GatewayPersistence,
  userId: string,
  messageId: string,
  review: AnswerReview,
  evidence: EvidenceRecord[],
): Promise<void> {
  if (!review.available) return;
  const evidenceById = new Map(evidence.map((item) => [item.id, item]));
  const saved = new Set<string>();
  for (const claim of review.claims) {
    if (claim.status !== 'supported' && claim.status !== 'partially_supported') continue;
    for (const quote of claim.evidenceQuotes) {
      const source = evidenceById.get(quote.sourceId);
      if (!source || !source.content.includes(quote.quote)) continue;
      const key = `${source.id}\u0000${quote.quote}`;
      if (saved.has(key)) continue;
      saved.add(key);
      const reference = source.reference ?? source.displayLabel ?? source.label;
      await persistence.saveCitation(userId, messageId, {
        citationType: source.kind === 'retrieved_source'
          ? 'external_research'
          : source.sourceType === 'scripture'
            ? 'scripture'
            : 'context_evidence',
        sourceType: source.sourceType,
        source: source.kind === 'retrieved_source'
          ? source.publisher ?? null
          : source.source ?? null,
        reference,
        metadata: {
          schema_version: 1,
          evidence_kind: source.kind,
          display_label: source.displayLabel ?? source.label,
          evidence_label: source.label,
          supporting_quote: quote.quote,
          original_source_type: source.sourceType,
          original_reference: reference,
          original_source: source.kind === 'retrieved_source'
            ? source.publisher ?? null
            : source.source ?? null,
          ...(source.kind === 'retrieved_source'
            ? {
                external_source: {
                  title: source.title,
                  url: source.url ?? reference,
                  publisher: source.publisher,
                  author: source.author,
                  published_at: source.publishedAt,
                  source_format: source.sourceFormat,
                  document_id: source.documentId,
                  section: source.section,
                  page_start: source.pageStart,
                  page_end: source.pageEnd,
                  retrieval_checkpoint: source.retrievalCheckpoint,
                  source_category: source.sourceCategory,
                },
              }
            : {
                context_evidence: {
                  source: source.source,
                  translation: source.translation,
                  subject: source.subject,
                  retrieval_method: source.retrievalMethod,
                  retrieval_classification: source.retrievalClassification,
                  evidence: source.evidence,
                },
              }),
        },
      });
    }
  }
}

async function recordUsage(persistence: GatewayPersistence, record: UsageRecord): Promise<void> {
  await persistence.recordUsage(record);
}

async function withUsageWriteTimeout<T>(
  operation: Promise<T>,
  timeoutMs = 5000,
): Promise<T> {
  let timeout: ReturnType<typeof setTimeout> | undefined;
  try {
    return await Promise.race([
      operation,
      new Promise<never>((_resolve, reject) => {
        timeout = setTimeout(
          () => reject(new Error('Usage persistence timed out')),
          timeoutMs,
        );
      }),
    ]);
  } finally {
    if (timeout) clearTimeout(timeout);
  }
}

async function safeRecordFailure(
  persistence: GatewayPersistence,
  userId: string,
  requestId: string,
  conversationId: string | null,
  model: string,
  latencyMs: number,
  error: unknown,
  failureStage: string,
  usage: RequestUsageAccumulator,
  status: 'failed' | 'cancelled' | 'timed_out' | 'interrupted' = 'failed',
): Promise<void> {
  const diagnostics = usageFailureDiagnostics(error);
  try {
    await persistence.recordUsage({
      userId,
      requestId,
      conversationId,
      model,
      provider: 'openrouter',
      status,
      latencyMs,
      inputTokens: usage.inputTokens,
      inputTokensComplete: usage.inputTokensComplete,
      outputTokens: usage.outputTokens,
      outputTokensComplete: usage.outputTokensComplete,
      providerCalls: usage.providerCalls,
      errorCode: diagnostics.errorCode,
      failureStage,
      ...(diagnostics.diagnosticCode
        ? { diagnosticCode: diagnostics.diagnosticCode }
        : {}),
    });
  } catch (usageError) {
    const details = usageError instanceof SupabasePersistenceError
      ? persistenceErrorLogFields(usageError)
      : { errorName: usageError instanceof Error ? usageError.name : 'UnknownError' };
    try {
      console.error(JSON.stringify({
        type: 'usage_persistence_failure',
        phase: 'failed_request_telemetry',
        requestId,
        ...details,
      }));
    } catch {
      // Diagnostic logging must not replace the original request failure.
    }
  }
}

class BodySizeError extends Error {}

class RateLimitError extends Error {
  constructor() {
    super('Eden AI request limit reached. Please try again shortly.');
    this.name = 'RateLimitError';
  }
}

type RateLimiterOptions = {
  maxConcurrentRequests?: number;
  maxConcurrentRequestsPerUser: number;
  requestsPerMinutePerUser: number;
};

type UserRequestState = {
  requestTimestamps: number[];
  activeRequests: number;
};

class InMemoryRateLimiter {
  private readonly users = new Map<string, UserRequestState>();
  private activeRequests = 0;
  private lastPrunedAt = 0;

  constructor(private readonly options: RateLimiterOptions) {}

  get activeRequestCount(): number {
    return this.activeRequests;
  }

  acquire(userId: string): boolean {
    const now = Date.now();
    this.pruneExpiredUsers(now);
    const state = this.users.get(userId);
    const recent = (state?.requestTimestamps ?? [])
      .filter((timestamp) => now - timestamp < 60_000);
    if (
      (this.options.maxConcurrentRequests !== undefined &&
        this.activeRequests >= this.options.maxConcurrentRequests) ||
      (state?.activeRequests ?? 0) >= this.options.maxConcurrentRequestsPerUser ||
      recent.length >= this.options.requestsPerMinutePerUser
    ) {
      return false;
    }
    this.users.set(userId, {
      requestTimestamps: [...recent, now],
      activeRequests: (state?.activeRequests ?? 0) + 1,
    });
    this.activeRequests += 1;
    return true;
  }

  release(userId: string): void {
    const state = this.users.get(userId);
    if (!state || state.activeRequests === 0) return;
    state.activeRequests -= 1;
    this.activeRequests -= 1;
  }

  private pruneExpiredUsers(now: number): void {
    if (now - this.lastPrunedAt < 60_000) return;
    this.lastPrunedAt = now;
    for (const [userId, state] of this.users) {
      const requestTimestamps = state.requestTimestamps
        .filter((timestamp) => now - timestamp < 60_000);
      if (state.activeRequests === 0 && requestTimestamps.length === 0) {
        this.users.delete(userId);
      } else if (requestTimestamps.length !== state.requestTimestamps.length) {
        this.users.set(userId, { ...state, requestTimestamps });
      }
    }
  }
}

function readJson(request: IncomingMessage): Promise<unknown> {
  return new Promise((resolve, reject) => {
    const contentLength = Number(request.headers['content-length'] ?? 0);
    if (contentLength > MAX_BODY_BYTES) {
      request.resume();
      reject(new BodySizeError());
      return;
    }
    let body = '';
    let bodyBytes = 0;
    let settled = false;
    request.setEncoding('utf8');
    request.on('data', (chunk: string) => {
      if (settled) return;
      body += chunk;
      bodyBytes += Buffer.byteLength(chunk, 'utf8');
      if (bodyBytes > MAX_BODY_BYTES) {
        settled = true;
        request.resume();
        reject(new BodySizeError());
      }
    });
    request.on('end', () => {
      if (settled) return;
      try { resolve(JSON.parse(body)); } catch { reject(new RequestValidationError('Request body must be valid JSON')); }
    });
    request.on('error', reject);
  });
}

function writeEvent(response: ServerResponse, event: Record<string, unknown>): boolean {
  if (response.destroyed || response.writableEnded) return false;
  return response.write(`${JSON.stringify(event)}\n`);
}

function waitForResponseDrain(
  response: ServerResponse,
  signal: AbortSignal,
): Promise<void> {
  if (response.destroyed || response.writableEnded ||
      !response.writableNeedDrain || signal.aborted) {
    return Promise.resolve();
  }
  return new Promise((resolve) => {
    const finish = () => {
      response.off('drain', finish);
      response.off('close', finish);
      response.off('error', finish);
      signal.removeEventListener('abort', finish);
      resolve();
    };
    response.once('drain', finish);
    response.once('close', finish);
    response.once('error', finish);
    signal.addEventListener('abort', finish, { once: true });
    if (response.destroyed || response.writableEnded || signal.aborted) finish();
  });
}

function buildDeterministicResearchFallback(
  request: EdenRequest,
  lookup: Awaited<ReturnType<typeof retrieveSources>>,
  investigation: InvestigationState | undefined,
): string {
  const sections = [
    '**Limited fallback:** Eden could not complete provider-generated Research processing, so this answer is not fully researched or reviewed.',
  ];
  if (request.question.trim()) {
    sections.push(`**Question:** ${request.question.trim().slice(0, 500)}`);
  }

  const scripture = (request.context ?? [])
    .filter((item) =>
      item.sourceType === 'scripture' &&
      item.label.trim().length > 0 &&
      item.content.trim().length > 0,
    )
    .slice(0, 3);
  if (scripture.length > 0) {
    sections.push([
      '**Available Scripture context:**',
      ...scripture.map((item) =>
        `- ${item.label}: ${item.content.trim().slice(0, 500)}`),
    ].join('\n'));
  }

  const localEvidence = (request.context ?? [])
    .filter((item) =>
      item.sourceType !== 'scripture' &&
      item.label.trim().length > 0 &&
      item.content.trim().length > 0 &&
      item.label !== 'Context selection',
    )
    .slice(0, 3);
  if (localEvidence.length > 0) {
    sections.push([
      '**Available local context:**',
      ...localEvidence.map((item) =>
        `- ${item.label}: ${item.content.trim().slice(0, 300)}`),
    ].join('\n'));
  }

  if (investigation?.findings.length) {
    sections.push([
      '**Recorded investigation findings:**',
      ...investigation.findings
        .slice(0, 3)
        .map((finding) => `- ${finding.statement.slice(0, 300)}`),
    ].join('\n'));
  }

  if (scripture.length === 0 &&
      localEvidence.length === 0 &&
      !investigation?.findings.length) {
    sections.push(
      'No supplied Scripture or local evidence was available to summarize. No research finding is asserted.',
    );
  }
  if (lookup.status === 'available' || lookup.status === 'partial') {
    sections.push(
      'External sources may have been retrieved, but provider generation was interrupted and no external findings were synthesized.',
    );
  } else {
    sections.push(
      'External research was unavailable or not configured, and no external sources or citations are claimed.',
    );
  }
  sections.push(
    'This is a limited deterministic fallback; it may omit material evidence and should not be treated as a fully reviewed answer.',
  );
  return sections.join('\n\n');
}

function attachSourceBundle(
  answer: string,
  lookup: Awaited<ReturnType<typeof retrieveSources>>,
  review: AnswerReview,
  answerStatus: 'complete' | 'partial' | 'fallback' | 'failed',
): string {
  const bundle = {
    status: lookup.status,
    checkedAt: lookup.checkedAt,
    sources: lookup.sources,
    answerStatus,
    review: {
      available: review.available,
      status: review.status,
      claims: review.claims.map((claim) => ({
        text: claim.text.slice(0, 500),
        category: claim.category,
        sourceIds: claim.sourceIds,
        status: claim.status,
        verificationStrength: claim.verificationStrength,
      })),
      deficiencies: review.deficiencies.slice(0, 8),
    },
  };
  const encoded = Buffer.from(JSON.stringify(bundle), 'utf8').toString('base64url');
  return `${answer}\n[[EDEN_AI_SOURCE_BUNDLE_V1:${encoded}]]`;
}

function addUsage(current: number | null, incoming: number | null): number | null {
  if (incoming === null) return current;
  return current === null ? incoming : current + incoming;
}

function writeJson(response: ServerResponse, status: number, value: unknown): void {
  response.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  response.end(JSON.stringify(value));
}

function setCors(response: ServerResponse, origin: string): void {
  response.setHeader('access-control-allow-origin', origin);
  response.setHeader('vary', 'Origin');
  response.setHeader(
    'access-control-allow-headers',
    'authorization, content-type, x-eden-request-id',
  );
  response.setHeader('access-control-allow-methods', 'GET, POST, PUT, OPTIONS');
}

function getClientRequestId(request: IncomingMessage): string | null {
  const value = request.headers['x-eden-request-id'];
  return typeof value === 'string' &&
    value.length === 36 &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
    ? value.toLowerCase()
    : null;
}

function hasMalformedClientRequestId(request: IncomingMessage): boolean {
  const value = request.headers['x-eden-request-id'];
  return value !== undefined &&
    (typeof value !== 'string' ||
      value.length !== 36 ||
      !/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/i.test(value));
}
