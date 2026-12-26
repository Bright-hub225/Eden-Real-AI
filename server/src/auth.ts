import {
  createRemoteJWKSet,
  jwtVerify,
  type JWTPayload,
  type JWTVerifyGetKey,
} from 'jose';

export type AuthenticatedUser = {
  id: string;
  claims: JWTPayload;
};

export class AuthenticationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'AuthenticationError';
  }
}

type AuthConfig = {
  supabaseUrl: string;
  jwks?: JWTVerifyGetKey;
};

const jwksCache = new Map<string, JWTVerifyGetKey>();

function getSupabaseJWKS(supabaseUrl: string): JWTVerifyGetKey {
  const baseUrl = supabaseUrl.replace(/\/$/, '');
  const jwksUrl = `${baseUrl}/auth/v1/.well-known/jwks.json`;

  const cached = jwksCache.get(jwksUrl);
  if (cached) {
    return cached;
  }

  const jwks = createRemoteJWKSet(new URL(jwksUrl));
  jwksCache.set(jwksUrl, jwks);

  return jwks;
}

export async function verifySupabaseToken(
  authorization: string | null,
  config: AuthConfig,
): Promise<AuthenticatedUser> {
  if (!authorization?.startsWith('Bearer ')) {
    throw new AuthenticationError('Missing bearer token');
  }

  const token = authorization.slice('Bearer '.length).trim();

  if (!token) {
    throw new AuthenticationError('Missing bearer token');
  }

  try {
    const verificationKey = config.jwks ?? getSupabaseJWKS(config.supabaseUrl);

    const { payload } = await jwtVerify(token, verificationKey, {
      issuer: `${config.supabaseUrl.replace(/\/$/, '')}/auth/v1`,
      audience: 'authenticated',
    });

    if (
      typeof payload.sub !== 'string' ||
      payload.sub.length === 0
    ) {
      throw new AuthenticationError('Token has no subject');
    }

    return {
      id: payload.sub,
      claims: payload,
    };
  } catch (error) {
    console.error(JSON.stringify({
      type: 'supabase_jwt_verification_failed',
      errorName: error instanceof Error ? error.name : 'UnknownError',
    }));

    if (error instanceof AuthenticationError) {
      throw error;
    }

    throw new AuthenticationError('Invalid bearer token');
  }
}