import {
  corsHeaders,
  createServiceClient,
  createUserClient,
  jsonResponse,
} from '../_shared/utils.ts';

interface CreateOrderInput {
  job_id?: string;
  fee_due_id?: string;
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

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

  let input: CreateOrderInput;
  try {
    input = await req.json();
  } catch {
    return jsonResponse({ error: 'invalid_json' }, 400);
  }

  const hasJob = typeof input.job_id === 'string' && input.job_id.length > 0;
  const hasFee = typeof input.fee_due_id === 'string' && input.fee_due_id.length > 0;
  if (hasJob === hasFee) {
    return jsonResponse({ error: 'provide_exactly_one_of_job_id_or_fee_due_id' }, 400);
  }
  const targetId = hasJob ? input.job_id! : input.fee_due_id!;
  if (!UUID_RE.test(targetId)) {
    return jsonResponse({ error: 'invalid_uuid' }, 400);
  }

  const razorpayKeyId = Deno.env.get('RAZORPAY_KEY_ID');
  const razorpayKeySecret = Deno.env.get('RAZORPAY_KEY_SECRET');
  if (!razorpayKeyId || !razorpayKeySecret) {
    return jsonResponse({ error: 'payment_gateway_not_configured' }, 500);
  }

  try {
    const userClient = createUserClient(authHeader);
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return jsonResponse({ error: 'not_authenticated' }, 401);
    }
    const callerId = userData.user.id;
    const admin = createServiceClient();

    let jobId: string;
    let kind: 'job' | 'cancellation_fee';
    let amountInr: number;
    let feeDueId: string | null = null;

    if (hasJob) {
      jobId = input.job_id!;
      kind = 'job';

      const { data: job, error: jobErr } = await admin
        .from('jobs')
        .select('id, customer_id, status, payment_status, final_amount')
        .eq('id', jobId)
        .maybeSingle();
      if (jobErr) {
        return jsonResponse({ error: 'database_error' }, 500);
      }
      if (!job) {
        return jsonResponse({ error: 'job_not_found' }, 404);
      }
      if (job.customer_id !== callerId) {
        return jsonResponse({ error: 'not_your_job' }, 403);
      }
      if (job.status !== 'completed' || job.payment_status !== 'pending') {
        return jsonResponse({ error: 'not_awaiting_payment' }, 409);
      }

      const { data: paidPayment, error: paidErr } = await admin
        .from('payments')
        .select('id')
        .eq('job_id', jobId)
        .eq('kind', 'job')
        .eq('status', 'paid')
        .maybeSingle();
      if (paidErr) {
        return jsonResponse({ error: 'database_error' }, 500);
      }
      if (paidPayment) {
        return jsonResponse({ error: 'already_paid' }, 409);
      }

      amountInr = Number(job.final_amount);
      if (!Number.isFinite(amountInr) || amountInr <= 0) {
        return jsonResponse({ error: 'nothing_to_bill' }, 400);
      }
      if (Math.round(amountInr * 100) < 100) {
        return jsonResponse({ error: 'amount_below_minimum' }, 400);
      }

      const { data: pendingPay, error: pendErr } = await admin
        .from('payments')
        .select('razorpay_order_id, amount')
        .eq('job_id', jobId)
        .eq('kind', 'job')
        .eq('status', 'pending')
        .not('razorpay_order_id', 'is', null)
        .order('created_at', { ascending: false })
        .limit(1)
        .maybeSingle();
      if (pendErr) {
        return jsonResponse({ error: 'database_error' }, 500);
      }
      if (pendingPay?.razorpay_order_id && Number(pendingPay.amount) === amountInr) {
        const pendingPaise = Math.round(amountInr * 100);
        return jsonResponse({
          order_id: pendingPay.razorpay_order_id,
          amount: pendingPaise,
          amount_paise: pendingPaise,
          currency: 'INR',
          key_id: razorpayKeyId,
          job_id: jobId,
        });
      }
    } else {
      feeDueId = input.fee_due_id!;
      kind = 'cancellation_fee';

      const { data: fee, error: feeErr } = await admin
        .from('customer_fees_due')
        .select('id, customer_id, job_id, amount, status')
        .eq('id', feeDueId)
        .maybeSingle();
      if (feeErr) {
        return jsonResponse({ error: 'database_error' }, 500);
      }
      if (!fee) {
        return jsonResponse({ error: 'fee_not_found' }, 404);
      }
      if (fee.customer_id !== callerId) {
        return jsonResponse({ error: 'not_your_fee' }, 403);
      }
      if (fee.status !== 'open') {
        return jsonResponse({ error: 'fee_not_open' }, 409);
      }

      jobId = fee.job_id;
      amountInr = Number(fee.amount);
      if (!Number.isFinite(amountInr) || amountInr <= 0) {
        return jsonResponse({ error: 'invalid_fee_amount' }, 400);
      }
      if (Math.round(amountInr * 100) < 100) {
        return jsonResponse({ error: 'amount_below_minimum' }, 400);
      }

      const { data: pendingPay, error: pendErr } = await admin
        .from('payments')
        .select('razorpay_order_id, amount')
        .eq('fee_due_id', feeDueId)
        .eq('kind', 'cancellation_fee')
        .eq('status', 'pending')
        .not('razorpay_order_id', 'is', null)
        .order('created_at', { ascending: false })
        .limit(1)
        .maybeSingle();
      if (pendErr) {
        return jsonResponse({ error: 'database_error' }, 500);
      }
      if (pendingPay?.razorpay_order_id && Number(pendingPay.amount) === amountInr) {
        const pendingPaise = Math.round(amountInr * 100);
        return jsonResponse({
          order_id: pendingPay.razorpay_order_id,
          amount: pendingPaise,
          amount_paise: pendingPaise,
          currency: 'INR',
          key_id: razorpayKeyId,
          job_id: jobId,
        });
      }
    }

