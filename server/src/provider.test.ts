import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  parseOpenAiStream,
  ProviderRequestError,
  streamProviderAnswer,
} from './provider.js';

describe('OpenAI-compatible stream parser', () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('handles split chunks, token deltas, usage, and DONE', async () => {
    const chunks = [
      'data: {"choices":[{"delta":{"content":"Hel',
      'lo"}}]}\n\ndata: {"choices":[{"delta":{"content":" world"}}]}\n\n',
      'data: {"choices":[],"usage":{"prompt_tokens":4,"completion_tokens":2}}\n\ndata: [DONE]\n\n',
    ];
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        for (const chunk of chunks) controller.enqueue(new TextEncoder().encode(chunk));
        controller.close();
      },
    });

    const events = [];
    for await (const event of parseOpenAiStream(body)) events.push(event);
    expect(events).toEqual([
      { type: 'token', text: 'Hello' },
      { type: 'token', text: ' world' },
      { type: 'usage', inputTokens: 4, outputTokens: 2 },
    ]);
  });

  it('preserves provider error metadata for server-side diagnostics', async () => {
    vi.stubGlobal(
      'fetch',
      async () => new Response(
        JSON.stringify({ error: { message: 'Invalid API key', type: 'authentication_error' } }),
        {
          status: 401,
          headers: { 'content-type': 'application/json' },
        },
      ),
    );

    const error = await streamProviderAnswer(
      [{ role: 'user', content: 'Say hello.' }],
      {
        apiKey: 'test-api-key',
        model: 'nvidia/nemotron-3-ultra-550b-a55b:free',
        baseUrl: 'https://openrouter.ai/api/v1',
      },
      new AbortController().signal,
    ).catch((caught) => caught);

    expect(error).toBeInstanceOf(ProviderRequestError);
    expect(error).toMatchObject({
      provider: 'openai-compatible',
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      status: 401,
      hasApiKey: true,
      errorName: 'authentication_error',
      errorMessage: 'Invalid API key',
    });
  });
});