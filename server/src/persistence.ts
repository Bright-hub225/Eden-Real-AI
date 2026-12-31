import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { randomUUID } from 'node:crypto';
import type { GatewayConfig } from './config.js';
import type { EdenRequest } from './request.js';
import { parseInvestigationState, type InvestigationState } from './investigation.js';
import { measureRequestStage } from './performance_telemetry.js';
import {
  ModelConfigurationConflictError,
  type ModelConfigurationAuditRecord,
  type ModelConfigurationChange,
  type ModelConfigurationStore,
} from './model_config.js';
import type { EdenMode } from './request.js';

export type UsageRecord = {
  userId: string;
  requestId: string;
  conversationId: string | null;
  model: string;
  provider: 'openrouter';
  status: 'completed' | 'partial' | 'fallback' | 'failed' | 'cancelled' | 'timed_out' | 'interrupted';
  latencyMs: number;
  inputTokens: number | null;
  inputTokensComplete: boolean;
  outputTokens: number | null;
  outputTokensComplete: boolean;
  errorCode?: UsageErrorCode;
  failureStage?: string;
  diagnosticCode?: string;
  providerCalls?: ProviderCallUsage[];
};

export type ProviderCallUsage = {
  provider: 'openrouter';
  stage: string;
  model: string;
  status: 'completed' | 'failed' | 'timed_out';
  inputTokens: number | null;
  outputTokens: number | null;
  totalTokens?: number | null;
  costUsd?: number | null;
};

export type RequestLifecycleStatus =
  | 'in_progress'
  | 'completed'
  | 'partial'
  | 'fallback'
  | 'failed'
  | 'cancelled'
  | 'timed_out'
  | 'interrupted';

export type RequestLifecycleClaim = {
  status: RequestLifecycleStatus;
  claimed: boolean;
  conversationId?: string;
  answerStatus?: string;
  answerMessageId?: string;
  answerText?: string;
};

export type UsageErrorCode =
  | 'provider_http_4xx'
  | 'provider_http_5xx'
  | 'provider_configuration'
  | 'provider_empty_response'
  | 'provider_timeout'
  | 'provider_request_failed'
  | 'provider_call_budget_exhausted'
  | 'database_persistence_error'
  | 'request_validation_error'
  | 'access_denied'
  | 'request_failed';

export const EDEN_AI_USAGE_EVENT_TYPE = 'eden_ai_request';
const POSTGRES_INTEGER_MAX = 2_147_483_647;

export function totalTokensWhenComplete(
  inputTokens: number | null,
  outputTokens: number | null,
): number | null {
  if (!isPostgresInteger(inputTokens) || !isPostgresInteger(outputTokens)) return null;
  const total = inputTokens + outputTokens;
  return isPostgresInteger(total) ? total : null;
}

export function buildUsageEventPayload(record: UsageRecord): Record<string, unknown> {
  const inputTokens = record.inputTokensComplete && isPostgresInteger(record.inputTokens)
    ? record.inputTokens
    : null;
  const outputTokens = record.outputTokensComplete && isPostgresInteger(record.outputTokens)
    ? record.outputTokens
    : null;
  const totalTokens = totalTokensWhenComplete(inputTokens, outputTokens);
  const success = record.status === 'completed';
  const completedWithoutFailure = record.status === 'partial' ||
    record.status === 'fallback';
  const errorCode = success || completedWithoutFailure
    ? null
    : isUsageErrorCode(record.errorCode)
      ? record.errorCode
      : 'request_failed';

  return {
    user_id: record.userId,
    conversation_id: record.conversationId,
    event_type: EDEN_AI_USAGE_EVENT_TYPE,
    model_name: record.model,
    input_tokens: inputTokens,
    output_tokens: outputTokens,
    total_tokens: totalTokens,
    status: record.status,
    latency_ms: isPostgresInteger(record.latencyMs) ? record.latencyMs : null,
    success,
    error_code: errorCode,
    metadata: {
      schema_version: 1,
      request_id: record.requestId,
      provider: record.provider,
      usage_status: record.status,
      input_tokens_complete: inputTokens !== null,
      output_tokens_complete: outputTokens !== null,
      total_tokens_complete: totalTokens !== null,
      latency_scope: 'full_request',
      ...(record.failureStage && isSafeDiagnosticLabel(record.failureStage)
        ? { failure_stage: record.failureStage }
        : {}),
      ...(record.diagnosticCode && isSafeDiagnosticLabel(record.diagnosticCode)
        ? { diagnostic_code: record.diagnosticCode }
        : {}),
      ...(record.providerCalls
        ? {
            provider_calls: record.providerCalls.map((call) => ({
              provider: call.provider,
              stage: call.stage,
              model: call.model,
              status: call.status,
              input_tokens: isPostgresInteger(call.inputTokens)
                ? call.inputTokens
                : null,
              output_tokens: isPostgresInteger(call.outputTokens)
                ? call.outputTokens
                : null,
              total_tokens: isPostgresInteger(call.totalTokens ?? null)
                ? call.totalTokens ?? null
                : null,
              cost_usd: isValidCostUsd(call.costUsd) ? call.costUsd : null,
            })),
          }
        : {}),
    },
  };
}

