import { performance } from 'node:perf_hooks';
import {
  currentProviderStage,
  recordRequestStage,
} from './performance_telemetry.js';
import {
  isNemotronModel,
  OPENROUTER_BASE_URL,
} from './config.js';

export type ChatMessage = { role: 'system' | 'user' | 'assistant'; content: string };
export type ProviderStreamEvent =
  | { type: 'token'; text: string }
  | {
      type: 'usage';
      inputTokens: number | null;
      outputTokens: number | null;
      totalTokens?: number | null;
      costUsd?: number | null;
    };

type ProviderStreamObservation = 'text' | 'reasoning' | 'non_text';

type ProviderConfig = {
  apiKey: string;
  model: string;
  timeoutMs?: number;
  maxTokens?: number;
};
export const PROVIDER_TIMEOUT_MS = 120000;

export class ProviderRequestError extends Error {
  readonly provider = 'openrouter';
  readonly status?: number;
  readonly baseUrl: string;
  readonly model: string;
  readonly hasApiKey: boolean;
  readonly errorName?: string;
  readonly errorMessage?: string;

  constructor(
    message: string,
    details: {
      baseUrl: string;
      model: string;
      hasApiKey: boolean;
      status?: number;
      errorName?: string;
      errorMessage?: string;
    },
  ) {
    super(message);
    this.name = 'ProviderRequestError';
    this.baseUrl = details.baseUrl;
    this.model = details.model;
    this.hasApiKey = details.hasApiKey;
    this.status = details.status;
    this.errorName = details.errorName;
    this.errorMessage = details.errorMessage;
  }
}

export class ProviderEmptyResponseError extends Error {
  readonly provider = 'openrouter';
  readonly baseUrl: string;
  readonly model: string;
  readonly hasApiKey: boolean;

  constructor(model: string, hasApiKey: boolean) {
    super('AI provider returned an empty response');
    this.name = 'ProviderEmptyResponseError';
    this.baseUrl = OPENROUTER_BASE_URL;
    this.model = model;
    this.hasApiKey = hasApiKey;
  }
}

export class ProviderIncompleteResponseError extends Error {
  readonly provider = 'openrouter';
  readonly baseUrl: string;
  readonly model: string;
  readonly hasApiKey: boolean;
  readonly reason: string;

  constructor(
    model: string,
    hasApiKey: boolean,
    reason: string,
  ) {
    super('AI provider response ended before completion');
    this.name = 'ProviderIncompleteResponseError';
    this.baseUrl = OPENROUTER_BASE_URL;
    this.model = model;
    this.hasApiKey = hasApiKey;
    this.reason = /^[A-Za-z0-9_-]{1,40}$/.test(reason)
      ? reason
      : 'unknown_finish_reason';
  }
}

export async function validateOpenRouterModel(
  apiKey: string,
  model: string,
): Promise<void> {
  const events = await streamProviderAnswer(
    [
      { role: 'system', content: 'Reply briefly with OK.' },
      { role: 'user', content: 'Validate this server-side model configuration.' },
    ],
    {
      apiKey,
      model,
      timeoutMs: 20000,
      maxTokens: 16,
    },
    AbortSignal.timeout(25000),
  );
  let receivedText = false;
  for await (const event of events) {
    if (event.type === 'token' && event.text.trim().length > 0) {
      receivedText = true;
    }
  }
  if (!receivedText) {
    throw new ProviderEmptyResponseError(model, apiKey.trim().length > 0);
  }
}

