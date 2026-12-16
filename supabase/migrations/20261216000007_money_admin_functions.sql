-- 007_money_admin_functions.sql
set search_path = public, extensions;

-- ---------------------------------------------------------------------------
-- MODEL 2: CASH. Mechanic confirms he received the cash.
-- Commission is always computed on final_amount (what the customer approved in the app),
-- so the mechanic cannot lower VLink's fee by under-reporting. The commission becomes a NEGATIVE
-- ledger entry, which is netted against his future online earnings.
-- ---------------------------------------------------------------------------
create or replace function public.mechanic_confirm_cash(p_job_id uuid, p_amount_received numeric default null)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_job public.jobs; v_comm numeric(10,2); v_pay uuid;
begin
  select * into v_job from public.jobs where id = p_job_id and mechanic_id = v_uid for update;
  if not found then raise exception 'job_not_found'; end if;
  if v_job.status <> 'completed' or v_job.payment_status <> 'pending' then raise exception 'not_awaiting_payment'; end if;

  v_comm := round(v_job.final_amount * v_job.commission_pct / 100, 2);
  insert into public.payments (job_id, kind, method, amount, status, paid_at, raw)
  values (p_job_id, 'job', 'cash', v_job.final_amount, 'paid', now(),
          jsonb_build_object('mechanic_reported_amount', p_amount_received))
  returning id into v_pay;

  insert into public.earnings_ledger (mechanic_id, job_id, payment_id, entry_type,
                                      gross_amount, commission_amount, net_amount, note, created_by)
  values (v_uid, p_job_id, v_pay, 'cash_job_commission', v_job.final_amount, v_comm, -v_comm,
          'Cash job: commission owed to VLink', v_uid);

  update public.jobs set payment_method = 'cash', payment_status = 'paid', status = 'paid', paid_at = now(),
         mechanic_reported_cash = p_amount_received
   where id = p_job_id returning * into v_job;
  update public.mechanics set completed_jobs_count = completed_jobs_count + 1 where user_id = v_uid;

  if p_amount_received is not null and p_amount_received <> v_job.final_amount then
    insert into public.payment_flags (job_id, flag_type, details)
    values (p_job_id, 'cash_amount_differs',
            jsonb_build_object('final_amount', v_job.final_amount, 'mechanic_reported', p_amount_received));
  end if;
  perform public.notify(v_job.customer_id, 'Cash payment recorded',
    'Please confirm the amount you paid.', jsonb_build_object('type','cash_recorded','job_id', p_job_id));
  return v_job;
end $$;

-- customer double-checks a cash payment (catches off-the-record extra charges)
create or replace function public.customer_declare_cash(p_job_id uuid, p_amount numeric)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs;
begin
  select * into v_job from public.jobs
   where id = p_job_id and customer_id = auth.uid() and payment_method = 'cash' and status = 'paid' for update;
  if not found then raise exception 'invalid_state'; end if;
  if v_job.customer_declared_at is not null then raise exception 'already_declared'; end if;
  if v_job.paid_at < now() - make_interval(hours => public.setting_num('cash_declaration_window_hours')::integer) then
    raise exception 'declaration_window_closed';
  end if;
  update public.jobs set customer_declared_amount = p_amount, customer_declared_at = now() where id = p_job_id;
  if p_amount <> v_job.final_amount then
    insert into public.payment_flags (job_id, flag_type, details)
    values (p_job_id, 'customer_amount_differs',
            jsonb_build_object('final_amount', v_job.final_amount, 'customer_declared', p_amount));
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- MODEL 1: ONLINE. Called ONLY by the razorpay-webhook Edge Function (service role).
-- Idempotent: calling it twice for the same order does nothing the second time.
-- ---------------------------------------------------------------------------
create or replace function public.record_online_payment(
  p_razorpay_order_id text, p_razorpay_payment_id text, p_amount_paise bigint)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare v_pay public.payments; v_job public.jobs; v_comm numeric(10,2);
