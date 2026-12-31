import type { EdenMode } from './request.js';
import {
  isValidModelIdentifier,
  isValidOpenRouterModelId,
} from './config.js';
import {
  ProviderEmptyResponseError,
  ProviderRequestError,
} from './provider.js';

export const MODEL_CONFIG_MODES: readonly EdenMode[] = [
  'ask',
  'study',
  'research',
  'compare',
];

export const RUNTIME_MODEL_CONFIG_MODES = [
  ...MODEL_CONFIG_MODES,
  'review',
] as const;

export type ModelConfiguration = {
  mode: EdenMode | 'review';
  model: string;
  enabled: boolean;
  version: number;
  updatedAt: string | null;
  source: 'database' | 'last_known_good' | 'environment';
};

export type ModelConfigurationChange = {
  model: string;
  enabled: boolean;
};

type EnvironmentModels = Partial<Record<EdenMode | 'review', string>>;

export type ModelConfigurationAuditRecord = {
  mode: EdenMode;
  version: number;
  action: 'update' | 'disable' | 'rollback';
  actorId: string;
  changedAt: string;
  oldConfig: unknown;
  newConfig: unknown;
};

export interface ModelConfigurationStore {
  listModelConfigurations(): Promise<unknown[]>;
  getLatestModelConfigurationAudit(mode: EdenMode): Promise<unknown | null>;
  getModelConfigurationHistory(mode: EdenMode): Promise<ModelConfigurationAuditRecord[]>;
  isAdministrator(userId: string): Promise<boolean>;
  applyModelConfiguration(
    mode: EdenMode,
    expectedVersion: number,
    change: ModelConfigurationChange,
    actorId: string,
    action: 'update' | 'disable' | 'rollback',
  ): Promise<unknown>;
}

export class ModelConfigurationValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ModelConfigurationValidationError';
  }
}

export class ModelConfigurationConflictError extends Error {
  constructor() {
    super('Model configuration changed; reload and retry');
    this.name = 'ModelConfigurationConflictError';
  }
}

export class ModelConfigurationDisabledError extends Error {
  constructor() {
    super('AI is disabled for this mode');
    this.name = 'ModelConfigurationDisabledError';
  }
}

export class RuntimeModelConfiguration {
  private readonly configurations = new Map<EdenMode | 'review', ModelConfiguration>();
  private refreshTimer: ReturnType<typeof setInterval> | undefined;

  constructor(
    private readonly legacyModels: string | EnvironmentModels,
    private readonly store?: ModelConfigurationStore,
    private readonly validateModel?: (model: string) => Promise<void>,
    private readonly refreshIntervalMs = 15000,
  ) {}

  snapshot(mode: EdenMode | 'review'): ModelConfiguration {
    return this.configurations.get(mode) ?? {
      mode,
      model: typeof this.legacyModels === 'string'
        ? this.legacyModels
        : this.legacyModels[mode] ?? '',
      enabled: true,
      version: 0,
      updatedAt: null,
      source: 'environment',
    };
  }

  start(): void {
    if (!this.store || this.refreshTimer) return;
    void this.refresh();
    this.refreshTimer = setInterval(() => {
      void this.refresh();
    }, this.refreshIntervalMs);
    this.refreshTimer.unref?.();
  }

  stop(): void {
    if (this.refreshTimer) clearInterval(this.refreshTimer);
    this.refreshTimer = undefined;
  }

  async refresh(): Promise<void> {
    if (!this.store) return;
    try {
      const rows = await this.store.listModelConfigurations();
      const byMode = new Map<EdenMode, unknown>();
      for (const row of rows) {
        if (isRecord(row) && isModelMode(row.mode)) byMode.set(row.mode, row);
      }
      for (const mode of MODEL_CONFIG_MODES) {
        const row = byMode.get(mode);
        if (row === undefined) {
          this.configurations.delete(mode);
          continue;
        }
        try {
          this.configurations.set(mode, parseModelConfiguration(row, mode, 'database'));
        } catch (error) {
          const lastKnownGood = await this.store.getLatestModelConfigurationAudit(mode);
          const newConfig = isRecord(lastKnownGood)
            ? (
                isRecord(lastKnownGood.new_config)
                  ? lastKnownGood.new_config
                  : lastKnownGood
              )
            : undefined;
          try {
            if (newConfig === undefined) throw error;
            this.configurations.set(
              mode,
              parseModelConfiguration(newConfig, mode, 'last_known_good'),
            );
            console.error(JSON.stringify({
              type: 'model_configuration_invalid_using_last_known_good',
              mode,
            }));
          } catch {
            this.configurations.delete(mode);
            console.error(JSON.stringify({
              type: 'model_configuration_invalid_using_environment',
              mode,
              errorName: error instanceof Error ? error.name : 'UnknownError',
            }));
          }
        }
      }
    } catch (error) {
      console.error(JSON.stringify({
        type: 'model_configuration_refresh_failed',
        errorName: error instanceof Error ? error.name : 'UnknownError',
      }));
    }
  }

  async isAdministrator(userId: string): Promise<boolean> {
    return this.store?.isAdministrator(userId) ?? false;
  }

  async history(mode: EdenMode): Promise<ModelConfigurationAuditRecord[]> {
    if (!this.store) throw new Error('Model configuration storage is unavailable');
    return this.store.getModelConfigurationHistory(mode);
  }

