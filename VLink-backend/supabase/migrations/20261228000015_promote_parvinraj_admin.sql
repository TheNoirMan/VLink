-- Promote the requested existing account without changing any other user.
do $$
declare
  v_user_id uuid;
begin
  select id into v_user_id
  from auth.users
  where lower(email) = lower('parvinraj545@gmail.com')
  limit 1;

  if v_user_id is null then
    raise exception 'No Supabase account found for parvinraj545@gmail.com';
  end if;

  update public.profiles
  set role = 'admin'
  where id = v_user_id;

  if not found then
    raise exception 'Account exists but no profile row was found for %', v_user_id;
  end if;
end $$;
