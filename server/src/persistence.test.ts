import { describe, expect, it } from 'vitest';
import {
  AccessDeniedError,
  InvestigationRevisionConflictError,
  SupabasePersistenceError,
  SupabasePersistence,
  type UsageRecord,
} from './persistence.js';
import { createInvestigation } from './investigation.js';

describe('Supabase persistence', () => {
  it('creates a distinct investigation session for each new request', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    let inserted: Record<string, unknown> | undefined;
    (persistence as any).client = {
      from: (table: string) => {
        if (table === 'ai_conversations') {
          return {
            select: () => ({
              eq: () => ({
                eq: () => ({
                  maybeSingle: async () => ({
                    data: { id: 'conversation-1' },
                    error: null,
                  }),
                }),
              }),
            }),
          };
        }
        if (table !== 'research_sessions') throw new Error(`Unexpected table: ${table}`);
        return {
          insert: (payload: Record<string, unknown>) => {
            inserted = payload;
            return {
              select: () => ({
                single: async () => ({ data: { id: 'session-1' }, error: null }),
              }),
            };
          },
        };
      },
    };

    const sessionId = await persistence.startResearch(
      'user-123',
      { mode: 'research', depth: 'deep', question: 'Continue the study.' },
      'conversation-1',
    );

    expect(sessionId).toBe('session-1');
    expect(inserted).toMatchObject({
      user_id: 'user-123',
      conversation_id: 'conversation-1',
      status: 'active',
      completed_at: null,
    });
  });

  it('rejects research sessions for conversations owned by another user', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const tables: string[] = [];
    (persistence as any).client = {
      from: (table: string) => {
        tables.push(table);
        return {
          select: () => ({
            eq: () => ({
              eq: () => ({
                maybeSingle: async () => ({ data: null, error: null }),
              }),
            }),
          }),
          insert: () => {
            throw new Error('Must not insert a foreign conversation session');
          },
        };
      },
    };

    await expect(persistence.startResearch(
      'user-123',
      { mode: 'research', depth: 'deep', question: 'Continue the study.' },
      'conversation-owned-by-another-user',
    )).rejects.toBeInstanceOf(AccessDeniedError);
    expect(tables).toEqual(['ai_conversations']);
  });

  it('loads a versioned investigation checkpoint scoped to its owner', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const state = createInvestigation({
      id: 'session-1',
      originalQuestion: 'How did this develop?',
      mode: 'research',
    });
    const filters: Array<[string, string]> = [];
    (persistence as any).client = {
      from: (table: string) => {
        if (table !== 'research_sessions') throw new Error(`Unexpected table: ${table}`);
        return {
          select: () => ({
            eq: (column: string, value: string) => {
              filters.push([column, value]);
              return {
                eq: (nextColumn: string, nextValue: string) => {
                  filters.push([nextColumn, nextValue]);
                  return {
                    maybeSingle: async () => ({
                      data: { investigation_state: state, investigation_revision: 4 },
                      error: null,
                    }),
                  };
                },
              };
            },
          }),
        };
      },
    };

    const checkpoint = await persistence.loadInvestigation('user-123', 'session-1');

    expect(checkpoint).toEqual({ state, revision: 4 });
    expect(filters).toEqual([
      ['id', 'session-1'],
      ['user_id', 'user-123'],
    ]);
  });

  it('saves checkpoint and idempotent items atomically with a revision', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const state = createInvestigation({
      id: 'session-1',
      originalQuestion: 'How did this develop?',
      mode: 'research',
    });
    let rpcName: string | undefined;
    let rpcArguments: Record<string, unknown> | undefined;
    (persistence as any).client = {
      rpc: async (name: string, args: Record<string, unknown>) => {
        rpcName = name;
        rpcArguments = args;
        return { data: 5, error: null };
      },
    };

    const revision = await persistence.saveInvestigation(
      'user-123',
      'session-1',
      state,
      [{
        type: 'evidence',
        key: 'evidence-1',
        payload: { sourceIdentity: 'archive-1' },
      }],
      4,
    );

    expect(revision).toBe(5);
    expect(rpcName).toBe('save_eden_ai_investigation_checkpoint');
    expect(rpcArguments).toEqual({
      p_user_id: 'user-123',
      p_session_id: 'session-1',
      p_expected_revision: 4,
      p_state: state,
      p_items: [{
        type: 'evidence',
        key: 'evidence-1',
        payload: { sourceIdentity: 'archive-1' },
      }],
    });
  });

  it('rejects a stale investigation revision without overwriting newer state', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    (persistence as any).client = {
      rpc: async () => ({
        data: null,
        error: {
          code: '40001',
          message: 'revision conflict',
          details: 'revision did not match',
          hint: 'Reload the investigation.',
        },
      }),
    };

    await expect(persistence.saveInvestigation(
      'user-123',
      'session-1',
      createInvestigation({
        id: 'session-1',
        originalQuestion: 'Question',
        mode: 'ask',
      }),
      [],
      4,
    )).rejects.toMatchObject({
      name: 'InvestigationRevisionConflictError',
      persistenceError: {
        operation: 'rpc',
        table: 'research_sessions',
        routine: 'save_eden_ai_investigation_checkpoint',
        code: '40001',
        errorMessage: 'revision conflict',
        details: 'revision did not match',
        hint: 'Reload the investigation.',
      },
    });
  });

  it('finalizes the checkpoint and Research session through one validated RPC', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const state = {
      ...createInvestigation({
        id: 'session-1',
        originalQuestion: 'How did this develop?',
        mode: 'research',
      }),
      status: 'completed' as const,
      completionRationale: 'The available evidence answers the research question.',
    };
    const items = [{
      type: 'finding' as const,
      key: 'finding-1',
      payload: { text: 'A supported finding.' },
    }];
    let rpcName: string | undefined;
    let rpcArguments: Record<string, unknown> | undefined;
    let rpcCalls = 0;
    (persistence as any).client = {
      rpc: async (name: string, args: Record<string, unknown>) => {
        rpcCalls += 1;
        rpcName = name;
        rpcArguments = args;
        return { data: 5, error: null };
      },
    };

    const revision = await persistence.finalizeResearch(
      'user-123',
      'session-1',
      state,
      items,
      4,
    );

    expect(revision).toBe(5);
    expect(rpcCalls).toBe(1);
    expect(rpcName).toBe('finalize_eden_ai_research');
    expect(rpcArguments).toEqual({
      p_user_id: 'user-123',
      p_session_id: 'session-1',
      p_expected_revision: 4,
      p_state: state,
      p_items: items,
    });
  });

  it('propagates stale finalization revisions instead of treating them as success', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const state = {
      ...createInvestigation({
        id: 'session-1',
        originalQuestion: 'Question',
        mode: 'research',
      }),
      status: 'completed' as const,
    };
    (persistence as any).client = {
      rpc: async () => ({
        data: null,
        error: { code: '40001', message: 'revision conflict' },
      }),
    };

    await expect(persistence.finalizeResearch(
      'user-123',
      'session-1',
      state,
      [],
      4,
    )).rejects.toBeInstanceOf(InvestigationRevisionConflictError);
  });

  it('uses the production ai_conversations schema when creating a conversation', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'meta-llama/llama-3.3-70b-instruct:free',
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

    const conversationId = await persistence.resolveConversation('user-123', {
      mode: 'ask',
      depth: 'standard',
      question: 'Hello',
    });

    expect(conversationId).toBe('conversation-1');
    expect(insertedPayload).toMatchObject({
      user_id: 'user-123',
      title: 'Hello',
      mode: 'ask',
      is_incognito: false,
    });
    expect(insertedPayload).not.toHaveProperty('incognito');
  });

  it('does not persist incognito conversations or research sessions', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    let databaseCalls = 0;
    (persistence as any).client = {
      from: () => {
        databaseCalls += 1;
        throw new Error('Incognito requests must not access persistence');
      },
    };
    const request = {
      mode: 'ask' as const,
      depth: 'standard' as const,
      question: 'Keep this conversation private.',
      incognito: true,
    };

    await expect(persistence.resolveConversation('user-123', request)).resolves.toBeNull();
    await expect(persistence.startResearch('user-123', request)).resolves.toBeNull();
    expect(databaseCalls).toBe(0);
  });

  it('looks up an existing conversation scoped to its owner', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const filters: Array<[string, string]> = [];
    (persistence as any).client = {
      from: (table: string) => {
        expect(table).toBe('ai_conversations');
        return {
          select: (columns: string) => {
            expect(columns).toBe('id');
            return {
              eq: (column: string, value: string) => {
                filters.push([column, value]);
                return {
                  eq: (nextColumn: string, nextValue: string) => {
                    filters.push([nextColumn, nextValue]);
                    return {
                      maybeSingle: async () => ({
                        data: { id: 'conversation-existing' },
                        error: null,
                      }),
                    };
                  },
                };
              },
            };
          },
        };
      },
    };

    await expect(persistence.resolveConversation('user-123', {
      mode: 'ask',
      depth: 'standard',
      question: 'Continue the conversation.',
      conversationId: 'conversation-existing',
    })).resolves.toBe('conversation-existing');
    expect(filters).toEqual([
      ['id', 'conversation-existing'],
      ['user_id', 'user-123'],
    ]);
  });

  it('persists ai_citations with the production columns and verified conversation ID', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'meta-llama/llama-3.3-70b-instruct:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    let insertedCitation: Record<string, unknown> | undefined;
    let ownershipFilters: Array<[string, unknown]> = [];
    let selectedColumns = '';

    (persistence as any).client = {
      from: (table: string) => {
        if (table === 'ai_messages') {
          return {
            select: (columns: string) => {
              selectedColumns = columns;
              const query = {
                eq: (column: string, value: unknown) => {
                  ownershipFilters.push([column, value]);
                  return query;
                },
                maybeSingle: async () => ({
                  data: { id: 'message-1', conversation_id: 'conversation-1', user_id: 'user-123' },
                  error: null,
                }),
              };
              return query;
            },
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
      citationType: 'scripture',
      sourceType: 'scripture',
      source: 'local Bible database',
      reference: 'John 3:16',
      metadata: {
        schema_version: 1,
        evidence_kind: 'request_context',
        display_label: 'John 3:16',
        evidence_label: 'scripture: John 3:16',
        supporting_quote: 'For God so loved the world...',
        original_source_type: 'scripture',
        original_reference: 'John 3:16',
        original_source: 'local Bible database',
        context_evidence: { translation: 'KJV' },
      },
    });

    expect(selectedColumns).toBe('id, conversation_id, user_id');
    expect(ownershipFilters).toEqual([
      ['id', 'message-1'],
      ['user_id', 'user-123'],
    ]);
    expect(insertedCitation).toEqual({
      message_id: 'message-1',
      conversation_id: 'conversation-1',
      user_id: 'user-123',
      citation_type: 'scripture',
      reference: 'John 3:16',
      source: 'local Bible database',
      source_type: 'scripture',
      start_offset: null,
      end_offset: null,
      metadata: {
        schema_version: 1,
        evidence_kind: 'request_context',
        display_label: 'John 3:16',
        evidence_label: 'scripture: John 3:16',
        supporting_quote: 'For God so loved the world...',
        original_source_type: 'scripture',
        original_reference: 'John 3:16',
        original_source: 'local Bible database',
        context_evidence: { translation: 'KJV' },
      },
    });
  });

  it('does not insert a citation without a verified conversation ID', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    let citationInsertAttempted = false;
    (persistence as any).client = {
      from: (table: string) => table === 'ai_messages'
        ? {
            select: () => ({
              eq: () => ({
                eq: () => ({
                  maybeSingle: async () => ({
                    data: { id: 'message-1', conversation_id: null, user_id: 'user-123' },
                    error: null,
                  }),
                }),
              }),
            }),
          }
        : {
            insert: () => {
              citationInsertAttempted = true;
              return { error: null };
            },
          },
    };

    await expect(persistence.saveCitation('user-123', 'message-1', {
      citationType: 'external_research',
      sourceType: 'research',
      source: null,
      reference: 'https://example.org/source',
      metadata: {},
    })).rejects.toMatchObject({
      name: 'SupabasePersistenceError',
      table: 'ai_messages',
      operation: 'select',
    });
    expect(citationInsertAttempted).toBe(false);
  });

  it('persists research events with the production schema fields', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    let insertedEvent: Record<string, unknown> | undefined;
    (persistence as any).client = {
      from: (table: string) => {
        if (table === 'research_sessions') {
          return {
            select: () => ({
              eq: () => ({
                eq: () => ({
                  maybeSingle: async () => ({
                    data: { id: 'session-1' },
                    error: null,
                  }),
                }),
              }),
            }),
          };
        }
        if (table === 'research_events') {
          return {
            insert: (payload: Record<string, unknown>) => {
              insertedEvent = payload;
              return { error: null };
            },
          };
        }
        throw new Error(`Unexpected table: ${table}`);
      },
    };

    await persistence.recordResearchEvent('user-123', 'session-1', {
      type: 'context_processed',
      data: { count: 2 },
    });

    expect(insertedEvent).toEqual({
      session_id: 'session-1',
      user_id: 'user-123',
      event_type: 'context_processed',
      event_data: { count: 2 },
    });
  });

  it('does not insert research events for a session not owned by the user', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const tables: string[] = [];
    (persistence as any).client = {
      from: (table: string) => {
        tables.push(table);
        return {
          select: () => ({
            eq: () => ({
              eq: () => ({
                maybeSingle: async () => ({ data: null, error: null }),
              }),
            }),
          }),
          insert: () => {
            throw new Error('Must not insert an event for a foreign session');
          },
        };
      },
    };

    await expect(persistence.recordResearchEvent(
      'user-123',
      'session-owned-by-another-user',
      { type: 'context_processed', data: { count: 2 } },
    )).rejects.toBeInstanceOf(AccessDeniedError);
    expect(tables).toEqual(['research_sessions']);
  });

  it('persists successful usage in the production schema without supplying an ID', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'meta-llama/llama-3.3-70b-instruct:free',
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
      inputTokensComplete: true,
      outputTokens: 8,
      outputTokensComplete: true,
    });

    expect(insertedUsage).toEqual({
      user_id: 'user-123',
      conversation_id: 'conversation-1',
      event_type: 'eden_ai_request',
      model_name: 'openai/gpt-oss-20b',
      input_tokens: 12,
      output_tokens: 8,
      total_tokens: 20,
      latency_ms: 100,
      success: true,
      error_code: null,
      metadata: {
        schema_version: 1,
        request_id: 'request-1',
        provider: 'openai-compatible',
        input_tokens_complete: true,
        output_tokens_complete: true,
        total_tokens_complete: true,
        latency_scope: 'full_request',
      },
    });
    expect(insertedUsage).not.toHaveProperty('id');
  });

  it('persists failed usage with a stable error code and safe metadata', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    let insertedUsage: Record<string, unknown> | undefined;
    (persistence as any).client = {
      from: (table: string) => {
        expect(table).toBe('ai_usage_events');
        return {
          insert: (payload: Record<string, unknown>) => {
            insertedUsage = payload;
            return { error: null };
          },
        };
      },
    };

    await persistence.recordUsage({
      userId: 'user-123',
      requestId: 'request-2',
      conversationId: null,
      model: 'test-model',
      provider: 'openai-compatible',
      status: 'failed',
      latencyMs: 120,
      inputTokens: null,
      inputTokensComplete: false,
      outputTokens: null,
      outputTokensComplete: false,
      errorCode: 'provider_http_5xx',
      failureStage: 'provider_generation',
      diagnosticCode: 'HTTP_503',
    });

    expect(insertedUsage).toEqual({
      user_id: 'user-123',
      conversation_id: null,
      event_type: 'eden_ai_request',
      model_name: 'test-model',
      input_tokens: null,
      output_tokens: null,
      total_tokens: null,
      latency_ms: 120,
      success: false,
      error_code: 'provider_http_5xx',
      metadata: {
        schema_version: 1,
        request_id: 'request-2',
        provider: 'openai-compatible',
        input_tokens_complete: false,
        output_tokens_complete: false,
        total_tokens_complete: false,
        latency_scope: 'full_request',
        failure_stage: 'provider_generation',
        diagnostic_code: 'HTTP_503',
      },
    });
    expect(insertedUsage).not.toHaveProperty('id');
    expect(JSON.stringify(insertedUsage)).not.toContain('prompt');
    expect(JSON.stringify(insertedUsage)).not.toContain('answer');
  });

  it('does not report incomplete, invalid, or overflowing token totals', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const payloads: Array<Record<string, unknown>> = [];
    (persistence as any).client = {
      from: () => ({
        insert: (payload: Record<string, unknown>) => {
          payloads.push(payload);
          return { error: null };
        },
      }),
    };
    const baseRecord: UsageRecord = {
      userId: 'user-123',
      requestId: 'request-3',
      conversationId: null,
      model: 'test-model',
      provider: 'openai-compatible',
      status: 'completed',
      latencyMs: 100,
      inputTokens: 12,
      inputTokensComplete: true,
      outputTokens: 8,
      outputTokensComplete: true,
    };

    await persistence.recordUsage({
      ...baseRecord,
      inputTokensComplete: false,
    });
    await persistence.recordUsage({
      ...baseRecord,
      inputTokens: 2_147_483_648,
    });
    await persistence.recordUsage({
      ...baseRecord,
      inputTokens: 2_147_483_647,
      outputTokens: 1,
    });

    expect(payloads[0]).toMatchObject({
      input_tokens: null,
      output_tokens: 8,
      total_tokens: null,
      metadata: {
        input_tokens_complete: false,
        output_tokens_complete: true,
        total_tokens_complete: false,
      },
    });
    expect(payloads[1]).toMatchObject({
      input_tokens: null,
      output_tokens: 8,
      total_tokens: null,
      metadata: {
        input_tokens_complete: false,
        total_tokens_complete: false,
      },
    });
    expect(payloads[2]).toMatchObject({
      input_tokens: 2_147_483_647,
      output_tokens: 1,
      total_tokens: null,
      metadata: {
        input_tokens_complete: true,
        output_tokens_complete: true,
        total_tokens_complete: false,
      },
    });
  });

  it('reports Supabase usage insert errors without sending legacy columns', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    let submittedPayload: Record<string, unknown> | undefined;
    (persistence as any).client = {
      from: (table: string) => {
        expect(table).toBe('ai_usage_events');
        return {
          insert: async (payload: Record<string, unknown>) => {
            submittedPayload = payload;
            return {
              error: {
                code: '500',
                message: 'Usage event insert failed',
                status: 500,
              },
            };
          },
        };
      },
    };

    await expect(persistence.recordUsage({
      userId: 'user-123',
      requestId: 'request-1',
      conversationId: null,
      model: 'test-model',
      provider: 'openai-compatible',
      status: 'completed',
      latencyMs: 100,
      inputTokens: null,
      inputTokensComplete: false,
      outputTokens: null,
      outputTokensComplete: false,
    })).rejects.toMatchObject({
      name: 'SupabasePersistenceError',
      operation: 'insert',
      table: 'ai_usage_events',
      code: '500',
      status: 500,
      errorMessage: 'Usage event insert failed',
    } satisfies Partial<SupabasePersistenceError>);
    expect(submittedPayload).toMatchObject({
      event_type: 'eden_ai_request',
      model_name: 'test-model',
      success: true,
      metadata: {
        provider: 'openai-compatible',
      },
    });
    expect(submittedPayload).not.toHaveProperty('id');
    expect(submittedPayload).not.toHaveProperty('request_id');
    expect(submittedPayload).not.toHaveProperty('model');
    expect(submittedPayload).not.toHaveProperty('provider');
    expect(submittedPayload).not.toHaveProperty('status');
    expect(submittedPayload).not.toHaveProperty('error_message');
  });

  it('assigns sequence_number for user and assistant messages using the existing conversation history', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'meta-llama/llama-3.3-70b-instruct:free',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });

    const insertCalls: Array<Record<string, unknown>> = [];
    const conversationTouchUpdates: Array<{
      payload: Record<string, unknown>;
      filters: Array<[string, string]>;
    }> = [];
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
            update: (payload: Record<string, unknown>) => ({
              eq: (column: string, value: string) => {
                const filters: Array<[string, string]> = [[column, value]];
                return {
                  eq: async (nextColumn: string, nextValue: string) => {
                    filters.push([nextColumn, nextValue]);
                    conversationTouchUpdates.push({ payload, filters });
                    return { error: null };
                  },
                };
              },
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
    expect(conversationTouchUpdates).toHaveLength(2);
    expect(conversationTouchUpdates[0]).toMatchObject({
      payload: { updated_at: expect.any(String) },
      filters: [
        ['id', 'conversation-1'],
        ['user_id', 'user-123'],
      ],
    });
  });

  it('rejects message persistence when the int4 sequence range is exhausted', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    let insertCalled = false;
    (persistence as any).client = {
      from: (table: string) => {
        if (table !== 'ai_messages') throw new Error(`Unexpected table: ${table}`);
        return {
          select: () => ({
            eq: () => ({
              eq: () => ({
                order: () => ({
                  limit: async () => ({
                    data: [{ sequence_number: 2_147_483_647 }],
                    error: null,
                  }),
                }),
              }),
            }),
          }),
          insert: () => {
            insertCalled = true;
            throw new Error('Must not insert an out-of-range sequence');
          },
        };
      },
    };

    await expect(
      persistence.saveMessage('user-123', 'conversation-1', 'user', 'Hello'),
    ).rejects.toMatchObject({
      name: 'SupabasePersistenceError',
      operation: 'insert',
      table: 'ai_messages',
    } satisfies Partial<SupabasePersistenceError>);
    expect(insertCalled).toBe(false);
  });

  it('replaces a saved message turn through the atomic database operation', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      edenAllowedOrigin: 'https://example.com',
    });
    const rpcCalls: Array<{ name: string; args: Record<string, unknown> }> = [];
    (persistence as any).client = {
      rpc: async (name: string, args: Record<string, unknown>) => {
        rpcCalls.push({ name, args });
        return { error: null };
      },
    };

    await persistence.replaceMessageTurn(
      'user-1',
      'conversation-1',
      3,
      'Edited question',
      'Revised answer',
      'ask',
      'test-model',
    );

    expect(rpcCalls).toEqual([{
      name: 'replace_eden_ai_message_turn',
      args: {
        p_user_id: 'user-1',
        p_conversation_id: 'conversation-1',
        p_user_sequence_number: 3,
        p_question: 'Edited question',
        p_answer: 'Revised answer',
        p_mode: 'ask',
        p_model: 'test-model',
      },
    }]);
  });

  it('preserves the underlying ai_conversations insert failure details', async () => {
    const persistence = new SupabasePersistence({
      port: 3000,
      supabaseUrl: 'https://example.supabase.co',
      supabaseServiceRoleKey: 'service-role-key',
      openAiApiKey: 'provider-key',
      openAiModel: 'meta-llama/llama-3.3-70b-instruct:free',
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
                details: 'The requested relation was not found.',
                hint: 'Check the configured table name.',
              },
            }),
          }),
        }),
      }),
    };

    await expect(
      persistence.resolveConversation('user-123', {
        mode: 'ask',
        depth: 'standard',
        question: 'Hello',
      }),
    ).rejects.toMatchObject({
      name: 'SupabasePersistenceError',
      operation: 'insert',
      table: 'ai_conversations',
      code: '42P01',
      status: 400,
      errorMessage: 'relation "public.ai_conversations" does not exist',
      details: 'The requested relation was not found.',
      hint: 'Check the configured table name.',
    });
  });
});
