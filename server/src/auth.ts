import { createSecretKey } from 'node:crypto';
import { jwtVerify, type JWTPayload } from 'jose';

export type AuthenticatedUser = { id: string; claims: JWTPayload };

export class AuthenticationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'AuthenticationError';
  }
}

export async function verifySupabaseToken(
  authorization: string | null,
  config: { supabaseUrl: string; supabaseJwtSecret: string },
): Promise<AuthenticatedUser> {
  if (!authorization?.startsWith('Bearer ')) throw new AuthenticationError('Missing bearer token');
  const token = authorization.slice('Bearer '.length).trim();
  if (!token) throw new AuthenticationError('Missing bearer token');

  try {
    const { payload } = await jwtVerify(token, createSecretKey(config.supabaseJwtSecret, 'utf8'), {
      algorithms: ['HS256'],
      issuer: `${config.supabaseUrl.replace(/\/$/, '')}/auth/v1`,
    });
    if (typeof payload.sub !== 'string' || payload.sub.length === 0) throw new AuthenticationError('Token has no subject');
    return { id: payload.sub, claims: payload };
  } catch (error) {
    if (error instanceof AuthenticationError) throw error;
    throw new AuthenticationError('Invalid bearer token');
  }
}