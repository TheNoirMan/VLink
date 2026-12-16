-- 004_money_tables.sql
set search_path = public, extensions;

-- Cancellation (convenience) fees a customer still owes
create table public.customer_fees_due (
  id          uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id),
  job_id      uuid not null unique references public.jobs(id),
  amount      numeric(10,2) not null check (amount > 0),
  status      public.fee_status not null default 'open',
  created_at  timestamptz not null default now(),
  settled_at  timestamptz,
  note        text
);
create index customer_fees_due_cust_idx on public.customer_fees_due(customer_id, status);

-- Every payment attempt (online via Razorpay, or cash confirmed by the mechanic)
create table public.payments (
  id                  uuid primary key default gen_random_uuid(),
  job_id              uuid not null references public.jobs(id),
  kind                public.payment_kind not null default 'job',
  method              public.payment_method not null,
  amount              numeric(10,2) not null check (amount > 0),
  status              public.payment_status not null default 'pending',
  razorpay_order_id   text unique,
  razorpay_payment_id text unique,
  fee_due_id          uuid references public.customer_fees_due(id),
  created_at          timestamptz not null default now(),
  paid_at             timestamptz,
  raw                 jsonb
);
create index payments_job_idx on public.payments(job_id);
-- never two successful payments for the same job
create unique index payments_one_paid_job on public.payments(job_id)
  where kind = 'job' and status = 'paid';

-- Razorpay webhook idempotency (event id comes from the x-razorpay-event-id header)
create table public.webhook_events (
  id           text primary key,
  event        text,
  payload      jsonb,
  received_at  timestamptz not null default now(),
  processed_at timestamptz
);

-- IMMUTABLE EARNINGS LEDGER ---------------------------------------------------
-- net_amount > 0 : VLink owes the mechanic.  net_amount < 0 : the mechanic owes VLink
-- (e.g. commission on a cash job). A mechanic's balance = sum of net_amount of entries not yet in a payout.
create table public.earnings_ledger (
  id                bigint generated always as identity primary key,
  mechanic_id       uuid not null references public.mechanics(user_id),
  job_id            uuid references public.jobs(id),
  payment_id        uuid references public.payments(id),
  entry_type        public.ledger_entry_type not null,
  gross_amount      numeric(10,2) not null default 0,
  commission_amount numeric(10,2) not null default 0,
  net_amount        numeric(10,2) not null,
  note              text,
  created_by        uuid,
  created_at        timestamptz not null default now(),
  check (entry_type not in ('job_earning','cancellation_fee_earning')
         or net_amount = gross_amount - commission_amount),
  check (entry_type <> 'cash_job_commission' or net_amount = -commission_amount)
);
create index earnings_ledger_mech_idx on public.earnings_ledger(mechanic_id, created_at desc);

create or replace function public.block_ledger_changes()
returns trigger language plpgsql as $$
begin
  raise exception 'earnings_ledger is append-only: add a reversing entry instead';
end $$;
create trigger earnings_ledger_no_update before update on public.earnings_ledger
  for each row execute function public.block_ledger_changes();
create trigger earnings_ledger_no_delete before delete on public.earnings_ledger
  for each row execute function public.block_ledger_changes();
create trigger earnings_ledger_no_truncate before truncate on public.earnings_ledger
  for each statement execute function public.block_ledger_changes();

-- PAYOUTS ---------------------------------------------------------------------
create table public.payouts (
  id             uuid primary key default gen_random_uuid(),
  mechanic_id    uuid not null references public.mechanics(user_id),
  amount         numeric(10,2) not null check (amount > 0),
  status         public.payout_status not null default 'pending',
  scheduled_for  date,
  approved_by    uuid references public.profiles(id),
  approved_at    timestamptz,
  paid_at        timestamptz,
  reference      text,            -- UPI / bank reference once paid
  failure_reason text,
  created_by     uuid references public.profiles(id),
  created_at     timestamptz not null default now()
);
create index payouts_mech_idx on public.payouts(mechanic_id, created_at desc);

-- a ledger entry can belong to only one payout (unique ledger_id)
create table public.payout_items (
  payout_id uuid not null references public.payouts(id) on delete cascade,
  ledger_id bigint not null unique references public.earnings_ledger(id),
  primary key (payout_id, ledger_id)
);

create view public.mechanic_balances with (security_invoker = true) as
select l.mechanic_id, coalesce(sum(l.net_amount), 0)::numeric(12,2) as balance
from public.earnings_ledger l
where not exists (select 1 from public.payout_items pi where pi.ledger_id = l.id)
group by l.mechanic_id;

-- Things an admin must look at (amount mismatches etc.)
create table public.payment_flags (
  id          uuid primary key default gen_random_uuid(),
  job_id      uuid not null references public.jobs(id),
  flag_type   text not null,
  details     jsonb not null default '{}'::jsonb,
  resolved    boolean not null default false,
  resolved_by uuid references public.profiles(id),
  resolved_at timestamptz,
  note        text,
  created_at  timestamptz not null default now()
);

create table public.admin_actions (
  id          bigint generated always as identity primary key,
  admin_id    uuid references public.profiles(id),
  action      text not null,
  target_type text,
  target_id   text,
  details     jsonb,
  created_at  timestamptz not null default now()
);
