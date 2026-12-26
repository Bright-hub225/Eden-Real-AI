import { describe, expect, it, vi } from 'vitest';
import { InvestigationWorker } from './investigation_worker.js';
import type {
  GatewayPersistence,
  InvestigationJob,
} from './persistence.js';

describe('InvestigationWorker', () => {
  it('shares an active drain instead of claiming work from overlapping polls', async () => {
    let releaseJob: () => void = () => undefined;
    let markJobStarted: () => void = () => undefined;
    const jobStarted = new Promise<void>((resolve) => {
      markJobStarted = resolve;
    });
    const waitForRelease = new Promise<void>((resolve) => {
      releaseJob = resolve;
    });
    const job: InvestigationJob = {
      id: 'job-1',
      userId: 'user-1',
      sessionId: 'session-1',
      payload: {},
      attemptCount: 1,
      maxAttempts: 3,
    };
    let claimCount = 0;
    const persistence = createPersistence({
      claimInvestigationJob: vi.fn(async () => {
        claimCount += 1;
        return claimCount === 1 ? job : null;
      }),
      completeInvestigationJob: vi.fn(async () => true),
    });
    const worker = new InvestigationWorker({
      persistence,
      tavilyBaseUrl: 'https://search.example.test',
    });
    const processJob = vi.fn(async () => {
      markJobStarted();
      await waitForRelease;
      return 'complete' as const;
    });
    worker.processJob = processJob;

    const firstDrain = worker.drainOnce();
    await jobStarted;
    const overlappingDrain = worker.drainOnce();
    await Promise.resolve();

    expect(claimCount).toBe(1);
    releaseJob();
    await Promise.all([firstDrain, overlappingDrain]);

    expect(processJob).toHaveBeenCalledTimes(1);
    expect(persistence.completeInvestigationJob).toHaveBeenCalledTimes(1);
    expect(claimCount).toBe(2);
  });

  it('keeps a failed job update from rejecting the background drain with private error text', async () => {
    const job: InvestigationJob = {
      id: 'job-1',
      userId: 'user-1',
      sessionId: 'session-1',
      payload: {},
      attemptCount: 1,
      maxAttempts: 3,
    };
    let claimed = false;
    const failInvestigationJob = vi.fn(async () => {
      throw new Error('private provider response');
    });
    const persistence = createPersistence({
      claimInvestigationJob: async () => {
        if (claimed) return null;
        claimed = true;
        return job;
      },
      failInvestigationJob,
    });
    const worker = new InvestigationWorker({
      persistence,
      tavilyBaseUrl: 'https://search.example.test',
    });
    worker.processJob = async () => {
      throw new Error('private provider response');
    };

    await expect(worker.drainOnce()).resolves.toBe(0);

    expect(failInvestigationJob).toHaveBeenCalledWith(
      job.id,
      expect.any(String),
      expect.any(String),
      'Error: Investigation processing failed',
    );
  });
});

function createPersistence(
  overrides: Partial<GatewayPersistence> = {},
): GatewayPersistence {
  return {
    resolveConversation: async () => null,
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
    ...overrides,
  };
}