function isValidCostUsd(value: number | null | undefined): value is number {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0;
}

export function isPostgresInteger(value: number | null): value is number {
  return value !== null &&
    Number.isSafeInteger(value) &&
    value >= 0 &&
    value <= POSTGRES_INTEGER_MAX;
}

function isUsageErrorCode(value: UsageErrorCode | undefined): value is UsageErrorCode {
  return value !== undefined && new Set<UsageErrorCode>([
    'provider_http_4xx',
    'provider_http_5xx',
    'provider_configuration',
    'provider_empty_response',
    'provider_timeout',
    'provider_request_failed',
    'database_persistence_error',
    'request_validation_error',
    'access_denied',
    'request_failed',
  ]).has(value);
}

function isSafeDiagnosticLabel(value: string): boolean {
  return /^[A-Za-z0-9_]{1,32}$/.test(value);
}

export type PersistedCitation = {
  citationType: 'scripture' | 'external_research' | 'context_evidence';
  sourceType: string;
  source: string | null;
  reference: string;
  metadata: Record<string, unknown>;
};

export type ResearchEvent = { type: string; data: Record<string, unknown> };
export type InvestigationItem = {
  type: 'action' | 'evidence' | 'finding' | 'question' | 'stage' | 'interpretation' | 'contradiction' | 'synthesis';
  key: string;
  payload: Record<string, unknown>;
};
export type InvestigationJob = {
  id: string;
  userId: string;
  sessionId: string;
  payload: Record<string, unknown>;
  attemptCount: number;
  maxAttempts: number;
};
export type StoredInvestigation = {
  state: InvestigationState;
  revision: number;
};

export class SupabasePersistenceError extends Error {
  readonly operation: 'select' | 'insert' | 'update' | 'delete' | 'rpc';
  readonly table: string;
  readonly routine?: string;
  readonly code?: string;
  readonly status?: number;
  readonly errorMessage?: string;
  readonly details?: string;
  readonly hint?: string;

  constructor(
    message: string,
    details: {
      operation: 'select' | 'insert' | 'update' | 'delete' | 'rpc';
      table: string;
      routine?: string;
      code?: string;
      status?: number;
      errorMessage?: string;
      details?: string;
      hint?: string;
    },
  ) {
    super(message);
    this.name = 'SupabasePersistenceError';
    this.operation = details.operation;
    this.table = details.table;
    this.routine = details.routine;
    this.code = details.code;
    this.status = details.status;
    this.errorMessage = details.errorMessage ?? message;
    this.details = details.details;
    this.hint = details.hint;
  }
}

export class AccessDeniedError extends Error {
  readonly persistenceError?: SupabasePersistenceError;

  constructor(persistenceError?: SupabasePersistenceError) {
    super('Conversation access denied');
    this.name = 'AccessDeniedError';
    this.persistenceError = persistenceError;
  }
}

