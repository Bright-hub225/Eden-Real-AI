export type ChatMessage = { role: 'system' | 'user' | 'assistant'; content: string };
export type ProviderStreamEvent =
  | { type: 'token'; text: string }
  | { type: 'usage'; inputTokens: number | null; outputTokens: number | null };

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
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      const lines = buffer.split('\n');
      buffer = lines.pop() ?? '';
      for (const line of lines) yield* parseOpenAiLine(line);
    }
    buffer += decoder.decode();
    if (buffer.trim()) yield* parseOpenAiLine(buffer);
  } finally {
    reader.releaseLock();
  }
}

function* parseOpenAiLine(line: string): Iterable<ProviderStreamEvent> {
  const data = line.trim().replace(/^data:\s*/, '');
  if (!data || data === '[DONE]') return;
  let payload: { choices?: Array<{ delta?: { content?: string } }>; usage?: { prompt_tokens?: number; completion_tokens?: number } };
  try {
    payload = JSON.parse(data);
  } catch {
    throw new Error('AI provider returned malformed stream data');
  }
  const text = payload.choices?.[0]?.delta?.content;
  if (text) yield { type: 'token', text };
  if (payload.usage) yield {
    type: 'usage',
    inputTokens: typeof payload.usage.prompt_tokens === 'number' ? payload.usage.prompt_tokens : null,
    outputTokens: typeof payload.usage.completion_tokens === 'number' ? payload.usage.completion_tokens : null,
  };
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
