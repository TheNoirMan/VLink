-- 012_advisor_fixes.sql
-- Resolves Supabase database advisor warnings and info items without altering business rules or API contracts:
--   1. function_search_path_mutable (touch_updated_at, block_ledger_changes, _validate_items) + db lint fixes
--   2. auth_rls_initplan (wrap auth.uid() in (select auth.uid()) across 27 policies)
--   3. multiple_permissive_policies (split admin/owner write policies away from SELECT on 5 tables)
--   4. rls_enabled_no_policy (explicit deny-all policy on webhook_events for client roles)
--   5. unindexed_foreign_keys (covering indexes for all 21 foreign keys)
set search_path = public, extensions;

-- 1. FUNCTION SEARCH_PATH & LINT FIXES ---------------------------------------
alter function public.touch_updated_at() set search_path = public;
alter function public.block_ledger_changes() set search_path = public;
alter function public._validate_items(jsonb) stable;
alter function public._validate_items(jsonb) set search_path = public;

create or replace function public.admin_mark_payout_paid(p_payout_id uuid, p_reference text)
returns void language plpgsql security definer set search_path = public as $$
declare v_payout public.payouts;
begin
  perform public._require_admin();
  if p_reference is null or btrim(p_reference) = '' then raise exception 'reference_required'; end if;
  update public.payouts set status = 'paid', paid_at = now(), reference = p_reference
   where id = p_payout_id and status = 'approved' returning * into v_payout;
  if not found then raise exception 'invalid_state'; end if;
  perform public.notify(v_payout.mechanic_id, 'Payout sent', '₹' || v_payout.amount || ' (ref ' || p_reference || ')',
    jsonb_build_object('type','payout_paid','payout_id', p_payout_id));
end $$;

create or replace function public.admin_fail_payout(p_payout_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public._require_admin();
  update public.payouts set status = 'failed', failure_reason = p_reason
   where id = p_payout_id and status in ('pending','approved');
  if not found then raise exception 'invalid_state'; end if;
  delete from public.payout_items where payout_id = p_payout_id;
end $$;

-- 2 & 3. RLS INITPLAN + SINGLE PERMISSIVE SELECT POLICY PER TABLE ------------

-- app_settings
drop policy if exists settings_admin on public.app_settings;
create policy settings_admin_insert on public.app_settings for insert to authenticated
  with check (public.is_admin());
create policy settings_admin_update on public.app_settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy settings_admin_delete on public.app_settings for delete to authenticated
  using (public.is_admin());

-- profiles
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.is_admin() or public.shares_job_with(id));

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- device_tokens
drop policy if exists tokens_own on public.device_tokens;
create policy tokens_own on public.device_tokens for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- vehicles (merge SELECT into one policy; split write actions)
drop policy if exists vehicles_own on public.vehicles;
drop policy if exists vehicles_admin_read on public.vehicles;
create policy vehicles_read on public.vehicles for select to authenticated
  using (owner_id = (select auth.uid()) or public.is_admin());
create policy vehicles_insert on public.vehicles for insert to authenticated
  with check (owner_id = (select auth.uid()));
create policy vehicles_update on public.vehicles for update to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy vehicles_delete on public.vehicles for delete to authenticated
  using (owner_id = (select auth.uid()));

-- mechanics
drop policy if exists mechanics_read on public.mechanics;
create policy mechanics_read on public.mechanics for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin() or public.shares_job_with(user_id));

drop policy if exists mechanics_update_own on public.mechanics;
create policy mechanics_update_own on public.mechanics for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- mechanic_documents
drop policy if exists mdocs_read on public.mechanic_documents;
create policy mdocs_read on public.mechanic_documents for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists mdocs_insert on public.mechanic_documents;
create policy mdocs_insert on public.mechanic_documents for insert to authenticated
  with check (mechanic_id = (select auth.uid()));

-- mechanic_photos
drop policy if exists mphotos_read on public.mechanic_photos;
create policy mphotos_read on public.mechanic_photos for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin() or public.shares_job_with(mechanic_id));

drop policy if exists mphotos_write on public.mechanic_photos;
create policy mphotos_write on public.mechanic_photos for insert to authenticated
  with check (mechanic_id = (select auth.uid()));

drop policy if exists mphotos_delete on public.mechanic_photos;
create policy mphotos_delete on public.mechanic_photos for delete to authenticated
  using (mechanic_id = (select auth.uid()));

-- services (services_read already allows is_admin(); split admin writes)
drop policy if exists services_admin on public.services;
create policy services_admin_insert on public.services for insert to authenticated
  with check (public.is_admin());
create policy services_admin_update on public.services for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy services_admin_delete on public.services for delete to authenticated
  using (public.is_admin());

-- service_price_bands (bands_read already allows all authenticated; split admin writes)
drop policy if exists bands_admin on public.service_price_bands;
create policy bands_admin_insert on public.service_price_bands for insert to authenticated
  with check (public.is_admin());
create policy bands_admin_update on public.service_price_bands for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy bands_admin_delete on public.service_price_bands for delete to authenticated
  using (public.is_admin());

