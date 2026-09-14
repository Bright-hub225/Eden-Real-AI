import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { AuthenticationError, verifySupabaseToken } from './auth.js';
import type { GatewayConfig } from './config.js';
import { ProviderEmptyResponseError, ProviderRequestError, streamProviderAnswer, type ProviderStreamEvent } from './provider.js';
import { buildProviderMessages, parseEdenRequest, RequestValidationError, type EdenRequest } from './request.js';
import { AccessDeniedError, createRequestId, SupabasePersistenceError, type GatewayPersistence, type UsageRecord } from './persistence.js';

const MAX_BODY_BYTES = 256_000;
const PROVIDER_CONCURRENCY_LIMIT = 2;
const REQUESTS_PER_MINUTE_LIMIT = 20;

export type GatewayDependencies = {
  persistence: GatewayPersistence;
  provider?: typeof streamProviderAnswer;
  authenticate?: typeof verifySupabaseToken;
};

export function createGatewayServer(config: GatewayConfig, dependencies: GatewayDependencies) {
  const provider = dependencies.provider ?? streamProviderAnswer;
  const authenticate = dependencies.authenticate ?? verifySupabaseToken;
  const limiter = new InMemoryRateLimiter();
  return createServer(async (request, response) => {
    setCors(response, config.edenAllowedOrigin);
    if (request.method === 'OPTIONS') return response.end();
    if (request.method === 'GET' && request.url === '/health') return writeJson(response, 200, { status: 'ok' });
    if (request.method !== 'POST' || request.url !== '/api/eden-ai/stream') return writeJson(response, 404, { error: 'Not found' });

    const requestId = createRequestId();
    const startedAt = Date.now();
    let userId: string | undefined;
    let edenRequest: EdenRequest | undefined;
    let conversationId: string | null = null;
    let researchSessionId: string | null = null;
    let inputTokens: number | null = null;
    let outputTokens: number | null = null;
    let tokenCount = 0;
    let acquired = false;

    try {
      const user = await authenticate(request.headers.authorization ?? null, config);
      userId = user.id;
      if (!limiter.acquire(userId)) throw new RateLimitError();
      acquired = true;
      edenRequest = parseEdenRequest(await readJson(request));
      conversationId = await dependencies.persistence.resolveConversation(userId, edenRequest);
      if (conversationId) await dependencies.persistence.saveMessage(userId, conversationId, 'user', edenRequest.question, { mode: edenRequest.mode });
      researchSessionId = await dependencies.persistence.startResearch(userId, edenRequest);

      const abort = new AbortController();
      response.on('close', () => {
        if (!response.writableEnded) abort.abort();
      });
      const tokens = await provider(buildProviderMessages(edenRequest), {
        apiKey: config.openAiApiKey,
        model: config.openAiModel,
        baseUrl: config.openAiBaseUrl,
      }, abort.signal);

      response.writeHead(200, {
        'content-type': 'application/x-ndjson; charset=utf-8',
        'cache-control': 'no-cache',
        connection: 'keep-alive',
      });
      writeEvent(response, { type: 'started' });
      await emitResearch(response, dependencies.persistence, userId, researchSessionId, 'request_started');
      await emitResearch(response, dependencies.persistence, userId, researchSessionId, 'context_processed', { count: edenRequest.context?.length ?? 0 });
      for (const citation of edenRequest.context?.filter((item) => item.sourceType === 'scripture') ?? []) {
        writeEvent(response, { type: 'citation', reference: citation.label });
        await emitResearch(response, dependencies.persistence, userId, researchSessionId, 'citation_discovered', { reference: citation.label });
      }
      await emitResearch(response, dependencies.persistence, userId, researchSessionId, 'generation_started');

      let answer = '';
      if (conversationId) writeEvent(response, { type: 'conversation', id: conversationId });
      for await (const event of tokens) {
        if (event.type === 'token') {
          tokenCount += 1;
          answer += event.text;
          writeEvent(response, { type: 'token', text: event.text });
        } else {
          inputTokens = event.inputTokens;
          outputTokens = event.outputTokens;
        }
      }

      if (answer.trim().length === 0) {
        throw new ProviderEmptyResponseError(config.openAiBaseUrl, config.openAiModel, config.openAiApiKey.trim().length > 0);
      }

      if (conversationId) {
        const assistantMessageId = await dependencies.persistence.saveMessage(userId, conversationId, 'assistant', answer, { model: config.openAiModel });
        for (const citation of edenRequest.context?.filter((item) => item.sourceType === 'scripture') ?? []) {
          await dependencies.persistence.saveCitation(userId, assistantMessageId, citation);
        }
      }
      await emitResearch(response, dependencies.persistence, userId, researchSessionId, 'generation_completed');
      await dependencies.persistence.completeResearch(userId, researchSessionId, 'completed');
      await recordUsage(dependencies.persistence, { userId, requestId, conversationId, model: config.openAiModel, provider: 'openai-compatible', status: 'completed', latencyMs: Date.now() - startedAt, inputTokens, outputTokens });
      console.info(JSON.stringify({ requestId, userId, mode: edenRequest.mode, provider: 'openai-compatible', model: config.openAiModel, providerReturnedContent: true, tokenCount, status: 'completed', latencyMs: Date.now() - startedAt }));
      writeEvent(response, { type: 'completed' });
      response.end();
    } catch (error) {
      const safeMessage = 'Eden AI generation failed.';
      logProviderFailure(error, requestId, config);
      if (userId) {
        await safeRecordFailure(dependencies.persistence, userId, requestId, conversationId, config.openAiModel, Date.now() - startedAt, error);
        await safeCompleteResearch(dependencies.persistence, userId, researchSessionId);
      }
      if (response.headersSent) {
        writeEvent(response, { type: 'error', message: safeMessage });
        response.end();
        return;
      }
      writeJson(response, statusForError(error), { error: publicError(error) });
    } finally {
      if (acquired && userId) limiter.release(userId);
    }
  });
}

