import { afterEach, describe, expect, it, vi } from 'vitest';
import { OPENROUTER_BASE_URL } from './config.js';
import {
  RuntimeModelConfiguration,
  type ModelConfigurationStore,
} from './model_config.js';
import { validateOpenRouterModel } from './provider.js';

const API_KEY = 'server-only-openrouter-test-key';
const VALIDATION_STREAM =
  'data: {"choices":[{"delta":{"content":"OK"},"finish_reason":"stop"}]}\n\n' +
  'data: [DONE]\n\n';

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe('admin OpenRouter model validation', () => {
  it('uses the mode-specific environment model when database refresh fails', () => {
    const modelConfiguration = new RuntimeModelConfiguration({
      ask: 'google/gemini-2.5-flash-lite',
      study: 'openai/gpt-5-mini',
      research: 'deepseek/deepseek-v3.2',
      compare: 'openai/gpt-5-mini',
      review: 'openai/gpt-5-mini',
    });

    expect(modelConfiguration.snapshot('ask').model)
      .toBe('google/gemini-2.5-flash-lite');
    expect(modelConfiguration.snapshot('study').model)
      .toBe('openai/gpt-5-mini');
    expect(modelConfiguration.snapshot('research').model)
      .toBe('deepseek/deepseek-v3.2');
    expect(modelConfiguration.snapshot('compare').model)
      .toBe('openai/gpt-5-mini');
  });

  it.each([
    'openai/gpt-5-mini',
    'google/gemini-2.5-flash-lite',
  ])('validates OpenRouter model ID %s through the pinned adapter', async (model) => {
    let requestUrl = '';
    let requestInit: RequestInit | undefined;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      requestUrl = String(input);
      requestInit = init;
      return new Response(VALIDATION_STREAM, {
        status: 200,
        headers: { 'content-type': 'text/event-stream' },
      });
    });

    const modelConfiguration = new RuntimeModelConfiguration(
      'google/gemini-2.5-flash-lite',
      createStore(),
      (configuredModel) => validateOpenRouterModel(API_KEY, configuredModel),
    );

    const configuration = await modelConfiguration.update(
      'ask',
      0,
      { model, enabled: true },
      'admin-1',
    );

    expect(configuration.model).toBe(model);
    expect(requestUrl).toBe(`${OPENROUTER_BASE_URL}/chat/completions`);
    expect(JSON.parse(String(requestInit?.body))).toMatchObject({
      model,
      stream: true,
    });
    expect(requestInit?.headers).toMatchObject({
      authorization: `Bearer ${API_KEY}`,
    });
  });

  it('rejects Nemotron before validation can make a network request', async () => {
    const fetchMock = vi.fn();
    const validateModel = vi.fn(async () => undefined);
    vi.stubGlobal('fetch', fetchMock);
    const modelConfiguration = new RuntimeModelConfiguration(
      'google/gemini-2.5-flash-lite',
      createStore(),
      validateModel,
    );

    await expect(modelConfiguration.update(
      'ask',
      0,
      { model: 'nvidia/nemotron-3.5-lightning-30b-a3b', enabled: true },
      'admin-1',
    )).rejects.toThrow(/Nemotron is not supported/i);

    expect(validateModel).not.toHaveBeenCalled();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('returns useful provider errors without exposing credentials or response bodies', async () => {
    vi.stubGlobal('fetch', async () => new Response(
      JSON.stringify({ error: { message: `invalid model; ${API_KEY}` } }),
      { status: 400 },
    ));
    const modelConfiguration = new RuntimeModelConfiguration(
      'google/gemini-2.5-flash-lite',
      createStore(),
      (model) => validateOpenRouterModel(API_KEY, model),
    );

    let message = '';
    try {
      await modelConfiguration.update(
        'ask',
        0,
        { model: 'vendor/unavailable-model', enabled: true },
        'admin-1',
      );
    } catch (error) {
      message = error instanceof Error ? error.message : String(error);
    }
    expect(message).toBe(
      'OpenRouter rejected this model (HTTP 400); check that the model ID is available to your account',
    );
    expect(message).not.toContain(API_KEY);
    expect(message).not.toContain('invalid model');
  });
});

describe('database model configuration refresh', () => {
  it('keeps the environment-enabled default when the first refresh fails', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const modelConfiguration = new RuntimeModelConfiguration(
      'google/gemini-2.5-flash-lite',
      createStore(async () => {
        throw new Error('database unavailable');
      }),
    );

    await modelConfiguration.refresh();

    expect(modelConfiguration.snapshot('ask')).toMatchObject({
      model: 'google/gemini-2.5-flash-lite',
      enabled: true,
      source: 'environment',
    });
  });

  it('retains the last successfully loaded kill-switch state when refresh fails', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    let shouldFail = false;
    const modelConfiguration = new RuntimeModelConfiguration(
      'google/gemini-2.5-flash-lite',
      createStore(async () => {
        if (shouldFail) throw new Error('database unavailable');
        return [{
          mode: 'ask',
          model: 'nvidia/nemotron-3.5-lightning-30b-a3b',
          enabled: false,
          version: 1,
          updated_at: null,
        }];
      }),
    );

    await modelConfiguration.refresh();
    shouldFail = true;
    await modelConfiguration.refresh();

    expect(modelConfiguration.snapshot('ask')).toMatchObject({
      model: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      enabled: false,
      source: 'database',
    });
  });
});

function createStore(
  listModelConfigurations: () => Promise<unknown[]> = async () => [],
): ModelConfigurationStore {
  return {
    listModelConfigurations,
    getLatestModelConfigurationAudit: async () => null,
    getModelConfigurationHistory: async () => [],
    isAdministrator: async () => true,
    applyModelConfiguration: async (mode, _expectedVersion, change) => ({
      mode,
      model: change.model,
      enabled: change.enabled,
      version: 1,
      updated_at: null,
    }),
  };
}
