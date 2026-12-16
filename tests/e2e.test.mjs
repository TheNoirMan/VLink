import test from 'node:test';
import assert from 'node:assert/strict';
import { createClient } from '@supabase/supabase-js';
import { loadSupabaseTestEnv } from './helpers/env.mjs';

const {
  url: SUPABASE_URL,
  anonKey: SUPABASE_ANON_KEY,
  serviceRoleKey: SUPABASE_SERVICE_ROLE_KEY,
} = loadSupabaseTestEnv();

const serviceClient = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const anonClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

async function createAuthedUser(emailPrefix, fullName) {
  const email = `${emailPrefix}.${Date.now()}.${Math.random().toString(36).slice(2, 8)}@vlink.test`;
  const password = 'TestPassword!123';

  const { data: created, error: createErr } = await serviceClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  });
  assert.ifError(createErr);
  assert.ok(created?.user?.id, `Expected user id for ${emailPrefix}`);

  const client = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { error: signInErr } = await client.auth.signInWithPassword({ email, password });
  assert.ifError(signInErr);

  return { id: created.user.id, email, client };
}

async function expectRpcError(promise, substring) {
  const { data, error } = await promise;
  assert.ok(error, `Expected RPC error (${substring}), got data=${JSON.stringify(data)}`);
  if (substring) {
    assert.match(error.message, new RegExp(substring, 'i'));
  }
  return error;
}

