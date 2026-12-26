export type GatewayConfig = {
  port: number;
  supabaseUrl: string;
  supabaseServiceRoleKey: string;
  openAiApiKey: string;
  openAiModel: string;
  openAiBaseUrl: string;
  openAiReviewModel?: string;
  openAiReviewTimeoutMs?: number;
  maxConcurrentRequests?: number;
  maxConcurrentRequestsPerUser?: number;
  requestsPerMinutePerUser?: number;
  edenAllowedOrigin: string;
  tavilyApiKey?: string;
  tavilyBaseUrl?: string;
};

export const NVIDIA_NEMOTRON_MODEL = 'nvidia/nemotron-3-ultra-550b-a55b';

export function loadConfig(env: NodeJS.ProcessEnv = process.env): GatewayConfig {
  const required = (name: string): string => {
    const value = env[name]?.trim();
    if (!value) throw new Error(`Missing required environment variable: ${name}`);
    return value;
  };

  const openAiBaseUrl = parseHttpUrl(required('OPENAI_BASE_URL'), 'OPENAI_BASE_URL').replace(/\/+$/, '');
  const openAiModel = resolveProviderModel(openAiBaseUrl, required('OPENAI_MODEL'));
  const configuredReviewModel = env.OPENAI_REVIEW_MODEL?.trim();
  const openAiReviewTimeoutMs = parseOptionalPositiveInteger(
    env.OPENAI_REVIEW_TIMEOUT_MS,
    'OPENAI_REVIEW_TIMEOUT_MS',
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

  return {
    port: parsePort(required('PORT')),
    supabaseUrl: parseHttpUrl(required('SUPABASE_URL'), 'SUPABASE_URL', true),
    supabaseServiceRoleKey: required('SUPABASE_SERVICE_ROLE_KEY'),
    openAiApiKey: required('OPENAI_API_KEY'),
    openAiModel,
    openAiReviewModel: configuredReviewModel
      ? resolveProviderModel(openAiBaseUrl, configuredReviewModel)
      : undefined,
    openAiReviewTimeoutMs,
    maxConcurrentRequests,
    maxConcurrentRequestsPerUser,
    requestsPerMinutePerUser,
    openAiBaseUrl,
    edenAllowedOrigin: parseAllowedOrigin(required('EDEN_ALLOWED_ORIGIN')),
    tavilyApiKey: env.TAVILY_API_KEY?.trim() || undefined,
    tavilyBaseUrl: parseHttpUrl(
      env.TAVILY_BASE_URL?.trim() || 'https://api.tavily.com',
      'TAVILY_BASE_URL',
    ).replace(/\/+$/, ''),
  };
}

export function resolveProviderModel(baseUrl: string, model: string): string {
  const configuredModel = model.trim();

  if (
    isNvidiaProvider(baseUrl)
    && configuredModel === `${NVIDIA_NEMOTRON_MODEL}:free`
  ) {
    return NVIDIA_NEMOTRON_MODEL;
  }

  return configuredModel;
}

export function isNvidiaProvider(baseUrl: string): boolean {
  return new URL(baseUrl).hostname.toLowerCase() === 'integrate.api.nvidia.com';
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