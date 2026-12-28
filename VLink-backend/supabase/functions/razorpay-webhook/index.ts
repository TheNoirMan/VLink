import {
  createServiceClient,
  jsonResponse,
  timingSafeEqual,
} from '../_shared/utils.ts';

async function computeHmacSha256Hex(secret: string, body: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('HMAC', key, enc.encode(body));
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function sanitizePayload(payload: Record<string, unknown>): Record<string, unknown> {
  const paymentEntity = (payload?.payload as Record<string, Record<string, unknown>> | undefined)?.payment?.entity;
  const orderEntity = (payload?.payload as Record<string, Record<string, unknown>> | undefined)?.order?.entity;
  return {
    event: payload.event ?? null,
    created_at: payload.created_at ?? null,
    payment: paymentEntity
      ? {
          id: paymentEntity.id ?? null,
          order_id: paymentEntity.order_id ?? null,
          amount: paymentEntity.amount ?? null,
          currency: paymentEntity.currency ?? null,
          status: paymentEntity.status ?? null,
          method: paymentEntity.method ?? null,
        }
      : null,
    order: orderEntity
      ? {
          id: orderEntity.id ?? null,
          amount: orderEntity.amount ?? null,
          amount_paid: orderEntity.amount_paid ?? null,
          status: orderEntity.status ?? null,
        }
      : null,
  };
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'method_not_allowed' }, 405);
  }

  const webhookSecret = Deno.env.get('RAZORPAY_WEBHOOK_SECRET');
  if (!webhookSecret) {
    return jsonResponse({ error: 'webhook_not_configured' }, 500);
  }

  const signature = req.headers.get('x-razorpay-signature');
  const eventId = req.headers.get('x-razorpay-event-id');
  if (!signature || !eventId) {
    return jsonResponse({ error: 'missing_signature_or_event_id' }, 400);
  }

  const rawBody = await req.text();
  const expectedSig = await computeHmacSha256Hex(webhookSecret, rawBody);
  if (!timingSafeEqual(expectedSig, signature.toLowerCase())) {
    return jsonResponse({ error: 'invalid_signature' }, 400);
  }

  let payload: Record<string, unknown>;
  try {
    payload = JSON.parse(rawBody);
  } catch {
    return jsonResponse({ error: 'invalid_json' }, 400);
  }

  const eventName = typeof payload.event === 'string' ? payload.event : '';
  const admin = createServiceClient();

  const { error: eventErr } = await admin.from('webhook_events').insert({
    id: eventId,
    event: eventName || null,
    payload: sanitizePayload(payload),
  });

  if (eventErr) {
    if (eventErr.code === '23505') {
      return jsonResponse({ status: 'duplicate' }, 200);
    }
    console.error('webhook_events insert failed', eventErr.code);
    return jsonResponse({ error: 'database_error' }, 500);
  }

  try {
    const p = (payload.payload ?? {}) as Record<string, { entity?: Record<string, unknown> }>;
    const paymentEntity = p.payment?.entity;
    const orderEntity = p.order?.entity;

    let result: unknown = 'ignored';

    if (eventName === 'payment.captured' || eventName === 'order.paid') {
      const orderId = (paymentEntity?.order_id ?? orderEntity?.id) as string | undefined;
      const paymentId = paymentEntity?.id as string | undefined;
      const amountRaw = paymentEntity?.amount ?? orderEntity?.amount_paid ?? orderEntity?.amount;
      const amountPaise = typeof amountRaw === 'number' ? Math.trunc(amountRaw) : Number.NaN;

      if (!orderId || !paymentId || !Number.isFinite(amountPaise)) {
        return jsonResponse({ error: 'incomplete_payment_payload' }, 400);
      }

      const { data: rpcRes, error: rpcErr } = await admin.rpc('record_online_payment', {
        p_razorpay_order_id: orderId,
        p_razorpay_payment_id: paymentId,
        p_amount_paise: amountPaise,
      });

      if (rpcErr) {
        console.error('record_online_payment rpc failed', rpcErr.code);
        return jsonResponse({ error: 'payment_recording_failed' }, 500);
      }
      result = rpcRes;
    } else if (eventName === 'payment.failed') {
      const orderId = paymentEntity?.order_id as string | undefined;
      const paymentId = (paymentEntity?.id as string | undefined) ?? null;

      if (orderId) {
        const { error: updErr } = await admin
          .from('payments')
          .update({
            status: 'failed',
            ...(paymentId ? { razorpay_payment_id: paymentId } : {}),
          })
          .eq('razorpay_order_id', orderId)
          .eq('status', 'pending');

        if (updErr) {
          console.error('payment.failed update error', updErr.code);
          return jsonResponse({ error: 'database_error' }, 500);
        }
        result = 'marked_failed';
      }
    }

    const { error: procErr } = await admin
      .from('webhook_events')
      .update({ processed_at: new Date().toISOString() })
      .eq('id', eventId);

    if (procErr) {
      console.error('webhook_events processed_at update error', procErr.code);
      return jsonResponse({ error: 'database_error' }, 500);
    }

    return jsonResponse({ status: 'ok', result }, 200);
  } catch (err) {
    console.error('razorpay-webhook error', err instanceof Error ? err.message : 'unknown');
    return jsonResponse({ error: 'internal_error' }, 500);
  }
});