export function statusForError(error: unknown): number {
  if (error instanceof AuthenticationError) return 401;
  if (error instanceof RequestValidationError) return 400;
  if (error instanceof BodySizeError) return 413;
  if (error instanceof AccessDeniedError) return 403;
  if (error instanceof RateLimitError) return 429;
  return 502;
}

function publicError(error: unknown): string {
  if (error instanceof AuthenticationError || error instanceof RequestValidationError || error instanceof AccessDeniedError) return error.message;
  if (error instanceof BodySizeError) return 'Request body is too large';
  if (error instanceof RateLimitError) return error.message;
  return 'AI provider unavailable';
}

function logProviderFailure(error: unknown, requestId: string, config: GatewayConfig): void {
  const details = error instanceof ProviderRequestError
    ? {
        requestId,
        provider: error.provider,
        baseUrl: error.baseUrl,
        model: error.model,
        hasApiKey: error.hasApiKey,
        status: error.status,
        errorName: error.errorName,
        errorMessage: error.errorMessage ?? error.message,
      }
    : error instanceof SupabasePersistenceError
      ? {
          requestId,
          provider: 'openai-compatible',
          baseUrl: config.openAiBaseUrl,
          model: config.openAiModel,
          hasApiKey: config.openAiApiKey.trim().length > 0,
          errorName: error.name,
          operation: error.operation,
          table: error.table,
          status: error.status,
          code: error.code,
          errorMessage: error.errorMessage ?? error.message,
        }
      : {
          requestId,
          provider: 'openai-compatible',
          baseUrl: config.openAiBaseUrl,
          model: config.openAiModel,
          hasApiKey: config.openAiApiKey.trim().length > 0,
          errorName: error instanceof Error ? error.name : 'UnknownError',
          errorMessage: error instanceof Error ? error.message : 'Unknown provider failure',
        };

  const logType = error instanceof SupabasePersistenceError
    ? 'persistence_failure'
    : error instanceof ProviderRequestError
      ? 'provider_failure'
      : 'request_failure';

  console.error(JSON.stringify({
    type: logType,
    ...details,
  }));
}

async function emitResearch(response: ServerResponse, persistence: GatewayPersistence, userId: string, sessionId: string | null, type: string, data: Record<string, unknown> = {}): Promise<void> {
  writeEvent(response, { type: 'research_step', step: type });
  await persistence.recordResearchEvent(userId, sessionId, { type, data });
}

async function recordUsage(persistence: GatewayPersistence, record: UsageRecord): Promise<void> {
  await persistence.recordUsage(record);
}

async function safeRecordFailure(persistence: GatewayPersistence, userId: string, requestId: string, conversationId: string | null, model: string, latencyMs: number, error: unknown): Promise<void> {
  try {
    await persistence.recordUsage({ userId, requestId, conversationId, model, provider: 'openai-compatible', status: 'failed', latencyMs, inputTokens: null, outputTokens: null, errorMessage: 'Request failed' });
  } catch {
    // Failure telemetry must never leak provider or database details to the client.
  }
}

async function safeCompleteResearch(persistence: GatewayPersistence, userId: string, sessionId: string | null): Promise<void> {
  try {
    await persistence.completeResearch(userId, sessionId, 'archived');
  } catch {
    // The stream is already failing; do not replace its safe error response.
  }
}

class BodySizeError extends Error {}

class RateLimitError extends Error {
  constructor() {
    super('Eden AI request limit reached. Please try again shortly.');
    this.name = 'RateLimitError';
  }
}

class InMemoryRateLimiter {
  private readonly requests = new Map<string, number[]>();
  private readonly active = new Map<string, number>();

  acquire(userId: string): boolean {
    const now = Date.now();
    const recent = (this.requests.get(userId) ?? []).filter((timestamp) => now - timestamp < 60_000);
    const active = this.active.get(userId) ?? 0;
    if (active >= PROVIDER_CONCURRENCY_LIMIT || recent.length >= REQUESTS_PER_MINUTE_LIMIT) return false;
    this.requests.set(userId, [...recent, now]);
    this.active.set(userId, active + 1);
    return true;
  }

  release(userId: string): void {
    const active = this.active.get(userId) ?? 0;
    if (active <= 1) this.active.delete(userId);
    else this.active.set(userId, active - 1);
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
    let settled = false;
    request.setEncoding('utf8');
    request.on('data', (chunk: string) => {
      if (settled) return;
      body += chunk;
      if (Buffer.byteLength(body, 'utf8') > MAX_BODY_BYTES) {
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

function writeEvent(response: ServerResponse, event: Record<string, unknown>): void {
  response.write(`${JSON.stringify(event)}\n`);
}

function writeJson(response: ServerResponse, status: number, value: unknown): void {
  response.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  response.end(JSON.stringify(value));
}

function setCors(response: ServerResponse, origin: string): void {
  response.setHeader('access-control-allow-origin', origin);
  response.setHeader('vary', 'Origin');
  response.setHeader('access-control-allow-headers', 'authorization, content-type');
  response.setHeader('access-control-allow-methods', 'POST, OPTIONS');
}