export async function streamProviderAnswer(
  messages: ChatMessage[],
  config: ProviderConfig,
  signal: AbortSignal,
): Promise<AsyncIterable<ProviderStreamEvent>> {
  const baseUrl = OPENROUTER_BASE_URL;
  const model = config.model.trim();
  const apiKey = config.apiKey.trim();
  const hasApiKey = apiKey.length > 0;

  if (!model) {
    throw new ProviderRequestError('Provider model is missing', {
      baseUrl,
      model,
      hasApiKey,
      errorName: 'ConfigurationError',
      errorMessage: 'Provider model is missing',
    });
  }

  if (isNemotronModel(model)) {
    throw new ProviderRequestError('Nemotron cannot be selected as an OpenRouter primary model', {
      baseUrl,
      model,
      hasApiKey,
      errorName: 'ConfigurationError',
      errorMessage: 'Nemotron cannot be selected as an OpenRouter primary model',
    });
  }

  if (!hasApiKey) {
    throw new ProviderRequestError('Provider API key is missing', {
      baseUrl,
      model,
      hasApiKey,
      errorName: 'ConfigurationError',
      errorMessage: 'Provider API key is missing',
    });
  }

  const requestUrl = `${baseUrl}/chat/completions`;
  const timeoutMs = config.timeoutMs && config.timeoutMs > 0
    ? config.timeoutMs
    : PROVIDER_TIMEOUT_MS;
  const timeout = AbortSignal.timeout(timeoutMs);
  const providerSignal = AbortSignal.any([signal, timeout]);

  const providerRequestStartedAt = performance.now();
  const providerStage = currentProviderStage();
  recordRequestStage('provider_request_started', undefined, {
    provider: 'openrouter',
    ...(providerStage ? { providerStage } : {}),
    model,
  });
  const requestPayload = {
    model,
    messages,
    stream: true,
    provider: {
      allow_fallbacks: false,
      require_parameters: true,
    },
    ...(config.maxTokens && /^openai\/gpt-5(?:-|$)/i.test(model)
      ? { max_completion_tokens: config.maxTokens }
      : config.maxTokens
        ? { max_tokens: config.maxTokens }
        : {}),
    stream_options: { include_usage: true },
  };
  const requestBody = JSON.stringify(requestPayload);
  recordRequestStage('provider_request_payload_prepared', undefined, {
    provider: 'openrouter',
    ...(providerStage ? { providerStage } : {}),
    model,
    messageCount: messages.length,
    messageContentBytes: messages.reduce(
      (total, message) => total + Buffer.byteLength(message.content, 'utf8'),
      0,
    ),
    systemPromptBytes: messages
      .filter((message) => message.role === 'system')
      .reduce(
        (total, message) => total + Buffer.byteLength(message.content, 'utf8'),
        0,
      ),
    requestBodyBytes: Buffer.byteLength(requestBody, 'utf8'),
  });
  let response: Response;
  try {
    response = await fetch(requestUrl, {
      method: 'POST',
      signal: providerSignal,
      headers: {
        authorization: `Bearer ${apiKey}`,
        'content-type': 'application/json',
        'x-openrouter-title': 'Eden Bible',
      },
      body: requestBody,
    });
  } catch (error) {
    throw new ProviderRequestError('AI provider request failed', {
      baseUrl,
      model,
      hasApiKey,
      errorName: error instanceof Error ? error.name : 'FetchError',
      errorMessage: error instanceof Error ? error.message : 'Unknown provider request failure',
    });
  }
  const responseHeadersAt = performance.now();
  recordRequestStage(
    'provider_response_headers_received',
    responseHeadersAt - providerRequestStartedAt,
    {
      provider: 'openrouter',
      ...(providerStage ? { providerStage } : {}),
      httpStatus: response.status,
    },
  );

  if (!response.ok || !response.body) {
    const detail = await response.text().catch(() => '');
    const parsed = parseProviderError(detail, response.status);

    throw new ProviderRequestError(
      `AI provider returned ${response.status}`,
      {
        baseUrl,
        model,
        hasApiKey,
        status: response.status,
        errorName: parsed.errorName,
        errorMessage: parsed.errorMessage,
      },
    );
  }

  return (async function* (): AsyncIterable<ProviderStreamEvent> {
    let sawToken = false;
    let firstTextTokenAt: number | undefined;
    let lastTextTokenAt: number | undefined;
    let firstStreamEventAt: number | undefined;
    let firstReasoningEventAt: number | undefined;
    let completed = false;
    const streamStartedAt = performance.now();
    try {
      for await (const event of parseOpenAiStream(
        response.body!,
        (reason) => new ProviderIncompleteResponseError(
          model,
          hasApiKey,
          reason,
        ),
        (kind) => {
          const observedAt = performance.now();
          if (firstStreamEventAt === undefined) {
            firstStreamEventAt = observedAt;
            recordRequestStage(
              'provider_first_stream_event_received',
              observedAt - providerRequestStartedAt,
              {
                provider: 'openrouter',
                ...(providerStage ? { providerStage } : {}),
                eventKind: kind,
              },
            );
          }
          if (kind === 'reasoning' && firstReasoningEventAt === undefined) {
            firstReasoningEventAt = observedAt;
            recordRequestStage(
              'provider_first_reasoning_event_received',
              observedAt - providerRequestStartedAt,
              {
                provider: 'openrouter',
                ...(providerStage ? { providerStage } : {}),
              },
            );
          }
        },
      )) {
        if (event.type === 'token' && event.text.length > 0) {
          sawToken = true;
          const tokenAt = performance.now();
          lastTextTokenAt = tokenAt;
          if (firstTextTokenAt === undefined) {
            firstTextTokenAt = tokenAt;
            recordRequestStage(
              'provider_first_text_token',
              firstTextTokenAt - providerRequestStartedAt,
              { provider: 'openrouter', ...(providerStage ? { providerStage } : {}) },
            );
          }
        }
        yield event;
      }
      if (!sawToken) {
        throw new ProviderEmptyResponseError(model, hasApiKey);
      }
      completed = true;
    } finally {
      if (lastTextTokenAt !== undefined) {
        recordRequestStage(
          'provider_last_text_token',
          lastTextTokenAt - providerRequestStartedAt,
          { provider: 'openrouter', ...(providerStage ? { providerStage } : {}) },
        );
      }
      recordRequestStage(
        'provider_stream_completed',
        performance.now() - streamStartedAt,
        {
          provider: 'openrouter',
          ...(providerStage ? { providerStage } : {}),
          success: completed,
        },
      );
    }
  })();
}

