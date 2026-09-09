import { createSecretKey } from 'node:crypto';
import { SignJWT } from 'jose';
import { describe, expect, it } from 'vitest';
import { AuthenticationError, verifySupabaseToken } from './auth.js';

const config = { supabaseUrl: 'https://example.supabase.co', supabaseJwtSecret: 'test-secret-test-secret-test-secret' };

describe('Supabase JWT authentication', () => {
  it('rejects missing and invalid bearer tokens', async () => {
    await expect(verifySupabaseToken(null, config)).rejects.toBeInstanceOf(AuthenticationError);
    await expect(verifySupabaseToken('Bearer invalid', config)).rejects.toBeInstanceOf(AuthenticationError);
  });

  it('accepts a signed token with the required issuer and subject', async () => {
    const token = await new SignJWT({ role: 'authenticated' })
      .setProtectedHeader({ alg: 'HS256' })
      .setSubject('user-123')
      .setIssuer(`${config.supabaseUrl}/auth/v1`)
      .setIssuedAt()
      .setExpirationTime('1h')
      .sign(createSecretKey(config.supabaseJwtSecret, 'utf8'));
    await expect(verifySupabaseToken(`Bearer ${token}`, config)).resolves.toMatchObject({ id: 'user-123' });
  });
});