begin
  select * into v_pay from public.payments where razorpay_order_id = p_razorpay_order_id for update;
  if not found then return 'unknown_order'; end if;
  if v_pay.status = 'paid' then return 'already_processed'; end if;
  if (v_pay.amount * 100)::bigint <> p_amount_paise then
    insert into public.payment_flags (job_id, flag_type, details)
    values (v_pay.job_id, 'online_amount_mismatch',
            jsonb_build_object('expected_paise', (v_pay.amount * 100)::bigint, 'received_paise', p_amount_paise,
                               'razorpay_payment_id', p_razorpay_payment_id));
    return 'amount_mismatch';
  end if;

  update public.payments set status = 'paid', razorpay_payment_id = p_razorpay_payment_id, paid_at = now()
   where id = v_pay.id;
  select * into v_job from public.jobs where id = v_pay.job_id for update;

  if v_pay.kind = 'job' then
    v_comm := round(v_pay.amount * v_job.commission_pct / 100, 2);
    insert into public.earnings_ledger (mechanic_id, job_id, payment_id, entry_type,
                                        gross_amount, commission_amount, net_amount, note)
    values (v_job.mechanic_id, v_job.id, v_pay.id, 'job_earning', v_pay.amount, v_comm, v_pay.amount - v_comm, 'Online payment');
    update public.jobs set payment_method = 'online', payment_status = 'paid', status = 'paid', paid_at = now()
     where id = v_job.id;
    update public.mechanics set completed_jobs_count = completed_jobs_count + 1 where user_id = v_job.mechanic_id;
    perform public.notify(v_job.mechanic_id, 'Payment received', '₹' || (v_pay.amount - v_comm) || ' added to your earnings.',
      jsonb_build_object('type','payment_received','job_id', v_job.id));
    perform public.notify(v_job.customer_id, 'Payment successful', 'Thank you! Rate your mechanic.',
      jsonb_build_object('type','payment_ok','job_id', v_job.id));
  else
    update public.customer_fees_due set status = 'paid', settled_at = now() where id = v_pay.fee_due_id;
    v_comm := round(v_pay.amount * public.setting_num('cancel_fee_commission_pct') / 100, 2);
    insert into public.earnings_ledger (mechanic_id, job_id, payment_id, entry_type,
                                        gross_amount, commission_amount, net_amount, note)
    values (v_job.mechanic_id, v_job.id, v_pay.id, 'cancellation_fee_earning', v_pay.amount, v_comm, v_pay.amount - v_comm,
            'Customer cancellation fee');
    perform public.notify(v_job.mechanic_id, 'Cancellation fee received', null,
      jsonb_build_object('type','fee_received','job_id', v_job.id));
  end if;
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------
-- REVIEWS
-- ---------------------------------------------------------------------------
create or replace function public.submit_review(p_job_id uuid, p_rating smallint, p_comment text default null)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs; v_id uuid;
begin
  select * into v_job from public.jobs where id = p_job_id and customer_id = auth.uid() and status = 'paid';
  if not found then raise exception 'job_not_reviewable'; end if;
  insert into public.reviews (job_id, customer_id, mechanic_id, rating, comment)
  values (p_job_id, v_job.customer_id, v_job.mechanic_id, p_rating, nullif(btrim(p_comment), ''))
  returning id into v_id;
  perform public.notify(v_job.mechanic_id, 'New review', p_rating || ' stars',
    jsonb_build_object('type','review','review_id', v_id));
  return v_id;
exception when unique_violation then
  raise exception 'already_reviewed';
end $$;

create or replace function public.reply_to_review(p_review_id uuid, p_reply text)
returns void language sql security definer set search_path = public as $$
  update public.reviews set mechanic_reply = left(btrim(p_reply), 1000), replied_at = now()
   where id = p_review_id and mechanic_id = auth.uid();
$$;

-- ---------------------------------------------------------------------------
-- ADMIN FUNCTIONS (every one checks is_admin() and writes admin_actions)
-- ---------------------------------------------------------------------------
create or replace function public._require_admin()
returns uuid language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'admin_only'; end if;
  return auth.uid();
end $$;

