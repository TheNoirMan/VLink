-- 002_core_tables.sql
set search_path = public, extensions;

-- PROFILES (one row per auth user; created automatically on first Google sign-in)
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  role        public.user_role not null default 'customer',
  full_name   text,
  phone       text,
  email       text,
  avatar_url  text,
  is_blocked  boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name, avatar_url)
  values (
    new.id, new.email,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'),
    coalesce(new.raw_user_meta_data->>'avatar_url', new.raw_user_meta_data->>'picture'))
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- PUSH TOKENS
create table public.device_tokens (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  token        text not null unique,
  platform     text,
  created_at   timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens(user_id);

-- VEHICLES
create table public.vehicles (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references public.profiles(id) on delete cascade,
  type        public.vehicle_type not null,
  make        text,
  model       text,
  reg_number  text,
  created_at  timestamptz not null default now()
);
create index vehicles_owner_idx on public.vehicles(owner_id);

-- MECHANICS (extra data for users whose role = mechanic)
create table public.mechanics (
  user_id            uuid primary key references public.profiles(id) on delete cascade,
  shop_name          text,
  experience_years   smallint check (experience_years between 0 and 60),
  bio                text,
  status             public.mechanic_status not null default 'pending',
  is_online          boolean not null default false,
  vehicle_types      public.vehicle_type[] not null default '{bike}',
  service_radius_km  numeric(5,1) not null default 10 check (service_radius_km between 1 and 50),
  last_location      geography(Point,4326),
  last_location_at   timestamptz,
  rating_avg         numeric(3,2) not null default 0,
  rating_count       integer not null default 0,
  completed_jobs_count      integer not null default 0,
  cancel_after_accept_count integer not null default 0,
  payout_upi_id      text,
  razorpay_contact_id      text,
  razorpay_fund_account_id text,
  approved_at        timestamptz,
  approved_by        uuid references public.profiles(id),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index mechanics_location_gix on public.mechanics using gist (last_location);
create index mechanics_online_idx   on public.mechanics (is_online) where is_online;
create trigger mechanics_touch before update on public.mechanics
  for each row execute function public.touch_updated_at();

create table public.mechanic_documents (
  id           uuid primary key default gen_random_uuid(),
  mechanic_id  uuid not null references public.mechanics(user_id) on delete cascade,
  doc_type     text not null check (doc_type in ('id_proof','license','shop_proof','other')),
  storage_path text not null,
  verified     boolean not null default false,
  verified_by  uuid references public.profiles(id),
  created_at   timestamptz not null default now()
);

create table public.mechanic_photos (
  id           uuid primary key default gen_random_uuid(),
  mechanic_id  uuid not null references public.mechanics(user_id) on delete cascade,
  kind         public.photo_kind not null,
  storage_path text not null,
  created_at   timestamptz not null default now()
);
create index mechanic_photos_mech_idx on public.mechanic_photos(mechanic_id);

-- SERVICE CATALOG ------------------------------------------------------------
-- requires_quote = false  -> fixed price, mechanic picks his price inside the admin band
-- requires_quote = true   -> mechanic quotes after inspection, customer approves
create table public.services (
  id             integer generated always as identity primary key,
  code           text not null unique,
  name           text not null,
  description    text,
  requires_quote boolean not null default true,
  commission_pct numeric(5,2) check (commission_pct between 0 and 50),  -- null = use default_commission_pct
  is_active      boolean not null default true,
  sort_order     integer not null default 100
);

create table public.service_price_bands (
  service_id   integer not null references public.services(id) on delete cascade,
  vehicle_type public.vehicle_type not null,
  min_price    numeric(10,2) not null check (min_price >= 0),
  max_price    numeric(10,2) not null,
  primary key (service_id, vehicle_type),
  check (min_price <= max_price)
);

create table public.mechanic_rate_card (
  mechanic_id  uuid not null references public.mechanics(user_id) on delete cascade,
  service_id   integer not null references public.services(id),
  vehicle_type public.vehicle_type not null,
  price        numeric(10,2),            -- null for quote-after-inspection services
  is_active    boolean not null default true,
  updated_at   timestamptz not null default now(),
  primary key (mechanic_id, service_id, vehicle_type)
);

create or replace function public.enforce_rate_card_band()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_svc public.services; v_band public.service_price_bands;
begin
  select * into v_svc from public.services where id = new.service_id;
  if not found then raise exception 'service_not_found'; end if;
  if v_svc.requires_quote then
    new.price := null;
  else
    if new.price is null then raise exception 'price_required'; end if;
    select * into v_band from public.service_price_bands
      where service_id = new.service_id and vehicle_type = new.vehicle_type;
    if not found then raise exception 'price_band_not_configured'; end if;
    if new.price < v_band.min_price or new.price > v_band.max_price then
      raise exception 'price_out_of_band (allowed % to %)', v_band.min_price, v_band.max_price;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger rate_card_band before insert or update on public.mechanic_rate_card
  for each row execute function public.enforce_rate_card_band();
