-- 001_extensions_enums_settings.sql
set search_path = public, extensions;

create extension if not exists postgis with schema extensions;
-- pg_cron: if this line errors, enable it in Dashboard > Database > Extensions, then re-run.
create extension if not exists pg_cron;

-- ENUMS --------------------------------------------------------------------
create type public.user_role        as enum ('customer','mechanic','admin');
create type public.vehicle_type     as enum ('bike','car');
create type public.mechanic_status  as enum ('pending','approved','suspended','rejected');
create type public.job_status       as enum (
  'requested','accepted','en_route','arrived','inspecting','quoted',
  'in_service','completed','paid','cancelled','expired');
create type public.payment_method   as enum ('online','cash');
create type public.payment_status   as enum ('pending','paid','failed','refunded');
create type public.payment_kind     as enum ('job','cancellation_fee');
create type public.ledger_entry_type as enum (
  'job_earning','cash_job_commission','cancellation_fee_earning','refund_reversal','manual_adjustment');
create type public.payout_status    as enum ('pending','approved','paid','failed');
create type public.offer_status     as enum ('offered','accepted','expired','declined');
create type public.item_kind        as enum ('base','labour','part','extra','other');
create type public.fee_status       as enum ('open','paid','waived');
create type public.photo_kind       as enum ('profile','shop','work');

-- SETTINGS (all business numbers live here; admin can edit without a release) -
create table public.app_settings (
  key         text primary key,
  value       jsonb not null,
  description text,
  updated_at  timestamptz not null default now()
);

create or replace function public.setting_num(p_key text)
returns numeric
language sql stable security definer set search_path = public as $$
  select (value #>> '{}')::numeric from public.app_settings where key = p_key
$$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger app_settings_touch before update on public.app_settings
  for each row execute function public.touch_updated_at();
