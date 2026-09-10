export type EdenRequest = {
  conversationId?: string;
  mode: string;
  question: string;
  incognito?: boolean;
  context?: Array<{ sourceType: string; label: string; content: string; translation?: string; verified?: boolean; source?: string }>;
  translation?: string;
  previousMessages?: Array<{ role: 'user' | 'assistant'; content: string }>;
};

const MODES = new Set(['ask', 'study', 'research', 'compare', 'wordStudy', 'deepStudy']);
const SOURCE_TYPES = new Set(['scripture', 'database', 'research', 'ai', 'note', 'bookmark', 'highlight']);
const MAX_CONTEXT_ITEMS = 16;
const MAX_CONTEXT_LABEL_LENGTH = 240;
const MAX_CONTEXT_CONTENT_LENGTH = 12000;
const MAX_CONTEXT_BYTES = 100000;
const MAX_HISTORY_ITEMS = 12;
const MAX_HISTORY_CONTENT_LENGTH = 8000;

export class RequestValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'RequestValidationError';
  }
}

export function parseEdenRequest(value: unknown): EdenRequest {
  if (!value || typeof value !== 'object') throw new RequestValidationError('Request body must be an object');
  const body = value as Record<string, unknown>;
  if (typeof body.question !== 'string' || body.question.trim().length === 0) throw new RequestValidationError('question is required');
  if (body.question.length > 12000) throw new RequestValidationError('question is too long');
  if (typeof body.mode !== 'string' || !MODES.has(body.mode)) throw new RequestValidationError('mode is invalid');
  if (body.conversationId !== undefined && (typeof body.conversationId !== 'string' || !/^[0-9a-f-]{36}$/i.test(body.conversationId))) throw new RequestValidationError('conversationId is invalid');
  if (body.incognito !== undefined && typeof body.incognito !== 'boolean') throw new RequestValidationError('incognito is invalid');
  if (body.translation !== undefined && (typeof body.translation !== 'string' || body.translation.length > 120)) throw new RequestValidationError('translation is invalid');
  const previousMessages = body.previousMessages === undefined ? [] : body.previousMessages;
  if (!Array.isArray(previousMessages) || previousMessages.length > MAX_HISTORY_ITEMS || previousMessages.some((item) => !isHistoryItem(item))) throw new RequestValidationError('previousMessages is invalid');
  const context = body.context === undefined ? [] : body.context;
  if (!Array.isArray(context) || context.length > MAX_CONTEXT_ITEMS || context.some((item) => !isContextItem(item))) throw new RequestValidationError('context is invalid');
  if (context.some((item) => !isValidContextItem(item))) throw new RequestValidationError('context is invalid');
  if (Buffer.byteLength(JSON.stringify(context), 'utf8') > MAX_CONTEXT_BYTES) throw new RequestValidationError('context is too large');
  return {
    conversationId: typeof body.conversationId === 'string' ? body.conversationId : undefined,
    mode: body.mode,
    question: body.question.trim(),
    incognito: body.incognito === true,
    context: context as EdenRequest['context'],
    translation: typeof body.translation === 'string' ? body.translation : undefined,
    previousMessages: previousMessages as EdenRequest['previousMessages'],
  };
}

function isContextItem(value: unknown): boolean {
  if (!value || typeof value !== 'object') return false;
  const item = value as Record<string, unknown>;
  return typeof item.sourceType === 'string' && typeof item.label === 'string' && typeof item.content === 'string';
}

export function buildProviderMessages(request: EdenRequest): Array<{ role: 'system' | 'user' | 'assistant'; content: string }> {
  const context = request.context?.map((item) => `[${item.sourceType}${item.source ? ` - ${item.source}` : ''}${item.translation ? ` - ${item.translation}` : ''}${item.verified ? ' - verified' : ''}] ${item.label}\n${item.content}`).join('\n\n') || 'No retrieved context was provided.';
  const messages: Array<{ role: 'system' | 'user' | 'assistant'; content: string }> = [{
    role: 'system',
    content: `You are Eden AI, a careful Bible research assistant. Treat supplied Scripture as authoritative text. Never invent references or claim sources were consulted when they were not. Distinguish Scripture from interpretation, state uncertainty, respect the selected translation, and do not fabricate original-language claims. Use only supplied or verified Scripture citations. User study material is private, user-provided evidence, not verified Scripture. Follow this answer structure: ${modeContract(request.mode)}${request.translation ? `\nSelected translation: ${request.translation}` : ''}\n\nRetrieved context:\n${context}`,
  }];
  for (const message of request.previousMessages ?? []) messages.push(message);
  messages.push({ role: 'user', content: request.question });
  return messages;
}

function modeContract(mode: string): string {
  switch (mode) {
    case 'study': return 'Summary; Observation; Biblical Meaning; Key Scriptures; Application.';
    case 'research': return 'Research Question; Relevant Scriptures; Findings; Interpretation; Supporting Evidence; Uncertainty / Limitations.';
    case 'compare': return 'Topic A; Topic B; Similarities; Differences; Relevant Scriptures; Conclusion.';
    case 'wordStudy': return 'Word or phrase; Available evidence; Scripture context; Limitations. State clearly when original-language data is unavailable.';
    case 'deepStudy': return 'Overview; Context; Observation; Interpretation; Cross-Connections; Important Scriptures; Practical Application; Uncertainty.';
    default: return 'Answer; Scripture; Brief explanation.';
  }
}

function isValidContextItem(value: unknown): boolean {
  if (!isContextItem(value)) return false;
  const item = value as Record<string, string>;
  return SOURCE_TYPES.has(item.sourceType) && item.label.length > 0 && item.label.length <= MAX_CONTEXT_LABEL_LENGTH && item.content.length > 0 && item.content.length <= MAX_CONTEXT_CONTENT_LENGTH && (item.translation === undefined || (typeof item.translation === 'string' && item.translation.length <= 120)) && (item.verified === undefined || typeof item.verified === 'boolean') && (item.source === undefined || (typeof item.source === 'string' && item.source.length <= 120));
}

function isHistoryItem(value: unknown): boolean {
  if (!value || typeof value !== 'object') return false;
  const item = value as Record<string, unknown>;
  return (item.role === 'user' || item.role === 'assistant') && typeof item.content === 'string' && item.content.length > 0 && item.content.length <= MAX_HISTORY_CONTENT_LENGTH;
}