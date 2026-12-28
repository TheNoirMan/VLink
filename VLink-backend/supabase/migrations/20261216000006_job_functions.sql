-- 006_job_functions.sql
-- All writes to jobs go through these functions (clients have no direct INSERT/UPDATE on jobs).
set search_path = public, extensions;

-- ---------------------------------------------------------------------------
-- MECHANIC ONBOARDING / PRESENCE
-- ---------------------------------------------------------------------------
create or replace function public.become_mechanic(
  p_shop_name text, p_experience_years smallint,
  p_vehicle_types public.vehicle_type[], p_phone text default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_admin uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if (select role from public.profiles where id = v_uid) <> 'customer' then
    raise exception 'already_has_role';
  end if;
  if exists (select 1 from public.jobs where customer_id = v_uid) then
    raise exception 'account_has_customer_jobs';
  end if;
  update public.profiles set role = 'mechanic', phone = coalesce(p_phone, phone) where id = v_uid;
  insert into public.mechanics (user_id, shop_name, experience_years, vehicle_types)
  values (v_uid, p_shop_name, p_experience_years, coalesce(p_vehicle_types, '{bike}'))
  on conflict (user_id) do nothing;
  for v_admin in select id from public.profiles where role = 'admin' loop
    perform public.notify(v_admin, 'New mechanic application', p_shop_name,
      jsonb_build_object('type','mechanic_application','mechanic_id', v_uid));
  end loop;
end $$;

create or replace function public.set_online(p_online boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  update public.mechanics set is_online = p_online
   where user_id = v_uid and status = 'approved';
  if not found then raise exception 'not_approved_mechanic'; end if;
end $$;

-- Called by the mechanic app every ~15-20 s while online. (Live movement is sent over Realtime Broadcast.)
create or replace function public.update_my_location(p_lat double precision, p_lng double precision)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_job uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'bad_location'; end if;
  update public.mechanics
     set last_location = st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography,
         last_location_at = now()
   where user_id = v_uid and status = 'approved';
  if not found then raise exception 'not_approved_mechanic'; end if;

  select id into v_job from public.jobs
   where mechanic_id = v_uid
     and status in ('accepted','en_route','arrived','inspecting','quoted','in_service') limit 1;
  if v_job is not null and not exists (
       select 1 from public.job_locations
        where job_id = v_job
          and recorded_at > now() - make_interval(secs => public.setting_num('location_save_interval_seconds')::double precision)) then
    insert into public.job_locations (job_id, mechanic_id, location)
    values (v_job, v_uid, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- OFFERS (broadcast to nearby mechanics)
-- ---------------------------------------------------------------------------
create or replace function public.create_offers_for_job(p_job_id uuid)
returns integer language plpgsql security definer set search_path = public, extensions as $$
declare v_count integer := 0;
begin
  with ins as (
    insert into public.job_offers (job_id, mechanic_id, distance_km, expires_at)
    select j.id, m.user_id,
           round((st_distance(m.last_location, j.pickup) / 1000.0)::numeric, 2),
           j.expires_at
      from public.jobs j
      join public.mechanics m on true
     where j.id = p_job_id
       and j.status = 'requested'
       and m.status = 'approved'
       and m.is_online
       and m.user_id <> j.customer_id
       and m.last_location is not null
       and m.last_location_at > now() - make_interval(secs => public.setting_num('location_fresh_seconds')::double precision)
       and j.vehicle_type = any (m.vehicle_types)
       and not (m.user_id = any (j.rejected_mechanic_ids))
       and st_dwithin(m.last_location, j.pickup,
             least(m.service_radius_km, public.setting_num('broadcast_radius_km')) * 1000)
       and exists (select 1 from public.mechanic_rate_card rc
                    where rc.mechanic_id = m.user_id and rc.service_id = j.service_id
                      and rc.vehicle_type = j.vehicle_type and rc.is_active)
       and coalesce((select b.balance from public.mechanic_balances b where b.mechanic_id = m.user_id), 0)
             > -public.setting_num('mechanic_dues_block_limit')
       and not exists (select 1 from public.jobs a where a.mechanic_id = m.user_id
                        and a.status in ('accepted','en_route','arrived','inspecting','quoted','in_service'))
       and not exists (select 1 from public.jobs c   -- cool-down: customer just cancelled on this mechanic
                        where c.customer_id = j.customer_id and c.mechanic_id = m.user_id
                          and c.status = 'cancelled' and c.cancelled_by = c.customer_id
                          and c.cancelled_at > now() - interval '10 minutes')
    on conflict (job_id, mechanic_id) do update
       set status = 'offered', offered_at = now(),
           expires_at = excluded.expires_at, distance_km = excluded.distance_km
       where job_offers.status = 'expired'
    returning mechanic_id, job_id
  )
  insert into public.notifications (user_id, title, body, data)
  select mechanic_id, 'New request nearby', 'A customer needs help. Tap to view.',
         jsonb_build_object('type','job_offer','job_id', job_id)
    from ins;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

-- Mechanic's inbox of open requests. Exact pickup is NOT exposed (rounded to ~1 km) until accept.
create or replace function public.nearby_requests()
returns table (
  offer_id uuid, job_id uuid, service_id integer, service_name text,
  vehicle_type public.vehicle_type, distance_km numeric, approx_lat numeric, approx_lng numeric,
  offered_price numeric, requires_quote boolean, expires_at timestamptz, requested_at timestamptz)
language sql stable security definer set search_path = public, extensions as $$
  select o.id, j.id, j.service_id, s.name, j.vehicle_type, o.distance_km,
         round(st_y(j.pickup::geometry)::numeric, 2), round(st_x(j.pickup::geometry)::numeric, 2),
         rc.price, j.requires_quote, o.expires_at, j.created_at
    from public.job_offers o
    join public.jobs j on j.id = o.job_id
    join public.services s on s.id = j.service_id
    left join public.mechanic_rate_card rc
           on rc.mechanic_id = o.mechanic_id and rc.service_id = j.service_id and rc.vehicle_type = j.vehicle_type
   where o.mechanic_id = auth.uid()
     and o.status = 'offered' and o.expires_at > now()
     and j.status = 'requested'
   order by o.distance_km
$$;

create or replace function public.decline_offer(p_job_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.job_offers set status = 'declined'
   where job_id = p_job_id and mechanic_id = auth.uid() and status = 'offered';
$$;

-- ---------------------------------------------------------------------------
-- CUSTOMER: REQUEST A JOB
-- ---------------------------------------------------------------------------
create or replace function public.request_job(
  p_vehicle_id uuid, p_service_id integer, p_lat double precision, p_lng double precision,
  p_address text default null, p_note text default null, p_photo_path text default null)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_vehicle public.vehicles; v_service public.services; v_job_id uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if exists (select 1 from public.profiles where id = v_uid and (is_blocked or role <> 'customer')) then
    raise exception 'customers_only_or_blocked';
  end if;
  if p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'bad_location'; end if;

  select * into v_vehicle from public.vehicles where id = p_vehicle_id and owner_id = v_uid;
  if not found then raise exception 'vehicle_not_found'; end if;
  select * into v_service from public.services where id = p_service_id and is_active;
  if not found then raise exception 'service_unavailable'; end if;

  if exists (select 1 from public.customer_fees_due where customer_id = v_uid and status = 'open') then
    raise exception 'unpaid_cancellation_fee';
  end if;
  if (select count(*) from public.jobs
       where customer_id = v_uid and status = 'cancelled' and cancelled_by = v_uid
         and accepted_at is not null and cancelled_at > now() - interval '24 hours')
     >= public.setting_num('free_cancel_limit_per_day') then
    raise exception 'too_many_cancellations';
  end if;

  insert into public.jobs (customer_id, vehicle_id, vehicle_type, service_id, requires_quote,
                           pickup, pickup_address, pickup_note, issue_photo_path, expires_at)
  values (v_uid, v_vehicle.id, v_vehicle.type, v_service.id, v_service.requires_quote,
          st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography, p_address, p_note, p_photo_path,
          now() + make_interval(secs => public.setting_num('offer_expiry_seconds')::double precision))
  returning id into v_job_id;

  perform public.create_offers_for_job(v_job_id);
  return v_job_id;
exception when unique_violation then
  raise exception 'active_job_exists';
end $$;

-- ---------------------------------------------------------------------------
-- MECHANIC: ACCEPT (first one wins) -> customer has ~60 s to confirm or cancel free
-- ---------------------------------------------------------------------------
create or replace function public.accept_job(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_mech public.mechanics; v_job public.jobs; v_svc public.services;
  v_price numeric(10,2); v_dist numeric(6,2); v_comm numeric(5,2); v_balance numeric;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_mech from public.mechanics where user_id = v_uid for update;  -- serialises this mechanic's accepts
  if not found or v_mech.status <> 'approved' then raise exception 'not_approved_mechanic'; end if;
  if not v_mech.is_online then raise exception 'mechanic_offline'; end if;
  if v_mech.last_location is null
     or v_mech.last_location_at < now() - make_interval(secs => public.setting_num('location_fresh_seconds')::double precision) then
    raise exception 'location_stale';
  end if;
  v_balance := coalesce((select balance from public.mechanic_balances where mechanic_id = v_uid), 0);
  if v_balance <= -public.setting_num('mechanic_dues_block_limit') then raise exception 'dues_limit_reached'; end if;

  if not exists (select 1 from public.job_offers
                  where job_id = p_job_id and mechanic_id = v_uid and status = 'offered' and expires_at > now()) then
    raise exception 'no_valid_offer';
  end if;

  select * into v_job from public.jobs where id = p_job_id;
  if not found or v_job.status <> 'requested' then raise exception 'job_already_taken'; end if;
  select * into v_svc from public.services where id = v_job.service_id;
  if not v_svc.requires_quote then
    select price into v_price from public.mechanic_rate_card
     where mechanic_id = v_uid and service_id = v_job.service_id
       and vehicle_type = v_job.vehicle_type and is_active;
    if v_price is null then raise exception 'rate_card_missing'; end if;
  end if;

  -- estimated route distance (straight line x 1.3). An Edge Function may overwrite it later with Mapbox Directions.
  v_dist := round((st_distance(v_mech.last_location, v_job.pickup) / 1000.0 * 1.3)::numeric, 2);
  v_comm := coalesce(v_svc.commission_pct, public.setting_num('default_commission_pct'));

  update public.jobs
     set status = 'accepted', mechanic_id = v_uid, accepted_at = now(),
         agreed_price = v_price, route_distance_km = v_dist, commission_pct = v_comm
   where id = p_job_id and status = 'requested' and mechanic_id is null
   returning * into v_job;
  if not found then raise exception 'job_already_taken'; end if;   -- someone else won the race

  if v_price is not null then
    insert into public.job_items (job_id, kind, description, qty, unit_price, approved, created_by)
    values (p_job_id, 'base', v_svc.name, 1, v_price, true, v_uid);
  end if;
  update public.job_offers set status = 'accepted' where job_id = p_job_id and mechanic_id = v_uid;
  update public.job_offers set status = 'expired'  where job_id = p_job_id and mechanic_id <> v_uid and status = 'offered';

  perform public.notify(v_job.customer_id, 'Mechanic found',
    'Check the price and confirm within a minute.',
    jsonb_build_object('type','job_accepted','job_id', p_job_id));
  return v_job;
exception when unique_violation then
  raise exception 'already_on_job';
end $$;

-- customer taps Confirm during the window -> mechanic may start travelling immediately
create or replace function public.customer_confirm_job(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs;
begin
  update public.jobs set status = 'en_route', customer_confirmed_at = now(), en_route_at = now()
   where id = p_job_id and customer_id = auth.uid() and status = 'accepted'
   returning * into v_job;
  if not found then raise exception 'cannot_confirm'; end if;
  perform public.notify(v_job.mechanic_id, 'Customer confirmed', 'Start navigation to the customer.',
    jsonb_build_object('type','job_confirmed','job_id', p_job_id));
  return v_job;
end $$;

-- mechanic starts travelling once the confirm window has passed without a cancel
create or replace function public.start_travel(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs;
begin
  update public.jobs set status = 'en_route', en_route_at = now()
   where id = p_job_id and mechanic_id = auth.uid() and status = 'accepted'
     and accepted_at + make_interval(secs => public.setting_num('accept_window_seconds')::double precision) <= now()
   returning * into v_job;
  if not found then raise exception 'confirm_window_active_or_invalid'; end if;
  return v_job;
end $$;

-- GPS-verified arrival
create or replace function public.mark_arrived(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_job public.jobs; v_mech public.mechanics;
begin
  select * into v_job from public.jobs where id = p_job_id and mechanic_id = v_uid for update;
  if not found or v_job.status <> 'en_route' then raise exception 'invalid_state'; end if;
  select * into v_mech from public.mechanics where user_id = v_uid;
  if v_mech.last_location is null or v_mech.last_location_at < now() - interval '90 seconds' then
    raise exception 'location_stale';
  end if;
  if not st_dwithin(v_mech.last_location, v_job.pickup, public.setting_num('arrival_geofence_m')) then
    raise exception 'not_at_pickup';
  end if;
  update public.jobs set status = 'arrived', arrived_at = now() where id = p_job_id returning * into v_job;
  perform public.notify(v_job.customer_id, 'Mechanic arrived', 'Your mechanic is at your location.',
    jsonb_build_object('type','job_arrived','job_id', p_job_id));
  return v_job;
end $$;

create or replace function public.start_inspection(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs;
begin
  update public.jobs set status = 'inspecting'
   where id = p_job_id and mechanic_id = auth.uid() and status = 'arrived' and requires_quote
   returning * into v_job;
  if not found then raise exception 'invalid_state'; end if;
  return v_job;
end $$;

-- fixed-price services skip the quote step
create or replace function public.begin_service(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs;
begin
  update public.jobs set status = 'in_service', in_service_at = now()
   where id = p_job_id and mechanic_id = auth.uid() and status = 'arrived' and not requires_quote
   returning * into v_job;
  if not found then raise exception 'invalid_state'; end if;
  return v_job;
end $$;

-- ---------------------------------------------------------------------------
-- QUOTE AFTER INSPECTION + EXTRA ITEMS
-- p_items = [{"kind":"labour|part|other","description":"...","qty":1,"unit_price":250}, ...]
-- ---------------------------------------------------------------------------
create or replace function public._validate_items(p_items jsonb)
returns void language plpgsql immutable as $$
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) not between 1 and 30 then
    raise exception 'invalid_items';
  end if;
  if exists (select 1 from jsonb_to_recordset(p_items) as i(kind text, description text, qty numeric, unit_price numeric)
              where i.description is null or btrim(i.description) = ''
                 or i.unit_price is null or i.unit_price < 0 or coalesce(i.qty, 1) <= 0) then
    raise exception 'invalid_items';
  end if;
end $$;

create or replace function public.submit_quote(p_job_id uuid, p_items jsonb)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_job public.jobs;
begin
  perform public._validate_items(p_items);
  select * into v_job from public.jobs
   where id = p_job_id and mechanic_id = v_uid and status in ('arrived','inspecting') and requires_quote for update;
  if not found then raise exception 'invalid_state'; end if;
  delete from public.job_items where job_id = p_job_id and approved is null;   -- allow re-quote
  insert into public.job_items (job_id, kind, description, qty, unit_price, approved, created_by)
  select p_job_id, coalesce(i.kind, 'labour')::public.item_kind, btrim(i.description),
         coalesce(i.qty, 1), i.unit_price, null, v_uid
    from jsonb_to_recordset(p_items) as i(kind text, description text, qty numeric, unit_price numeric);
  update public.jobs set status = 'quoted' where id = p_job_id returning * into v_job;
  perform public.notify(v_job.customer_id, 'Quote ready', 'Review and approve the quote.',
    jsonb_build_object('type','quote_ready','job_id', p_job_id));
  return v_job;
end $$;

create or replace function public.respond_quote(p_job_id uuid, p_approve boolean)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_job public.jobs;
begin
  select * into v_job from public.jobs
   where id = p_job_id and customer_id = v_uid and status = 'quoted' for update;
  if not found then raise exception 'invalid_state'; end if;
  if p_approve then
    update public.job_items set approved = true where job_id = p_job_id and approved is null;
    update public.jobs set status = 'in_service', in_service_at = now()
     where id = p_job_id returning * into v_job;
    perform public.notify(v_job.mechanic_id, 'Quote approved', 'You can start the work.',
      jsonb_build_object('type','quote_approved','job_id', p_job_id));
    return v_job;
  end if;
  -- rejecting the quote after arrival counts as a cancel after arrival (fee unless the setting waives it)
  return public._cancel_job(p_job_id, v_uid, 'quote_rejected',
                            public.setting_num('waive_fee_on_quote_reject') = 1);
end $$;

create or replace function public.add_extra_items(p_job_id uuid, p_items jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_uid uuid := auth.uid(); v_job public.jobs;
begin
  perform public._validate_items(p_items);
  select * into v_job from public.jobs where id = p_job_id and mechanic_id = v_uid and status = 'in_service';
  if not found then raise exception 'invalid_state'; end if;
  insert into public.job_items (job_id, kind, description, qty, unit_price, approved, created_by)
  select p_job_id, 'extra', btrim(i.description), coalesce(i.qty, 1), i.unit_price, null, v_uid
    from jsonb_to_recordset(p_items) as i(kind text, description text, qty numeric, unit_price numeric);
  perform public.notify(v_job.customer_id, 'Extra work needs approval', 'Your mechanic added items.',
    jsonb_build_object('type','extra_items','job_id', p_job_id));
end $$;

create or replace function public.respond_extra_items(p_job_id uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs;
begin
  select * into v_job from public.jobs where id = p_job_id and customer_id = auth.uid() and status = 'in_service';
  if not found then raise exception 'invalid_state'; end if;
  update public.job_items set approved = p_approve where job_id = p_job_id and approved is null;
  perform public.notify(v_job.mechanic_id, case when p_approve then 'Extra items approved' else 'Extra items declined' end,
    null, jsonb_build_object('type','extra_items_response','job_id', p_job_id));
end $$;

create or replace function public.complete_job(p_job_id uuid)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs; v_total numeric(10,2);
begin
  select * into v_job from public.jobs
   where id = p_job_id and mechanic_id = auth.uid() and status = 'in_service' for update;
  if not found then raise exception 'invalid_state'; end if;
  if exists (select 1 from public.job_items where job_id = p_job_id and approved is null) then
    raise exception 'pending_items';
  end if;
  select coalesce(sum(amount), 0) into v_total from public.job_items where job_id = p_job_id and approved;
  if v_total <= 0 then raise exception 'nothing_to_bill'; end if;
  update public.jobs set status = 'completed', completed_at = now(), final_amount = v_total, payment_status = 'pending'
   where id = p_job_id returning * into v_job;
  perform public.notify(v_job.customer_id, 'Service completed', 'Please pay ₹' || v_total || '.',
    jsonb_build_object('type','pay_now','job_id', p_job_id, 'amount', v_total));
  return v_job;
end $$;

-- ---------------------------------------------------------------------------
-- CANCELLATION
-- Customer: free before the mechanic arrives; after arrival pays a small distance-based fee.
-- Mechanic: job goes back to the pool for other mechanics; his cancel counter goes up.
-- ---------------------------------------------------------------------------
create or replace function public._cancel_job(p_job_id uuid, p_actor uuid, p_reason text, p_waive_fee boolean default false)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
declare v_job public.jobs; v_fee numeric(10,2) := 0;
begin
  select * into v_job from public.jobs where id = p_job_id for update;
  if not found then raise exception 'job_not_found'; end if;

  if p_actor = v_job.customer_id then
    if v_job.status in ('requested','accepted','en_route') then
      v_fee := 0;
    elsif v_job.status in ('arrived','inspecting','quoted') then
      if not p_waive_fee then
        v_fee := round(least(public.setting_num('cancel_fee_cap'),
                   public.setting_num('cancel_fee_base')
                   + public.setting_num('cancel_fee_per_km') * coalesce(v_job.route_distance_km, 0)), 2);
      end if;
    else
      raise exception 'cannot_cancel_now';
    end if;
    update public.jobs set status = 'cancelled', cancelled_by = p_actor, cancelled_at = now(),
           cancel_reason = p_reason, cancel_fee_amount = v_fee
     where id = p_job_id returning * into v_job;
    update public.job_offers set status = 'expired' where job_id = p_job_id and status = 'offered';
    if v_fee > 0 then
      insert into public.customer_fees_due (customer_id, job_id, amount) values (v_job.customer_id, p_job_id, v_fee);
    end if;
    if v_job.mechanic_id is not null then
      perform public.notify(v_job.mechanic_id, 'Customer cancelled',
        case when v_fee > 0 then 'A convenience fee is due from the customer.' else 'The request was cancelled.' end,
        jsonb_build_object('type','job_cancelled','job_id', p_job_id));
    end if;
    return v_job;

  elsif p_actor = v_job.mechanic_id then
    if v_job.status not in ('accepted','en_route','arrived','inspecting','quoted') then
      raise exception 'cannot_cancel_now';
    end if;
    update public.mechanics set cancel_after_accept_count = cancel_after_accept_count + 1 where user_id = p_actor;
    delete from public.job_items where job_id = p_job_id;
    update public.job_offers set status = 'declined' where job_id = p_job_id and mechanic_id = p_actor;
    update public.jobs
       set status = 'requested', mechanic_id = null, accepted_at = null, customer_confirmed_at = null,
           en_route_at = null, arrived_at = null, agreed_price = null, route_distance_km = null,
           commission_pct = null,
           rejected_mechanic_ids = array_append(rejected_mechanic_ids, p_actor),
           expires_at = now() + make_interval(secs => public.setting_num('offer_expiry_seconds')::double precision)
     where id = p_job_id returning * into v_job;
    perform public.create_offers_for_job(p_job_id);
    perform public.notify(v_job.customer_id, 'Mechanic cancelled', 'We are finding another mechanic for you.',
      jsonb_build_object('type','mechanic_cancelled','job_id', p_job_id));
    return v_job;
  end if;
  raise exception 'not_your_job';
end $$;

create or replace function public.cancel_job(p_job_id uuid, p_reason text default null)
returns public.jobs language plpgsql security definer set search_path = public, extensions as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  return public._cancel_job(p_job_id, auth.uid(), p_reason, false);
end $$;

-- ---------------------------------------------------------------------------
-- CHAT
-- ---------------------------------------------------------------------------
create or replace function public.mark_messages_read(p_job_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.messages set read_at = now()
   where job_id = p_job_id and sender_id <> auth.uid() and read_at is null
     and public.is_job_participant(p_job_id);
$$;

-- ---------------------------------------------------------------------------
-- SWEEPS (run every minute by pg_cron)
-- ---------------------------------------------------------------------------
create or replace function public.run_job_sweeps()
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  -- requests nobody accepted in time
  with e as (
    update public.jobs set status = 'expired', cancelled_at = now()
     where status = 'requested' and expires_at < now()
     returning id, customer_id)
  insert into public.notifications (user_id, title, body, data)
  select customer_id, 'No mechanic available', 'Please try again in a few minutes.',
         jsonb_build_object('type','job_expired','job_id', id) from e;
  update public.job_offers set status = 'expired' where status = 'offered' and expires_at < now();

  -- accepted jobs whose confirm window passed: let the mechanic go
  with a as (
    update public.jobs set status = 'en_route', en_route_at = now()
     where status = 'accepted'
       and accepted_at + make_interval(secs => public.setting_num('accept_window_seconds')::double precision) <= now()
     returning id, mechanic_id)
  insert into public.notifications (user_id, title, body, data)
  select mechanic_id, 'Start navigation', 'Head to the customer now.',
         jsonb_build_object('type','job_en_route','job_id', id) from a;
end $$;
