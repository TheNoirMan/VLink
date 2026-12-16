import {
  createServiceClient,
  jsonResponse,
  timingSafeEqual,
} from '../_shared/utils.ts';

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

interface NotificationRecord {
  id: string;
  user_id: string;
  title: string;
  body?: string | null;
  data?: Record<string, unknown> | null;
}

let cachedToken: { token: string; expiresAt: number } | null = null;

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === 'string' ? new TextEncoder().encode(input) : input;
  let binary = '';
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToDer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

function loadServiceAccount(): ServiceAccount {
  const b64 = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  if (!b64) {
    throw new Error('missing_fcm_service_account');
  }
  const jsonText = new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));
  const parsed = JSON.parse(jsonText) as Partial<ServiceAccount>;
  if (!parsed.project_id || !parsed.client_email || !parsed.private_key) {
    throw new Error('invalid_fcm_service_account');
  }
  return parsed as ServiceAccount;
}

async function getFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt > nowSec + 60) {
    return cachedToken.token;
  }

  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );
  const unsignedJwt = `${header}.${claimSet}`;

  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    pemToDer(sa.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(unsignedJwt),
  );
  const jwt = `${unsignedJwt}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenRes.ok) {
    throw new Error(`fcm_oauth_failed_${tokenRes.status}`);
  }
  const tokenJson = await tokenRes.json();
  const accessToken = tokenJson.access_token as string;
  const expiresIn = Number(tokenJson.expires_in ?? 3600);
  cachedToken = { token: accessToken, expiresAt: nowSec + expiresIn };
  return accessToken;
}

function toStringData(data: Record<string, unknown> | null | undefined, notificationId: string): Record<string, string> {
  const out: Record<string, string> = { notification_id: notificationId };
  if (!data) return out;
  for (const [k, v] of Object.entries(data)) {
    if (v === null || v === undefined) continue;
    out[k] = typeof v === 'string' ? v : JSON.stringify(v);
  }
  return out;
}

function isUnregisteredFcmError(status: number, errBody: unknown): boolean {
  if (status === 404) return true;
  const details = (errBody as { error?: { details?: Array<{ errorCode?: string }> } })?.error?.details;
  if (Array.isArray(details)) {
    return details.some((d) => d.errorCode === 'UNREGISTERED');
  }
  return false;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'method_not_allowed' }, 405);
  }

  const expectedSecret = Deno.env.get('PUSH_WEBHOOK_SECRET');
  if (!expectedSecret) {
    return jsonResponse({ error: 'webhook_secret_not_configured' }, 500);
  }

  const providedSecret = req.headers.get('x-webhook-secret') ?? '';
  if (!providedSecret || !timingSafeEqual(expectedSecret, providedSecret)) {
    return jsonResponse({ error: 'unauthorized' }, 401);
  }

  let body: { record?: NotificationRecord };
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: 'invalid_json' }, 400);
  }

  const record = body.record;
  if (!record?.id || !record?.user_id || !record?.title) {
    return jsonResponse({ error: 'invalid_notification_record' }, 400);
  }

  const admin = createServiceClient();

  try {
    const { data: tokens, error: tokErr } = await admin
      .from('device_tokens')
      .select('id, token')
      .eq('user_id', record.user_id);

    if (tokErr) {
      console.error('device_tokens fetch error', tokErr.code);
      return jsonResponse({ error: 'database_error' }, 500);
    }

    if (!tokens || tokens.length === 0) {
      await admin
        .from('notifications')
        .update({ sent_at: new Date().toISOString() })
        .eq('id', record.id);
      return jsonResponse({ sent: 0, failed: 0, removed_tokens: 0 });
    }

    const sa = loadServiceAccount();
    const accessToken = await getFcmAccessToken(sa);
    const dataMap = toStringData(record.data, record.id);
    const androidPriority = record.data?.type === 'job_offer' ? 'high' : 'normal';
    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

    let sent = 0;
    let failed = 0;
    const staleTokenIds: string[] = [];

    for (const row of tokens) {
      const fcmRes = await fetch(fcmUrl, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token: row.token,
            notification: {
              title: record.title,
              ...(record.body ? { body: record.body } : {}),
            },
            data: dataMap,
            android: { priority: androidPriority },
          },
        }),
      });

      if (fcmRes.ok) {
        sent += 1;
      } else {
        failed += 1;
        let errJson: unknown = null;
        try {
          errJson = await fcmRes.json();
        } catch {
          // ignore non-json error body
        }
        if (isUnregisteredFcmError(fcmRes.status, errJson)) {
          staleTokenIds.push(row.id);
        }
      }
    }

    if (staleTokenIds.length > 0) {
      await admin.from('device_tokens').delete().in('id', staleTokenIds);
    }

    await admin
      .from('notifications')
      .update({ sent_at: new Date().toISOString() })
      .eq('id', record.id);

    return jsonResponse({ sent, failed, removed_tokens: staleTokenIds.length });
  } catch (err) {
    console.error('send-push error', err instanceof Error ? err.message : 'unknown');
    return jsonResponse({ error: 'internal_error' }, 500);
  }
});
