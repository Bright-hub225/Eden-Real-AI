export type ChatMessage = { role: 'system' | 'user' | 'assistant'; content: string };
export type ProviderStreamEvent =
  | { type: 'token'; text: string }
  | { type: 'usage'; inputTokens: number | null; outputTokens: number | null };

export class ProviderEmptyResponseError extends Error {
  constructor() {
    super('AI provider returned no generated text');
    this.name = 'ProviderEmptyResponseError';
  }
}

type ProviderConfig = { apiKey: string; model: string; baseUrl: string };
export const PROVIDER_TIMEOUT_MS = 120000;

export class ProviderRequestError extends Error {
  readonly provider = 'openai-compatible';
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

export async function streamProviderAnswer(
  messages: ChatMessage[],
  config: ProviderConfig,
  signal: AbortSignal,
): Promise<AsyncIterable<ProviderStreamEvent>> {
  const baseUrl = config.baseUrl.trim().replace(/\/+$/, '');
  const model = config.model.trim();
  const apiKey = config.apiKey.trim();
  const hasApiKey = apiKey.length > 0;

  if (!baseUrl) {
    throw new ProviderRequestError('Provider base URL is missing', {
      baseUrl,
      model,
      hasApiKey,
      errorName: 'ConfigurationError',
      errorMessage: 'Provider base URL is missing',
    });
  }

  try {
    new URL(baseUrl);
  } catch {
    throw new ProviderRequestError('Provider base URL is invalid', {
      baseUrl,
      model,
      hasApiKey,
      errorName: 'ConfigurationError',
      errorMessage: 'Provider base URL is invalid',
    });
  }

  if (!model) {
    throw new ProviderRequestError('Provider model is missing', {
      baseUrl,
      model,
      hasApiKey,
      errorName: 'ConfigurationError',
      errorMessage: 'Provider model is missing',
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
  const timeout = AbortSignal.timeout(PROVIDER_TIMEOUT_MS);
  const providerSignal = AbortSignal.any([signal, timeout]);

  let response: Response;
  try {
    response = await fetch(requestUrl, {
      method: 'POST',
      signal: providerSignal,
      headers: {
        authorization: `Bearer ${apiKey}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({ model, messages, stream: true, stream_options: { include_usage: true } }),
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

  return parseOpenAiStream(response.body);
}

export async function* parseOpenAiStream(body: ReadableStream<Uint8Array>): AsyncIterable<ProviderStreamEvent> {
  const reader = body.getReader();
  const decoder = new TextDecoder();
  let buffer = '';
  let emittedToken = false;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true }).replaceAll('\r\n', '\n');
      for (const event of parseCompleteOpenAiEvents(buffer)) {
        if (event.type === 'token') emittedToken = true;
        yield event;
      }
      buffer = getIncompleteOpenAiEvent(buffer);
    }
    buffer += decoder.decode().replaceAll('\r\n', '\n');
    if (buffer.trim()) {
      for (const event of parseOpenAiEvent(buffer)) {
        if (event.type === 'token') emittedToken = true;
        yield event;
      }
    }
    if (!emittedToken) throw new ProviderEmptyResponseError();
  } finally {
    reader.releaseLock();
  }
}

function* parseCompleteOpenAiEvents(buffer: string): Iterable<ProviderStreamEvent> {
  let separatorIndex = buffer.indexOf('\n\n');
  while (separatorIndex >= 0) {
    yield* parseOpenAiEvent(buffer.slice(0, separatorIndex));
    buffer = buffer.slice(separatorIndex + 2);
    separatorIndex = buffer.indexOf('\n\n');
  }
}

function getIncompleteOpenAiEvent(buffer: string): string {
  const separatorIndex = buffer.lastIndexOf('\n\n');
  return separatorIndex >= 0 ? buffer.slice(separatorIndex + 2) : buffer;
}

function* parseOpenAiEvent(event: string): Iterable<ProviderStreamEvent> {
  const data = event
    .split('\n')
    .filter((line) => line.startsWith('data:'))
    .map((line) => line.slice(5).startsWith(' ') ? line.slice(6) : line.slice(5))
    .join('\n')
    .trim();
  if (!data || data === '[DONE]') return;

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
  const delta = firstChoice && typeof firstChoice === 'object' && !Array.isArray(firstChoice)
    ? (firstChoice as Record<string, unknown>).delta
    : undefined;
  const message = firstChoice && typeof firstChoice === 'object' && !Array.isArray(firstChoice)
    ? (firstChoice as Record<string, unknown>).message
    : undefined;
  const text = extractText(delta) ?? extractText(firstChoice) ?? extractText(message);
  if (text) yield { type: 'token', text };

  const usage = record.usage;
  if (usage && typeof usage === 'object' && !Array.isArray(usage)) yield {
    type: 'usage',
    inputTokens: typeof (usage as Record<string, unknown>).prompt_tokens === 'number' ? (usage as Record<string, unknown>).prompt_tokens as number : null,
    outputTokens: typeof (usage as Record<string, unknown>).completion_tokens === 'number' ? (usage as Record<string, unknown>).completion_tokens as number : null,
  };
}

function extractText(value: unknown): string | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const record = value as Record<string, unknown>;
  for (const field of ['content', 'text']) {
    const candidate = record[field];
    if (typeof candidate === 'string' && candidate.length > 0) return candidate;
    if (Array.isArray(candidate)) {
      const text = candidate
        .map((part) => part && typeof part === 'object' && typeof (part as Record<string, unknown>).text === 'string' ? (part as Record<string, unknown>).text : '')
        .join('');
      if (text.length > 0) return text;
    }
  }
  return null;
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
