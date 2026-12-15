import { describe, expect, it } from 'vitest';
import {
  instrumentPersistence,
  measureRequestStage,
  recordRequestStage,
  RequestPerformanceTelemetry,
  withRequestPerformanceTelemetry,
} from './performance_telemetry.js';

describe('request performance telemetry', () => {
  it('isolates concurrent request stages and excludes non-allowlisted fields', async () => {
    const records = new Map<string, string>();
    const createTelemetry = (requestId: string) =>
      new RequestPerformanceTelemetry(requestId, (record) => {
        records.set(requestId, record);
      });

    await Promise.all(
      ['request-a', 'request-b'].map((requestId) => {
        const telemetry = createTelemetry(requestId);
        return withRequestPerformanceTelemetry(telemetry, async () => {
          await new Promise((resolve) => setTimeout(resolve, 5));
          recordRequestStage('isolated_stage', undefined, {
            mode: requestId === 'request-a' ? 'ask' : 'research',
            question: 'private content',
          });
          telemetry.finish('completed');
        });
      }),
    );

    const first = JSON.parse(records.get('request-a') ?? '{}') as {
      requestId: string;
      stages: Array<Record<string, unknown>>;
    };
    const second = JSON.parse(records.get('request-b') ?? '{}') as {
      requestId: string;
      stages: Array<Record<string, unknown>>;
    };
    expect(first.requestId).toBe('request-a');
    expect(second.requestId).toBe('request-b');
    expect(first.stages[0]).toMatchObject({ mode: 'ask' });
    expect(second.stages[0]).toMatchObject({ mode: 'research' });
    expect(JSON.stringify([...records.values()])).not.toContain('private content');
  });

  it('measures persistence operations and isolates sink failures from the operation', async () => {
    let completed = false;
    const telemetry = new RequestPerformanceTelemetry('request-id', () => {
      throw new Error('telemetry sink failure');
    });
    const persistence = instrumentPersistence({
      async saveMessage() {
        completed = true;
        return 'saved';
      },
    });

    await withRequestPerformanceTelemetry(telemetry, async () => {
      await expect(
        measureRequestStage('request_stage', () => persistence.saveMessage()),
      ).resolves.toBe('saved');
      telemetry.finish('completed');
    });

    expect(completed).toBe(true);
  });

  it('records failed stage completion without replacing the original error', async () => {
    const records: string[] = [];
    const telemetry = new RequestPerformanceTelemetry(
      'request-id',
      (record) => records.push(record),
    );
    const originalError = new Error('operation failure');

    await withRequestPerformanceTelemetry(telemetry, async () => {
      await expect(
        measureRequestStage('failing_stage', () => {
          throw originalError;
        }),
      ).rejects.toBe(originalError);
      telemetry.finish('failed');
    });

    const log = JSON.parse(records[0] ?? '{}') as {
      stages: Array<Record<string, unknown>>;
    };
    expect(log.stages).toContainEqual(
      expect.objectContaining({ event: 'failing_stage', success: false }),
    );
    expect(records.join('\n')).not.toContain('operation failure');
  });
});
