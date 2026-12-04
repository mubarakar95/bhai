export interface AppConfig {
  port: number;
  publicApiUrl: string;
  portalUrl: string;
  supabaseUrl: string;
  supabaseServiceRoleKey: string;
  cashfreeEnv: 'sandbox' | 'production';
  cashfreeClientId: string;
  cashfreeClientSecret: string;
  cashfreeApiVersion: string;
  redisUrl: string;
  corsOrigins: string[];
}

export const APP_CONFIG = Symbol('APP_CONFIG');

function required(env: NodeJS.ProcessEnv, key: string): string {
  const value = env[key];
  if (!value) throw new Error(`Missing required environment variable ${key}`);
  return value;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): AppConfig {
  const cashfreeEnv = env.CASHFREE_ENV ?? 'sandbox';
  if (cashfreeEnv !== 'sandbox' && cashfreeEnv !== 'production') {
    throw new Error('CASHFREE_ENV must be "sandbox" or "production"');
  }
  return {
    port: Number(env.PORT ?? 3000),
    publicApiUrl: required(env, 'PUBLIC_API_URL').replace(/\/$/, ''),
    portalUrl: required(env, 'PORTAL_URL').replace(/\/$/, ''),
    supabaseUrl: required(env, 'SUPABASE_URL'),
    supabaseServiceRoleKey: required(env, 'SUPABASE_SERVICE_ROLE_KEY'),
    cashfreeEnv,
    cashfreeClientId: required(env, 'CASHFREE_CLIENT_ID'),
    cashfreeClientSecret: required(env, 'CASHFREE_CLIENT_SECRET'),
    cashfreeApiVersion: env.CASHFREE_API_VERSION ?? '2026-01-01',
    redisUrl: env.REDIS_URL ?? 'redis://localhost:6379',
    corsOrigins: (env.CORS_ORIGINS ?? '').split(',').map((s) => s.trim()).filter(Boolean),
  };
}
