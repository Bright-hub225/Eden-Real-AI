export const OPENROUTER_BASE_URL = 'https://openrouter.ai/api/v1';
export const NVIDIA_NEMOTRON_MODEL = 'nvidia/nemotron-3.5-lightning-30b-a3b';

const DEFAULT_MODELS = {
  ask: 'google/gemini-2.5-flash-lite',
  study: 'openai/gpt-5-mini',
  research: 'deepseek/deepseek-v3.2',
  compare: 'openai/gpt-5-mini',
  review: 'openai/gpt-5-mini',
} as const;

export type OpenRouterModels = {
  ask: string;
  study: string;
  research: string;
  compare: string;
  review: string;
};

export type EdenMode = keyof Pick<OpenRouterModels, 'ask' | 'study' | 'research' | 'compare'>;

export type OpenRouterOutputTokenLimits = {
  planning: number;
  review: number;
  correction: number;
  answer: Record<EdenMode, number>;
};

export const PROVIDER_CALL_LIMITS: Readonly<Record<EdenMode, number>> = {
  ask: 8,
  study: 14,
  research: 20,
  compare: 6,
};

export type GatewayConfig = {
  port: number;
  supabaseUrl: string;
  supabaseServiceRoleKey: string;
  openRouterApiKey: string;
  openRouterModels: OpenRouterModels;
  providerCallLimits: Readonly<Record<EdenMode, number>>;
  openRouterOutputTokenLimits: OpenRouterOutputTokenLimits;
  openRouterReviewTimeoutMs?: number;
  maxConcurrentRequests?: number;
  maxConcurrentRequestsPerUser?: number;
  requestsPerMinutePerUser?: number;
  edenAllowedOrigin: string;
  tavilyApiKey?: string;
  tavilyBaseUrl?: string;
};

export function isNemotronModel(model: string): boolean {
  return /^nvidia\/nemotron-/i.test(model.trim());
}

export function isValidModelIdentifier(model: string): boolean {
  return model.length <= 200 &&
    /^[A-Za-z0-9][A-Za-z0-9._-]*\/[A-Za-z0-9][A-Za-z0-9._:/-]*$/.test(model);
}

