export type ChatMessage = { role: 'system' | 'user' | 'assistant'; content: string };
export type ProviderStreamEvent =
  | { type: 'token'; text: string }
  | { type: 'usage'; inputTokens: number | null; outputTokens: number | null };

type ProviderConfig = { apiKey: string; model: string; baseUrl: string };
export const PROVIDER_TIMEOUT_MS = 120000;

export async function streamProviderAnswer(
  messages: ChatMessage[],
  config: ProviderConfig,
  signal: AbortSignal,
): Promise<AsyncIterable<ProviderStreamEvent>> {
  const timeout = AbortSignal.timeout(PROVIDER_TIMEOUT_MS);
  const providerSignal = AbortSignal.any([signal, timeout]);
  const response = await fetch(`${config.baseUrl}/chat/completions`, {
    method: 'POST',
    signal: providerSignal,
    headers: {
      authorization: `Bearer ${config.apiKey}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({ model: config.model, messages, stream: true, stream_options: { include_usage: true } }),
  });
  if (!response.ok || !response.body) {
    const detail = (await response.text()).slice(0, 500);
    throw new Error(`AI provider returned ${response.status}: ${detail}`);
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