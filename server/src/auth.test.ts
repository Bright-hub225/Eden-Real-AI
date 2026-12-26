import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  exportJWK,
  generateKeyPair,
  SignJWT,
  createLocalJWKSet,
} from 'jose';

import {
  AuthenticationError,
  verifySupabaseToken,
} from './auth.js';

describe('Supabase JWT authentication', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('rejects missing and invalid bearer tokens', async () => {
    const config = {
      supabaseUrl: 'https://example.supabase.co',
    };

    await expect(
      verifySupabaseToken(null, config),
    ).rejects.toBeInstanceOf(AuthenticationError);

    await expect(
      verifySupabaseToken('Bearer invalid', config),
    ).rejects.toBeInstanceOf(AuthenticationError);
  });

  it('logs only a safe error category when bearer-token verification fails', async () => {
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const token = 'Bearer test-token-not-for-logs';

    await expect(
      verifySupabaseToken(token, {
        supabaseUrl: 'https://example.supabase.co',
      }),
    ).rejects.toBeInstanceOf(AuthenticationError);

    const logEntry = JSON.parse(String(log.mock.calls[0]?.[0])) as {
      type?: string;
      errorName?: string;
    };
    expect(logEntry.type).toBe('supabase_jwt_verification_failed');
    expect(logEntry.errorName).toEqual(expect.any(String));
    expect(log.mock.calls.flat().join(' ')).not.toContain(token);
  });

  it('accepts a valid ES256 JWT', async () => {
    const supabaseUrl = 'https://example.supabase.co';

    const { publicKey, privateKey } = await generateKeyPair('ES256');

    const publicJwk = await exportJWK(publicKey);

    publicJwk.kid = 'test-key';
    publicJwk.alg = 'ES256';
    publicJwk.use = 'sig';

    const jwks = createLocalJWKSet({
      keys: [publicJwk],
    });

    const token = await new SignJWT({
      role: 'authenticated',
    })
      .setProtectedHeader({
        alg: 'ES256',
        kid: 'test-key',
        typ: 'JWT',
      })
      .setSubject('user-123')
      .setIssuer(`${supabaseUrl}/auth/v1`)
      .setAudience('authenticated')
      .setIssuedAt()
      .setExpirationTime('1h')
      .sign(privateKey);

    await expect(
      verifySupabaseToken(
        `Bearer ${token}`,
        {
          supabaseUrl,
          jwks,
        },
      ),
    ).resolves.toMatchObject({
      id: 'user-123',
    });
  });
});