export async function* parseOpenAiStream(
  body: ReadableStream<Uint8Array>,
  incompleteError: (reason: string) => Error = (reason) =>
    new ProviderIncompleteResponseError('', false, reason),
  observe?: (kind: ProviderStreamObservation) => void,
): AsyncIterable<ProviderStreamEvent> {
  const reader = body.getReader();
  const decoder = new TextDecoder();
  let buffer = '';
  let sawDone = false;
  let bodyEnded = false;
  const markDone = () => {
    sawDone = true;
  };
  try {
    while (true) {
      let result: ReadableStreamReadResult<Uint8Array>;
      try {
        result = await reader.read();
      } catch (error) {
        const timedOut = error instanceof Error &&
          (error.name === 'AbortError' || error.name === 'TimeoutError');
        throw incompleteError(timedOut ? 'provider_timeout' : 'stream_interrupted');
      }
      const { done, value } = result;
      if (done) {
        bodyEnded = true;
        break;
      }
      buffer += decoder.decode(value, { stream: true }).replaceAll('\r\n', '\n');
      yield* parseCompleteOpenAiEvents(
        buffer,
        markDone,
        () => sawDone,
        incompleteError,
        observe,
      );
      buffer = getIncompleteOpenAiEvent(buffer);
      if (sawDone) break;
    }
    if (bodyEnded) {
      buffer += decoder.decode().replaceAll('\r\n', '\n');
      if (buffer.trim()) {
        yield* parseOpenAiEvent(buffer, markDone, incompleteError, observe);
      }
    }
    if (!sawDone) throw incompleteError('missing_done');
  } finally {
    if (!bodyEnded) {
      await reader.cancel().catch(() => undefined);
    }
    reader.releaseLock();
  }
}

function* parseCompleteOpenAiEvents(
  buffer: string,
  onDone: () => void,
  isDone: () => boolean,
  incompleteError: (reason: string) => Error,
  observe?: (kind: ProviderStreamObservation) => void,
): Iterable<ProviderStreamEvent> {
  let separatorIndex = buffer.indexOf('\n\n');
  while (separatorIndex >= 0) {
    yield* parseOpenAiEvent(
      buffer.slice(0, separatorIndex),
      onDone,
      incompleteError,
      observe,
    );
    if (isDone()) return;
    buffer = buffer.slice(separatorIndex + 2);
    separatorIndex = buffer.indexOf('\n\n');
  }
}

function getIncompleteOpenAiEvent(buffer: string): string {
  const separatorIndex = buffer.lastIndexOf('\n\n');
  return separatorIndex >= 0 ? buffer.slice(separatorIndex + 2) : buffer;
}

