import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { randomUUID } from 'node:crypto';
import type { GatewayConfig } from './config.js';
import type { EdenRequest } from './request.js';

export type UsageRecord = {
  userId: string;
  requestId: string;
  conversationId: string | null;
  model: string;
  provider: string;
  status: 'completed' | 'failed';
  latencyMs: number;
  inputTokens: number | null;
  outputTokens: number | null;
  errorMessage?: string;
};

export type ResearchEvent = { type: string; data: Record<string, unknown> };

export class SupabasePersistenceError extends Error {
  readonly operation: 'select' | 'insert' | 'update' | 'delete';
  readonly table: string;
  readonly code?: string;
  readonly status?: number;
  readonly errorMessage?: string;
  readonly details?: unknown;

  constructor(
    message: string,
    details: {
      operation: 'select' | 'insert' | 'update' | 'delete';
      table: string;
      code?: string;
      status?: number;
      errorMessage?: string;
      details?: unknown;
    },
  ) {
    super(message);
    this.name = 'SupabasePersistenceError';
    this.operation = details.operation;
    this.table = details.table;
    this.code = details.code;
    this.status = details.status;
    this.errorMessage = details.errorMessage ?? message;
    this.details = details.details;
  }
}

export class AccessDeniedError extends Error {
  constructor() {
    super('Conversation access denied');
    this.name = 'AccessDeniedError';
  }
}

export interface GatewayPersistence {
  resolveConversation(userId: string, request: EdenRequest): Promise<string | null>;
  saveMessage(userId: string, conversationId: string, role: 'user' | 'assistant', content: string, metadata?: Record<string, unknown>): Promise<string>;
  saveCitation(userId: string, messageId: string, citation: { label: string; content: string; sourceType: string }): Promise<void>;
  startResearch(userId: string, request: EdenRequest): Promise<string | null>;
  recordResearchEvent(userId: string, sessionId: string | null, event: ResearchEvent): Promise<void>;
  completeResearch(userId: string, sessionId: string | null, status: 'completed' | 'failed'): Promise<void>;
  recordUsage(record: UsageRecord): Promise<void>;
}

export class SupabasePersistence implements GatewayPersistence {
  private readonly client: SupabaseClient;

  constructor(config: GatewayConfig) {
    this.client = createClient(config.supabaseUrl, config.supabaseServiceRoleKey, { auth: { autoRefreshToken: false, persistSession: false } });
  }

  async resolveConversation(userId: string, request: EdenRequest): Promise<string | null> {
    if (request.incognito) return null;
    if (request.conversationId) {
      const { data, error } = await this.client.from('ai_conversations').select('id').eq('id', request.conversationId).eq('user_id', userId).maybeSingle();
      if (error) throw wrapSupabaseError(error, 'select', 'ai_conversations', 'Conversation lookup failed');
      if (!data) throw new AccessDeniedError();
      return data.id as string;
    }
    const { data, error } = await this.client.from('ai_conversations').insert({ user_id: userId, title: request.question.slice(0, 80), mode: request.mode, is_incognito: false }).select('id').single();
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_conversations', 'Conversation creation failed');
    if (!data) throw new SupabasePersistenceError('Conversation creation failed', { operation: 'insert', table: 'ai_conversations', errorMessage: 'No conversation data returned' });
    return data.id as string;
  }

  async saveMessage(userId: string, conversationId: string, role: 'user' | 'assistant', content: string, metadata: Record<string, unknown> = {}): Promise<string> {
    const { data, error } = await this.client.from('ai_messages').insert({ user_id: userId, conversation_id: conversationId, role, content, metadata }).select('id').single();
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_messages', 'Message persistence failed');
    if (!data) throw new SupabasePersistenceError('Message persistence failed', { operation: 'insert', table: 'ai_messages', errorMessage: 'No message data returned' });
    await this.touchConversation(userId, conversationId);
    return data.id as string;
  }