export interface GatewayPersistence {
  resolveConversation(userId: string, request: EdenRequest): Promise<string | null>;
  deleteConversationIfEmpty?(userId: string, conversationId: string): Promise<void>;
  claimRequestLifecycle?(
    userId: string,
    requestId: string,
    mode: EdenMode,
  ): Promise<RequestLifecycleClaim>;
  bindRequestLifecycleConversation?(
    userId: string,
    requestId: string,
    conversationId: string,
  ): Promise<void>;
  markRequestLifecycleProviderStarted?(
    userId: string,
    requestId: string,
  ): Promise<void>;
  completeRequestLifecycle?(
    userId: string,
    requestId: string,
    status: RequestLifecycleStatus,
    answerStatus: string,
    answerMessageId: string | null,
    answerText: string | null,
  ): Promise<void>;
  saveMessage(userId: string, conversationId: string, role: 'user' | 'assistant', content: string, metadata?: Record<string, unknown>): Promise<string>;
  replaceMessageTurn(userId: string, conversationId: string, userSequenceNumber: number, question: string, answer: string, mode: string, model: string): Promise<void>;
  saveCitation(userId: string, messageId: string, citation: PersistedCitation): Promise<void>;
  startResearch(userId: string, request: EdenRequest, conversationId?: string | null): Promise<string | null>;
  recordResearchEvent(userId: string, sessionId: string | null, event: ResearchEvent): Promise<void>;
  finalizeResearch(
    userId: string,
    sessionId: string | null,
    state: InvestigationState,
    items: InvestigationItem[],
    expectedRevision: number,
  ): Promise<number>;
  loadInvestigation(userId: string, sessionId: string | null): Promise<StoredInvestigation | null>;
  saveInvestigation(
    userId: string,
    sessionId: string | null,
    state: InvestigationState,
    items: InvestigationItem[],
    expectedRevision: number,
  ): Promise<number>;
  enqueueInvestigationJob?: (
    userId: string,
    sessionId: string,
    payload: Record<string, unknown>,
  ) => Promise<string>;
  claimInvestigationJob?: (
    workerId: string,
    leaseSeconds: number,
  ) => Promise<InvestigationJob | null>;
  heartbeatInvestigationJob?: (
    jobId: string,
    workerId: string,
    leaseSeconds: number,
  ) => Promise<boolean>;
  completeInvestigationJob?: (
    jobId: string,
    workerId: string,
  ) => Promise<boolean>;
  failInvestigationJob?: (
    jobId: string,
    workerId: string,
    retryAt: string | null,
    error: string,
  ) => Promise<boolean>;
  recordUsage(record: UsageRecord): Promise<void>;
}

export class InvestigationRevisionConflictError extends Error {
  readonly persistenceError?: SupabasePersistenceError;

  constructor(persistenceError?: SupabasePersistenceError) {
    super('Investigation checkpoint changed during continuation');
    this.name = 'InvestigationRevisionConflictError';
    this.persistenceError = persistenceError;
  }
}

export class SupabasePersistence implements GatewayPersistence, ModelConfigurationStore {
  private readonly client: SupabaseClient;

  constructor(config: Pick<GatewayConfig, 'supabaseUrl' | 'supabaseServiceRoleKey'>) {
    this.client = createClient(config.supabaseUrl, config.supabaseServiceRoleKey, { auth: { autoRefreshToken: false, persistSession: false } });
  }

  async listModelConfigurations(): Promise<unknown[]> {
    const { data, error } = await this.client
      .from('eden_ai_model_config')
      .select('mode, model, enabled, version, updated_at');
    if (error) {
      throw wrapSupabaseError(
        error,
        'select',
        'eden_ai_model_config',
        'Model configuration lookup failed',
      );
    }
    return data ?? [];
  }