create or replace function public.admin_set_mechanic_status(p_mechanic_id uuid, p_status public.mechanic_status, p_note text default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_admin uuid := public._require_admin();
begin
  update public.mechanics
     set status = p_status,
         is_online = case when p_status = 'approved' then is_online else false end,
         approved_at = case when p_status = 'approved' then now() else approved_at end,
         approved_by = case when p_status = 'approved' then v_admin else approved_by end
   where user_id = p_mechanic_id;
  if not found then raise exception 'mechanic_not_found'; end if;
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (v_admin, 'set_mechanic_status', 'mechanic', p_mechanic_id::text, jsonb_build_object('status', p_status, 'note', p_note));
  perform public.notify(p_mechanic_id, 'Account ' || p_status::text, p_note, jsonb_build_object('type','mechanic_status'));
end $$;

create or replace function public.admin_block_user(p_user_id uuid, p_blocked boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin();
begin
  update public.profiles set is_blocked = p_blocked where id = p_user_id;
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (v_admin, 'block_user', 'profile', p_user_id::text, jsonb_build_object('blocked', p_blocked));
end $$;

create or replace function public.admin_waive_fee(p_fee_id uuid, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin();
begin
  update public.customer_fees_due set status = 'waived', settled_at = now(), note = p_note
   where id = p_fee_id and status = 'open';
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (v_admin, 'waive_fee', 'customer_fee', p_fee_id::text, jsonb_build_object('note', p_note));
end $$;

create or replace function public.admin_resolve_flag(p_flag_id uuid, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin();
begin
  update public.payment_flags set resolved = true, resolved_by = v_admin, resolved_at = now(), note = p_note
   where id = p_flag_id;
end $$;

create or replace function public.admin_hide_review(p_review_id uuid, p_hidden boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin();
begin
  update public.reviews set hidden = p_hidden where id = p_review_id;
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (v_admin, 'hide_review', 'review', p_review_id::text, jsonb_build_object('hidden', p_hidden));
end $$;

-- Manual correction: positive = VLink owes the mechanic, negative = mechanic owes VLink. Never edits history.
create or replace function public.admin_add_ledger_adjustment(p_mechanic_id uuid, p_net_amount numeric, p_note text)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin(); v_id bigint;
begin
  if p_note is null or btrim(p_note) = '' then raise exception 'note_required'; end if;
  insert into public.earnings_ledger (mechanic_id, entry_type, gross_amount, commission_amount, net_amount, note, created_by)
  values (p_mechanic_id, 'manual_adjustment', 0, 0, p_net_amount, p_note, v_admin) returning id into v_id;
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (v_admin, 'ledger_adjustment', 'mechanic', p_mechanic_id::text, jsonb_build_object('net', p_net_amount, 'note', p_note));
  return v_id;
end $$;

-- PAYOUTS: create (locks all unsettled entries) -> approve -> mark paid with the UPI/bank reference.
create or replace function public.admin_create_payout(p_mechanic_id uuid, p_scheduled_for date default current_date)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin(); v_amount numeric(12,2); v_id uuid;
begin
  perform 1 from public.mechanics where user_id = p_mechanic_id for update;   -- serialise payouts per mechanic
  if not found then raise exception 'mechanic_not_found'; end if;
  select coalesce(sum(l.net_amount), 0) into v_amount from public.earnings_ledger l
   where l.mechanic_id = p_mechanic_id
     and not exists (select 1 from public.payout_items pi where pi.ledger_id = l.id);
  if v_amount <= 0 then raise exception 'nothing_to_pay'; end if;
  insert into public.payouts (mechanic_id, amount, scheduled_for, created_by)
  values (p_mechanic_id, v_amount, p_scheduled_for, v_admin) returning id into v_id;
  insert into public.payout_items (payout_id, ledger_id)
  select v_id, l.id from public.earnings_ledger l
   where l.mechanic_id = p_mechanic_id
     and not exists (select 1 from public.payout_items pi where pi.ledger_id = l.id);
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (v_admin, 'create_payout', 'payout', v_id::text, jsonb_build_object('amount', v_amount));
  return v_id;
end $$;

create or replace function public.admin_approve_payout(p_payout_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin();
begin
  update public.payouts set status = 'approved', approved_by = v_admin, approved_at = now()
   where id = p_payout_id and status = 'pending';
  if not found then raise exception 'invalid_state'; end if;
end $$;

create or replace function public.admin_mark_payout_paid(p_payout_id uuid, p_reference text)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin(); v_payout public.payouts;
begin
  if p_reference is null or btrim(p_reference) = '' then raise exception 'reference_required'; end if;
  update public.payouts set status = 'paid', paid_at = now(), reference = p_reference
   where id = p_payout_id and status = 'approved' returning * into v_payout;
  if not found then raise exception 'invalid_state'; end if;
  perform public.notify(v_payout.mechanic_id, 'Payout sent', '₹' || v_payout.amount || ' (ref ' || p_reference || ')',
    jsonb_build_object('type','payout_paid','payout_id', p_payout_id));
end $$;

-- failure frees the ledger entries so they are included in the next payout
create or replace function public.admin_fail_payout(p_payout_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v_admin uuid := public._require_admin();
begin
  update public.payouts set status = 'failed', failure_reason = p_reason
   where id = p_payout_id and status in ('pending','approved');
  if not found then raise exception 'invalid_state'; end if;
  delete from public.payout_items where payout_id = p_payout_id;
end $$;