  async saveCitation(userId: string, messageId: string, citation: { label: string; content: string; sourceType: string }): Promise<void> {
    const { data: message, error: messageError } = await this.client.from('ai_messages').select('id').eq('id', messageId).eq('user_id', userId).maybeSingle();
    if (messageError) throw wrapSupabaseError(messageError, 'select', 'ai_messages', 'Citation message ownership check failed');
    if (!message) throw new AccessDeniedError();
    const { error } = await this.client.from('ai_citations').insert({ user_id: userId, message_id: messageId, source_type: citation.sourceType, source_label: citation.label, content: citation.content, reference: citation.label });
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_citations', 'Citation persistence failed');
  }

  async startResearch(userId: string, request: EdenRequest): Promise<string | null> {
    if (request.incognito) return null;
    const { data, error } = await this.client.from('research_sessions').insert({ user_id: userId, title: request.question.slice(0, 80), description: `Eden AI ${request.mode} request`, status: 'active' }).select('id').single();
    if (error) throw wrapSupabaseError(error, 'insert', 'research_sessions', 'Research session creation failed');
    if (!data) throw new SupabasePersistenceError('Research session creation failed', { operation: 'insert', table: 'research_sessions', errorMessage: 'No research session data returned' });
    return data.id as string;
  }

  async recordResearchEvent(userId: string, sessionId: string | null, event: ResearchEvent): Promise<void> {
    if (!sessionId) return;
    const { data: session, error: sessionError } = await this.client.from('research_sessions').select('id').eq('id', sessionId).eq('user_id', userId).maybeSingle();
    if (sessionError) throw wrapSupabaseError(sessionError, 'select', 'research_sessions', 'Research session ownership check failed');
    if (!session) throw new AccessDeniedError();
    const { error } = await this.client.from('research_events').insert({ user_id: userId, session_id: sessionId, event_type: event.type, event_data: event.data });
    if (error) throw wrapSupabaseError(error, 'insert', 'research_events', 'Research event persistence failed');
  }

  async completeResearch(userId: string, sessionId: string | null, status: 'completed' | 'failed'): Promise<void> {
    if (!sessionId) return;
    const { error } = await this.client.from('research_sessions').update({ status, completed_at: new Date().toISOString() }).eq('id', sessionId).eq('user_id', userId);
    if (error) throw wrapSupabaseError(error, 'update', 'research_sessions', 'Research session update failed');
  }

  async recordUsage(record: UsageRecord): Promise<void> {
    const { error } = await this.client.from('ai_usage_events').insert({ user_id: record.userId, request_id: record.requestId, conversation_id: record.conversationId, model: record.model, provider: record.provider, input_tokens: record.inputTokens, output_tokens: record.outputTokens, latency_ms: record.latencyMs, status: record.status, error_message: record.errorMessage ?? null });
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_usage_events', 'Usage persistence failed');
  }

  private async touchConversation(userId: string, conversationId: string): Promise<void> {
    const { error } = await this.client.from('ai_conversations').update({ updated_at: new Date().toISOString() }).eq('id', conversationId).eq('user_id', userId);
    if (error) throw wrapSupabaseError(error, 'update', 'ai_conversations', 'Conversation update failed');
  }
}

function wrapSupabaseError(error: { message?: string; code?: string; status?: number; details?: unknown }, operation: 'select' | 'insert' | 'update' | 'delete', table: string, fallbackMessage: string): SupabasePersistenceError {
  const message = typeof error?.message === 'string' && error.message.trim().length > 0 ? error.message : fallbackMessage;
  return new SupabasePersistenceError(message, {
    operation,
    table,
    code: typeof error?.code === 'string' ? error.code : undefined,
    status: typeof error?.status === 'number' ? error.status : undefined,
    errorMessage: message,
    details: error?.details,
  });
}


export function createRequestId(): string {
  return randomUUID();
}