import { describe, expect, it } from 'vitest';
import { SupabasePersistence } from './persistence.js';

describe('Supabase persistence', () => {
  it('uses the production ai_conversations schema when creating a conversation', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    let insertedPayload: Record<string, unknown> | undefined;

    (persistence as any).client = {
      from: () => ({
        insert: (payload: Record<string, unknown>) => {
          insertedPayload = payload;
          return {
            select: () => ({
              single: async () => ({
                data: { id: 'conversation-1' },
                error: null,
              }),
            }),
          };
        },
      }),
    };

    const conversationId = await persistence.resolveConversation('user-123', { mode: 'ask', question: 'Hello' });

    expect(conversationId).toBe('conversation-1');
    expect(insertedPayload).toMatchObject({
      user_id: 'user-123',
      title: 'Hello',
      mode: 'ask',
      is_incognito: false,
    });
    expect(insertedPayload).not.toHaveProperty('incognito');
  });

  it('persists ai_citations with the production schema columns and conversation id', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    let insertedCitation: Record<string, unknown> | undefined;

    (persistence as any).client = {
      from: (table: string) => {
        if (table === 'ai_messages') {
          return {
            select: () => ({
              eq: () => ({
                eq: () => ({
                  maybeSingle: async () => ({
                    data: { id: 'message-1', conversation_id: 'conversation-1', user_id: 'user-123' },
                    error: null,
                  }),
                }),
              }),
            }),
          };
        }

        if (table === 'ai_citations') {
          return {
            insert: (payload: Record<string, unknown>) => {
              insertedCitation = payload;
              return { error: null };
            },
          };
        }

        return {
          insert: () => ({ error: null }),
        };
      },
    };

    await persistence.saveCitation('user-123', 'message-1', {
      label: 'John 3:16',
      content: 'For God so loved the world...',
      sourceType: 'scripture',
      source: 'Bible',
    });

    expect(insertedCitation).toMatchObject({
      message_id: 'message-1',
      conversation_id: 'conversation-1',
      user_id: 'user-123',
      citation_type: 'scripture',
      reference: 'John 3:16',
      source: 'Bible',
      source_type: 'scripture',
      metadata: {
        content: 'For God so loved the world...',
        label: 'John 3:16',
      },
    });
    expect(insertedCitation).not.toHaveProperty('content');
  });

  it('persists ai_usage_events with the production schema fields', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    let insertedUsage: Record<string, unknown> | undefined;

    (persistence as any).client = {
      from: (table: string) => {
        if (table === 'ai_usage_events') {
          return {
            insert: (payload: Record<string, unknown>) => {
              insertedUsage = payload;
              return { error: null };
            },
          };
        }

        return {
          insert: () => ({ error: null }),
        };
      },
    };

    await persistence.recordUsage({
      userId: 'user-123',
      requestId: 'request-1',
      conversationId: 'conversation-1',
      model: 'openai/gpt-oss-20b',
      provider: 'openai-compatible',
      status: 'completed',
      latencyMs: 100,
      inputTokens: 12,
      outputTokens: 8,
      errorMessage: undefined,
    });

    expect(insertedUsage).toMatchObject({
      user_id: 'user-123',
      conversation_id: 'conversation-1',
      event_type: 'request_completed',
      model_name: 'openai/gpt-oss-20b',
      input_tokens: 12,
      output_tokens: 8,
      total_tokens: 20,
      latency_ms: 100,
      success: true,
      error_code: null,
      metadata: {
        requestId: 'request-1',
        provider: 'openai-compatible',
        status: 'completed',
      },
    });
    expect(insertedUsage).not.toHaveProperty('id');
    expect(insertedUsage).not.toHaveProperty('request_id');
    expect(insertedUsage).not.toHaveProperty('model');
    expect(insertedUsage).not.toHaveProperty('provider');
    expect(insertedUsage).not.toHaveProperty('status');
    expect(insertedUsage).not.toHaveProperty('error_message');
  });

  it('assigns sequence_number for user and assistant messages using the existing conversation history', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    const insertCalls: Array<Record<string, unknown>> = [];
    const lookupResponses = [
      [{ sequence_number: 2 }],
      [{ sequence_number: 3 }],
    ];
    let lookupIndex = 0;

    (persistence as any).client = {
      from: (table: string) => {
        if (table === 'ai_messages') {
          return {
            select: () => ({
              eq: () => ({
                eq: () => ({
                  order: () => ({
                    limit: async () => ({ data: lookupResponses[lookupIndex++] ?? lookupResponses[lookupResponses.length - 1], error: null }),
                  }),
                }),
              }),
            }),
            insert: (payload: Record<string, unknown>) => {
              insertCalls.push(payload);
              return {
                select: () => ({
                  single: async () => ({
                    data: { id: `message-${insertCalls.length}` },
                    error: null,
                  }),
                }),
              };
            },
            update: () => ({
              eq: () => ({
                eq: async () => ({ error: null }),
              }),
            }),
          };
        }

        if (table === 'ai_conversations') {
          return {
            update: () => ({
              eq: () => ({
                eq: async () => ({ error: null }),
              }),
            }),
          };
        }

        return {
          update: () => ({
            eq: () => ({
              eq: async () => ({ error: null }),
            }),
          }),
        };
      },
    };

    await persistence.saveMessage('user-123', 'conversation-1', 'user', 'Hello');
    await persistence.saveMessage('user-123', 'conversation-1', 'assistant', 'Hi there');

    expect(insertCalls).toHaveLength(2);
    expect(insertCalls[0]).toMatchObject({
      sequence_number: 3,
      role: 'user',
      conversation_id: 'conversation-1',
    });
    expect(insertCalls[1]).toMatchObject({
      sequence_number: 4,
      role: 'assistant',
      conversation_id: 'conversation-1',
    });
  });

  it('preserves the underlying ai_conversations insert failure details', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    (persistence as any).client = {
      from: () => ({
        insert: () => ({
          select: () => ({
            single: async () => ({
              data: null,
              error: {
                code: '42P01',
                message: 'relation "public.ai_conversations" does not exist',
                status: 400,
                details: { table: 'public.ai_conversations' },
              },
            }),
          }),
        }),
      }),
    };

    await expect(
      persistence.resolveConversation('user-123', { mode: 'ask', question: 'Hello' }),
    ).rejects.toMatchObject({
      name: 'SupabasePersistenceError',
      operation: 'insert',
      table: 'ai_conversations',
      code: '42P01',
      status: 400,
      errorMessage: 'relation "public.ai_conversations" does not exist',
    });
  });
});
