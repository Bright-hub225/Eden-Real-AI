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
      if (error) throw new Error('Conversation lookup failed');
      if (!data) throw new AccessDeniedError();
      return data.id as string;
    }
    const { data, error } = await this.client.from('ai_conversations').insert({ user_id: userId, title: request.question.slice(0, 80), mode: request.mode, incognito: false }).select('id').single();
    if (error || !data) throw new Error('Conversation creation failed');
    return data.id as string;
  }

  async saveMessage(userId: string, conversationId: string, role: 'user' | 'assistant', content: string, metadata: Record<string, unknown> = {}): Promise<string> {
    const { data, error } = await this.client.from('ai_messages').insert({ user_id: userId, conversation_id: conversationId, role, content, metadata }).select('id').single();
    if (error || !data) throw new Error('Message persistence failed');
    await this.touchConversation(userId, conversationId);
    return data.id as string;
  }

  async saveCitation(userId: string, messageId: string, citation: { label: string; content: string; sourceType: string }): Promise<void> {
    const { data: message, error: messageError } = await this.client.from('ai_messages').select('id').eq('id', messageId).eq('user_id', userId).maybeSingle();
    if (messageError || !message) throw new Error('Citation message ownership check failed');
    const { error } = await this.client.from('ai_citations').insert({ user_id: userId, message_id: messageId, source_type: citation.sourceType, source_label: citation.label, content: citation.content, reference: citation.label });
    if (error) throw new Error('Citation persistence failed');
  }

  async startResearch(userId: string, request: EdenRequest): Promise<string | null> {
    if (request.incognito) return null;
    const { data, error } = await this.client.from('research_sessions').insert({ user_id: userId, title: request.question.slice(0, 80), description: `Eden AI ${request.mode} request`, status: 'active' }).select('id').single();
    if (error || !data) throw new Error('Research session creation failed');
    return data.id as string;
  }

  async recordResearchEvent(userId: string, sessionId: string | null, event: ResearchEvent): Promise<void> {
    if (!sessionId) return;
    const { data: session, error: sessionError } = await this.client.from('research_sessions').select('id').eq('id', sessionId).eq('user_id', userId).maybeSingle();
    if (sessionError || !session) throw new Error('Research session ownership check failed');
    const { error } = await this.client.from('research_events').insert({ user_id: userId, session_id: sessionId, event_type: event.type, event_data: event.data });
    if (error) throw new Error('Research event persistence failed');
  }

  async completeResearch(userId: string, sessionId: string | null, status: 'completed' | 'failed'): Promise<void> {
    if (!sessionId) return;
    const { error } = await this.client.from('research_sessions').update({ status, completed_at: new Date().toISOString() }).eq('id', sessionId).eq('user_id', userId);
    if (error) throw new Error('Research session update failed');
  }

  async recordUsage(record: UsageRecord): Promise<void> {
    const { error } = await this.client.from('ai_usage_events').insert({ user_id: record.userId, request_id: record.requestId, conversation_id: record.conversationId, model: record.model, provider: record.provider, input_tokens: record.inputTokens, output_tokens: record.outputTokens, latency_ms: record.latencyMs, status: record.status, error_message: record.errorMessage ?? null });
    if (error) throw new Error('Usage persistence failed');
  }

  private async touchConversation(userId: string, conversationId: string): Promise<void> {
    const { error } = await this.client.from('ai_conversations').update({ updated_at: new Date().toISOString() }).eq('id', conversationId).eq('user_id', userId);
    if (error) throw new Error('Conversation update failed');
  }
}

export function createRequestId(): string {
  return randomUUID();
}