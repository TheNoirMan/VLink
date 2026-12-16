import { execFileSync } from 'node:child_process';

export function loadSupabaseTestEnv() {
  if (process.env.SUPABASE_ANON_KEY && process.env.SUPABASE_SERVICE_ROLE_KEY) {
    return {
      url: process.env.SUPABASE_URL ?? 'http://127.0.0.1:54321',
      anonKey: process.env.SUPABASE_ANON_KEY,
      serviceRoleKey: process.env.SUPABASE_SERVICE_ROLE_KEY,
    };
  }

  try {
    const out = execFileSync('supabase', ['status', '-o', 'json'], {
      encoding: 'utf8',
      shell: true,
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    const status = JSON.parse(out);
    if (status.API_URL && status.ANON_KEY && status.SERVICE_ROLE_KEY) {
      return {
        url: status.API_URL,
        anonKey: status.ANON_KEY,
        serviceRoleKey: status.SERVICE_ROLE_KEY,
      };
    }
  } catch {
    // Fall through to explicit error below
  }

  throw new Error(
    'Missing SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY and local `supabase status` is not running.',
  );
}
