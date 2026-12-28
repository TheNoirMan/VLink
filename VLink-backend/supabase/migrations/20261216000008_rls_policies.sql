-- 008_rls_policies.sql
-- Rule of the house: clients READ through these policies and WRITE through RPC functions,
-- except for the few self-service tables listed in 011_grants.sql.
set search_path = public, extensions;

do $$
declare t text;
begin
  foreach t in array array[
    'app_settings','profiles','device_tokens','vehicles','mechanics','mechanic_documents','mechanic_photos',
    'services','service_price_bands','mechanic_rate_card','jobs','job_offers','job_items','job_locations',
    'messages','notifications','reviews','review_photos','review_reports','customer_fees_due','payments',
    'webhook_events','earnings_ledger','payouts','payout_items','payment_flags','admin_actions']
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- app_settings: everyone logged-in can read (the app shows fee info); only admin edits
create policy settings_read  on public.app_settings for select to authenticated using (true);
create policy settings_admin on public.app_settings for all    to authenticated using (public.is_admin()) with check (public.is_admin());

-- profiles
create policy profiles_read on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin() or public.shares_job_with(id));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- device tokens / vehicles: owner only
create policy tokens_own on public.device_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy vehicles_own on public.vehicles for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy vehicles_admin_read on public.vehicles for select to authenticated using (public.is_admin());

-- mechanics
create policy mechanics_read on public.mechanics for select to authenticated
  using (user_id = auth.uid() or public.is_admin() or public.shares_job_with(user_id));
create policy mechanics_update_own on public.mechanics for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy mdocs_read   on public.mechanic_documents for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin());
create policy mdocs_insert on public.mechanic_documents for insert to authenticated
  with check (mechanic_id = auth.uid());
create policy mdocs_admin_update on public.mechanic_documents for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy mphotos_read on public.mechanic_photos for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin() or public.shares_job_with(mechanic_id));
create policy mphotos_write on public.mechanic_photos for insert to authenticated
  with check (mechanic_id = auth.uid());
create policy mphotos_delete on public.mechanic_photos for delete to authenticated
  using (mechanic_id = auth.uid());

-- catalog
create policy services_read  on public.services for select to authenticated using (is_active or public.is_admin());
create policy services_admin on public.services for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy bands_read     on public.service_price_bands for select to authenticated using (true);
create policy bands_admin    on public.service_price_bands for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy ratecard_read on public.mechanic_rate_card for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin());
create policy ratecard_write on public.mechanic_rate_card for all to authenticated
  using (mechanic_id = auth.uid()) with check (mechanic_id = auth.uid());

-- jobs (read only; all writes happen in functions)
create policy jobs_read on public.jobs for select to authenticated
  using (customer_id = auth.uid() or mechanic_id = auth.uid() or public.is_admin());

create policy offers_read on public.job_offers for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin());

create policy items_read on public.job_items for select to authenticated
  using (public.is_job_participant(job_id) or public.is_admin());

create policy locations_read on public.job_locations for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin());

-- chat: participants only, and only while the job is live
create policy messages_read on public.messages for select to authenticated
  using (public.is_job_participant(job_id) or public.is_admin());
create policy messages_send on public.messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and exists (select 1 from public.jobs j
                 where j.id = messages.job_id and auth.uid() in (j.customer_id, j.mechanic_id)
                   and j.status in ('accepted','en_route','arrived','inspecting','quoted','in_service','completed')));

create policy notif_read on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notif_mark on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- reviews
create policy reviews_read on public.reviews for select to authenticated
  using (not hidden or customer_id = auth.uid() or mechanic_id = auth.uid() or public.is_admin());
create policy review_photos_read on public.review_photos for select to authenticated
  using (exists (select 1 from public.reviews r where r.id = review_id and (not r.hidden or public.is_admin())));
create policy review_photos_insert on public.review_photos for insert to authenticated
  with check (exists (select 1 from public.reviews r where r.id = review_id and r.customer_id = auth.uid()));
create policy review_reports_insert on public.review_reports for insert to authenticated
  with check (reporter_id = auth.uid());
create policy review_reports_admin on public.review_reports for select to authenticated using (public.is_admin());

-- money (read only)
create policy fees_read on public.customer_fees_due for select to authenticated
  using (customer_id = auth.uid() or public.is_admin());
create policy payments_read on public.payments for select to authenticated
  using (public.is_admin() or exists (select 1 from public.jobs j
         where j.id = payments.job_id and auth.uid() in (j.customer_id, j.mechanic_id)));
create policy ledger_read on public.earnings_ledger for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin());
create policy payouts_read on public.payouts for select to authenticated
  using (mechanic_id = auth.uid() or public.is_admin());
create policy payout_items_read on public.payout_items for select to authenticated
  using (public.is_admin() or exists (select 1 from public.payouts p where p.id = payout_id and p.mechanic_id = auth.uid()));
create policy flags_admin   on public.payment_flags for select to authenticated using (public.is_admin());
create policy actions_admin on public.admin_actions for select to authenticated using (public.is_admin());
-- webhook_events: no policy on purpose (service role only)
