import { corsHeaders, createServiceClient, createUserClient, jsonResponse } from '../_shared/utils.ts';

const USER_BUCKETS = [
  'mechanic-photos',
  'review-photos',
  'issue-photos',
  'mechanic-documents',
];

async function collectPaths(
  service: ReturnType<typeof createServiceClient>,
  bucket: string,
  prefix: string,
): Promise<string[]> {
  const paths: string[] = [];
  let offset = 0;
  const limit = 100;

  while (true) {
    const { data, error } = await service.storage
      .from(bucket)
      .list(prefix, { limit, offset });
    if (error || !data || data.length === 0) break;

    for (const item of data) {
      const fullPath = `${prefix}/${item.name}`;
      if (item.id == null) {
        // Folder entry: recurse
        const nested = await collectPaths(service, bucket, fullPath);
        paths.push(...nested);
      } else {
        paths.push(fullPath);
      }
    }

    if (data.length < limit) break;
    offset += limit;
  }

  return paths;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'method_not_allowed' }, 405);
  }

  const authHeader = req.headers.get('Authorization');
  if (!authHeader) {
    return jsonResponse({ error: 'missing_authorization' }, 401);
  }

  try {
    const userClient = createUserClient(authHeader);
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return jsonResponse({ error: 'unauthorized' }, 401);
    }

    const userId = userData.user.id;
    const service = createServiceClient();

    // 1. Run SQL checks and anonymisation FIRST (blocks on open job, dispute, fee, or unsettled balance)
    const { error: rpcError } = await service.rpc('anonymise_user_account', {
      p_user_id: userId,
    });
    if (rpcError) {
      const msg = rpcError.message ?? 'delete_blocked';
      const isConflict = msg.includes('open_job_or_payment_exists') || msg.includes('open_dispute_exists');
      return jsonResponse(
        {
          error: msg.includes('open_dispute_exists')
            ? 'open_dispute_exists'
            : msg.includes('open_job_or_payment_exists')
            ? 'open_job_or_payment_exists'
            : msg,
        },
        isConflict ? 409 : 400,
      );
    }

    // 2. Only AFTER SQL anonymisation succeeds, delete user files from all storage buckets
    for (const bucket of USER_BUCKETS) {
      const paths = await collectPaths(service, bucket, userId);
      if (paths.length > 0) {
        await service.storage.from(bucket).remove(paths);
      }
    }

    // 3. Delete the auth.users record (idempotent retry if this step fails transiently)
    const { error: deleteErr } = await service.auth.admin.deleteUser(userId);
    if (deleteErr) {
      return jsonResponse(
        { error: 'auth_delete_failed', detail: deleteErr.message },
        500,
      );
    }

    return jsonResponse({ deleted: true });
  } catch (err) {
    const message = err instanceof Error ? err.message : 'internal_error';
    return jsonResponse({ error: message }, 500);
  }
});