  async update(
    mode: EdenMode,
    expectedVersion: number,
    change: ModelConfigurationChange,
    actorId: string,
  ): Promise<ModelConfiguration> {
    validateModelConfigurationChange(change);
    if (change.enabled) await this.validateConfiguredModel(change.model);
    return this.apply(mode, expectedVersion, change, actorId, change.enabled ? 'update' : 'disable');
  }

  async rollback(
    mode: EdenMode,
    targetVersion: number,
    expectedVersion: number,
    actorId: string,
  ): Promise<ModelConfiguration> {
    if (!this.store) throw new Error('Model configuration storage is unavailable');
    const history = await this.store.getModelConfigurationHistory(mode);
    const record = history.find((item) => item.version === targetVersion);
    if (!record) throw new ModelConfigurationValidationError('Requested configuration version was not found');
    const change = parseModelConfigurationChange(record.newConfig);
    validateModelConfigurationChange(change);
    if (change.enabled) await this.validateConfiguredModel(change.model);
    return this.apply(mode, expectedVersion, change, actorId, 'rollback');
  }

  private async apply(
    mode: EdenMode,
    expectedVersion: number,
    change: ModelConfigurationChange,
    actorId: string,
    action: 'update' | 'disable' | 'rollback',
  ): Promise<ModelConfiguration> {
    if (!this.store) throw new Error('Model configuration storage is unavailable');
    const row = await this.store.applyModelConfiguration(
      mode,
      expectedVersion,
      change,
      actorId,
      action,
    );
    const configuration = parseModelConfiguration(row, mode, 'database');
    this.configurations.set(mode, configuration);
    return configuration;
  }

  private async validateConfiguredModel(model: string): Promise<void> {
    if (!this.validateModel) throw new Error('Model validation is unavailable');
    try {
      await this.validateModel(model);
    } catch (error) {
      console.error(JSON.stringify({
        type: 'model_configuration_validation_failed',
        errorName: error instanceof Error ? error.name : 'UnknownError',
      }));
      throw new ModelConfigurationValidationError(
        modelValidationFailureMessage(error),
      );
    }
  }
}

export function validateModelConfigurationChange(
  change: ModelConfigurationChange,
): void {
  if (!isRecord(change) || typeof change.model !== 'string' ||
      !isValidOpenRouterModelId(change.model) ||
      typeof change.enabled !== 'boolean') {
    throw new ModelConfigurationValidationError(
      'Model configuration must use a valid OpenRouter model ID; Nemotron is not supported',
    );
  }
}

export function parseModelConfigurationChange(value: unknown): ModelConfigurationChange {
  if (!isRecord(value)) throw new ModelConfigurationValidationError('Model configuration is invalid');
  if (typeof value.model !== 'string' || typeof value.enabled !== 'boolean') {
    throw new ModelConfigurationValidationError('Model configuration is invalid');
  }
  const change = { model: value.model, enabled: value.enabled };
  validateModelConfigurationChange(change);
  return change;
}

function parseModelConfiguration(
  value: unknown,
  expectedMode: EdenMode,
  source: ModelConfiguration['source'],
): ModelConfiguration {
  if (!isRecord(value) ||
      value.mode !== expectedMode ||
      typeof value.model !== 'string' ||
      !isValidModelIdentifier(value.model) ||
      typeof value.enabled !== 'boolean' ||
      !Number.isInteger(value.version) ||
      (value.version as number) < 1 ||
      (value.updated_at !== null && typeof value.updated_at !== 'string')) {
    throw new ModelConfigurationValidationError('Stored model configuration is invalid');
  }
  return {
    mode: expectedMode,
    model: value.model,
    enabled: value.enabled,
    version: value.version as number,
    updatedAt: value.updated_at as string | null,
    source,
  };
}

function isModelMode(value: unknown): value is EdenMode {
  return typeof value === 'string' &&
    (MODEL_CONFIG_MODES as readonly string[]).includes(value);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function modelValidationFailureMessage(error: unknown): string {
  if (error instanceof ProviderRequestError) {
    if (error.status === 400 || error.status === 404) {
      return `OpenRouter rejected this model (HTTP ${error.status}); check that the model ID is available to your account`;
    }
    if (error.status === 401 || error.status === 403) {
      return `OpenRouter rejected model validation (HTTP ${error.status}); check the server key and account permissions`;
    }
    if (error.status === 402) {
      return 'OpenRouter account balance is insufficient to validate this model';
    }
    if (error.status === 429) {
      return 'OpenRouter rate-limited model validation; retry later';
    }
    if (error.status !== undefined && error.status >= 400 && error.status < 500) {
      return `OpenRouter rejected model validation (HTTP ${error.status}); check model access and account settings`;
    }
    if (error.status !== undefined && error.status >= 500) {
      return `OpenRouter is temporarily unavailable (HTTP ${error.status}); retry later`;
    }
    if (error.errorName === 'AbortError' || error.errorName === 'TimeoutError') {
      return 'OpenRouter model validation timed out; retry later';
    }
  }
  if (error instanceof ProviderEmptyResponseError) {
    return 'OpenRouter returned no answer while validating this model';
  }
  return 'OpenRouter model validation failed; check connectivity and retry';
}
