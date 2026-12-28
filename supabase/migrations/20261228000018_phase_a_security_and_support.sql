-- Phase A: feedback/safety support topics, active-job-only phone sharing, and idempotent anonymised account deletion.

-- 1. Allow 'feedback' and 'safety' topics in support_tickets
alter table public.support_tickets
  drop constraint if exists support_tickets_topic_check;

alter table public.support_tickets
  add constraint support_tickets_topic_check
  check (topic in ('payment', 'mechanic_customer', 'app_problem', 'safety', 'feedback', 'other'));

-- 2. Restrict shares_job_with to active jobs only (no cross-user profile/phone reads after completion)
create or replace function public.shares_job_with(p_other uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.jobs j
    where j.status in ('accepted', 'en_route', 'arrived', 'inspecting', 'quoted', 'in_service')
      and (
        (j.customer_id = auth.uid() and j.mechanic_id = p_other)
        or (j.mechanic_id = auth.uid() and j.customer_id = p_other)
      )
  )
$$;

-- Dedicated RPC for the active-job Call button
create or replace function public.get_active_job_contact_phone(p_job_id uuid)
returns table (
  phone text,
  full_name text,
  contact_role text
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_job public.jobs%rowtype;
  v_other_id uuid;
  v_other_role text;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;

  select * into v_job
  from public.jobs j
  where j.id = p_job_id
    and v_uid in (j.customer_id, j.mechanic_id)
    and j.status in ('accepted', 'en_route', 'arrived', 'inspecting', 'quoted', 'in_service');

  if not found then
    return;
  end if;

  if v_job.customer_id = v_uid then
    v_other_id := v_job.mechanic_id;
    v_other_role := 'mechanic';
  else
    v_other_id := v_job.customer_id;
    v_other_role := 'customer';
  end if;

  if v_other_id is null then
    return;
  end if;

  return query
  select p.phone, p.full_name, v_other_role
  from public.profiles p
  where p.id = v_other_id
    and p.deleted_at is null;
end;
$$;

revoke all on function public.get_active_job_contact_phone(uuid) from public, anon;
grant execute on function public.get_active_job_contact_phone(uuid) to authenticated;

-- 3. Account deletion support: preserve anonymised financial/job records when auth user is deleted
alter table public.profiles
  add column if not exists deleted_at timestamptz;

alter table public.profiles
  drop constraint if exists profiles_id_fkey;

create or replace function public.anonymise_user_account(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_has_open boolean;
  v_has_dispute boolean;
  v_mech_balance numeric(12,2);
begin
  if p_user_id is null then
    raise exception 'invalid_user';
  end if;

  -- Block if any active/open job exists
  select exists (
    select 1 from public.jobs j
    where (j.customer_id = p_user_id or j.mechanic_id = p_user_id)
      and j.status in ('requested', 'accepted', 'en_route', 'arrived', 'inspecting', 'quoted', 'in_service')
  ) into v_has_open;
  if v_has_open then
    raise exception 'open_job_or_payment_exists';
  end if;

  -- Block if any unresolved payment dispute exists
  select exists (
    select 1
    from public.payment_flags pf
    join public.jobs j on j.id = pf.job_id
    where not pf.resolved
      and (j.customer_id = p_user_id or j.mechanic_id = p_user_id)
  ) into v_has_dispute;
  if v_has_dispute then
    raise exception 'open_dispute_exists';
  end if;

  -- Block if any open fee, unpaid completed job, or pending/approved payout exists
  -- (Abandoned Razorpay payments left 'pending' do not block if the job/fee itself is not open.)
  select (
    exists (
      select 1 from public.customer_fees_due f
      where f.customer_id = p_user_id and f.status = 'open'
    )
    or exists (
      select 1 from public.jobs j
      where (j.customer_id = p_user_id or j.mechanic_id = p_user_id)
        and j.status = 'completed'
        and j.payment_status = 'pending'
    )
    or exists (
      select 1 from public.payouts po
      where po.mechanic_id = p_user_id
        and po.status in ('pending', 'approved')
    )
  ) into v_has_open;
  if v_has_open then
    raise exception 'open_job_or_payment_exists';
  end if;

  -- Block if mechanic has unsettled balance (owes commission < 0 or owed earnings > 0).
  -- Only ignore ledger rows belonging to a payout with status = 'paid'; failed/pending/approved still count.
  select coalesce(sum(l.net_amount), 0)::numeric(12,2)
    into v_mech_balance
  from public.earnings_ledger l
  where l.mechanic_id = p_user_id
    and not exists (
      select 1
      from public.payout_items pi
      join public.payouts po on po.id = pi.payout_id
      where pi.ledger_id = l.id
        and po.status = 'paid'
    );

  if v_mech_balance <> 0 then
    raise exception 'open_job_or_payment_exists';
  end if;

  -- Mark any abandoned pending Razorpay orders on this user's jobs as failed
  update public.payments p
     set status = 'failed'
   where p.status = 'pending'
     and exists (
       select 1 from public.jobs j
       where j.id = p.job_id
         and (j.customer_id = p_user_id or j.mechanic_id = p_user_id)
     );

  -- Delete personal non-financial rows
  delete from public.device_tokens where user_id = p_user_id;
  delete from public.notifications where user_id = p_user_id;
  delete from public.job_locations
   where mechanic_id = p_user_id
      or job_id in (select id from public.jobs where customer_id = p_user_id);
  delete from public.mechanic_documents where mechanic_id = p_user_id;
  delete from public.mechanic_photos where mechanic_id = p_user_id;
  delete from public.mechanic_services where mechanic_id = p_user_id;
  delete from public.mechanic_rate_card where mechanic_id = p_user_id;
  delete from public.review_reports where reporter_id = p_user_id;
  delete from public.review_photos
   where review_id in (
     select id from public.reviews where customer_id = p_user_id
   );

  -- Vehicles: delete unreferenced ones, anonymise ones referenced by historical jobs
  delete from public.vehicles v
   where v.owner_id = p_user_id
     and not exists (select 1 from public.jobs j where j.vehicle_id = v.id);

  update public.vehicles
     set make = null,
         model = null,
         reg_number = null
   where owner_id = p_user_id;

  -- Anonymise profile (keep row as FK anchor for jobs, fees, payouts, ledger)
  update public.profiles
     set full_name = 'Deleted User',
         phone = null,
         email = null,
         avatar_url = null,
         is_blocked = true,
         deleted_at = coalesce(deleted_at, now())
   where id = p_user_id;

  -- Anonymise mechanic profile if present
  update public.mechanics
     set shop_name = 'Deleted Shop',
         bio = null,
         payout_upi_id = null,
         razorpay_contact_id = null,
         razorpay_fund_account_id = null,
         shop_address = null,
         shop_location = null,
         last_location = null,
         last_location_at = null,
         is_online = false,
         status = 'rejected'
   where user_id = p_user_id;

  -- Anonymise customer PII & coordinates on historical jobs while preserving amounts & payment records
  update public.jobs
     set pickup = ST_SetSRID(ST_MakePoint(0, 0), 4326)::geography,
         pickup_address = null,
         pickup_note = null,
         issue_photo_path = null
   where customer_id = p_user_id;

  -- Scrub chat & support message text (keep non-empty placeholder for CHECK constraints)
  update public.messages
     set body = '[Removed]'
   where sender_id = p_user_id;

  update public.support_messages
     set body = '[Removed]'
   where sender_id = p_user_id;

  -- Scrub review text while keeping rating & job/mechanic totals
  update public.reviews
     set comment = null
   where customer_id = p_user_id;

  update public.reviews
     set mechanic_reply = null
   where mechanic_id = p_user_id;
end;
$$;

revoke all on function public.anonymise_user_account(uuid) from public, anon, authenticated;
grant execute on function public.anonymise_user_account(uuid) to service_role;
