import { createHash, randomUUID } from 'node:crypto';
import type { GatewayPersistence, InvestigationJob } from './persistence.js';
import {
  buildHierarchicalSynthesis,
  markEvidenceExamined,
  markEvidenceSelected,
  nextPendingInvestigationAction,
  recordDiscoveredEvidence,
  updateInvestigationAction,
  completeInvestigationStage,
  finishInvestigationStage,
  type InvestigationEvidence,
  type InvestigationState,
} from './investigation.js';
import { retrieveSources, type RetrievedSource, type SourceLookup } from './source_retrieval.js';
import type { EdenMode } from './request.js';

export type InvestigationWorkerDependencies = {
  persistence: GatewayPersistence;
  tavilyApiKey?: string;
  tavilyBaseUrl: string;
  retrieve?: typeof retrieveSources;
  fetcher?: typeof fetch;
  workerId?: string;
  leaseSeconds?: number;
  pollIntervalMs?: number;
};

export class InvestigationWorker {
  private timer: ReturnType<typeof setInterval> | undefined;
  private readonly workerId: string;
  private readonly leaseSeconds: number;
  private readonly pollIntervalMs: number;
  private activeDrain: Promise<number> | undefined;

  constructor(private readonly dependencies: InvestigationWorkerDependencies) {
    this.workerId = dependencies.workerId ?? `eden-worker-${randomUUID()}`;
    this.leaseSeconds = dependencies.leaseSeconds ?? 60;
    this.pollIntervalMs = dependencies.pollIntervalMs ?? 5000;
  }

  start(): void {
    if (this.timer) return;
    this.scheduleDrain();
    this.timer = setInterval(() => this.scheduleDrain(), this.pollIntervalMs);
  }

  stop(): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = undefined;
    }
  }

  async drainOnce(): Promise<number> {
    if (this.activeDrain) return this.activeDrain;
    const drain = this.drainAvailableJobs();
    this.activeDrain = drain;
    try {
      return await drain;
    } finally {
      if (this.activeDrain === drain) this.activeDrain = undefined;
    }
  }

  private scheduleDrain(): void {
    void this.drainOnce().catch((error: unknown) => {
      console.error(JSON.stringify({
        type: 'investigation_worker_drain_failed',
        errorName: error instanceof Error ? error.name : 'UnknownError',
      }));
    });
  }

  private async drainAvailableJobs(): Promise<number> {
    if (!this.dependencies.persistence.claimInvestigationJob ||
        !this.dependencies.persistence.loadInvestigation ||
        !this.dependencies.persistence.saveInvestigation ||
        !this.dependencies.persistence.completeInvestigationJob) {
      return 0;
    }
    let processed = 0;
    for (;;) {
      let job: InvestigationJob | null;
      try {
        job = await this.dependencies.persistence.claimInvestigationJob(
          this.workerId,
          this.leaseSeconds,
        );
      } catch (error) {
        console.error(JSON.stringify({
          type: 'investigation_worker_claim_failed',
          errorName: error instanceof Error ? error.name : 'UnknownError',
        }));
        break;
      }
      if (!job) break;
      let heartbeatPending = false;
      const heartbeat = this.dependencies.persistence.heartbeatInvestigationJob
        ? setInterval(() => {
            if (heartbeatPending) return;
            heartbeatPending = true;
            void this.dependencies.persistence.heartbeatInvestigationJob?.(
              job.id,
              this.workerId,
              this.leaseSeconds,
            ).then((renewed) => {
              if (!renewed) {
                console.warn(JSON.stringify({
                  type: 'investigation_worker_lease_not_renewed',
                }));
              }
            }).catch((error: unknown) => {
              console.error(JSON.stringify({
                type: 'investigation_worker_heartbeat_failed',
                errorName: error instanceof Error ? error.name : 'UnknownError',
              }));
            }).finally(() => {
              heartbeatPending = false;
            });
          }, Math.max(1000, Math.floor(this.leaseSeconds * 1000 / 3)))
        : undefined;
      try {
        const outcome = await this.processJob(job);
        if (outcome === 'requeue') {
          const requeued = await this.dependencies.persistence.failInvestigationJob?.(
            job.id,
            this.workerId,
            new Date(Date.now() + 1000).toISOString(),
            'Investigation stage completed; additional work remains queued.',
          );
          if (requeued === false) {
            console.warn(JSON.stringify({
              type: 'investigation_worker_job_update_rejected',
              operation: 'requeue',
            }));
          }
        } else {
          const completed = await this.dependencies.persistence.completeInvestigationJob(job.id, this.workerId);
          if (!completed) {
            console.warn(JSON.stringify({
              type: 'investigation_worker_job_update_rejected',
              operation: 'complete',
            }));
          }
        }
        processed += 1;
      } catch (error) {
        const retryAt = new Date(
          Date.now() + Math.min(
            60_000,
            5_000 * (2 ** Math.max(0, job.attemptCount - 1)),
          ),
        ).toISOString();
        try {
          const updated = await this.dependencies.persistence.failInvestigationJob?.(
            job.id,
            this.workerId,
            job.attemptCount < job.maxAttempts ? retryAt : null,
            error instanceof Error
              ? `${error.name}: Investigation processing failed`
              : 'UnknownError: Investigation processing failed',
          );
          if (updated === false) {
            console.warn(JSON.stringify({
              type: 'investigation_worker_job_update_rejected',
              operation: 'fail',
            }));
          }
        } catch (failureError) {
          console.error(JSON.stringify({
            type: 'investigation_worker_failure_update_failed',
            errorName: failureError instanceof Error
              ? failureError.name
              : 'UnknownError',
          }));
        }
      } finally {
        if (heartbeat) clearInterval(heartbeat);
      }
    }
    return processed;
  }

  async processJob(job: InvestigationJob): Promise<'complete' | 'requeue'> {
    const checkpoint = await this.dependencies.persistence.loadInvestigation(
      job.userId,
      job.sessionId,
    );
    if (!checkpoint) {
      throw new Error('Investigation checkpoint is unavailable');
    }
    let state = checkpoint.state;
    if (state.status === 'completed') return 'complete';

    const action = nextPendingInvestigationAction(state);
    if (!action) {
      const stageId = state.stages.at(-1)?.id;
      if (stageId) state = finishInvestigationStage(state, stageId, 'completed');
      await this.dependencies.persistence.saveInvestigation(
        job.userId,
        job.sessionId,
        state,
        investigationItems(state),
        checkpoint.revision,
      );
      return 'complete';
    }

    const stageId = state.stages.at(-1)?.id;
    if (!stageId) throw new Error('Investigation worker found no active stage');
    state = updateInvestigationAction(state, action.id, stageId, 'executing');
    let revision = await this.dependencies.persistence.saveInvestigation(
      job.userId,
      job.sessionId,
      state,
      investigationItems(state),
      checkpoint.revision,
    );

    const lookup = await this.retrieve(action.searchQuery, state.mode);
    const known = new Set(state.evidence.map((item) =>
      `${item.sourceIdentity}\u0000${item.content}`,
    ));
    const evidence = lookup.sources
      .filter((source) => !known.has(`${source.url}\u0000${source.excerpt}`))
      .map((source) => investigationEvidence(source, stageId));
    if (evidence.length > 0) {
      state = recordDiscoveredEvidence(state, stageId, evidence);
    }

    state = updateInvestigationAction(
      state,
      action.id,
      stageId,
      evidence.length > 0 ? 'completed' : 'blocked',
      evidence.length > 0
        ? `Worker retrieved ${evidence.length} new evidence record(s).`
        : `Worker retrieval returned no new evidence: ${lookup.status}.`,
    );
    if (evidence.length > 0) {
      state = markEvidenceSelected(
        state,
        stageId,
        evidence.map((item) => item.id),
      );
      state = markEvidenceExamined(
        state,
        stageId,
        evidence.map((item) => item.id),
      );
    }
    state = buildHierarchicalSynthesis(
      state,
      stageId,
      state.synthesis.find((item) => item.level === 'final')?.statement ??
        'Incremental evidence synthesis checkpoint.',
    );
    state = completeInvestigationStage(state, stageId);

    revision = await this.dependencies.persistence.saveInvestigation(
      job.userId,
      job.sessionId,
      state,
      investigationItems(state),
      revision,
    );
    return nextPendingInvestigationAction(state) ? 'requeue' : 'complete';
  }

  private async retrieve(query: string, mode: EdenMode): Promise<SourceLookup> {
    const retrieve = this.dependencies.retrieve ?? retrieveSources;
    if (!this.dependencies.tavilyApiKey) {
      return { status: 'not_configured', sources: [] };
    }
    return retrieve(
      mode,
      query,
      {
        tavilyApiKey: this.dependencies.tavilyApiKey,
        tavilyBaseUrl: this.dependencies.tavilyBaseUrl,
      },
      this.dependencies.fetcher ?? fetch,
    );
  }
}

