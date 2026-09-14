import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  parseOpenAiStream,
  ProviderEmptyResponseError,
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

  it('handles CRLF, blank lines, empty choices, null content, metadata, and multiple events per read', async () => {
    const events = await collectEvents([
      'data: {"choices":[{"delta":{"content":"Hello"}}]}\r\n\r\n\r\ndata: {"choices":[]}\r\n\r\ndata: {"choices":[{"delta":{"content":null}}]}\r\n\r\ndata: {"id":"response-1","object":"chat.completion.chunk"}\r\n\r\ndata: {"choices":[],"usage":{"prompt_tokens":3,"completion_tokens":5}}\r\n\r\ndata: [DONE]\r\n\r\n',
    ]);

    expect(events).toEqual([
      { type: 'token', text: 'Hello' },
      { type: 'usage', inputTokens: 3, outputTokens: 5 },
    ]);
  });

  it('handles data split across arbitrary network reads', async () => {
    const events = await collectEvents([
      'data: {"choices":[{"delta":{"con',
      'tent":"Hello"}}]}\n\ndata: {"choices":[{"delta":{"content":" world"}}]}\n\ndata: [DONE]\n\n',
    ]);

    expect(events).toEqual([
      { type: 'token', text: 'Hello' },
      { type: 'token', text: ' world' },
    ]);
  });

  it('extracts delta text, message content, and structured content parts', async () => {
    const events = await collectEvents([
      'data: {"choices":[{"delta":{"text":"delta text"}}]}\n\n',
      'data: {"choices":[{"message":{"content":"message content"}}]}\n\n',
      'data: {"choices":[{"delta":{"content":[{"type":"text","text":"structured "},{"type":"text","text":"parts"}]}}]}\n\n',
      'data: [DONE]\n\n',
    ]);

    expect(events).toEqual([
      { type: 'token', text: 'delta text' },
      { type: 'token', text: 'message content' },
      { type: 'token', text: 'structured parts' },
    ]);
  });

  it('raises a controlled error for invalid JSON data', async () => {
    await expect(collectEvents(['data: {not-json}\n\n'])).rejects.toThrow('AI provider returned malformed stream data');
  });

  it('raises a controlled error when the provider stream contains no token text', async () => {
    vi.stubGlobal(
      'fetch',
      async () => new Response(
        'data: {"choices":[],"usage":{"prompt_tokens":2,"completion_tokens":0}}\n\ndata: [DONE]\n\n',
        { status: 200, headers: { 'content-type': 'text/event-stream' } },
      ),
    );

    const tokens = await streamProviderAnswer(
      [{ role: 'user', content: 'Say hello.' }],
      {
        apiKey: 'test-api-key',
        model: 'nvidia/nemotron-3-ultra-550b-a55b:free',
        baseUrl: 'https://openrouter.ai/api/v1',
      },
      new AbortController().signal,
    );

    await expect(collectProviderEvents(tokens)).rejects.toBeInstanceOf(ProviderEmptyResponseError);
  });

  it('raises a controlled error for provider error payloads', async () => {
    await expect(collectEvents(['data: {"error":{"message":"rate limited"}}\n\n'])).rejects.toThrow('AI provider returned a stream error: rate limited');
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

async function collectEvents(chunks: string[]) {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(new TextEncoder().encode(chunk));
      controller.close();
    },
  });
  const events = [];
  for await (const event of parseOpenAiStream(body)) events.push(event);
  return events;
}

async function collectProviderEvents(events: AsyncIterable<unknown>) {
  const collected = [];
  for await (const event of events) collected.push(event);
  return collected;
}