-- mechanic_rate_card (ratecard_read covers owner + admin; split owner writes)
drop policy if exists ratecard_read on public.mechanic_rate_card;
drop policy if exists ratecard_write on public.mechanic_rate_card;
create policy ratecard_read on public.mechanic_rate_card for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());
create policy ratecard_insert on public.mechanic_rate_card for insert to authenticated
  with check (mechanic_id = (select auth.uid()));
create policy ratecard_update on public.mechanic_rate_card for update to authenticated
  using (mechanic_id = (select auth.uid())) with check (mechanic_id = (select auth.uid()));
create policy ratecard_delete on public.mechanic_rate_card for delete to authenticated
  using (mechanic_id = (select auth.uid()));

-- jobs / offers / locations / messages / notifications
drop policy if exists jobs_read on public.jobs;
create policy jobs_read on public.jobs for select to authenticated
  using (customer_id = (select auth.uid()) or mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists offers_read on public.job_offers;
create policy offers_read on public.job_offers for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists locations_read on public.job_locations;
create policy locations_read on public.job_locations for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists messages_send on public.messages;
create policy messages_send on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1 from public.jobs j
       where j.id = messages.job_id
         and (select auth.uid()) in (j.customer_id, j.mechanic_id)
         and j.status in ('accepted','en_route','arrived','inspecting','quoted','in_service','completed')
    )
  );

drop policy if exists notif_read on public.notifications;
create policy notif_read on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists notif_mark on public.notifications;
create policy notif_mark on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- reviews / review_photos / review_reports
drop policy if exists reviews_read on public.reviews;
create policy reviews_read on public.reviews for select to authenticated
  using (not hidden or customer_id = (select auth.uid()) or mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists review_photos_insert on public.review_photos;
create policy review_photos_insert on public.review_photos for insert to authenticated
  with check (exists (select 1 from public.reviews r where r.id = review_id and r.customer_id = (select auth.uid())));

drop policy if exists review_reports_insert on public.review_reports;
create policy review_reports_insert on public.review_reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

-- money tables
drop policy if exists fees_read on public.customer_fees_due;
create policy fees_read on public.customer_fees_due for select to authenticated
  using (customer_id = (select auth.uid()) or public.is_admin());

drop policy if exists payments_read on public.payments;
create policy payments_read on public.payments for select to authenticated
  using (
    public.is_admin()
    or exists (
      select 1 from public.jobs j
       where j.id = payments.job_id
         and (select auth.uid()) in (j.customer_id, j.mechanic_id)
    )
  );

drop policy if exists ledger_read on public.earnings_ledger;
create policy ledger_read on public.earnings_ledger for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists payouts_read on public.payouts;
create policy payouts_read on public.payouts for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());

drop policy if exists payout_items_read on public.payout_items;
create policy payout_items_read on public.payout_items for select to authenticated
  using (
    public.is_admin()
    or exists (
      select 1 from public.payouts p
       where p.id = payout_id
         and p.mechanic_id = (select auth.uid())
    )
  );

-- 4. EXPLICIT DENY POLICY FOR webhook_events (service_role bypasses RLS) -------
drop policy if exists webhook_events_deny_clients on public.webhook_events;
create policy webhook_events_deny_clients on public.webhook_events
  for all to authenticated, anon
  using (false) with check (false);

-- 5. COVERING INDEXES FOR ALL UNINDEXED FOREIGN KEYS -------------------------
create index if not exists admin_actions_admin_id_idx            on public.admin_actions(admin_id);
create index if not exists earnings_ledger_job_id_idx            on public.earnings_ledger(job_id);
create index if not exists earnings_ledger_payment_id_idx        on public.earnings_ledger(payment_id);
create index if not exists job_items_created_by_idx              on public.job_items(created_by);
create index if not exists job_locations_mechanic_id_idx         on public.job_locations(mechanic_id);
create index if not exists jobs_cancelled_by_idx                 on public.jobs(cancelled_by);
create index if not exists jobs_service_id_idx                   on public.jobs(service_id);
create index if not exists jobs_vehicle_id_idx                   on public.jobs(vehicle_id);
create index if not exists mechanic_documents_mechanic_id_idx    on public.mechanic_documents(mechanic_id);
create index if not exists mechanic_documents_verified_by_idx    on public.mechanic_documents(verified_by);
create index if not exists mechanic_rate_card_service_id_idx     on public.mechanic_rate_card(service_id);
create index if not exists mechanics_approved_by_idx             on public.mechanics(approved_by);
create index if not exists messages_sender_id_idx                on public.messages(sender_id);
create index if not exists payment_flags_job_id_idx              on public.payment_flags(job_id);
create index if not exists payment_flags_resolved_by_idx         on public.payment_flags(resolved_by);
create index if not exists payments_fee_due_id_idx               on public.payments(fee_due_id);
create index if not exists payouts_approved_by_idx               on public.payouts(approved_by);
create index if not exists payouts_created_by_idx                on public.payouts(created_by);
create index if not exists review_photos_review_id_idx           on public.review_photos(review_id);
create index if not exists review_reports_reporter_id_idx        on public.review_reports(reporter_id);
create index if not exists reviews_customer_id_idx               on public.reviews(customer_id);