function investigationEvidence(
  source: RetrievedSource,
  stageId: string,
): InvestigationEvidence {
  return {
    id: `worker-${createHash('sha256')
      .update(`${source.url}\u0000${source.documentId ?? ''}\u0000${source.excerpt}`)
      .digest('hex')
      .slice(0, 32)}`,
    sourceIdentity: source.url,
    sourceName: source.title,
    retrievalMethod: source.documentId ? 'tavily_extract' : 'tavily_search',
    verification: 'retrieved',
    completeness: source.sourceFormat === 'full_document'
      ? 'complete_document'
      : source.sourceFormat === 'section'
        ? 'section'
        : 'search_snippet',
    contentReference: source.documentId
      ? `${source.documentId}#${source.section ?? 'document'}`
      : source.url,
    content: source.excerpt,
    discoveredAtStage: stageId,
    selectedAtStages: [],
    examinedAtStages: [],
    supportingFindingIds: [],
    limitations: source.sourceFormat === 'search_snippet'
      ? ['search_snippet_only']
      : source.sourceFormat === 'section'
        ? ['section_only']
        : [],
    ...(source.documentId ? { documentIdentity: source.documentId } : {}),
    ...(source.section ? { sectionReferences: [source.section] } : {}),
    ...(source.retrievalCheckpoint
      ? { retrievalCheckpoint: source.retrievalCheckpoint }
      : {}),
  };
}

function investigationItems(state: InvestigationState): import('./persistence.js').InvestigationItem[] {
  return [
    ...state.actions.map((item) => ({ type: 'action' as const, key: item.id, payload: { ...item } })),
    ...state.evidence.map((item) => ({ type: 'evidence' as const, key: item.id, payload: { ...item } })),
    ...state.findings.map((item) => ({ type: 'finding' as const, key: item.id, payload: { ...item } })),
    ...state.stages.map((item) => ({ type: 'stage' as const, key: item.id, payload: { ...item } })),
    ...state.contradictions.map((item) => ({ type: 'contradiction' as const, key: item.id, payload: { ...item } })),
    ...state.synthesis.map((item) => ({ type: 'synthesis' as const, key: item.id, payload: { ...item } })),
  ];
}