function* parseOpenAiEvent(
  event: string,
  onDone: () => void,
  incompleteError: (reason: string) => Error,
  observe?: (kind: ProviderStreamObservation) => void,
): Iterable<ProviderStreamEvent> {
  const data = event
    .split('\n')
    .filter((line) => line.startsWith('data:'))
    .map((line) => line.slice(5).startsWith(' ') ? line.slice(6) : line.slice(5))
    .join('\n')
    .trim();
  if (!data) return;
  if (data === '[DONE]') {
    onDone();
    return;
  }

  let payload: unknown;
  try {
    payload = JSON.parse(data);
  } catch {
    throw new Error('AI provider returned malformed stream data');
  }

  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return;
  const record = payload as Record<string, unknown>;
  const providerError = record.error;
  if (providerError) {
    throw new Error(`AI provider returned a stream error: ${describeProviderError(providerError)}`);
  }

  const choices = Array.isArray(record.choices) ? record.choices : [];
  const firstChoice = choices[0];
  const choice = firstChoice && typeof firstChoice === 'object' && !Array.isArray(firstChoice)
    ? firstChoice as Record<string, unknown>
    : undefined;
  const finishReason = choice?.finish_reason;
  const incompleteFinishReason =
    typeof finishReason === 'string' && finishReason !== 'stop'
      ? finishReason
      : undefined;
  const delta = choice?.delta && typeof choice.delta === 'object' && !Array.isArray(choice.delta)
    ? choice.delta as Record<string, unknown>
    : undefined;
  const message = choice?.message && typeof choice.message === 'object' && !Array.isArray(choice.message)
    ? choice.message as Record<string, unknown>
    : undefined;
  const text = extractProviderText(delta?.content ?? delta?.text ?? message?.content ?? message?.text);
  const reasoning = delta?.reasoning ??
    delta?.reasoning_content ??
    delta?.reasoning_details ??
    message?.reasoning ??
    message?.reasoning_content ??
    message?.reasoning_details;
  observe?.(
    text
      ? 'text'
      : hasProviderContent(reasoning)
        ? 'reasoning'
        : 'non_text',
  );
  if (text) yield { type: 'token', text };

  const usage = record.usage;
  if (usage && typeof usage === 'object' && !Array.isArray(usage)) {
    const usageRecord = usage as Record<string, unknown>;
    const totalTokens = readTokenCount(usageRecord.total_tokens);
    const costUsd = readCostUsd(usageRecord.cost);
    yield {
      type: 'usage',
      inputTokens: readTokenCount(usageRecord.prompt_tokens),
      outputTokens: readTokenCount(usageRecord.completion_tokens),
      ...(totalTokens === null ? {} : { totalTokens }),
      ...(costUsd === null ? {} : { costUsd }),
    };
  }
  if (incompleteFinishReason) throw incompleteError(incompleteFinishReason);
}

function hasProviderContent(value: unknown): boolean {
  if (typeof value === 'string') return value.length > 0;
  return Array.isArray(value) ? value.length > 0 : false;
}

function readTokenCount(value: unknown): number | null {
  return Number.isSafeInteger(value) && (value as number) >= 0
    ? value as number
    : null;
}

function readCostUsd(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? value
    : null;
}

function extractProviderText(value: unknown): string {
  if (typeof value === 'string') return value;
  if (!Array.isArray(value)) return '';

  return value
    .map((part) => {
      if (typeof part === 'string') return part;
      if (!part || typeof part !== 'object' || Array.isArray(part)) return '';
      const record = part as Record<string, unknown>;
      return extractProviderText(record.text ?? record.content);
    })
    .join('');
}

function describeProviderError(error: unknown): string {
  if (!error || typeof error !== 'object') return 'Provider returned an error payload';
  const message = (error as Record<string, unknown>).message;
  return typeof message === 'string' ? message.slice(0, 500) : 'Provider returned an error payload';
}

function parseProviderError(detail: string, status: number): { errorName: string; errorMessage: string } {
  const trimmed = detail.trim();
  if (!trimmed) {
    return { errorName: 'ProviderError', errorMessage: `HTTP ${status}` };
  }

  try {
    const payload = JSON.parse(trimmed);
    const error = payload.error ?? payload;
    if (error && typeof error === 'object') {
      const errorName = typeof error.type === 'string' ? error.type : 'ProviderError';
      const errorMessage = typeof error.message === 'string' ? error.message : trimmed.slice(0, 500);
      return { errorName, errorMessage };
    }
  } catch {
    // Fall through to the safe string-based message below.
  }

  return {
    errorName: 'ProviderError',
    errorMessage: trimmed.slice(0, 500),
  };
}
