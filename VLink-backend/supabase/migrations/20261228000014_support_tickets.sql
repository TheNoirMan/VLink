-- Support inbox: separate from job-participant chat.
create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  topic text not null check (topic in ('payment','mechanic_customer','app_problem','other')),
  job_id uuid references public.jobs(id) on delete set null,
  status text not null default 'open' check (status in ('open','replied','resolved')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_message_at timestamptz not null default now()
);

create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (length(trim(body)) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index if not exists support_tickets_requester_idx on public.support_tickets(requester_id, updated_at desc);
create index if not exists support_tickets_status_idx on public.support_tickets(status, updated_at desc);
create index if not exists support_messages_ticket_idx on public.support_messages(ticket_id, created_at);

create or replace function public.support_touch_ticket()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_requester uuid;
  v_is_admin boolean;
begin
  select requester_id into v_requester from public.support_tickets where id = new.ticket_id;
  v_is_admin := public.is_admin();
  update public.support_tickets
    set status = case when v_is_admin then 'replied' else 'open' end,
        updated_at = now(), last_message_at = now()
    where id = new.ticket_id;
  if v_is_admin then
    perform public.notify(v_requester, 'Support replied', left(new.body, 120), jsonb_build_object('type','support_ticket','ticket_id',new.ticket_id));
  else
    insert into public.notifications(user_id, title, body, data)
      select p.id, 'New support message', left(new.body, 120), jsonb_build_object('type','support_ticket','ticket_id',new.ticket_id)
      from public.profiles p where p.role = 'admin' and not p.is_blocked;
  end if;
  return new;
end;
$$;

drop trigger if exists support_messages_touch on public.support_messages;
create trigger support_messages_touch after insert on public.support_messages
for each row execute function public.support_touch_ticket();

create or replace function public.support_updated_at()
returns trigger language plpgsql as $$ begin new.updated_at = now(); return new; end; $$;
drop trigger if exists support_tickets_updated_at on public.support_tickets;
create trigger support_tickets_updated_at before update on public.support_tickets
for each row execute function public.support_updated_at();

alter table public.support_tickets enable row level security;
alter table public.support_messages enable row level security;

drop policy if exists support_tickets_read on public.support_tickets;
create policy support_tickets_read on public.support_tickets for select to authenticated
  using (requester_id = auth.uid() or public.is_admin());
drop policy if exists support_tickets_insert on public.support_tickets;
create policy support_tickets_insert on public.support_tickets for insert to authenticated
  with check (requester_id = auth.uid());
drop policy if exists support_tickets_update on public.support_tickets;
create policy support_tickets_update on public.support_tickets for update to authenticated
  using (public.is_admin() or requester_id = auth.uid())
  with check (public.is_admin() or (requester_id = auth.uid() and status = 'open'));

drop policy if exists support_messages_read on public.support_messages;
create policy support_messages_read on public.support_messages for select to authenticated
  using (exists (select 1 from public.support_tickets t where t.id = ticket_id and (t.requester_id = auth.uid() or public.is_admin())));
drop policy if exists support_messages_insert on public.support_messages;
create policy support_messages_insert on public.support_messages for insert to authenticated
  with check (sender_id = auth.uid() and exists (select 1 from public.support_tickets t where t.id = ticket_id and (t.requester_id = auth.uid() or public.is_admin())));
drop policy if exists support_messages_update on public.support_messages;
create policy support_messages_update on public.support_messages for update to authenticated
  using (sender_id = auth.uid() or public.is_admin())
  with check (sender_id = auth.uid() or public.is_admin());

grant select, insert, update on public.support_tickets, public.support_messages to authenticated;
alter publication supabase_realtime add table public.support_tickets;
alter publication supabase_realtime add table public.support_messages;
