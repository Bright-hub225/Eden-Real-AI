import { AsyncLocalStorage } from 'node:async_hooks';
import { performance } from 'node:perf_hooks';

type SafeValue = string | number | boolean | null;
type SafeFields = Record<string, SafeValue>;

const allowedFields = new Set([
  'mode',
  'conversationType',
  'stage',
  'status',
  'success',
  'errorCategory',
  'queryCount',
  'sourceCount',
  'evidenceCount',
  'contextItemCount',
  'contextSizeBytes',
  'attachmentPresent',
  'attachmentCount',
  'complexity',
  'taskCategory',
  'intent',
  'operation',
  'pageCount',
  'recordCount',
  'claimCount',
  'providerCallCount',
  'model',
  'reviewStatus',
  'providerStage',
  'httpStatus',
  'clientRequestIdAccepted',
  'semanticAssistanceStatus',
  'invocationCount',
  'theologicalApplicable',
  'theologicalQuestionType',
  'theologicalPositionCount',
  'theologicalCheckCount',
  'attemptedModelCalls',
  'successfulModelCalls',
  'failedModelCalls',
  'timedOutModelCalls',
  'retriedModelCalls',
  'stageStatus',
  'errorCode',
  'providerModel',
  'providerHttpStatus',
  'activeRequestCount',
  'eventKind',
  'messageCount',
  'messageContentBytes',
  'systemPromptBytes',
  'requestBodyBytes',
]);

const telemetryContext = new AsyncLocalStorage<RequestPerformanceTelemetry>();
const providerStageContext = new AsyncLocalStorage<string>();
const MAX_STAGES_PER_REQUEST = 1024;

function isSafeValue(value: unknown): value is SafeValue {
  return value === null ||
    typeof value === 'string' ||
    typeof value === 'number' ||
    typeof value === 'boolean';
}

export class RequestPerformanceTelemetry {
  private readonly startedAt = performance.now();
  private readonly stages: Array<Record<string, SafeValue>> = [];
  private droppedStageCount = 0;
  private finished = false;

  constructor(
    readonly requestId: string,
    private readonly sink: (record: string) => void = (record) => {
      setImmediate(() => {
        try {
          console.info(record);
        } catch {
          // Telemetry must never affect request handling.
        }
      });
    },
  ) {}

  record(
    event: string,
    durationMs?: number,
    fields: Record<string, unknown> = {},
  ): void {
    if (this.finished) return;
    try {
      if (this.stages.length >= MAX_STAGES_PER_REQUEST) {
        this.droppedStageCount += 1;
        return;
      }
      const safeFields: SafeFields = {};
      for (const [key, value] of Object.entries(fields)) {
        if (allowedFields.has(key) && isSafeValue(value)) {
          safeFields[key] = value;
        }
      }
      this.stages.push({
        event,
        timestampUtc: new Date().toISOString(),
        elapsedMs: Math.max(0, performance.now() - this.startedAt),
        ...(durationMs === undefined
          ? {}
          : { durationMs: Math.max(0, durationMs) }),
        ...safeFields,
      });
    } catch {
      this.droppedStageCount += 1;
    }
  }

  finish(status: string): void {
    if (this.finished) return;
    this.finished = true;
    try {
      this.sink(
        JSON.stringify({
          type: 'eden_ai_performance',
          requestId: this.requestId,
          status,
          totalBackendMs: Math.max(0, performance.now() - this.startedAt),
          stages: this.stages,
          ...(this.droppedStageCount > 0
            ? { droppedStageCount: this.droppedStageCount }
            : {}),
        }),
      );
    } catch {
      // Telemetry must never affect request handling.
    }
  }
}

export function withRequestPerformanceTelemetry<T>(
  telemetry: RequestPerformanceTelemetry,
  operation: () => T,
): T {
  return telemetryContext.run(telemetry, operation);
}

export function recordRequestStage(
  event: string,
  durationMs?: number,
  fields: Record<string, unknown> = {},
): void {
  telemetryContext.getStore()?.record(event, durationMs, fields);
}

export function withProviderStage<T>(stage: string, operation: () => T): T {
  return providerStageContext.run(stage, operation);
}

export function currentProviderStage(): string | undefined {
  return providerStageContext.getStore();
}

export async function measureRequestStage<T>(
  event: string,
  operation: () => Promise<T> | T,
  fields: Record<string, unknown> = {},
): Promise<T> {
  const telemetry = telemetryContext.getStore();
  if (!telemetry) return await operation();
  const startedAt = performance.now();
  let success = false;
  try {
    const result = await operation();
    success = true;
    return result;
  } finally {
    telemetry.record(event, performance.now() - startedAt, {
      ...fields,
      success,
    });
  }
}

export function instrumentPersistence<T extends object>(persistence: T): T {
  return new Proxy(persistence, {
    get(target, property, receiver) {
      const value = Reflect.get(target, property, receiver);
      if (typeof value !== 'function') return value;
      return (...args: unknown[]) =>
        measureRequestStage(
          `persistence.${String(property)}`,
          () => Reflect.apply(value, target, args),
          { operation: String(property) },
        );
    },
  });
}
