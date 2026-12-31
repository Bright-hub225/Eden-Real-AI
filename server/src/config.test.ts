import { describe, expect, it } from 'vitest';
import { loadConfig, OPENROUTER_BASE_URL } from './config.js';

function validEnvironment(): NodeJS.ProcessEnv {
  return {
    PORT: '8080',
    SUPABASE_URL: 'https://example.supabase.co',
    SUPABASE_SERVICE_ROLE_KEY: 'server-secret',
    OPENROUTER_API_KEY: 'openrouter-secret',
    EDEN_ALLOWED_ORIGIN: 'https://eden.example',
  };
}

describe('loadConfig', () => {
  it('uses OpenRouter and the approved per-mode model defaults', () => {
    const config = loadConfig(validEnvironment());

    expect(OPENROUTER_BASE_URL).toBe('https://openrouter.ai/api/v1');
    expect(config.openRouterModels).toEqual({
      ask: 'google/gemini-2.5-flash-lite',
      study: 'openai/gpt-5-mini',
      research: 'deepseek/deepseek-v3.2',
      compare: 'openai/gpt-5-mini',
      review: 'openai/gpt-5-mini',
    });
    expect(config.openRouterApiKey).toBe('openrouter-secret');
    expect(config.providerCallLimits).toEqual({
      ask: 8,
      study: 14,
      research: 20,
      compare: 6,
    });
    expect(config.openRouterOutputTokenLimits).toEqual({
      planning: 1200,
      review: 3000,
      correction: 5000,
      answer: {
        ask: 4096,
        study: 8192,
        research: 8192,
        compare: 6144,
      },
    });
  });

  it('allows each OpenRouter mode model to be configured independently', () => {
    const config = loadConfig({
      ...validEnvironment(),
      OPENROUTER_MODEL_ASK: 'google/gemini-2.5-flash-lite',
      OPENROUTER_MODEL_STUDY: 'openai/gpt-5-mini',
      OPENROUTER_MODEL_RESEARCH: 'deepseek/deepseek-v3.2',
      OPENROUTER_MODEL_COMPARE: 'openai/gpt-5-mini',
      OPENROUTER_MODEL_REVIEW: 'openai/gpt-5-mini',
    });

    expect(Object.values(config.openRouterModels)).toEqual([
      'google/gemini-2.5-flash-lite',
      'openai/gpt-5-mini',
      'deepseek/deepseek-v3.2',
      'openai/gpt-5-mini',
      'openai/gpt-5-mini',
    ]);
  });

  it('loads optional server-only source search configuration', () => {
    expect(loadConfig({
      ...validEnvironment(),
      TAVILY_API_KEY: 'server-search-key',
      TAVILY_BASE_URL: 'https://search.example.test/',
    })).toMatchObject({
      tavilyApiKey: 'server-search-key',
      tavilyBaseUrl: 'https://search.example.test',
    });
  });

  it('loads admission limits and the bounded OpenRouter review timeout', () => {
    expect(loadConfig({
      ...validEnvironment(),
      OPENROUTER_REVIEW_TIMEOUT_MS: '45000',
      EDEN_MAX_CONCURRENT_REQUESTS: '48',
      EDEN_MAX_CONCURRENT_REQUESTS_PER_USER: '3',
      EDEN_REQUESTS_PER_MINUTE_PER_USER: '24',
    })).toMatchObject({
      openRouterReviewTimeoutMs: 45000,
      maxConcurrentRequests: 48,
      maxConcurrentRequestsPerUser: 3,
      requestsPerMinutePerUser: 24,
    });
  });

  it('loads bounded per-stage output-token overrides', () => {
    expect(loadConfig({
      ...validEnvironment(),
      OPENROUTER_MAX_OUTPUT_TOKENS_PLANNING: '1600',
      OPENROUTER_MAX_OUTPUT_TOKENS_REVIEW: '2800',
      OPENROUTER_MAX_OUTPUT_TOKENS_CORRECTION: '6000',
      OPENROUTER_MAX_OUTPUT_TOKENS_ASK: '3500',
      OPENROUTER_MAX_OUTPUT_TOKENS_STUDY: '9000',
      OPENROUTER_MAX_OUTPUT_TOKENS_RESEARCH: '10000',
      OPENROUTER_MAX_OUTPUT_TOKENS_COMPARE: '5500',
    }).openRouterOutputTokenLimits).toEqual({
      planning: 1600,
      review: 2800,
      correction: 6000,
      answer: {
        ask: 3500,
        study: 9000,
        research: 10000,
        compare: 5500,
      },
    });
  });

  it('does not let legacy NVIDIA configuration redirect OpenRouter models', () => {
    const config = loadConfig({
      ...validEnvironment(),
      OPENAI_API_KEY: 'legacy-nvidia-key',
      OPENAI_BASE_URL: 'http://integrate.api.nvidia.com/v1',
      OPENAI_MODEL: 'nvidia/nemotron-3.5-lightning-30b-a3b',
    });

    expect(config.openRouterApiKey).toBe('openrouter-secret');
    expect(config.openRouterModels.ask).toBe('google/gemini-2.5-flash-lite');
    expect(OPENROUTER_BASE_URL).toBe('https://openrouter.ai/api/v1');
  });

  it('reports missing server secrets without printing secret values', () => {
    const { OPENROUTER_API_KEY: _apiKey, ...missingKey } = validEnvironment();
    expect(() => loadConfig(missingKey)).toThrow(
      'Missing required environment variable: OPENROUTER_API_KEY',
    );
    try {
      loadConfig(missingKey);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      expect(message).toBe('Missing required environment variable: OPENROUTER_API_KEY');
      expect(message).not.toContain('openrouter-secret');
    }
  });

  it('rejects Nemotron as a configured primary model', () => {
    expect(() => loadConfig({
      ...validEnvironment(),
      OPENROUTER_MODEL_ASK: 'nvidia/nemotron-3.5-lightning-30b-a3b',
    })).toThrow(/cannot select Nemotron/i);
  });

  it('keeps server security and concurrency configuration validation', () => {
    expect(() => loadConfig({
      ...validEnvironment(),
      EDEN_ALLOWED_ORIGIN: '*',
    })).toThrow(/explicit origin/i);
    expect(() => loadConfig({
      ...validEnvironment(),
      EDEN_MAX_CONCURRENT_REQUESTS_PER_USER: '0',
    })).toThrow(/EDEN_MAX_CONCURRENT_REQUESTS_PER_USER/);
  });

  it.each(['0', '-1', '65536', 'not-a-port'])('rejects invalid PORT %s', (port) => {
    expect(() => loadConfig({ ...validEnvironment(), PORT: port })).toThrow(
      'PORT must be an integer between 1 and 65535',
    );
  });

  it.each([
    ['OPENROUTER_REVIEW_TIMEOUT_MS', '999'],
    ['EDEN_MAX_CONCURRENT_REQUESTS', '0'],
    ['EDEN_MAX_CONCURRENT_REQUESTS_PER_USER', '-1'],
    ['EDEN_REQUESTS_PER_MINUTE_PER_USER', 'not-a-number'],
  ])('rejects invalid admission or timeout value %s', (name, value) => {
    expect(() => loadConfig({ ...validEnvironment(), [name]: value })).toThrow(name);
  });

  it.each([
    ['SUPABASE_URL', 'not-a-url'],
    ['SUPABASE_URL', 'https://user:password@project.example.test'],
    ['SUPABASE_URL', 'https://project.example.test/path'],
    ['EDEN_ALLOWED_ORIGIN', '*'],
    ['EDEN_ALLOWED_ORIGIN', 'https://eden.example/path'],
  ])('rejects unsafe or invalid %s configuration', (name, value) => {
    expect(() => loadConfig({ ...validEnvironment(), [name]: value })).toThrow(name);
  });

  it('allows a loopback HTTP origin for local development', () => {
    expect(loadConfig({
      ...validEnvironment(),
      EDEN_ALLOWED_ORIGIN: 'http://127.0.0.1:3000',
    }).edenAllowedOrigin).toBe('http://127.0.0.1:3000');
  });
});
