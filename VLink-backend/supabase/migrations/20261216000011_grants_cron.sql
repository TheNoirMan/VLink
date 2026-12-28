-- 011_grants_cron.sql
-- Default-deny: take everything away from the API roles, then grant back only what the apps need.
set search_path = public, extensions;

revoke all on all tables    in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;

grant all on all tables    in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- READ access (RLS decides which rows). webhook_events is intentionally not readable.
grant select on
  public.app_settings, public.profiles, public.device_tokens, public.vehicles, public.mechanics,
  public.mechanic_documents, public.mechanic_photos, public.services, public.service_price_bands,
  public.mechanic_rate_card, public.jobs, public.job_offers, public.job_items, public.job_locations,
  public.messages, public.notifications, public.reviews, public.review_photos, public.review_reports,
  public.customer_fees_due, public.payments, public.earnings_ledger, public.payouts, public.payout_items,
  public.payment_flags, public.admin_actions, public.mechanic_balances
to authenticated;

-- SELF-SERVICE WRITES (RLS restricts them to the caller's own rows)
grant update (full_name, phone, avatar_url) on public.profiles to authenticated;
grant insert, update, delete on public.device_tokens to authenticated;
grant insert, update, delete on public.vehicles to authenticated;
grant update (shop_name, experience_years, bio, vehicle_types, service_radius_km, payout_upi_id)
  on public.mechanics to authenticated;
grant insert on public.mechanic_documents to authenticated;
grant insert, delete on public.mechanic_photos to authenticated;
grant insert, update, delete on public.mechanic_rate_card to authenticated;
grant insert on public.messages to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant insert on public.review_photos to authenticated;
grant insert on public.review_reports to authenticated;

-- ADMIN WRITES (policies require is_admin())
grant insert, update, delete on public.app_settings, public.services, public.service_price_bands to authenticated;
grant update (verified, verified_by) on public.mechanic_documents to authenticated;

-- RPC FUNCTIONS the apps may call
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = any (array[
         -- shared helpers used inside RLS policies
         'is_admin','shares_job_with','is_job_participant','can_access_job_channel',
         -- mechanic
         'become_mechanic','set_online','update_my_location','nearby_requests','decline_offer','accept_job',
         'start_travel','mark_arrived','start_inspection','begin_service','submit_quote','add_extra_items',
         'complete_job','mechanic_confirm_cash','reply_to_review',
         -- customer
         'request_job','customer_confirm_job','respond_quote','respond_extra_items','customer_declare_cash','submit_review',
         -- both
         'cancel_job','mark_messages_read',
         -- admin (each re-checks is_admin())
         'admin_set_mechanic_status','admin_block_user','admin_waive_fee','admin_resolve_flag','admin_hide_review',
         'admin_add_ledger_adjustment','admin_create_payout','admin_approve_payout','admin_mark_payout_paid','admin_fail_payout'])
  loop
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
-- NOT granted to clients (service role / database only):
--   create_offers_for_job, _cancel_job, _validate_items, _require_admin, notify, run_job_sweeps,
--   record_online_payment, handle_new_user, setting_num, trigger functions.

-- SCHEDULED SWEEPS: expire stale requests and let mechanics go after the confirm window
do $$ begin perform cron.unschedule('vlink-job-sweeps'); exception when others then null; end $$;
select cron.schedule('vlink-job-sweeps', '* * * * *', $$select public.run_job_sweeps()$$);
