-- Add shop_location & shop_address to public.mechanics and provide:
-- 1) nearby_verified_mechanics(p_lat, p_lng) for customer map browse pins
-- 2) update_my_shop_location(p_lat, p_lng, p_address) for mechanic shop setup/edit

alter table public.mechanics
  add column if not exists shop_location extensions.geography(Point,4326),
  add column if not exists shop_address  text;

create index if not exists mechanics_shop_location_gix
  on public.mechanics using gist (shop_location);

create or replace function public.nearby_verified_mechanics(
  p_lat double precision,
  p_lng double precision
)
returns table (
  user_id    uuid,
  shop_name  text,
  latitude   double precision,
  longitude  double precision
)
language sql
stable
security definer
set search_path = public, extensions, pg_temp
as $$
  select
    m.user_id,
    m.shop_name,
    st_y(m.shop_location::geometry) as latitude,
    st_x(m.shop_location::geometry) as longitude
  from public.mechanics m
  where m.status = 'approved'
    and m.shop_location is not null
    and p_lat between -90 and 90
    and p_lng between -180 and 180
    and st_dwithin(
      m.shop_location,
      st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography,
      10000
    )
  order by st_distance(
    m.shop_location,
    st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography
  ) asc
  limit 20;
$$;

revoke all on function public.nearby_verified_mechanics(double precision, double precision) from public, anon;
grant execute on function public.nearby_verified_mechanics(double precision, double precision) to authenticated;

create or replace function public.update_my_shop_location(
  p_lat     double precision,
  p_lng     double precision,
  p_address text default null
)
returns void
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_lat is null or p_lng is null
     or p_lat not between -90 and 90
     or p_lng not between -180 and 180 then
    raise exception 'bad_location';
  end if;

  update public.mechanics
     set shop_location = st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography,
         shop_address  = nullif(trim(coalesce(p_address, '')), '')
   where user_id = v_uid;

  if not found then
    raise exception 'mechanic_not_found';
  end if;
end;
$$;

revoke all on function public.update_my_shop_location(double precision, double precision, text) from public, anon;
grant execute on function public.update_my_shop_location(double precision, double precision, text) to authenticated;