    const amountPaise = Math.round(amountInr * 100);
    if (amountPaise < 100) {
      return jsonResponse({ error: 'amount_below_minimum' }, 400);
    }
    const shortId = targetId.replace(/-/g, '').slice(0, 28);
    const receipt = `vl_${kind === 'job' ? 'j' : 'f'}_${shortId}`;

    const razorpayRes = await fetch('https://api.razorpay.com/v1/orders', {
      method: 'POST',
      headers: {
        Authorization: `Basic ${btoa(`${razorpayKeyId}:${razorpayKeySecret}`)}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        amount: amountPaise,
        currency: 'INR',
        receipt,
        notes: {
          job_id: jobId,
          kind,
          ...(feeDueId ? { fee_due_id: feeDueId } : {}),
        },
      }),
    });

    if (!razorpayRes.ok) {
      console.error('Razorpay order creation failed with status', razorpayRes.status);
      if (razorpayRes.status === 401 || razorpayRes.status === 403) {
        return jsonResponse({ error: 'razorpay_auth_failed' }, 401);
      }
      return jsonResponse({ error: 'razorpay_order_failed' }, 500);
    }

    const order = await razorpayRes.json();
    const orderId = order?.id;
    if (typeof orderId !== 'string' || !orderId) {
      return jsonResponse({ error: 'razorpay_invalid_response' }, 500);
    }

    const { error: insertErr } = await admin.from('payments').insert({
      job_id: jobId,
      kind,
      method: 'online',
      amount: amountInr,
      status: 'pending',
      razorpay_order_id: orderId,
      fee_due_id: feeDueId,
      raw: { id: order.id, amount: order.amount, currency: order.currency, receipt: order.receipt },
    });

    if (insertErr) {
      console.error('Failed to persist pending payment row', insertErr.code);
      return jsonResponse({ error: 'database_error' }, 500);
    }

    return jsonResponse({
      order_id: orderId,
      amount: amountPaise,
      amount_paise: amountPaise,
      currency: typeof order.currency === 'string' && order.currency ? order.currency : 'INR',
      key_id: razorpayKeyId,
      job_id: jobId,
    });
  } catch (err) {
    console.error('create-payment-order error', err instanceof Error ? err.message : 'unknown');
    return jsonResponse({ error: 'internal_error' }, 500);
  }
});
