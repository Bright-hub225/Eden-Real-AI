import { describe, expect, it } from 'vitest';
import { loadConfig, NVIDIA_NEMOTRON_MODEL } from './config.js';

const validEnvironment = {
  PORT: '8787',
  SUPABASE_URL: 'https://project.example.test',
  SUPABASE_SERVICE_ROLE_KEY: 'test-service-role-key',
  OPENAI_API_KEY: 'test-provider-key',
  OPENAI_MODEL: 'test-model',
  OPENAI_BASE_URL: 'https://provider.example.test/v1/',
  EDEN_ALLOWED_ORIGIN: 'https://eden.example.test',
};

describe('gateway configuration', () => {
  it('loads required server configuration and normalizes URL endings', () => {
    expect(loadConfig(validEnvironment)).toEqual({
      port: 8787,
      supabaseUrl: 'https://project.example.test',
      supabaseServiceRoleKey: 'test-service-role-key',
      openAiApiKey: 'test-provider-key',
      openAiModel: 'test-model',
      openAiBaseUrl: 'https://provider.example.test/v1',
      edenAllowedOrigin: 'https://eden.example.test',
      tavilyApiKey: undefined,
      tavilyBaseUrl: 'https://api.tavily.com',
      openAiReviewModel: undefined,
      openAiReviewTimeoutMs: 30000,
      maxConcurrentRequests: undefined,
      maxConcurrentRequestsPerUser: 2,
      requestsPerMinutePerUser: 20,
    });
  });

  it('loads optional server-only search settings without requiring a search key', () => {
    expect(loadConfig({
      ...validEnvironment,
      TAVILY_API_KEY: 'server-search-key',
      TAVILY_BASE_URL: 'https://search.example.test/',
    })).toMatchObject({
      tavilyApiKey: 'server-search-key',
      tavilyBaseUrl: 'https://search.example.test',
    });
  });

  it('supports a separate review model and bounded review timeout while preserving fallback', () => {
    expect(loadConfig({
      ...validEnvironment,
      OPENAI_MODEL: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      OPENAI_BASE_URL: 'https://integrate.api.nvidia.com/v1',
      OPENAI_REVIEW_MODEL: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      OPENAI_REVIEW_TIMEOUT_MS: '30000',
    })).toMatchObject({
      openAiModel: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      openAiReviewModel: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      openAiReviewTimeoutMs: 30000,
    });

    expect(loadConfig(validEnvironment).openAiReviewModel).toBeUndefined();
  });

  it('loads optional process-wide and per-user admission limits', () => {
    expect(loadConfig({
      ...validEnvironment,
      EDEN_MAX_CONCURRENT_REQUESTS: '48',
      EDEN_MAX_CONCURRENT_REQUESTS_PER_USER: '3',
      EDEN_REQUESTS_PER_MINUTE_PER_USER: '24',
    })).toMatchObject({
      maxConcurrentRequests: 48,
      maxConcurrentRequestsPerUser: 3,
      requestsPerMinutePerUser: 24,
    });
  });

  it('allows loopback HTTP URLs for local development only', () => {
    expect(loadConfig({
      ...validEnvironment,
      OPENAI_BASE_URL: 'http://localhost:8080/v1',
      EDEN_ALLOWED_ORIGIN: 'http://127.0.0.1:3000',
    })).toMatchObject({
      openAiBaseUrl: 'http://localhost:8080/v1',
      edenAllowedOrigin: 'http://127.0.0.1:3000',
    });
  });

  it('uses the documented NVIDIA model without changing OpenRouter model identifiers', () => {
    expect(loadConfig({
      ...validEnvironment,
      OPENAI_BASE_URL: 'https://integrate.api.nvidia.com/v1/',
      OPENAI_MODEL: `${NVIDIA_NEMOTRON_MODEL}:free`,
    })).toMatchObject({
      openAiBaseUrl: 'https://integrate.api.nvidia.com/v1',
      openAiModel: NVIDIA_NEMOTRON_MODEL,
    });

    expect(loadConfig({
      ...validEnvironment,
      OPENAI_BASE_URL: 'https://openrouter.ai/api/v1',
      OPENAI_MODEL: 'meta-llama/llama-3.3-70b-instruct:free',
    })).toMatchObject({
      openAiBaseUrl: 'https://openrouter.ai/api/v1',
      openAiModel: 'meta-llama/llama-3.3-70b-instruct:free',
    });
  });

  it('reports the missing variable name without printing secret values', () => {
    const { OPENAI_API_KEY: _providerKey, ...missingKey } = validEnvironment;
    let errorMessage = '';

    try {
      loadConfig(missingKey);
    } catch (error) {
      errorMessage = error instanceof Error ? error.message : String(error);
    }

    expect(errorMessage).toBe('Missing required environment variable: OPENAI_API_KEY');
    expect(errorMessage).not.toContain('test-provider-key');
  });

  it.each(['0', '-1', '65536', 'not-a-port'])('rejects invalid PORT %s', (port) => {
    expect(() => loadConfig({ ...validEnvironment, PORT: port })).toThrow(
      'PORT must be an integer between 1 and 65535',
    );
  });

  it.each([
    ['EDEN_MAX_CONCURRENT_REQUESTS', '0'],
    ['EDEN_MAX_CONCURRENT_REQUESTS_PER_USER', '-1'],
    ['EDEN_REQUESTS_PER_MINUTE_PER_USER', 'not-a-number'],
  ])('rejects invalid admission limit %s', (name, value) => {
    expect(() => loadConfig({ ...validEnvironment, [name]: value })).toThrow(name);
  });

  it.each([
    ['SUPABASE_URL', 'not-a-url'],
    ['SUPABASE_URL', 'https://user:password@project.example.test'],
    ['SUPABASE_URL', 'https://project.example.test/path'],
    ['OPENAI_BASE_URL', 'file:///etc/passwd'],
    ['OPENAI_BASE_URL', 'http://provider.example.test/v1'],
    ['OPENAI_BASE_URL', 'https://user:password@provider.example.test/v1'],
    ['EDEN_ALLOWED_ORIGIN', '*'],
    ['EDEN_ALLOWED_ORIGIN', 'https://eden.example.test/path'],
  ])('rejects unsafe or invalid %s configuration', (name, value) => {
    expect(() => loadConfig({ ...validEnvironment, [name]: value })).toThrow(name);
  });
});