export function isValidOpenRouterModelId(model: string): boolean {
  return isValidModelIdentifier(model) && !isNemotronModel(model);
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): GatewayConfig {
  const required = (name: string): string => {
    const value = env[name]?.trim();
    if (!value) throw new Error(`Missing required environment variable: ${name}`);
    return value;
  };

  const openRouterReviewTimeoutMs = parseOptionalPositiveInteger(
    env.OPENROUTER_REVIEW_TIMEOUT_MS,
    'OPENROUTER_REVIEW_TIMEOUT_MS',
    30000,
    1000,
    120000,
  );
  const maxConcurrentRequests = parseOptionalPositiveInteger(
    env.EDEN_MAX_CONCURRENT_REQUESTS,
    'EDEN_MAX_CONCURRENT_REQUESTS',
    undefined,
    1,
    10000,
  );
  const maxConcurrentRequestsPerUser = parseOptionalPositiveInteger(
    env.EDEN_MAX_CONCURRENT_REQUESTS_PER_USER,
    'EDEN_MAX_CONCURRENT_REQUESTS_PER_USER',
    2,
    1,
    10000,
  );
  const requestsPerMinutePerUser = parseOptionalPositiveInteger(
    env.EDEN_REQUESTS_PER_MINUTE_PER_USER,
    'EDEN_REQUESTS_PER_MINUTE_PER_USER',
    20,
    1,
    10000,
  );
  const outputTokenLimit = (
    name: string,
    defaultValue: number,
  ): number => parseOptionalPositiveInteger(
    env[name],
    name,
    defaultValue,
    16,
    16384,
  )!;

  return {
    port: parsePort(required('PORT')),
    supabaseUrl: parseHttpUrl(required('SUPABASE_URL'), 'SUPABASE_URL', true),
    supabaseServiceRoleKey: required('SUPABASE_SERVICE_ROLE_KEY'),
    openRouterApiKey: required('OPENROUTER_API_KEY'),
    openRouterModels: {
      ask: readModel(env, 'OPENROUTER_MODEL_ASK', DEFAULT_MODELS.ask),
      study: readModel(env, 'OPENROUTER_MODEL_STUDY', DEFAULT_MODELS.study),
      research: readModel(env, 'OPENROUTER_MODEL_RESEARCH', DEFAULT_MODELS.research),
      compare: readModel(env, 'OPENROUTER_MODEL_COMPARE', DEFAULT_MODELS.compare),
      review: readModel(env, 'OPENROUTER_MODEL_REVIEW', DEFAULT_MODELS.review),
    },
    providerCallLimits: PROVIDER_CALL_LIMITS,
    openRouterOutputTokenLimits: {
      planning: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_PLANNING', 1200),
      review: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_REVIEW', 3000),
      correction: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_CORRECTION', 5000),
      answer: {
        ask: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_ASK', 4096),
        study: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_STUDY', 8192),
        research: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_RESEARCH', 8192),
        compare: outputTokenLimit('OPENROUTER_MAX_OUTPUT_TOKENS_COMPARE', 6144),
      },
    },
    openRouterReviewTimeoutMs,
    maxConcurrentRequests,
    maxConcurrentRequestsPerUser,
    requestsPerMinutePerUser,
    edenAllowedOrigin: parseAllowedOrigin(required('EDEN_ALLOWED_ORIGIN')),
    tavilyApiKey: env.TAVILY_API_KEY?.trim() || undefined,
    tavilyBaseUrl: parseHttpUrl(
      env.TAVILY_BASE_URL?.trim() || 'https://api.tavily.com',
      'TAVILY_BASE_URL',
    ).replace(/\/+$/, ''),
  };
}

function readModel(
  env: NodeJS.ProcessEnv,
  name: string,
  defaultValue: string,
): string {
  const model = env[name]?.trim() || defaultValue;
  if (!isValidOpenRouterModelId(model)) {
    throw new Error(`${name} must be a valid OpenRouter model ID and cannot select Nemotron`);
  }
  return model;
}

function parsePort(value: string): number {
  const port = Number(value);
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('PORT must be an integer between 1 and 65535');
  return port;
}

function parseOptionalPositiveInteger(
  value: string | undefined,
  name: string,
  defaultValue: number | undefined,
  minimum: number,
  maximum: number,
): number | undefined {
  if (!value?.trim()) return defaultValue;
  const parsed = Number(value);
  if (!Number.isInteger(parsed) || parsed < minimum || parsed > maximum) {
    throw new Error(`${name} must be an integer between ${minimum} and ${maximum}`);
  }
  return parsed;
}

function parseHttpUrl(value: string, name: string, originOnly = false): string {
  let url: URL;
  try {
    url = new URL(value);
  } catch {
    throw new Error(`${name} must be a valid HTTP(S) URL`);
  }

  if (!['http:', 'https:'].includes(url.protocol) || !url.hostname || url.username || url.password || url.search || url.hash) {
    throw new Error(`${name} must be a valid HTTP(S) URL without credentials, query, or fragment`);
  }
  if (url.protocol === 'http:' && !isLoopbackHost(url.hostname)) {
    throw new Error(`${name} must use HTTPS except for loopback development URLs`);
  }
  if (originOnly && url.pathname !== '/') {
    throw new Error(`${name} must be an origin without a path`);
  }

  return url.toString().replace(/\/+$/, '');
}

function parseAllowedOrigin(value: string): string {
  if (value === '*') throw new Error('EDEN_ALLOWED_ORIGIN must be an explicit origin');
  return parseHttpUrl(value, 'EDEN_ALLOWED_ORIGIN', true);
}

function isLoopbackHost(hostname: string): boolean {
  const host = hostname.toLowerCase();
  return host === 'localhost' || host === '127.0.0.1' || host === '[::1]';
}
