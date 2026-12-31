import type { IncomingMessage, ServerResponse } from 'node:http';
import { AuthenticationError, type AuthenticatedUser } from './auth.js';
import {
  ModelConfigurationConflictError,
  ModelConfigurationValidationError,
  MODEL_CONFIG_MODES,
  RUNTIME_MODEL_CONFIG_MODES,
  parseModelConfigurationChange,
  RuntimeModelConfiguration,
} from './model_config.js';
import type { EdenMode } from './request.js';

const ADMIN_CONFIG_PATH = '/api/admin/ai-config';
const MAX_ADMIN_BODY_BYTES = 8 * 1024;

export async function handleAdminModelConfigurationRequest(
  request: IncomingMessage,
  response: ServerResponse,
  dependencies: {
    authenticate: (authorization: string | null) => Promise<AuthenticatedUser>;
    modelConfiguration: RuntimeModelConfiguration;
  },
): Promise<boolean> {
  const url = new URL(request.url ?? '/', 'http://eden.local');
  if (url.pathname !== ADMIN_CONFIG_PATH &&
      !url.pathname.startsWith(`${ADMIN_CONFIG_PATH}/`)) {
    return false;
  }

  try {
    const user = await dependencies.authenticate(request.headers.authorization ?? null);
    if (!await dependencies.modelConfiguration.isAdministrator(user.id)) {
      writeJson(response, 403, { error: 'Administrator access required' });
      return true;
    }

    if (request.method === 'GET' && url.pathname === ADMIN_CONFIG_PATH) {
      const modes = Object.fromEntries(
        RUNTIME_MODEL_CONFIG_MODES.map((mode) => [
          mode,
          dependencies.modelConfiguration.snapshot(mode),
        ]),
      );
      writeJson(response, 200, { modes });
      return true;
    }

    const match = url.pathname.match(
      /^\/api\/admin\/ai-config\/(ask|study|research|compare)(?:\/(history|rollback))?$/,
    );
    if (!match) {
      writeJson(response, 404, { error: 'Not found' });
      return true;
    }
    const mode = match[1] as EdenMode;
    const action = match[2];

    if (request.method === 'GET' && action === 'history') {
      writeJson(response, 200, {
        mode,
        history: await dependencies.modelConfiguration.history(mode),
      });
      return true;
    }

    if (request.method === 'PUT' && action === undefined) {
      const body = await readJson(request);
      const expectedVersion = requiredVersion(body.expectedVersion, 'expectedVersion');
      const configuration = await dependencies.modelConfiguration.update(
        mode,
        expectedVersion,
        parseModelConfigurationChange(body),
        user.id,
      );
      writeJson(response, 200, { configuration, validated: configuration.enabled });
      return true;
    }

    if (request.method === 'POST' && action === 'rollback') {
      const body = await readJson(request);
      const targetVersion = requiredVersion(body.targetVersion, 'targetVersion');
      const expectedVersion = requiredVersion(body.expectedVersion, 'expectedVersion');
      const configuration = await dependencies.modelConfiguration.rollback(
        mode,
        targetVersion,
        expectedVersion,
        user.id,
      );
      writeJson(response, 200, { configuration, validated: true });
      return true;
    }

    writeJson(response, 405, { error: 'Method not allowed' });
  } catch (error) {
    if (error instanceof AuthenticationError) {
      writeJson(response, 401, { error: error.message });
      return true;
    }
    if (error instanceof ModelConfigurationValidationError) {
      writeJson(response, 422, { error: error.message });
      return true;
    }
    if (error instanceof ModelConfigurationConflictError) {
      writeJson(response, 409, { error: error.message });
      return true;
    }
    if (error instanceof AdminRequestValidationError) {
      writeJson(response, 400, { error: error.message });
      return true;
    }
    console.error(JSON.stringify({
      type: 'admin_model_configuration_request_failed',
      errorName: error instanceof Error ? error.name : 'UnknownError',
    }));
    writeJson(response, 502, { error: 'Model configuration service unavailable' });
    return true;
  }
  return true;
}

async function readJson(request: IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    size += buffer.length;
    if (size > MAX_ADMIN_BODY_BYTES) {
      throw new AdminRequestValidationError('Request body is too large');
    }
    chunks.push(buffer);
  }
  let value: unknown;
  try {
    value = JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new AdminRequestValidationError('Request body must be valid JSON');
  }
  if (!isRecord(value)) throw new AdminRequestValidationError('Request body must be a JSON object');
  return value;
}

function requiredVersion(value: unknown, name: string): number {
  if (!Number.isSafeInteger(value) || (value as number) < 0) {
    throw new AdminRequestValidationError(`${name} must be a non-negative integer`);
  }
  return value as number;
}

function writeJson(response: ServerResponse, status: number, value: unknown): void {
  response.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  response.end(JSON.stringify(value));
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

class AdminRequestValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'AdminRequestValidationError';
  }
}
