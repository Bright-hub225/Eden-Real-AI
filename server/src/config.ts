export type GatewayConfig = {
  port: number;
  supabaseUrl: string;
  supabaseJwtSecret: string;
  supabaseServiceRoleKey: string;
  openAiApiKey: string;
  openAiModel: string;
  openAiBaseUrl: string;
  edenAllowedOrigin: string;
};

export function loadConfig(env: NodeJS.ProcessEnv = process.env): GatewayConfig {
  const required = (name: string): string => {
    const value = env[name]?.trim();
    if (!value) throw new Error(`Missing required environment variable: ${name}`);
    return value;
  };

  return {
    port: parsePort(required('PORT')),
    supabaseUrl: required('SUPABASE_URL'),
    supabaseJwtSecret: required('SUPABASE_JWT_SECRET'),
    supabaseServiceRoleKey: required('SUPABASE_SERVICE_ROLE_KEY'),
    openAiApiKey: required('OPENAI_API_KEY'),
    openAiModel: required('OPENAI_MODEL'),
    openAiBaseUrl: required('OPENAI_BASE_URL').replace(/\/$/, ''),
    edenAllowedOrigin: required('EDEN_ALLOWED_ORIGIN'),
  };
}

function parsePort(value: string): number {
  const port = Number(value);
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('PORT must be an integer between 1 and 65535');
  return port;
}