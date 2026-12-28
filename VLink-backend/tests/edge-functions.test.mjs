import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import { loadSupabaseTestEnv } from './helpers/env.mjs';

const {
  url: SUPABASE_URL,
  anonKey: SUPABASE_ANON_KEY,
  serviceRoleKey: SUPABASE_SERVICE_ROLE_KEY,
} = loadSupabaseTestEnv();
const RAZORPAY_WEBHOOK_SECRET = process.env.RAZORPAY_WEBHOOK_SECRET;
const PUSH_WEBHOOK_SECRET = process.env.PUSH_WEBHOOK_SECRET;

const serviceClient = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function signRazorpay(secret, rawBody) {
  return crypto.createHmac('sha256', secret).update(rawBody).digest('hex');
}

test('create-payment-order rejects unauthenticated and invalid payloads', async () => {
  const unauthRes = await fetch(`${SUPABASE_URL}/functions/v1/create-payment-order`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: SUPABASE_ANON_KEY },
    body: JSON.stringify({ job_id: '00000000-0000-0000-0000-000000000000' }),
  });
  assert.equal(unauthRes.status, 401);

  const email = `ef_user.${Date.now()}@vlink.test`;
  const password = 'TestPassword!123';
  const { error: createErr } = await serviceClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
  });
  assert.ifError(createErr);

  const userClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: signInData, error: signInErr } = await userClient.auth.signInWithPassword({
    email,
    password,
  });
  assert.ifError(signInErr);
  const jwt = signInData.session.access_token;

  const badBodyRes = await fetch(`${SUPABASE_URL}/functions/v1/create-payment-order`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${jwt}`,
    },
    body: JSON.stringify({}),
  });
  assert.equal(badBodyRes.status, 400);
});

test('verify-payment rejects unauthenticated, missing fields, and unknown orders', async () => {
  const unauthRes = await fetch(`${SUPABASE_URL}/functions/v1/verify-payment`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: SUPABASE_ANON_KEY },
    body: JSON.stringify({
      razorpay_order_id: 'order_test_1',
      razorpay_payment_id: 'pay_test_1',
      razorpay_signature: 'deadbeef',
    }),
  });
  assert.equal(unauthRes.status, 401);

  const email = `vp_user.${Date.now()}@vlink.test`;
  const password = 'TestPassword!123';
  const { error: createErr } = await serviceClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
  });
  assert.ifError(createErr);

  const userClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: signInData, error: signInErr } = await userClient.auth.signInWithPassword({
    email,
    password,
  });
  assert.ifError(signInErr);
  const jwt = signInData.session.access_token;

  const missingRes = await fetch(`${SUPABASE_URL}/functions/v1/verify-payment`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${jwt}`,
    },
    body: JSON.stringify({ razorpay_order_id: 'order_test_1' }),
  });
  assert.equal(missingRes.status, 400);

  const unknownOrderRes = await fetch(`${SUPABASE_URL}/functions/v1/verify-payment`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${jwt}`,
    },
    body: JSON.stringify({
      razorpay_order_id: `order_missing_${Date.now()}`,
      razorpay_payment_id: 'pay_test_1',
      razorpay_signature: 'deadbeef',
    }),
  });
  assert.equal(unknownOrderRes.status, 404);
});

test('razorpay-webhook verifies signature, enforces idempotency, and handles payment.failed', async (t) => {
  if (!RAZORPAY_WEBHOOK_SECRET) {
    t.skip('RAZORPAY_WEBHOOK_SECRET not set in test environment');
    return;
  }

  const badSigRes = await fetch(`${SUPABASE_URL}/functions/v1/razorpay-webhook`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-razorpay-signature': 'deadbeef',
      'x-razorpay-event-id': `evt_bad_${Date.now()}`,
    },
    body: JSON.stringify({ event: 'payment.captured' }),
  });
  assert.equal(badSigRes.status, 400);

  const evtId = `evt_test_${Date.now()}`;
  const rawBody = JSON.stringify({
    event: 'payment.failed',
    payload: {
      payment: {
        entity: {
          id: `pay_fail_${Date.now()}`,
          order_id: `order_nonexistent_${Date.now()}`,
          amount: 25000,
        },
      },
    },
  });
  const sig = signRazorpay(RAZORPAY_WEBHOOK_SECRET, rawBody);

  const okRes = await fetch(`${SUPABASE_URL}/functions/v1/razorpay-webhook`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-razorpay-signature': sig,
      'x-razorpay-event-id': evtId,
    },
    body: rawBody,
  });
  assert.equal(okRes.status, 200);
  const okJson = await okRes.json();
  assert.equal(okJson.status, 'ok');

  const dupRes = await fetch(`${SUPABASE_URL}/functions/v1/razorpay-webhook`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-razorpay-signature': sig,
      'x-razorpay-event-id': evtId,
    },
    body: rawBody,
  });
  assert.equal(dupRes.status, 200);
  const dupJson = await dupRes.json();
  assert.equal(dupJson.status, 'duplicate');
});

test('send-push rejects unauthorized requests and handles zero-token users', async (t) => {
  if (!PUSH_WEBHOOK_SECRET) {
    t.skip('PUSH_WEBHOOK_SECRET not set in test environment');
    return;
  }

  const badRes = await fetch(`${SUPABASE_URL}/functions/v1/send-push`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-webhook-secret': 'wrong-secret',
    },
    body: JSON.stringify({ record: { id: '00000000-0000-0000-0000-000000000000', user_id: '00000000-0000-0000-0000-000000000000', title: 'Test' } }),
  });
  assert.equal(badRes.status, 401);

  const email = `push_user.${Date.now()}@vlink.test`;
  const { data: userRes, error: uErr } = await serviceClient.auth.admin.createUser({
    email,
    password: 'TestPassword!123',
    email_confirm: true,
  });
  assert.ifError(uErr);

  const { data: notif, error: nErr } = await serviceClient
    .from('notifications')
    .insert({ user_id: userRes.user.id, title: 'Hello', body: 'Test push' })
    .select('id, user_id, title, body, data')
    .single();
  assert.ifError(nErr);

  const okRes = await fetch(`${SUPABASE_URL}/functions/v1/send-push`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-webhook-secret': PUSH_WEBHOOK_SECRET,
    },
    body: JSON.stringify({ type: 'INSERT', table: 'notifications', record: notif }),
  });
  assert.equal(okRes.status, 200);
  const okJson = await okRes.json();
  assert.equal(okJson.sent, 0);
});
