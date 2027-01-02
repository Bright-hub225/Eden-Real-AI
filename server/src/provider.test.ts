import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  parseOpenAiStream,
  ProviderEmptyResponseError,
  ProviderIncompleteResponseError,
  ProviderRequestError,
  streamProviderAnswer,
  type ProviderStreamEvent,
} from './provider.js';
import { NVIDIA_NEMOTRON_MODEL } from './config.js';
import {
  RequestPerformanceTelemetry,
  withProviderStage,
  withRequestPerformanceTelemetry,
} from './performance_telemetry.js';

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

    const events: ProviderStreamEvent[] = [];
    for await (const event of parseOpenAiStream(body)) events.push(event);
    expect(events).toEqual([
      { type: 'token', text: 'Hello' },
      { type: 'token', text: ' world' },
      { type: 'usage', inputTokens: 4, outputTokens: 2 },
    ]);
  });

  it('captures OpenRouter total tokens and an actual zero-cost usage value', async () => {
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(new TextEncoder().encode(
          'data: {"choices":[],"usage":{"prompt_tokens":4,"completion_tokens":2,"total_tokens":6,"cost":0}}\n\n',
        ));
        controller.enqueue(new TextEncoder().encode('data: [DONE]\n\n'));
        controller.close();
      },
    });
    const events: ProviderStreamEvent[] = [];

    for await (const event of parseOpenAiStream(body)) events.push(event);

    expect(events).toContainEqual({
      type: 'usage',
      inputTokens: 4,
      outputTokens: 2,
      totalTokens: 6,
      costUsd: 0,
    });
  });

  it('preserves final partial text and usage while classifying a length finish as incomplete', async () => {
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(new TextEncoder().encode(
          'data: {"choices":[{"delta":{"content":"Partial answer"},"finish_reason":"length"}],"usage":{"prompt_tokens":5,"completion_tokens":7,"total_tokens":12,"cost":0.0002}}\n\n',
        ));
        controller.close();
      },
    });
    const iterator = parseOpenAiStream(body)[Symbol.asyncIterator]();

    await expect(iterator.next()).resolves.toMatchObject({
      value: { type: 'token', text: 'Partial answer' },
    });
    await expect(iterator.next()).resolves.toMatchObject({
      value: {
        type: 'usage',
        inputTokens: 5,
        outputTokens: 7,
        totalTokens: 12,
        costUsd: 0.0002,
      },
    });
    await expect(iterator.next()).rejects.toMatchObject({
      name: 'ProviderIncompleteResponseError',
      reason: 'length',
    });
  });

  it('stops reading and cancels the body as soon as DONE arrives', async () => {
    let bodyCancelled = false;
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(new TextEncoder().encode(
          'data: {"choices":[{"delta":{"content":"Answer."}}]}\n\n' +
          'data: [DONE]\n\n',
        ));
      },
      cancel() {
        bodyCancelled = true;
      },
    }, { highWaterMark: 0 });
    const iterator = parseOpenAiStream(body)[Symbol.asyncIterator]();

    await expect(iterator.next()).resolves.toMatchObject({
      done: false,
      value: { type: 'token', text: 'Answer.' },
    });
    await expect(iterator.next()).resolves.toEqual({
      done: true,
      value: undefined,
    });

    expect(bodyCancelled).toBe(true);
  });

  it('measures delayed provider headers, first and last text chunks, and stream completion', async () => {
    const headerDelayMs = 30;
    const chunkDelayMs = 30;
    let chunkIndex = 0;
    vi.stubGlobal('fetch', async () => {
      await delay(headerDelayMs);
      const body = new ReadableStream<Uint8Array>({
        async pull(controller) {
          await delay(chunkDelayMs);
          if (chunkIndex === 0) {
            controller.enqueue(
              new TextEncoder().encode(
                'data: {"choices":[{"delta":{"content":"private answer"},"finish_reason":"stop"}]}\n\n',
              ),
            );
            chunkIndex += 1;
            return;
          }
          if (chunkIndex === 1) {
            controller.enqueue(
              new TextEncoder().encode(
                'data: {"choices":[{"delta":{"content":" second"}}]}\n\n',
              ),
            );
            chunkIndex += 1;
            return;
          }
          controller.enqueue(new TextEncoder().encode('data: [DONE]\n\n'));
          controller.close();
        },
      }, { highWaterMark: 0 });
      return new Response(body, {
        status: 200,
        headers: { 'content-type': 'text/event-stream' },
      });
    });

    const records: string[] = [];
    const requestId = '123e4567-e89b-42d3-a456-426614174000';
    const telemetry = new RequestPerformanceTelemetry(
      requestId,
      (record) => records.push(record),
    );
    await withRequestPerformanceTelemetry(telemetry, async () => {
      const events = await withProviderStage(
        'answer_generation',
        () => streamProviderAnswer(
          [{ role: 'user', content: 'private question' }],
          {
            apiKey: 'test-api-key',
            model: 'test-model',
          },
          new AbortController().signal,
        ),
      );
      await collectProviderEvents(events);
      telemetry.finish('completed');
    });

    const log = JSON.parse(records[0] ?? '{}') as {
      requestId?: string;
      stages?: TelemetryStage[];
    };
    const stages = log.stages ?? [];
    const payload = getTelemetryStage(
      stages,
      'provider_request_payload_prepared',
    );
    const headers = getTelemetryStage(stages, 'provider_response_headers_received');
    const firstText = getTelemetryStage(stages, 'provider_first_text_token');
    const lastText = getTelemetryStage(stages, 'provider_last_text_token');
    const completion = getTelemetryStage(stages, 'provider_stream_completed');

    expect(log.requestId).toBe(requestId);
    for (const stage of [headers, firstText, lastText, completion]) {
      expect(stage.providerStage).toBe('answer_generation');
    }
    expect(payload.messageContentBytes).toBeGreaterThan(0);
    expect(payload.requestBodyBytes).toBeGreaterThan(payload.messageContentBytes!);
    expect(payload.providerStage).toBe('answer_generation');
    expect(headers.durationMs).toBeGreaterThanOrEqual(headerDelayMs - 5);
    expect(firstText.durationMs! - headers.durationMs!).toBeGreaterThanOrEqual(
      chunkDelayMs - 5,
    );
    expect(lastText.durationMs! - firstText.durationMs!).toBeGreaterThanOrEqual(
      chunkDelayMs - 5,
    );
    expect(completion.durationMs).toBeGreaterThanOrEqual(chunkDelayMs * 2 - 5);
    expect(completion.success).toBe(true);
    expect(records.join('\n')).not.toContain('private question');
    expect(records.join('\n')).not.toContain('private answer');
  });

  it('distinguishes provider reasoning events from the first visible text token', async () => {
    let chunkIndex = 0;
    vi.stubGlobal('fetch', async () => {
      const body = new ReadableStream<Uint8Array>({
        async pull(controller) {
          await delay(25);
          if (chunkIndex === 0) {
            controller.enqueue(new TextEncoder().encode(
              'data: {"choices":[{"delta":{"reasoning":"internal reasoning"}}]}\n\n',
            ));
            chunkIndex += 1;
            return;
          }
          if (chunkIndex === 1) {
            controller.enqueue(new TextEncoder().encode(
              'data: {"choices":[{"delta":{"content":"Visible answer."}}]}\n\n',
            ));
            chunkIndex += 1;
            return;
          }
          controller.enqueue(new TextEncoder().encode('data: [DONE]\n\n'));
          controller.close();
        },
      }, { highWaterMark: 0 });
      return new Response(body, {
        status: 200,
        headers: { 'content-type': 'text/event-stream' },
      });
    });

    const records: string[] = [];
    const telemetry = new RequestPerformanceTelemetry(
      '123e4567-e89b-42d3-a456-426614174000',
      (record) => records.push(record),
    );
    await withRequestPerformanceTelemetry(telemetry, async () => {
      const stream = await withProviderStage(
        'answer_generation',
        () => streamProviderAnswer(
          [{ role: 'user', content: 'private study question' }],
          { apiKey: 'test-api-key', model: 'openai/gpt-5-mini' },
          new AbortController().signal,
        ),
      );
      await collectProviderEvents(stream);
      telemetry.finish('completed');
    });

    const stages = (JSON.parse(records[0] ?? '{}') as {
      stages?: TelemetryStage[];
    }).stages ?? [];
    const firstEvent = getTelemetryStage(
      stages,
      'provider_first_stream_event_received',
    );
    const reasoning = getTelemetryStage(
      stages,
      'provider_first_reasoning_event_received',
    );
    const firstText = getTelemetryStage(stages, 'provider_first_text_token');

    expect(firstEvent.eventKind).toBe('reasoning');
    expect(reasoning.providerStage).toBe('answer_generation');
    expect(firstText.durationMs).toBeGreaterThan(reasoning.durationMs!);
    expect(records.join('\n')).not.toContain('internal reasoning');
    expect(records.join('\n')).not.toContain('private study question');
  });

  it('records response-header timing when the provider rejects the request', async () => {
    const headerDelayMs = 30;
    vi.stubGlobal('fetch', async () => {
      await delay(headerDelayMs);
      return new Response(
        JSON.stringify({ error: { message: 'provider error', type: 'upstream_error' } }),
        { status: 503, headers: { 'content-type': 'application/json' } },
      );
    });

    const records: string[] = [];
    const telemetry = new RequestPerformanceTelemetry(
      '123e4567-e89b-42d3-a456-426614174000',
      (record) => records.push(record),
    );
    await withRequestPerformanceTelemetry(telemetry, async () => {
      await expect(
        withProviderStage(
          'answer_generation',
          () => streamProviderAnswer(
            [{ role: 'user', content: 'Say hello.' }],
            {
              apiKey: 'test-api-key',
              model: 'test-model',
            },
            new AbortController().signal,
          ),
        ),
      ).rejects.toBeInstanceOf(ProviderRequestError);
      telemetry.finish('failed');
    });

    const log = JSON.parse(records[0] ?? '{}') as {
      stages?: TelemetryStage[];
    };
    const headers = getTelemetryStage(
      log.stages ?? [],
      'provider_response_headers_received',
    );
    expect(headers.durationMs).toBeGreaterThanOrEqual(headerDelayMs - 5);
    expect(headers.httpStatus).toBe(503);
  });

  it('does not send an unsupported default reasoning_effort parameter', async () => {
    let requestBody: Record<string, unknown> | undefined;
    vi.stubGlobal('fetch', async (
      _input: string | URL | Request,
      init?: RequestInit,
    ) => {
      requestBody = JSON.parse(String(init?.body)) as Record<string, unknown>;
      return new Response(
        'data: {"choices":[{"delta":{"content":"Reviewed."}}]}\n\n' +
          'data: [DONE]\n\n',
        { status: 200, headers: { 'content-type': 'text/event-stream' } },
      );
    });

    const stream = await streamProviderAnswer(
      [{ role: 'user', content: 'Review the answer.' }],
      { apiKey: 'test-api-key', model: 'openai/gpt-5-mini' },
      new AbortController().signal,
    );
    await collectProviderEvents(stream);

    expect(requestBody).toMatchObject({
      model: 'openai/gpt-5-mini',
      stream: true,
    });
    expect(requestBody).not.toHaveProperty('reasoning_effort');
  });

  it('records an unsuccessful stream completion when the request is aborted', async () => {
    const abortController = new AbortController();
    let streamController: ReadableStreamDefaultController<Uint8Array> | undefined;
    vi.stubGlobal(
      'fetch',
      async (_input: RequestInfo | URL, init?: RequestInit) => {
        const body = new ReadableStream<Uint8Array>({
          start(controller) {
            streamController = controller;
            controller.enqueue(
              new TextEncoder().encode(
                'data: {"choices":[{"delta":{"content":"first"}}]}\n\n',
              ),
            );
          },
        }, { highWaterMark: 0 });
        init?.signal?.addEventListener(
          'abort',
          () => streamController?.error(new Error('stream aborted')),
          { once: true },
        );
        return new Response(body, {
          status: 200,
          headers: { 'content-type': 'text/event-stream' },
        });
      },
    );

    const records: string[] = [];
    const telemetry = new RequestPerformanceTelemetry(
      '123e4567-e89b-42d3-a456-426614174000',
      (record) => records.push(record),
    );
    await withRequestPerformanceTelemetry(telemetry, async () => {
      const events = await withProviderStage(
        'answer_generation',
        () => streamProviderAnswer(
          [{ role: 'user', content: 'Say hello.' }],
          {
            apiKey: 'test-api-key',
            model: 'test-model',
          },
          abortController.signal,
        ),
      );
      const iterator = events[Symbol.asyncIterator]();
      await expect(iterator.next()).resolves.toMatchObject({
        done: false,
        value: { type: 'token', text: 'first' },
      });
      abortController.abort();
      await expect(iterator.next()).rejects.toThrow('stream aborted');
      telemetry.finish('cancelled');
    });

    const log = JSON.parse(records[0] ?? '{}') as {
      stages?: TelemetryStage[];
    };
    const completion = getTelemetryStage(
      log.stages ?? [],
      'provider_stream_completed',
    );
    expect(completion.success).toBe(false);
  });

  it('never routes a Nemotron model directly to NVIDIA or another provider', async () => {
    const fetchMock = vi.fn();
    vi.stubGlobal('fetch', fetchMock);

    await expect(streamProviderAnswer(
      [{ role: 'user', content: 'Say hello.' }],
      {
        apiKey: 'openrouter-test-key',
        model: NVIDIA_NEMOTRON_MODEL,
      },
      new AbortController().signal,
    )).rejects.toMatchObject({
      name: 'ProviderRequestError',
      provider: 'openrouter',
      errorName: 'ConfigurationError',
    });

    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('pins streaming requests to OpenRouter and uses the GPT-5 mini token limit field', async () => {
    const messages = [{ role: 'user' as const, content: 'Say hello.' }];
    let requestUrl = '';
    let requestInit: RequestInit | undefined;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      requestUrl = String(input);
      requestInit = init;
      return new Response(
        'data: {"choices":[{"delta":{"content":"Hello"},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n',
        {
          status: 200,
          headers: { 'content-type': 'text/event-stream' },
        },
      );
    });

    const events = await streamProviderAnswer(
      messages,
      {
        apiKey: 'openrouter-test-key',
        model: 'openai/gpt-5-mini',
        maxTokens: 4321,
      },
      new AbortController().signal,
    );
    await collectProviderEvents(events);

    expect(requestUrl).toBe('https://openrouter.ai/api/v1/chat/completions');
    expect(requestInit?.headers).toEqual({
      authorization: 'Bearer openrouter-test-key',
      'content-type': 'application/json',
      'x-openrouter-title': 'Eden Bible',
    });
    expect(JSON.parse(String(requestInit?.body))).toEqual({
      model: 'openai/gpt-5-mini',
      messages,
      stream: true,
      provider: {
        allow_fallbacks: false,
        require_parameters: true,
      },
      max_completion_tokens: 4321,
      stream_options: { include_usage: true },
    });
  });

  it('uses max_tokens for non-GPT-5 OpenRouter models', async () => {
    let requestInit: RequestInit | undefined;
    vi.stubGlobal('fetch', async (_input: RequestInfo | URL, init?: RequestInit) => {
      requestInit = init;
      return new Response(
        'data: {"choices":[{"delta":{"content":"Hello"},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n',
        { status: 200, headers: { 'content-type': 'text/event-stream' } },
      );
    });

    const events = await streamProviderAnswer(
      [{ role: 'user', content: 'Say hello.' }],
      {
        apiKey: 'openrouter-test-key',
        model: 'deepseek/deepseek-v3.2',
        maxTokens: 789,
      },
      new AbortController().signal,
    );
    await collectProviderEvents(events);

    expect(JSON.parse(String(requestInit?.body))).toMatchObject({
      model: 'deepseek/deepseek-v3.2',
      max_tokens: 789,
      stream_options: { include_usage: true },
    });
  });

  it('rejects a truncated stream that ends after tokens but before DONE', async () => {
    vi.stubGlobal(
      'fetch',
      async () => new Response(
        'data: {"choices":[{"delta":{"content":"partial answer"}}]}\n\n',
        { status: 200, headers: { 'content-type': 'text/event-stream' } },
      ),
    );

    const events = await streamProviderAnswer(
      [{ role: 'user', content: 'Say hello.' }],
      {
        apiKey: 'test-api-key',
        model: 'meta-llama/llama-3.3-70b-instruct:free',
      },
      new AbortController().signal,
    );
    const received: unknown[] = [];
    const consuming = (async () => {
      for await (const event of events) received.push(event);
    })();

    const error = await consuming.catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(ProviderIncompleteResponseError);
    expect(error).toMatchObject({ reason: 'missing_done' });
    expect(received).toEqual([{ type: 'token', text: 'partial answer' }]);
  });

  it('reports a provider connection interruption as incomplete', async () => {
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(
          new TextEncoder().encode(
            'data: {"choices":[{"delta":{"content":"partial answer"}}]}\n\n',
          ),
        );
        controller.error(new Error('connection closed'));
      },
    });
    const events: ProviderStreamEvent[] = [];
    const consuming = (async () => {
      for await (const event of parseOpenAiStream(body)) events.push(event);
    })();
    const error = await consuming.catch((caught: unknown) => caught);

    expect(error).toBeInstanceOf(ProviderIncompleteResponseError);
    expect(error).toMatchObject({ reason: 'stream_interrupted' });
    expect(events).toEqual([{ type: 'token', text: 'partial answer' }]);
  });

  it('records a provider stream timeout as an incomplete response', async () => {
    const timeout = new Error('provider timeout');
    timeout.name = 'TimeoutError';
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(
          new TextEncoder().encode(
            'data: {"choices":[{"delta":{"content":"partial answer"}}]}\n\n',
          ),
        );
        controller.error(timeout);
      },
    });
    await expect(
      collectProviderEvents(parseOpenAiStream(body)),
    ).rejects.toMatchObject({
      name: 'ProviderIncompleteResponseError',
      reason: 'provider_timeout',
    });
  });

  it('rejects length termination even when the provider sends DONE', async () => {
    const chunks = [
      'data: {"choices":[{"delta":{"content":"partial "},',
      '"finish_reason":"length"}]}\n\ndata: [DONE]\n\n',
    ];

    await expect(collectEvents(chunks)).rejects.toMatchObject({
      name: 'ProviderIncompleteResponseError',
      reason: 'length',
    });
  });

  it('accepts normal stop completion with a final completion marker', async () => {
    const events = await collectEvents([
      'data: {"choices":[{"delta":{"content":"complete answer"},"finish_reason":"stop"}]}\n\n',
      'data: [DONE]\n\n',
    ]);

    expect(events).toEqual([{ type: 'token', text: 'complete answer' }]);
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
        model: 'meta-llama/llama-3.3-70b-instruct:free',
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
        model: 'meta-llama/llama-3.3-70b-instruct:free',
      },
      new AbortController().signal,
    ).catch((caught) => caught);

    expect(error).toBeInstanceOf(ProviderRequestError);
    expect(error).toMatchObject({
      provider: 'openrouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'meta-llama/llama-3.3-70b-instruct:free',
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

type TelemetryStage = {
  event: string;
  durationMs?: number;
  httpStatus?: number;
  providerStage?: string;
  eventKind?: string;
  messageContentBytes?: number;
  requestBodyBytes?: number;
  success?: boolean;
};

function getTelemetryStage(stages: TelemetryStage[], event: string): TelemetryStage {
  const stage = stages.find((candidate) => candidate.event === event);
  if (!stage) throw new Error(`Missing telemetry stage: ${event}`);
  return stage;
}

function delay(milliseconds: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}
