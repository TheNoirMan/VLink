-- 003_jobs_chat_reviews.sql
set search_path = public, extensions;

-- JOBS ----------------------------------------------------------------------
create table public.jobs (
  id                    uuid primary key default gen_random_uuid(),
  customer_id           uuid not null references public.profiles(id),
  mechanic_id           uuid references public.mechanics(user_id),
  vehicle_id            uuid references public.vehicles(id),
  vehicle_type          public.vehicle_type not null,
  service_id            integer not null references public.services(id),
  requires_quote        boolean not null,
  status                public.job_status not null default 'requested',

  pickup                geography(Point,4326) not null,
  pickup_address        text,
  pickup_note           text,
  issue_photo_path      text,

  agreed_price          numeric(10,2),        -- fixed-price services: mechanic's rate-card price at accept time
  final_amount          numeric(10,2),        -- sum of approved items, set at completion
  commission_pct        numeric(5,2),         -- snapshot at accept time
  route_distance_km     numeric(6,2),         -- used for the cancellation fee
  payment_method        public.payment_method,
  payment_status        public.payment_status not null default 'pending',
  mechanic_reported_cash   numeric(10,2),
  customer_declared_amount numeric(10,2),
  customer_declared_at     timestamptz,

  cancel_fee_amount     numeric(10,2) not null default 0,
  cancelled_by          uuid references public.profiles(id),
  cancel_reason         text,
  rejected_mechanic_ids uuid[] not null default '{}',

  created_at            timestamptz not null default now(),
  expires_at            timestamptz,
  accepted_at           timestamptz,
  customer_confirmed_at timestamptz,
  en_route_at           timestamptz,
  arrived_at            timestamptz,
  in_service_at         timestamptz,
  completed_at          timestamptz,
  paid_at               timestamptz,
  cancelled_at          timestamptz,
  updated_at            timestamptz not null default now()
);
create index jobs_customer_idx on public.jobs(customer_id, created_at desc);
create index jobs_mechanic_idx on public.jobs(mechanic_id, created_at desc);
create index jobs_status_idx   on public.jobs(status);
create index jobs_pickup_gix   on public.jobs using gist (pickup);
create trigger jobs_touch before update on public.jobs
  for each row execute function public.touch_updated_at();

-- one open job per customer (a completed-but-unpaid job also blocks a new request)
create unique index jobs_one_open_per_customer on public.jobs(customer_id)
  where status in ('requested','accepted','en_route','arrived','inspecting','quoted','in_service','completed');
-- one active job per mechanic (database-level guard against double accept)
create unique index jobs_one_active_per_mechanic on public.jobs(mechanic_id)
  where status in ('accepted','en_route','arrived','inspecting','quoted','in_service');

-- OFFERS: which mechanics were notified about which request
create table public.job_offers (
  id          uuid primary key default gen_random_uuid(),
  job_id      uuid not null references public.jobs(id) on delete cascade,
  mechanic_id uuid not null references public.mechanics(user_id) on delete cascade,
  distance_km numeric(6,2),
  status      public.offer_status not null default 'offered',
  offered_at  timestamptz not null default now(),
  expires_at  timestamptz not null,
  unique (job_id, mechanic_id)
);
create index job_offers_mech_idx on public.job_offers(mechanic_id, status);

-- QUOTE / BILL LINES
create table public.job_items (
  id          uuid primary key default gen_random_uuid(),
  job_id      uuid not null references public.jobs(id) on delete cascade,
  kind        public.item_kind not null default 'labour',
  description text not null,
  qty         numeric(8,2) not null default 1 check (qty > 0),
  unit_price  numeric(10,2) not null check (unit_price >= 0),
  amount      numeric(10,2) generated always as (round(qty * unit_price, 2)) stored,
  approved    boolean,                      -- null = waiting for customer, true/false = decided
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index job_items_job_idx on public.job_items(job_id);

-- LOCATION TRAIL (saved every ~20 s while a job is active; evidence for disputes)
create table public.job_locations (
  id          bigint generated always as identity primary key,
  job_id      uuid not null references public.jobs(id) on delete cascade,
  mechanic_id uuid not null references public.mechanics(user_id),
  location    geography(Point,4326) not null,
  recorded_at timestamptz not null default now()
);
create index job_locations_job_idx on public.job_locations(job_id, recorded_at);

-- CHAT
create table public.messages (
  id         bigint generated always as identity primary key,
  job_id     uuid not null references public.jobs(id) on delete cascade,
  sender_id  uuid not null references public.profiles(id),
  body       text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index messages_job_idx on public.messages(job_id, created_at);

-- NOTIFICATIONS (every push is a row here; a Database Webhook sends it via FCM)
create table public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  title      text not null,
  body       text,
  data       jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  sent_at    timestamptz,
  read_at    timestamptz
);
create index notifications_user_idx on public.notifications(user_id, created_at desc);

-- REVIEWS
create table public.reviews (
  id             uuid primary key default gen_random_uuid(),
  job_id         uuid not null unique references public.jobs(id) on delete cascade,
  customer_id    uuid not null references public.profiles(id),
  mechanic_id    uuid not null references public.mechanics(user_id),
  rating         smallint not null check (rating between 1 and 5),
  comment        text check (char_length(comment) <= 1000),
  hidden         boolean not null default false,
  mechanic_reply text check (char_length(mechanic_reply) <= 1000),
  replied_at     timestamptz,
  created_at     timestamptz not null default now()
);
create index reviews_mech_idx on public.reviews(mechanic_id, created_at desc);

create table public.review_photos (
  id           uuid primary key default gen_random_uuid(),
  review_id    uuid not null references public.reviews(id) on delete cascade,
  storage_path text not null,
  created_at   timestamptz not null default now()
);

create table public.review_reports (
  review_id   uuid not null references public.reviews(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id),
  reason      text,
  created_at  timestamptz not null default now(),
  primary key (review_id, reporter_id)
);

create or replace function public.refresh_mechanic_rating()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_mech uuid := coalesce(new.mechanic_id, old.mechanic_id);
begin
  update public.mechanics m set
    rating_avg   = coalesce((select round(avg(rating)::numeric, 2) from public.reviews r where r.mechanic_id = v_mech and not r.hidden), 0),
    rating_count = (select count(*) from public.reviews r where r.mechanic_id = v_mech and not r.hidden)
  where m.user_id = v_mech;
  return null;
end $$;
create trigger reviews_rating after insert or update or delete on public.reviews
  for each row execute function public.refresh_mechanic_rating();
