-- Create mechanic accounts as mechanic profiles from the first auth signup.
-- The account type is supplied in auth user metadata as `account_type`.
set search_path = public, extensions;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_role public.user_role := case
    when new.raw_user_meta_data->>'account_type' = 'mechanic'
      then 'mechanic'::public.user_role
    else 'customer'::public.user_role
  end;
begin
  insert into public.profiles (id, role, email, full_name, avatar_url)
  values (
    new.id, v_role, new.email,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'),
    coalesce(new.raw_user_meta_data->>'avatar_url', new.raw_user_meta_data->>'picture'))
  on conflict (id) do nothing;

  if v_role = 'mechanic' then
    insert into public.mechanics (user_id) values (new.id) on conflict (user_id) do nothing;
  end if;
  return new;
end $$;

-- Existing accounts remain unchanged. New client signups must use the metadata
-- value above; role changes are still controlled by admin/RLS policies.

create or replace function public.submit_mechanic_application(
  p_shop_name text,
  p_experience_years smallint,
  p_vehicle_types public.vehicle_type[],
  p_phone text default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_admin uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.profiles where id = v_uid and role = 'mechanic') then
    raise exception 'mechanic_account_required';
  end if;
  update public.profiles set phone = coalesce(p_phone, phone) where id = v_uid;
  update public.mechanics set
    shop_name = nullif(trim(p_shop_name), ''),
    experience_years = p_experience_years,
    vehicle_types = coalesce(p_vehicle_types, '{bike}'),
    status = 'pending', is_online = false
  where user_id = v_uid;
  if not found then raise exception 'mechanic_not_found'; end if;
  for v_admin in select id from public.profiles where role = 'admin' loop
    perform public.notify(v_admin, 'New mechanic application', p_shop_name,
      jsonb_build_object('type','mechanic_application','mechanic_id', v_uid));
  end loop;
end $$;

grant execute on function public.submit_mechanic_application(text, smallint, public.vehicle_type[], text) to authenticated;
