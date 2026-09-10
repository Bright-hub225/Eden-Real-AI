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
