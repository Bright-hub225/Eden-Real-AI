import { describe, expect, it } from 'vitest';
import { parseOpenAiStream } from './provider.js';

describe('OpenAI-compatible stream parser', () => {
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
});