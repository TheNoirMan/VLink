import {
  computeHmacSha256Hex,
  corsHeaders,
  createServiceClient,
  createUserClient,
  jsonResponse,
  timingSafeEqual,
} from '../_shared/utils.ts';

interface VerifyPaymentInput {
  razorpay_order_id?: unknown;
  razorpay_payment_id?: unknown;
  razorpay_signature?: unknown;
}

function nonEmptyString(value: unknown): string | null {
  return typeof value === 'string' && value.trim().length > 0 ? value.trim() : null;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'method_not_allowed' }, 405);
  }

  const authHeader = req.headers.get('Authorization');
  if (!authHeader?.startsWith('Bearer ')) {
    return jsonResponse({ error: 'not_authenticated' }, 401);
  }

  let input: VerifyPaymentInput;
  try {
    input = await req.json();
  } catch {
    return jsonResponse({ error: 'invalid_json', verified: false }, 400);
  }

  const orderId = nonEmptyString(input.razorpay_order_id);
  const paymentId = nonEmptyString(input.razorpay_payment_id);
  const signature = nonEmptyString(input.razorpay_signature);

  if (!orderId || !paymentId || !signature) {
    return jsonResponse({ error: 'missing_payment_fields', verified: false }, 400);
  }

  const razorpayKeySecret = Deno.env.get('RAZORPAY_KEY_SECRET');
  if (!razorpayKeySecret) {
    return jsonResponse({ error: 'payment_gateway_not_configured', verified: false }, 500);
  }

  try {
    const userClient = createUserClient(authHeader);
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return jsonResponse({ error: 'not_authenticated', verified: false }, 401);
    }
    const callerId = userData.user.id;
    const admin = createServiceClient();

    const { data: payment, error: payErr } = await admin
      .from('payments')
      .select('id, job_id, kind, amount, status, fee_due_id')
      .eq('razorpay_order_id', orderId)
      .maybeSingle();

    if (payErr) {
      console.error('verify-payment lookup failed', payErr.code);
      return jsonResponse({ error: 'database_error', verified: false }, 500);
    }
    if (!payment) {
      return jsonResponse({ error: 'order_not_found', verified: false }, 404);
    }

    const { data: job, error: jobErr } = await admin
      .from('jobs')
      .select('customer_id')
      .eq('id', payment.job_id)
      .maybeSingle();

    if (jobErr) {
      console.error('verify-payment job lookup failed', jobErr.code);
      return jsonResponse({ error: 'database_error', verified: false }, 500);
    }
    if (!job || job.customer_id !== callerId) {
      return jsonResponse({ error: 'not_your_payment', verified: false }, 403);
    }

    const expectedSig = await computeHmacSha256Hex(
      razorpayKeySecret,
      `${orderId}|${paymentId}`,
    );
    if (!timingSafeEqual(expectedSig, signature.toLowerCase())) {
      return jsonResponse({ error: 'invalid_signature', verified: false }, 400);
    }

    const amountPaise = Math.round(Number(payment.amount) * 100);
    const { data: rpcRes, error: rpcErr } = await admin.rpc('record_online_payment', {
      p_razorpay_order_id: orderId,
      p_razorpay_payment_id: paymentId,
      p_amount_paise: amountPaise,
    });

    if (rpcErr) {
      console.error('record_online_payment rpc failed', rpcErr.code);
      return jsonResponse({ error: 'payment_recording_failed', verified: false }, 500);
    }

    if (rpcRes === 'amount_mismatch' || rpcRes === 'unknown_order') {
      return jsonResponse({ error: rpcRes, verified: false }, 400);
    }

    return jsonResponse({
      verified: true,
      status: 'paid',
      order_id: orderId,
      payment_id: paymentId,
      result: rpcRes,
    });
  } catch (err) {
    console.error('verify-payment error', err instanceof Error ? err.message : 'unknown');
    return jsonResponse({ error: 'internal_error', verified: false }, 500);
  }
});
