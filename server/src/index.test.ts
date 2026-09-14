import { afterEach, describe, expect, it, vi } from 'vitest';
import { createGatewayServer } from './index.js';
import type { GatewayConfig } from './config.js';
import type { GatewayPersistence } from './persistence.js';
import { parseOpenAiStream, type ProviderStreamEvent } from './provider.js';

const modes = [
  ['ask', 'Answer; Scripture; Brief explanation.'],
  ['study', 'Summary; Observation; Biblical Meaning; Key Scriptures; Application.'],
  ['research', 'Research Question; Relevant Scriptures; Findings; Interpretation; Supporting Evidence; Uncertainty / Limitations.'],
  ['compare', 'Topic A; Topic B; Similarities; Differences; Relevant Scriptures; Conclusion.'],
  ['wordStudy', 'Word or phrase; Available evidence; Scripture context; Limitations. State clearly when original-language data is unavailable.'],
  ['deepStudy', 'Overview; Context; Observation; Interpretation; Cross-Connections; Important Scriptures; Practical Application; Uncertainty.'],
] as const;

const config: GatewayConfig = {
  port: 0,
  supabaseUrl: 'https://supabase.example.test',
  supabaseServiceRoleKey: 'service-role-key',
  openAiApiKey: 'provider-key',
  openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
  openAiBaseUrl: 'https://openrouter.ai/api/v1',
  edenAllowedOrigin: '*',
};

describe('Eden gateway mode streaming', () => {
  let server: ReturnType<typeof createGatewayServer> | undefined;

  afterEach(async () => {
    vi.unstubAllGlobals();
    if (!server) return;
    await new Promise<void>((resolve, reject) => server?.close((error) => error ? reject(error) : resolve()));
    server = undefined;
  });

  it.each(modes)('%s emits provider tokens through the common gateway pipeline', async (mode, contract) => {
    const capturedMessages: Array<{ role: string; content: string }> = [];
    const realFetch = globalThis.fetch;
    const persistence = createPersistence();
    vi.stubGlobal('fetch', async (input: URL | RequestInfo, init?: RequestInit) => {
      if (String(input).startsWith('http://127.0.0.1:')) return realFetch(input, init);
      const body = JSON.parse(String(init?.body)) as { messages: Array<{ role: string; content: string }> };
      capturedMessages.push(...body.messages);
      return new Response(providerStream(mode), {
        status: 200,
        headers: { 'content-type': 'text/event-stream' },
      });
    });
    server = createGatewayServer(config, {
      persistence,
      authenticate: async () => ({ id: 'user-1', claims: {} }),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode, question: `Test ${mode}` }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    const eventTypes = events.map((event) => event.type);
    const firstTokenIndex = eventTypes.indexOf('token');
    const generationCompletedIndex = events.findIndex((event) => event.type === 'research_step' && event.step === 'generation_completed');
    expect(eventTypes.slice(0, 5)).toEqual(['started', 'research_step', 'research_step', 'research_step', 'conversation']);
    expect(firstTokenIndex).toBeGreaterThanOrEqual(0);
    expect(firstTokenIndex).toBeLessThan(generationCompletedIndex);
    expect(eventTypes.at(-2)).toBe('research_step');
    expect(events.at(-1)).toEqual({ type: 'completed' });
    expect(events.filter((event) => event.type === 'token').map((event) => event.text).join('')).toBe(`response for ${mode}`);
    expect(capturedMessages[0]?.content).toContain(contract);
  });

  it('does not complete when the provider emits no token', async () => {
    server = createGatewayServer(config, {
      persistence: createPersistence(),
      authenticate: async () => ({ id: 'user-1', claims: {} }),
      provider: async () => emptyProviderEvents(),
    });

    await listen(server);
    const response = await fetch(`http://127.0.0.1:${getPort(server)}/api/eden-ai/stream`, {
      method: 'POST',
      headers: { authorization: 'Bearer test-token', 'content-type': 'application/json' },
      body: JSON.stringify({ mode: 'ask', question: 'No response', incognito: true }),
    });
    const events = (await response.text()).trim().split('\n').map((line) => JSON.parse(line) as Record<string, unknown>);

    expect(response.status).toBe(200);
    expect(events.at(-1)).toEqual({ type: 'error', message: 'Eden AI generation failed.' });
    expect(events.some((event) => event.type === 'completed')).toBe(false);
    expect(events.some((event) => event.type === 'research_step' && event.step === 'generation_completed')).toBe(false);
  });
});

function createPersistence(): GatewayPersistence {
  return {
    resolveConversation: async () => 'conversation-1',
    saveMessage: async () => 'message-1',
    saveCitation: async () => undefined,
    startResearch: async () => null,
    recordResearchEvent: async () => undefined,
    completeResearch: async () => undefined,
    recordUsage: async () => undefined,
  };
}

function providerStream(mode: string): ReadableStream<Uint8Array> {
  return new ReadableStream<Uint8Array>({
    start(controller) {
      const encoder = new TextEncoder();
      controller.enqueue(encoder.encode(`data: {"choices":[{"delta":{"content":"response"}}]}\n\n`));
      controller.enqueue(encoder.encode(`data: {"choices":[{"delta":{"content":" for ${mode}"}}]}\n\n`));
      controller.enqueue(encoder.encode('data: {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":3}}\n\ndata: [DONE]\n\n'));
      controller.close();
    },
  });
}

async function* emptyProviderEvents(): AsyncIterable<ProviderStreamEvent> {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(new TextEncoder().encode('data: {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":0}}\n\ndata: [DONE]\n\n'));
      controller.close();
    },
  });
  yield* parseOpenAiStream(body);
}

function listen(server: ReturnType<typeof createGatewayServer>): Promise<void> {
  return new Promise((resolve) => server.listen(0, resolve));
}

function getPort(server: ReturnType<typeof createGatewayServer>): number {
  const address = server.address();
  if (!address || typeof address === 'string') throw new Error('Test server did not bind to a TCP port');
  return address.port;
}
