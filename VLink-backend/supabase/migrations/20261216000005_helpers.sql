-- 005_helpers.sql
set search_path = public, extensions;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'admin' and not is_blocked)
$$;

-- true when the caller and p_other have (or had) a live job together
create or replace function public.shares_job_with(p_other uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.jobs j
    where j.status not in ('cancelled','expired')
      and ((j.customer_id = auth.uid() and j.mechanic_id = p_other)
        or (j.mechanic_id = auth.uid() and j.customer_id = p_other)))
$$;

create or replace function public.is_job_participant(p_job_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.jobs j
                 where j.id = p_job_id and auth.uid() in (j.customer_id, j.mechanic_id))
$$;

-- Realtime private channel check: topic must look like  job:<uuid>
create or replace function public.can_access_job_channel(p_topic text)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare v_id uuid;
begin
  if p_topic is null or p_topic !~ '^job:[0-9a-fA-F-]{36}$' then return false; end if;
  v_id := substr(p_topic, 5)::uuid;
  return exists (select 1 from public.jobs j
                 where j.id = v_id
                   and auth.uid() in (j.customer_id, j.mechanic_id)
                   and j.status in ('accepted','en_route','arrived','inspecting','quoted','in_service'));
end $$;

-- internal: queue a push notification
create or replace function public.notify(p_user uuid, p_title text, p_body text, p_data jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = public as $$
  insert into public.notifications (user_id, title, body, data)
  values (p_user, p_title, p_body, coalesce(p_data, '{}'::jsonb));
$$;

-- chat: push the other person when a message arrives
create or replace function public.notify_new_message()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_job public.jobs; v_to uuid;
begin
  select * into v_job from public.jobs where id = new.job_id;
  v_to := case when new.sender_id = v_job.customer_id then v_job.mechanic_id else v_job.customer_id end;
  if v_to is not null then
    perform public.notify(v_to, 'New message', left(new.body, 80),
      jsonb_build_object('type','chat','job_id', new.job_id));
  end if;
  return new;
end $$;
create trigger messages_notify after insert on public.messages
  for each row execute function public.notify_new_message();