  async getLatestModelConfigurationAudit(mode: EdenMode): Promise<unknown | null> {
    const { data, error } = await this.client
      .from('eden_ai_model_config_audit')
      .select('new_config')
      .eq('mode', mode)
      .order('version', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (error) {
      throw wrapSupabaseError(
        error,
        'select',
        'eden_ai_model_config_audit',
        'Last-known-good model configuration lookup failed',
      );
    }
    return data ?? null;
  }

  async getModelConfigurationHistory(
    mode: EdenMode,
  ): Promise<ModelConfigurationAuditRecord[]> {
    const { data, error } = await this.client
      .from('eden_ai_model_config_audit')
      .select('mode, version, action, actor_id, changed_at, old_config, new_config')
      .eq('mode', mode)
      .order('version', { ascending: false })
      .limit(100);
    if (error) {
      throw wrapSupabaseError(
        error,
        'select',
        'eden_ai_model_config_audit',
        'Model configuration history lookup failed',
      );
    }
    if (!Array.isArray(data)) {
      throw new SupabasePersistenceError(
        'Model configuration history returned an invalid result',
        { operation: 'select', table: 'eden_ai_model_config_audit' },
      );
    }
    return data.map((row) => {
      if (
        row.mode !== mode ||
        !Number.isInteger(row.version) ||
        !['update', 'disable', 'rollback'].includes(row.action) ||
        typeof row.actor_id !== 'string' ||
        typeof row.changed_at !== 'string' ||
        !isRecord(row.new_config)
      ) {
        throw new SupabasePersistenceError(
          'Model configuration history contains an invalid record',
          { operation: 'select', table: 'eden_ai_model_config_audit' },
        );
      }
      return {
        mode,
        version: row.version as number,
        action: row.action as ModelConfigurationAuditRecord['action'],
        actorId: row.actor_id,
        changedAt: row.changed_at,
        oldConfig: row.old_config,
        newConfig: row.new_config,
      };
    });
  }

  async isAdministrator(userId: string): Promise<boolean> {
    const { data, error } = await this.client
      .from('profiles')
      .select('role')
      .eq('id', userId)
      .maybeSingle();
    if (error) {
      throw wrapSupabaseError(error, 'select', 'profiles', 'Administrator lookup failed');
    }
    return data?.role === 'admin';
  }

  async applyModelConfiguration(
    mode: EdenMode,
    expectedVersion: number,
    change: ModelConfigurationChange,
    actorId: string,
    action: 'update' | 'disable' | 'rollback',
  ): Promise<unknown> {
    const { data, error } = await this.client.rpc('apply_eden_ai_model_config', {
      p_mode: mode,
      p_expected_version: expectedVersion,
      p_model: change.model,
      p_enabled: change.enabled,
      p_actor_id: actorId,
      p_action: action,
    });
    if (error) {
      if (error.message?.includes('eden_ai_model_config_version_conflict')) {
        throw new ModelConfigurationConflictError();
      }
      throw wrapSupabaseError(
        error,
        'rpc',
        'eden_ai_model_config',
        'Model configuration update failed',
        'apply_eden_ai_model_config',
      );
    }
    const row = Array.isArray(data) ? data[0] : data;
    if (!isRecord(row)) {
      throw new SupabasePersistenceError(
        'Model configuration update returned an invalid result',
        { operation: 'rpc', table: 'eden_ai_model_config', routine: 'apply_eden_ai_model_config' },
      );
    }
    return row;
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

  async deleteConversationIfEmpty(
    userId: string,
    conversationId: string,
  ): Promise<void> {
    const { count, error: countError } = await this.client
      .from('ai_messages')
      .select('id', { count: 'exact', head: true })
      .eq('conversation_id', conversationId)
      .eq('user_id', userId);
    if (countError) {
      throw wrapSupabaseError(
        countError,
        'select',
        'ai_messages',
        'Conversation cleanup lookup failed',
      );
    }
    if ((count ?? 0) > 0) return;
    const { error } = await this.client
      .from('ai_conversations')
      .delete()
      .eq('id', conversationId)
      .eq('user_id', userId);
    if (error) {
      throw wrapSupabaseError(
        error,
        'delete',
        'ai_conversations',
        'Empty conversation cleanup failed',
      );
    }
  }

  async claimRequestLifecycle(
    userId: string,
    requestId: string,
    mode: EdenMode,
  ): Promise<RequestLifecycleClaim> {
    const { data, error } = await this.client.rpc('claim_eden_ai_request', {
      p_user_id: userId,
      p_conversation_id: null,
      p_request_id: requestId,
      p_mode: mode,
    });
    if (error) {
      throw wrapSupabaseError(
        error,
        'rpc',
        'eden_ai_request_lifecycle',
        'Request lifecycle claim failed',
      );
    }
    if (!isRecord(data)) {
      throw new SupabasePersistenceError(
        'Request lifecycle claim returned an invalid result',
        { operation: 'rpc', table: 'eden_ai_request_lifecycle' },
      );
    }
    const status = data.status;
    if (typeof status !== 'string' ||
        !['in_progress', 'completed', 'partial', 'fallback', 'failed', 'cancelled', 'timed_out', 'interrupted'].includes(status)) {
      throw new SupabasePersistenceError(
        'Request lifecycle claim returned an invalid state',
        { operation: 'rpc', table: 'eden_ai_request_lifecycle' },
      );
    }
    return {
      status: status as RequestLifecycleStatus,
      claimed: data.claimed === true,
      ...(typeof data.conversation_id === 'string'
        ? { conversationId: data.conversation_id }
        : {}),
      ...(typeof data.answer_status === 'string'
        ? { answerStatus: data.answer_status }
        : {}),
      ...(typeof data.answer_message_id === 'string'
        ? { answerMessageId: data.answer_message_id }
        : {}),
      ...(typeof data.answer_text === 'string'
        ? { answerText: data.answer_text }
        : {}),
    };
  }

  async bindRequestLifecycleConversation(
    userId: string,
    requestId: string,
    conversationId: string,
  ): Promise<void> {
    const { error } = await this.client.rpc('bind_eden_ai_request_conversation', {
      p_user_id: userId,
      p_request_id: requestId,
      p_conversation_id: conversationId,
    });
    if (error) {
      throw wrapSupabaseError(
        error,
        'rpc',
        'eden_ai_request_lifecycle',
        'Request lifecycle conversation binding failed',
      );
    }
  }

  async markRequestLifecycleProviderStarted(
    userId: string,
    requestId: string,
  ): Promise<void> {
    const { error } = await this.client.rpc(
      'mark_eden_ai_request_provider_started',
      {
        p_user_id: userId,
        p_request_id: requestId,
      },
    );
    if (error) {
      throw wrapSupabaseError(
        error,
        'rpc',
        'eden_ai_request_lifecycle',
        'Request lifecycle provider-start update failed',
      );
    }
  }

  async completeRequestLifecycle(
    userId: string,
    requestId: string,
    status: RequestLifecycleStatus,
    answerStatus: string,
    answerMessageId: string | null,
    answerText: string | null,
  ): Promise<void> {
    const { error } = await this.client.rpc('complete_eden_ai_request', {
      p_user_id: userId,
      p_request_id: requestId,
      p_status: status,
      p_answer_status: answerStatus,
      p_answer_message_id: answerMessageId,
      p_answer_text: answerText,
    });
    if (error) {
      throw wrapSupabaseError(
        error,
        'rpc',
        'eden_ai_request_lifecycle',
        'Request lifecycle update failed',
      );
    }
  }

  async saveMessage(userId: string, conversationId: string, role: 'user' | 'assistant', content: string, metadata: Record<string, unknown> = {}): Promise<string> {
    const sequenceNumber = await measureRequestStage(
      'persistence.sequence_lookup',
      () => this.getNextSequenceNumber(conversationId, userId),
    );
    const { data, error } = await measureRequestStage(
      'persistence.message_insert',
      async () => await this.client.from('ai_messages').insert({
        user_id: userId,
        conversation_id: conversationId,
        role,
        content,
        sequence_number: sequenceNumber,
        metadata,
      }).select('id').single(),
    );
    if (error) {
      const requestId = metadata.requestId;
      if (error.code === '23505' &&
          role === 'user' &&
          typeof requestId === 'string' &&
          requestId.length > 0) {
        const { data: existing, error: lookupError } = await this.client
          .from('ai_messages')
          .select('id')
          .eq('conversation_id', conversationId)
          .eq('user_id', userId)
          .eq('role', 'user')
          .contains('metadata', { requestId })
          .maybeSingle();
        if (!lookupError && existing && typeof existing.id === 'string') {
          return existing.id;
        }
      }
      throw wrapSupabaseError(error, 'insert', 'ai_messages', 'Message persistence failed');
    }
    if (!data) throw new SupabasePersistenceError('Message persistence failed', { operation: 'insert', table: 'ai_messages', errorMessage: 'No message data returned' });
    await measureRequestStage(
      'persistence.conversation_touch',
      () => this.touchConversation(userId, conversationId),
    );
    return data.id as string;
  }

  async replaceMessageTurn(
    userId: string,
    conversationId: string,
    userSequenceNumber: number,
    question: string,
    answer: string,
    mode: string,
    model: string,
  ): Promise<void> {
    const { error } = await this.client.rpc('replace_eden_ai_message_turn', {
      p_user_id: userId,
      p_conversation_id: conversationId,
      p_user_sequence_number: userSequenceNumber,
      p_question: question,
      p_answer: answer,
      p_mode: mode,
      p_model: model,
    });
    if (error) {
      throw wrapSupabaseError(
        error,
        'update',
        'ai_messages',
        'Edited message persistence failed',
      );
    }
  }

  async saveCitation(userId: string, messageId: string, citation: PersistedCitation): Promise<void> {
    const { data: message, error: messageError } = await measureRequestStage(
      'persistence.citation_ownership_lookup',
      async () => await this.client.from('ai_messages')
        .select('id, conversation_id, user_id')
        .eq('id', messageId)
        .eq('user_id', userId)
        .maybeSingle(),
    );
    if (messageError) throw wrapSupabaseError(messageError, 'select', 'ai_messages', 'Citation message ownership check failed');
    if (!message) throw new AccessDeniedError();
    if (typeof message.conversation_id !== 'string' || message.conversation_id.length === 0) {
      throw new SupabasePersistenceError(
        'Citation message has no conversation ID',
        { operation: 'select', table: 'ai_messages' },
      );
    }

    const payload = {
      message_id: messageId,
      conversation_id: message.conversation_id,
      user_id: userId,
      citation_type: citation.citationType,
      reference: citation.reference,
      source: citation.source,
      source_type: citation.sourceType,
      start_offset: null,
      end_offset: null,
      metadata: citation.metadata,
    };

    const { error } = await measureRequestStage(
      'persistence.citation_insert',
      async () => await this.client.from('ai_citations').insert(payload),
    );
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_citations', 'Citation persistence failed');
  }

  async startResearch(
    userId: string,
    request: EdenRequest,
    conversationId: string | null = request.conversationId ?? null,
  ): Promise<string | null> {
    if (request.incognito) return null;
    if (conversationId) {
      const { data: conversation, error: conversationError } = await this.client
        .from('ai_conversations')
        .select('id')
        .eq('id', conversationId)
        .eq('user_id', userId)
        .maybeSingle();
      if (conversationError) {
        throw wrapSupabaseError(
          conversationError,
          'select',
          'ai_conversations',
          'Research conversation ownership lookup failed',
        );
      }
      if (!conversation) throw new AccessDeniedError();
    }

    if (request.resumeInvestigationId) {
      const { data, error } = await this.client
        .from('research_sessions')
        .select('id, conversation_id')
        .eq('id', request.resumeInvestigationId)
        .eq('user_id', userId)
        .maybeSingle();
      if (error) {
        throw wrapSupabaseError(
          error,
          'select',
          'research_sessions',
          'Investigation ownership lookup failed',
        );
      }
      if (!data || data.conversation_id !== conversationId) {
        throw new AccessDeniedError();
      }
      return data.id as string;
    }
    const { data, error } = await this.client
      .from('research_sessions')
      .insert({
        user_id: userId,
        ...(conversationId ? { conversation_id: conversationId } : {}),
        title: request.question.slice(0, 80),
        description: `Eden AI ${request.mode} investigation`,
        status: 'active',
        completed_at: null,
      })
      .select('id')
      .single();
    if (error) throw wrapSupabaseError(error, 'insert', 'research_sessions', 'Research session creation failed');
    if (!data) throw new SupabasePersistenceError('Research session creation failed', { operation: 'insert', table: 'research_sessions', errorMessage: 'No research session data returned' });
    return data.id as string;
  }

  async recordResearchEvent(userId: string, sessionId: string | null, event: ResearchEvent): Promise<void> {
    if (!sessionId) return;
    const { data: session, error: sessionError } = await this.client.from('research_sessions').select('id').eq('id', sessionId).eq('user_id', userId).maybeSingle();
    if (sessionError) throw wrapSupabaseError(sessionError, 'select', 'research_sessions', 'Research session ownership check failed');
    if (!session) throw new AccessDeniedError();

    const { error } = await this.client.from('research_events').insert({
      session_id: sessionId,
      user_id: userId,
      event_type: event.type,
      event_data: event.data,
    });
    if (error) throw wrapSupabaseError(error, 'insert', 'research_events', 'Research event persistence failed');
  }

  async finalizeResearch(
    userId: string,
    sessionId: string | null,
    state: InvestigationState,
    items: InvestigationItem[],
    expectedRevision: number,
  ): Promise<number> {
    if (
      !sessionId ||
      state.id !== sessionId ||
      state.status !== 'completed' ||
      !Number.isSafeInteger(expectedRevision) ||
      expectedRevision < 0 ||
      !Number.isSafeInteger(expectedRevision + 1)
    ) {
      throw new SupabasePersistenceError('Research finalization request is invalid', {
        operation: 'update',
        table: 'research_sessions',
        errorMessage: 'Research finalization request is invalid',
      });
    }

    const { data, error } = await this.client.rpc('finalize_eden_ai_research', {
      p_user_id: userId,
      p_session_id: sessionId,
      p_expected_revision: expectedRevision,
      p_state: state,
      p_items: items,
    });
    if (error?.code === '40001') {
      throw new InvestigationRevisionConflictError(
        wrapSupabaseError(error, 'rpc', 'research_sessions', 'Research finalization failed', 'finalize_eden_ai_research'),
      );
    }
    if (error?.code === '42501') {
      throw new AccessDeniedError(
        wrapSupabaseError(error, 'rpc', 'research_sessions', 'Research finalization failed', 'finalize_eden_ai_research'),
      );
    }
    if (error) throw wrapSupabaseError(error, 'rpc', 'research_sessions', 'Research finalization failed', 'finalize_eden_ai_research');
    if (
      typeof data !== 'number' ||
      !Number.isSafeInteger(data) ||
      data !== expectedRevision + 1
    ) {
      throw new SupabasePersistenceError('Research finalization returned an invalid revision', {
        operation: 'update',
        table: 'research_sessions',
        errorMessage: 'Research finalization returned an invalid revision',
      });
    }
    return data;
  }

  async loadInvestigation(
    userId: string,
    sessionId: string | null,
  ): Promise<StoredInvestigation | null> {
    if (!sessionId) return null;
    const { data, error } = await this.client
      .from('research_sessions')
      .select('investigation_state, investigation_revision')
      .eq('id', sessionId)
      .eq('user_id', userId)
      .maybeSingle();
    if (error) throw wrapSupabaseError(error, 'select', 'research_sessions', 'Investigation checkpoint lookup failed');
    if (!data) throw new AccessDeniedError();
    const rawState = data.investigation_state;
    const revision = data.investigation_revision;
    if (
      rawState &&
      typeof rawState === 'object' &&
      !Array.isArray(rawState) &&
      Object.keys(rawState).length === 0 &&
      revision === 0
    ) {
      return null;
    }
    const state = parseInvestigationState(rawState);
    if (
      !state ||
      !Number.isSafeInteger(revision) ||
      revision < 0
    ) {
      throw new SupabasePersistenceError(
        'Stored investigation checkpoint is invalid',
        { operation: 'select', table: 'research_sessions' },
      );
    }
    return {
      state,
      revision: revision as number,
    };
  }

  async enqueueInvestigationJob(
    userId: string,
    sessionId: string,
    payload: Record<string, unknown>,
  ): Promise<string> {
    const { data, error } = await this.client.rpc('enqueue_eden_ai_investigation_job', {
      p_user_id: userId,
      p_session_id: sessionId,
      p_payload: payload,
    });
    if (error?.code === '42501') throw new AccessDeniedError();
    if (error) throw wrapSupabaseError(error, 'rpc', 'research_investigation_jobs', 'Investigation job enqueue failed', 'enqueue_eden_ai_investigation_job');
    if (typeof data !== 'string') throw new SupabasePersistenceError('Investigation job enqueue returned an invalid job ID', {
      operation: 'rpc',
      table: 'research_investigation_jobs',
    });
    return data;
  }

  async claimInvestigationJob(
    workerId: string,
    leaseSeconds: number,
  ): Promise<InvestigationJob | null> {
    const { data, error } = await this.client.rpc('claim_eden_ai_investigation_job', {
      p_worker_id: workerId,
      p_lease_seconds: leaseSeconds,
    });
    if (error) throw wrapSupabaseError(error, 'rpc', 'research_investigation_jobs', 'Investigation job claim failed', 'claim_eden_ai_investigation_job');

    const invalidClaimResult = (message: string) =>
      new SupabasePersistenceError(message, {
        operation: 'rpc',
        table: 'research_investigation_jobs',
        routine: 'claim_eden_ai_investigation_job',
      });

    if (!Array.isArray(data)) {
      throw invalidClaimResult('Investigation job claim returned an invalid result');
    }
    if (data.length === 0) return null;
    if (data.length !== 1) {
      throw invalidClaimResult('Investigation job claim returned multiple jobs');
    }

    const record = data[0];
    if (!isRecord(record)) {
      throw invalidClaimResult('Investigation job claim returned an invalid job row');
    }
    const {
      id,
      user_id: userId,
      session_id: sessionId,
      payload,
      attempt_count: attemptCount,
      max_attempts: maxAttempts,
    } = record;
    if (!isUuid(id) ||
        !isUuid(userId) ||
        !isUuid(sessionId) ||
        !isRecord(payload) ||
        typeof attemptCount !== 'number' ||
        !isPostgresInteger(attemptCount) ||
        typeof maxAttempts !== 'number' ||
        !isPostgresInteger(maxAttempts) ||
        maxAttempts < 1 ||
        maxAttempts > 20 ||
        attemptCount < 1 ||
        attemptCount > maxAttempts) {
      throw invalidClaimResult('Investigation job claim returned an invalid job row');
    }
    return {
      id,
      userId,
      sessionId,
      payload,
      attemptCount,
      maxAttempts,
    };
  }

  async heartbeatInvestigationJob(
    jobId: string,
    workerId: string,
    leaseSeconds: number,
  ): Promise<boolean> {
    const { data, error } = await this.client.rpc('heartbeat_eden_ai_investigation_job', {
      p_job_id: jobId,
      p_worker_id: workerId,
      p_lease_seconds: leaseSeconds,
    });
    if (error) throw wrapSupabaseError(error, 'rpc', 'research_investigation_jobs', 'Investigation job heartbeat failed');
    return data === true;
  }

  async completeInvestigationJob(jobId: string, workerId: string): Promise<boolean> {
    const { data, error } = await this.client.rpc('complete_eden_ai_investigation_job', {
      p_job_id: jobId,
      p_worker_id: workerId,
    });
    if (error) throw wrapSupabaseError(error, 'rpc', 'research_investigation_jobs', 'Investigation job completion failed');
    return data === true;
  }

  async failInvestigationJob(
    jobId: string,
    workerId: string,
    retryAt: string | null,
    errorMessage: string,
  ): Promise<boolean> {
    const { data, error } = await this.client.rpc('fail_eden_ai_investigation_job', {
      p_job_id: jobId,
      p_worker_id: workerId,
      p_retry_at: retryAt,
      p_error: errorMessage,
    });
    if (error) throw wrapSupabaseError(error, 'rpc', 'research_investigation_jobs', 'Investigation job failure update failed');
    return data === true;
  }

  async saveInvestigation(
    userId: string,
    sessionId: string | null,
    state: InvestigationState,
    items: InvestigationItem[],
    expectedRevision: number,
  ): Promise<number> {
    if (!sessionId) {
      throw new SupabasePersistenceError(
        'Cannot persist an investigation without a research session',
        { operation: 'update', table: 'research_sessions' },
      );
    }
    const { data, error } = await this.client.rpc(
      'save_eden_ai_investigation_checkpoint',
      {
        p_user_id: userId,
        p_session_id: sessionId,
        p_expected_revision: expectedRevision,
        p_state: state,
        p_items: items.map((item) => ({
          type: item.type,
          key: item.key,
          payload: item.payload,
        })),
      },
    );
    if (error?.code === '40001') {
      throw new InvestigationRevisionConflictError(
        wrapSupabaseError(error, 'rpc', 'research_sessions', 'Investigation checkpoint save failed', 'save_eden_ai_investigation_checkpoint'),
      );
    }
    if (error?.code === '42501') {
      throw new AccessDeniedError(
        wrapSupabaseError(error, 'rpc', 'research_sessions', 'Investigation checkpoint save failed', 'save_eden_ai_investigation_checkpoint'),
      );
    }
    if (error) {
      throw wrapSupabaseError(
        error,
        'rpc',
        'research_sessions',
        'Investigation checkpoint save failed',
        'save_eden_ai_investigation_checkpoint',
      );
    }
    if (
      typeof data !== 'number' ||
      !Number.isSafeInteger(data) ||
      data !== expectedRevision + 1
    ) {
      throw new SupabasePersistenceError(
        'Investigation checkpoint save returned an invalid revision',
        { operation: 'update', table: 'research_sessions' },
      );
    }
    return data;
  }

  async recordUsage(record: UsageRecord): Promise<void> {
    const { error } = await this.client
      .from('ai_usage_events')
      .insert(buildUsageEventPayload(record));
    if (error) throw wrapSupabaseError(error, 'insert', 'ai_usage_events', 'Usage persistence failed');
  }

  private async touchConversation(userId: string, conversationId: string): Promise<void> {
    const { error } = await this.client.from('ai_conversations').update({ updated_at: new Date().toISOString() }).eq('id', conversationId).eq('user_id', userId);
    if (error) throw wrapSupabaseError(error, 'update', 'ai_conversations', 'Conversation update failed');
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

    if (!Array.isArray(data) || data.length > 1) {
      throw new SupabasePersistenceError(
        'Message sequence lookup returned an invalid result',
        { operation: 'select', table: 'ai_messages' },
      );
    }

    const highestSequence = data.length === 0 ? 0 : data[0]?.sequence_number;
    if (typeof highestSequence !== 'number' || !isPostgresInteger(highestSequence)) {
      throw new SupabasePersistenceError(
        'Message sequence lookup returned an invalid sequence number',
        { operation: 'select', table: 'ai_messages' },
      );
    }
    if (highestSequence === POSTGRES_INTEGER_MAX) {
      throw new SupabasePersistenceError(
        'Conversation has reached the supported message sequence limit',
        { operation: 'insert', table: 'ai_messages' },
      );
    }

    return highestSequence + 1;
  }
}

function wrapSupabaseError(error: { message?: string; code?: string; status?: number; details?: string | null; hint?: string | null }, operation: 'select' | 'insert' | 'update' | 'delete' | 'rpc', table: string, fallbackMessage: string, routine?: string): SupabasePersistenceError {
  const message = typeof error?.message === 'string' && error.message.trim().length > 0 ? error.message : fallbackMessage;
  return new SupabasePersistenceError(message, {
    operation,
    table,
    routine,
    code: typeof error?.code === 'string' ? error.code : undefined,
    status: typeof error?.status === 'number' ? error.status : undefined,
    errorMessage: message,
    details: typeof error?.details === 'string' ? error.details : undefined,
    hint: typeof error?.hint === 'string' ? error.hint : undefined,
  });
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function isUuid(value: unknown): value is string {
  return typeof value === 'string' &&
    /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(value);
}

export function createRequestId(): string {
  return randomUUID();
}