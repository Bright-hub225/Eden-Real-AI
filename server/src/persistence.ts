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

const USAGE_EVENT_ID_MODULUS = 1000;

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
  completeResearch(userId: string, sessionId: string | null, status: 'completed' | 'archived'): Promise<void>;
  recordUsage(record: UsageRecord): Promise<void>;
}

export class SupabasePersistence implements GatewayPersistence {
  private readonly client: SupabaseClient;
  private usageEventSequence = 0;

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
    const sequenceNumber = await this.getNextSequenceNumber(conversationId, userId);
    const { data, error } = await this.client.from('ai_messages').insert({ user_id: userId, conversation_id: conversationId, role, content, sequence_number: sequenceNumber, metadata }).select('id').single();
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_messages', 'Message persistence failed');
    if (!data) throw new SupabasePersistenceError('Message persistence failed', { operation: 'insert', table: 'ai_messages', errorMessage: 'No message data returned' });
    await this.touchConversation(userId, conversationId);
    return data.id as string;
  }

  async saveCitation(userId: string, messageId: string, citation: { label: string; content: string; sourceType: string; source?: string }): Promise<void> {
    const { data: message, error: messageError } = await this.client.from('ai_messages').select('id, conversation_id, user_id').eq('id', messageId).eq('user_id', userId).maybeSingle();
    if (messageError) throw wrapSupabaseError(messageError, 'select', 'ai_messages', 'Citation message ownership check failed');
    if (!message) throw new AccessDeniedError();

    const payload = {
      message_id: messageId,
      conversation_id: message.conversation_id,
      user_id: userId,
      citation_type: citation.sourceType,
      reference: citation.label,
      source: citation.source ?? null,
      source_type: citation.sourceType,
      metadata: {
        content: citation.content,
        label: citation.label,
      },
    };

    const { error } = await this.client.from('ai_citations').insert(payload);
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

    const payload = {
      session_id: sessionId,
      user_id: userId,
      item_type: event.type,
      metadata: event.data,
      content: typeof event.data.content === 'string' ? event.data.content : JSON.stringify(event.data),
      reference: typeof event.data.reference === 'string' ? event.data.reference : null,
      title: typeof event.data.title === 'string' ? event.data.title : null,
      source: typeof event.data.source === 'string' ? event.data.source : null,
      provenance_type: typeof event.data.provenanceType === 'string' ? event.data.provenanceType : null,
      source_identifier: typeof event.data.sourceIdentifier === 'string' ? event.data.sourceIdentifier : null,
    };

    const { error } = await this.client.from('research_session_items').insert(payload);
    if (error) throw wrapSupabaseError(error, 'insert', 'research_session_items', 'Research event persistence failed');
  }

  async completeResearch(userId: string, sessionId: string | null, status: 'completed' | 'archived'): Promise<void> {
    if (!sessionId) return;
    const { error } = await this.client.from('research_sessions').update({ status, completed_at: status === 'completed' ? new Date().toISOString() : null, updated_at: new Date().toISOString() }).eq('id', sessionId).eq('user_id', userId);
    if (error) throw wrapSupabaseError(error, 'update', 'research_sessions', 'Research session update failed');
  }

  async recordUsage(record: UsageRecord): Promise<void> {
    const totalTokens = record.inputTokens != null && record.outputTokens != null ? record.inputTokens + record.outputTokens : null;
    const payload = {
      id: this.nextUsageEventId(),
      user_id: record.userId,
      conversation_id: record.conversationId,
      event_type: record.status === 'completed' ? 'request_completed' : 'request_failed',
      model_name: record.model,
      input_tokens: record.inputTokens,
      output_tokens: record.outputTokens,
      total_tokens: totalTokens,
      latency_ms: record.latencyMs,
      success: record.status === 'completed',
      error_code: record.status === 'failed' ? 'request_failed' : null,
      metadata: {
        requestId: record.requestId,
        provider: record.provider,
        status: record.status,
        ...(record.errorMessage ? { errorMessage: record.errorMessage } : {}),
      },
    };

    const { error } = await this.client.from('ai_usage_events').insert(payload);
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_usage_events', 'Usage persistence failed');
  }

  private async touchConversation(userId: string, conversationId: string): Promise<void> {
    const { error } = await this.client.from('ai_conversations').update({ updated_at: new Date().toISOString() }).eq('id', conversationId).eq('user_id', userId);
    if (error) throw wrapSupabaseError(error, 'update', 'ai_conversations', 'Conversation update failed');
  }

  private nextUsageEventId(): number {
    const now = Date.now();
    const id = Number(`${now}${String(this.usageEventSequence).padStart(3, '0')}`);
    this.usageEventSequence = (this.usageEventSequence + 1) % USAGE_EVENT_ID_MODULUS;
    return id;
  }

  private async getNextSequenceNumber(conversationId: string, userId: string): Promise<number> {
    const { data, error } = await this.client
      .from('ai_messages')
      .select('sequence_number')
      .eq('conversation_id', conversationId)
      .eq('user_id', userId)
      .order('sequence_number', { ascending: false })
      .limit(1);

    if (error) throw wrapSupabaseError(error, 'select', 'ai_messages', 'Message sequence lookup failed');

    const highestSequence = Array.isArray(data) && data.length > 0 && typeof data[0]?.sequence_number === 'number'
      ? data[0].sequence_number
      : 0;

    return highestSequence + 1;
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