test('VLink end-to-end Appendix A suite (Auth Admin API + real JWTs)', async () => {
  // 1. Setup users via Auth Admin API (no direct auth.users SQL inserts)
  const admin = await createAuthedUser('admin', 'Admin');
  const cust = await createAuthedUser('cust', 'Customer');
  const m1 = await createAuthedUser('m1', 'Mech One');
  const m2 = await createAuthedUser('m2', 'Mech Two');

  const { error: adminPromoErr } = await serviceClient
    .from('profiles')
    .update({ role: 'admin' })
    .eq('id', admin.id);
  assert.ifError(adminPromoErr);

  const { data: profilesData, error: profErr } = await serviceClient
    .from('profiles')
    .select('id')
    .in('id', [admin.id, cust.id, m1.id, m2.id]);
  assert.ifError(profErr);
  assert.equal(profilesData.length, 4, 'All 4 profiles auto-created by trigger');

  // 2. Mechanics apply, admin approves / rejects / re-approves
  assert.ifError(
    (
      await m1.client.rpc('become_mechanic', {
        p_shop_name: 'One Garage',
        p_experience_years: 5,
        p_vehicle_types: ['bike', 'car'],
        p_phone: '9000000001',
      })
    ).error,
  );
  assert.ifError(
    (
      await m2.client.rpc('become_mechanic', {
        p_shop_name: 'Two Garage',
        p_experience_years: 3,
        p_vehicle_types: ['bike'],
        p_phone: '9000000002',
      })
    ).error,
  );

  assert.ifError(
    (
      await admin.client.rpc('admin_set_mechanic_status', {
        p_mechanic_id: m1.id,
        p_status: 'approved',
      })
    ).error,
  );
  assert.ifError(
    (
      await admin.client.rpc('admin_set_mechanic_status', {
        p_mechanic_id: m2.id,
        p_status: 'approved',
      })
    ).error,
  );
  assert.ifError(
    (
      await admin.client.rpc('admin_set_mechanic_status', {
        p_mechanic_id: m2.id,
        p_status: 'rejected',
      })
    ).error,
  );
  assert.ifError(
    (
      await admin.client.rpc('admin_set_mechanic_status', {
        p_mechanic_id: m2.id,
        p_status: 'approved',
      })
    ).error,
  );

  // Non-admin tries admin function -> expect admin_only
  await expectRpcError(
    cust.client.rpc('admin_set_mechanic_status', {
      p_mechanic_id: m1.id,
      p_status: 'suspended',
    }),
    'admin_only',
  );

  // 3. Rate cards (band enforcement + quote service price forced null)
  const { data: services, error: svcErr } = await admin.client
    .from('services')
    .select('id, code');
  assert.ifError(svcErr);
  const punctureId = services.find((s) => s.code === 'puncture').id;
  const generalId = services.find((s) => s.code === 'general_repair').id;

  const { error: badRateErr } = await m1.client.from('mechanic_rate_card').insert({
    mechanic_id: m1.id,
    service_id: punctureId,
    vehicle_type: 'bike',
    price: 1000,
  });
  assert.ok(badRateErr, 'Expected out-of-band price error');
  assert.match(badRateErr.message, /price_out_of_band/);

  assert.ifError(
    (
      await m1.client.from('mechanic_rate_card').insert([
        { mechanic_id: m1.id, service_id: punctureId, vehicle_type: 'bike', price: 250 },
        { mechanic_id: m1.id, service_id: generalId, vehicle_type: 'bike', price: 999 },
      ])
    ).error,
  );
  assert.ifError(
    (
      await m2.client.from('mechanic_rate_card').insert([
        { mechanic_id: m2.id, service_id: punctureId, vehicle_type: 'bike', price: 300 },
        { mechanic_id: m2.id, service_id: generalId, vehicle_type: 'bike', price: null },
      ])
    ).error,
  );

  const { data: m1QuoteCard } = await m1.client
    .from('mechanic_rate_card')
    .select('price')
    .eq('mechanic_id', m1.id)
    .eq('service_id', generalId)
    .single();
  assert.equal(m1QuoteCard.price, null, 'Quote service rate card price forced to null');

  // 4. Mechanics go online with locations
  assert.ifError((await m1.client.rpc('update_my_location', { p_lat: 13.0, p_lng: 80.0 })).error);
  assert.ifError((await m1.client.rpc('set_online', { p_online: true })).error);
  assert.ifError((await m2.client.rpc('update_my_location', { p_lat: 13.03, p_lng: 80.03 })).error);
  assert.ifError((await m2.client.rpc('set_online', { p_online: true })).error);

  // 5. Customer adds vehicle and requests a puncture repair
  const { data: vehicle, error: vehErr } = await cust.client
    .from('vehicles')
    .insert({ owner_id: cust.id, type: 'bike', make: 'Honda', model: 'Shine' })
    .select('id')
    .single();
  assert.ifError(vehErr);

  const { data: jobId, error: reqErr } = await cust.client.rpc('request_job', {
    p_vehicle_id: vehicle.id,
    p_service_id: punctureId,
    p_lat: 13.0005,
    p_lng: 80.0005,
    p_address: 'Test road',
    p_note: 'flat rear tyre',
  });
  assert.ifError(reqErr);
  assert.ok(jobId);

  // Second request while one is open -> expect active_job_exists
  await expectRpcError(
    cust.client.rpc('request_job', {
      p_vehicle_id: vehicle.id,
      p_service_id: punctureId,
      p_lat: 13.0005,
      p_lng: 80.0005,
    }),
    'active_job_exists',
  );

  // 6. m1 and m2 inbox + privacy before accept
  const { data: m1Inbox, error: m1InboxErr } = await m1.client.rpc('nearby_requests');
  assert.ifError(m1InboxErr);
  assert.equal(m1Inbox.length, 1);
  assert.equal(Number(m1Inbox[0].offered_price), 250);
  assert.equal(Number(m1Inbox[0].approx_lat), 13.0);

  const { data: m2Inbox, error: m2InboxErr } = await m2.client.rpc('nearby_requests');
  assert.ifError(m2InboxErr);
  assert.equal(m2Inbox.length, 1);
  assert.equal(Number(m2Inbox[0].offered_price), 300);

  const { data: m2VisibleJobs } = await m2.client.from('jobs').select('id').eq('id', jobId);
  assert.equal(m2VisibleJobs.length, 0, 'm2 cannot read job row before accepting');

  // 7. m1 accepts; m2 loses race
  const { data: acceptedJob, error: accErr } = await m1.client.rpc('accept_job', {
    p_job_id: jobId,
  });
  assert.ifError(accErr);
  assert.equal(acceptedJob.status, 'accepted');
  assert.equal(Number(acceptedJob.agreed_price), 250);
  assert.equal(Number(acceptedJob.commission_pct), 10);

  await expectRpcError(
    m2.client.rpc('accept_job', { p_job_id: jobId }),
    'no_valid_offer|job_already_taken',
  );

  // 8. start_travel inside confirm window fails; customer confirms
  await expectRpcError(
    m1.client.rpc('start_travel', { p_job_id: jobId }),
    'confirm_window_active_or_invalid',
  );
  const { data: confirmedJob, error: confErr } = await cust.client.rpc('customer_confirm_job', {
    p_job_id: jobId,
  });
  assert.ifError(confErr);
  assert.equal(confirmedJob.status, 'en_route');

  // Profile visibility between job participants
  const { data: mechProfile } = await cust.client
    .from('profiles')
    .select('full_name, phone')
    .eq('id', m1.id)
    .single();
  assert.equal(mechProfile.phone, '9000000001');
  const { data: custProfile } = await m1.client
    .from('profiles')
    .select('full_name')
    .eq('id', cust.id)
    .single();
  assert.equal(custProfile.full_name, 'Customer');

  // 9. Chat RLS
  assert.ifError(
    (await m1.client.from('messages').insert({ job_id: jobId, sender_id: m1.id, body: 'On my way' }))
      .error,
  );
  assert.ifError(
    (
      await cust.client
        .from('messages')
        .insert({ job_id: jobId, sender_id: cust.id, body: 'Thanks' })
    ).error,
  );
  const { error: spoofMsgErr } = await cust.client
    .from('messages')
    .insert({ job_id: jobId, sender_id: m2.id, body: 'spoof' });
  assert.ok(spoofMsgErr, 'Expected RLS error when spoofing sender_id');

  // 10. Arrival (geofence) + fixed-price service + online payment + idempotency
  assert.ifError((await m1.client.rpc('update_my_location', { p_lat: 13.0003, p_lng: 80.0003 })).error);
  const { data: arrivedJob, error: arrErr } = await m1.client.rpc('mark_arrived', {
    p_job_id: jobId,
  });
  assert.ifError(arrErr);
  assert.equal(arrivedJob.status, 'arrived');

  const { data: inSvcJob, error: beginErr } = await m1.client.rpc('begin_service', {
    p_job_id: jobId,
  });
  assert.ifError(beginErr);
  assert.equal(inSvcJob.status, 'in_service');

  const { data: compJob, error: compErr } = await m1.client.rpc('complete_job', {
    p_job_id: jobId,
  });
  assert.ifError(compErr);
  assert.equal(compJob.status, 'completed');
  assert.equal(Number(compJob.final_amount), 250);

  const order1 = `order_TEST1_${Date.now()}`;
  const pay1 = `pay_TEST1_${Date.now()}`;
  assert.ifError(
    (
      await serviceClient.from('payments').insert({
        job_id: jobId,
        kind: 'job',
        method: 'online',
        amount: 250,
        razorpay_order_id: order1,
      })
    ).error,
  );
  const { data: rec1 } = await serviceClient.rpc('record_online_payment', {
    p_razorpay_order_id: order1,
    p_razorpay_payment_id: pay1,
    p_amount_paise: 25000,
  });
  assert.equal(rec1, 'ok');
  const { data: recDup } = await serviceClient.rpc('record_online_payment', {
    p_razorpay_order_id: order1,
    p_razorpay_payment_id: pay1,
    p_amount_paise: 25000,
  });
  assert.equal(recDup, 'already_processed');

  // Ledger append-only enforcement (even service_role blocked by trigger)
  const { error: ledUpdErr } = await serviceClient
    .from('earnings_ledger')
    .update({ net_amount: 9999 })
    .eq('mechanic_id', m1.id);
  assert.ok(ledUpdErr, 'earnings_ledger UPDATE must be blocked by trigger');
  const { error: ledDelErr } = await serviceClient
    .from('earnings_ledger')
    .delete()
    .eq('mechanic_id', m1.id);
  assert.ok(ledDelErr, 'earnings_ledger DELETE must be blocked by trigger');

  // 11. Review + rating trigger
  const { data: revId, error: revErr } = await cust.client.rpc('submit_review', {
    p_job_id: jobId,
    p_rating: 5,
    p_comment: 'Great and quick',
  });
  assert.ifError(revErr);
  assert.ok(revId);
  await expectRpcError(
    cust.client.rpc('submit_review', { p_job_id: jobId, p_rating: 4, p_comment: 'again' }),
    'already_reviewed',
  );
  const { data: m1AfterRev } = await m1.client
    .from('mechanics')
    .select('rating_avg, rating_count, completed_jobs_count')
    .eq('user_id', m1.id)
    .single();
  assert.equal(Number(m1AfterRev.rating_avg), 5);
  assert.equal(m1AfterRev.rating_count, 1);
  assert.equal(m1AfterRev.completed_jobs_count, 1);

  // 12. JOB 2: quote flow + extra items + cash + customer cash declaration mismatch
  const { data: job2, error: j2Err } = await cust.client.rpc('request_job', {
    p_vehicle_id: vehicle.id,
    p_service_id: generalId,
    p_lat: 13.0005,
    p_lng: 80.0005,
  });
  assert.ifError(j2Err);
  assert.ifError((await m1.client.rpc('accept_job', { p_job_id: job2 })).error);
  assert.ifError((await cust.client.rpc('customer_confirm_job', { p_job_id: job2 })).error);
  assert.ifError((await m1.client.rpc('mark_arrived', { p_job_id: job2 })).error);
  await expectRpcError(m1.client.rpc('begin_service', { p_job_id: job2 }), 'invalid_state');
  assert.ifError((await m1.client.rpc('start_inspection', { p_job_id: job2 })).error);
  assert.ifError(
    (
      await m1.client.rpc('submit_quote', {
        p_job_id: job2,
        p_items: [
          { kind: 'labour', description: 'Chain adjust', qty: 1, unit_price: 150 },
          { kind: 'part', description: 'Chain lube', qty: 2, unit_price: 40 },
        ],
      })
    ).error,
  );
  assert.ifError(
    (await cust.client.rpc('respond_quote', { p_job_id: job2, p_approve: true })).error,
  );
  assert.ifError(
    (
      await m1.client.rpc('add_extra_items', {
        p_job_id: job2,
        p_items: [{ description: 'Brake pad', qty: 1, unit_price: 300 }],
      })
    ).error,
  );
  await expectRpcError(m1.client.rpc('complete_job', { p_job_id: job2 }), 'pending_items');
  assert.ifError(
    (await cust.client.rpc('respond_extra_items', { p_job_id: job2, p_approve: false })).error,
  );
  const { data: compJob2, error: c2Err } = await m1.client.rpc('complete_job', { p_job_id: job2 });
  assert.ifError(c2Err);
  assert.equal(Number(compJob2.final_amount), 230);

  const { data: cashJob2, error: cashErr } = await m1.client.rpc('mechanic_confirm_cash', {
    p_job_id: job2,
    p_amount_received: 230,
  });
  assert.ifError(cashErr);
  assert.equal(cashJob2.status, 'paid');
  assert.equal(cashJob2.payment_status, 'paid');

  assert.ifError(
    (await cust.client.rpc('customer_declare_cash', { p_job_id: job2, p_amount: 260 })).error,
  );

  const { data: m1Bal } = await m1.client
    .from('mechanic_balances')
    .select('balance')
    .eq('mechanic_id', m1.id)
    .single();
  // 225 online net - 23 cash commission = 202
  assert.equal(Number(m1Bal.balance), 202);

  // 13. JOB 3: m2 accepts, customer cancels after arrival -> distance fee + block + fee payment
  const { data: job3, error: j3Err } = await cust.client.rpc('request_job', {
    p_vehicle_id: vehicle.id,
    p_service_id: punctureId,
    p_lat: 13.0005,
    p_lng: 80.0005,
  });
  assert.ifError(j3Err);
  assert.ifError((await m1.client.rpc('set_online', { p_online: false })).error);
  assert.ifError((await m2.client.rpc('accept_job', { p_job_id: job3 })).error);
  assert.ifError((await cust.client.rpc('customer_confirm_job', { p_job_id: job3 })).error);
  assert.ifError((await m2.client.rpc('update_my_location', { p_lat: 13.0004, p_lng: 80.0004 })).error);
  assert.ifError((await m2.client.rpc('mark_arrived', { p_job_id: job3 })).error);

  const { data: cancelledJob3, error: can3Err } = await cust.client.rpc('cancel_job', {
    p_job_id: job3,
    p_reason: 'changed my mind',
  });
  assert.ifError(can3Err);
  assert.ok(Number(cancelledJob3.cancel_fee_amount) > 0);

  await expectRpcError(
    cust.client.rpc('request_job', {
      p_vehicle_id: vehicle.id,
      p_service_id: punctureId,
      p_lat: 13.0005,
      p_lng: 80.0005,
    }),
    'unpaid_cancellation_fee',
  );

  const { data: feeDue } = await cust.client
    .from('customer_fees_due')
    .select('id, job_id, amount, status')
    .eq('customer_id', cust.id)
    .eq('status', 'open')
    .single();
  assert.equal(feeDue.status, 'open');

  const feeOrder = `order_FEE1_${Date.now()}`;
  const feePay = `pay_FEE1_${Date.now()}`;
  assert.ifError(
    (
      await serviceClient.from('payments').insert({
        job_id: feeDue.job_id,
        kind: 'cancellation_fee',
        method: 'online',
        amount: feeDue.amount,
        razorpay_order_id: feeOrder,
        fee_due_id: feeDue.id,
      })
    ).error,
  );
  const { data: feeRec } = await serviceClient.rpc('record_online_payment', {
    p_razorpay_order_id: feeOrder,
    p_razorpay_payment_id: feePay,
    p_amount_paise: Math.round(Number(feeDue.amount) * 100),
  });
  assert.equal(feeRec, 'ok');

  // 14. JOB 4: m2 cool-down, m1 accepts then cancels -> job returns to pool without m1
  assert.ifError((await m1.client.rpc('set_online', { p_online: true })).error);
  assert.ifError((await m1.client.rpc('update_my_location', { p_lat: 13.0, p_lng: 80.0 })).error);
  assert.ifError((await m2.client.rpc('update_my_location', { p_lat: 13.0, p_lng: 80.0 })).error);

  const { data: job4, error: j4Err } = await cust.client.rpc('request_job', {
    p_vehicle_id: vehicle.id,
    p_service_id: punctureId,
    p_lat: 13.0005,
    p_lng: 80.0005,
  });
  assert.ifError(j4Err);

  const { data: m2CoolOffers } = await m2.client.rpc('nearby_requests');
  assert.equal(
    m2CoolOffers.filter((o) => o.job_id === job4).length,
    0,
    'm2 must be excluded during 10-min cool-down',
  );
  const { data: m1Offers } = await m1.client.rpc('nearby_requests');
  assert.equal(m1Offers.filter((o) => o.job_id === job4).length, 1);

  assert.ifError((await m1.client.rpc('accept_job', { p_job_id: job4 })).error);
  const { data: m1Cancelled4, error: m1CanErr } = await m1.client.rpc('cancel_job', {
    p_job_id: job4,
    p_reason: 'my bike broke',
  });
  assert.ifError(m1CanErr);
  assert.equal(m1Cancelled4.status, 'requested');
  assert.equal(m1Cancelled4.mechanic_id, null);
  assert.deepEqual(m1Cancelled4.rejected_mechanic_ids, [m1.id]);

  const { data: m1OffersAfter } = await m1.client.rpc('nearby_requests');
  assert.equal(m1OffersAfter.filter((o) => o.job_id === job4).length, 0);

  const { data: custCan4, error: custCan4Err } = await cust.client.rpc('cancel_job', {
    p_job_id: job4,
    p_reason: 'no longer needed',
  });
  assert.ifError(custCan4Err);
  assert.equal(custCan4.status, 'cancelled');
  assert.equal(Number(custCan4.cancel_fee_amount), 0);

  // 15. Sweeps: expire stale request
  const { data: job5, error: j5Err } = await cust.client.rpc('request_job', {
    p_vehicle_id: vehicle.id,
    p_service_id: punctureId,
    p_lat: 13.0005,
    p_lng: 80.0005,
  });
  assert.ifError(j5Err);
  assert.ifError(
    (
      await serviceClient
        .from('jobs')
        .update({ expires_at: new Date(Date.now() - 60_000).toISOString() })
        .eq('id', job5)
    ).error,
  );
  assert.ifError((await serviceClient.rpc('run_job_sweeps')).error);
  const { data: job5After } = await serviceClient
    .from('jobs')
    .select('status')
    .eq('id', job5)
    .single();
  assert.equal(job5After.status, 'expired');

  // 16. SECURITY CHECKS
  assert.ok(
    (await m1.client.from('jobs').update({ final_amount: 1 }).eq('id', jobId)).error,
    'm1 cannot update jobs',
  );
  assert.ok(
    (
      await m1.client
        .from('mechanics')
        .update({ status: 'approved', rating_avg: 5 })
        .eq('user_id', m1.id)
    ).error,
    'm1 cannot update mechanics.status or rating_avg',
  );
  assert.ok(
    (await m1.client.from('profiles').update({ role: 'admin' }).eq('id', m1.id)).error,
    'm1 cannot escalate profiles.role',
  );
  assert.ok(
    (await m1.client.from('earnings_ledger').update({ net_amount: 1 }).eq('mechanic_id', m1.id))
      .error,
    'm1 cannot update earnings_ledger',
  );
  assert.ok(
    (
      await m1.client.from('earnings_ledger').insert({
        mechanic_id: m1.id,
        entry_type: 'manual_adjustment',
        net_amount: 100000,
      })
    ).error,
    'm1 cannot insert into earnings_ledger',
  );
  await expectRpcError(
    m1.client.rpc('record_online_payment', {
      p_razorpay_order_id: order1,
      p_razorpay_payment_id: 'x',
      p_amount_paise: 1,
    }),
  );
  await expectRpcError(m1.client.rpc('create_offers_for_job', { p_job_id: jobId }));
  await expectRpcError(
    m1.client.rpc('_cancel_job', { p_job_id: jobId, p_actor: m1.id, p_reason: 'x' }),
  );
  assert.ok((await m1.client.from('webhook_events').select('*')).error, 'webhook_events blocked');

  const { data: custLedger } = await cust.client.from('earnings_ledger').select('id');
  assert.equal(custLedger.length, 0);
  const { data: custFlags } = await cust.client.from('payment_flags').select('id');
  assert.equal(custFlags.length, 0);
  assert.ok(
    (
      await cust.client.from('jobs').insert({
        customer_id: cust.id,
        vehicle_type: 'bike',
        service_id: punctureId,
        requires_quote: false,
        pickup: 'POINT(80 13)',
      })
    ).error,
    'customer cannot insert into jobs directly',
  );
  assert.ok((await anonClient.from('jobs').select('id')).error, 'anon cannot read jobs');

  // 17. ADMIN: flags and payouts (create, approve, mark_paid, fail)
  const { data: flags } = await admin.client
    .from('payment_flags')
    .select('flag_type')
    .eq('job_id', job2);
  assert.equal(flags.length, 1);
  assert.equal(flags[0].flag_type, 'customer_amount_differs');

  const { data: payout1, error: p1Err } = await admin.client.rpc('admin_create_payout', {
    p_mechanic_id: m1.id,
  });
  assert.ifError(p1Err);
  assert.ifError(
    (await admin.client.rpc('admin_approve_payout', { p_payout_id: payout1 })).error,
  );
  assert.ifError(
    (
      await admin.client.rpc('admin_mark_payout_paid', {
        p_payout_id: payout1,
        p_reference: 'UPI-REF-123',
      })
    ).error,
  );
  const { data: m1BalAfterPayout } = await m1.client
    .from('mechanic_balances')
    .select('balance')
    .eq('mechanic_id', m1.id);
  assert.equal(m1BalAfterPayout.length, 0, 'All m1 entries settled into payout1');

  await expectRpcError(
    admin.client.rpc('admin_create_payout', { p_mechanic_id: m1.id }),
    'nothing_to_pay',
  );

  const { data: payout2, error: p2Err } = await admin.client.rpc('admin_create_payout', {
    p_mechanic_id: m2.id,
  });
  assert.ifError(p2Err);
  assert.ifError(
    (
      await admin.client.rpc('admin_fail_payout', {
        p_payout_id: payout2,
        p_reason: 'bank rejected',
      })
    ).error,
  );
  const { data: m2BalAfterFail } = await admin.client
    .from('mechanic_balances')
    .select('balance')
    .eq('mechanic_id', m2.id)
    .single();
  assert.ok(Number(m2BalAfterFail.balance) > 0, 'Failed payout released m2 ledger entries');

  // Location trail row check from Job 1
  const { data: trailRows } = await serviceClient
    .from('job_locations')
    .select('id')
    .eq('job_id', jobId);
  assert.ok(trailRows.length >= 1, 'Expected at least 1 location trail row for Job 1');
});
