-- 010_seed.sql
-- PLACEHOLDER VALUES: the owner must confirm every number below (see section 13 of the spec).
set search_path = public, extensions;

insert into public.app_settings (key, value, description) values
 ('accept_window_seconds',          '60',  'Customer can cancel free / confirm during this window after a mechanic accepts'),
 ('free_cancel_limit_per_day',      '3',   'Max customer cancels after a mechanic accepted, per rolling 24 h, before new requests are blocked'),
 ('broadcast_radius_km',            '10',  'Max distance for sending a request to mechanics'),
 ('offer_expiry_seconds',           '180', 'A request nobody accepts expires after this long'),
 ('location_fresh_seconds',         '120', 'Mechanic location older than this is considered stale'),
 ('location_save_interval_seconds', '20',  'How often the location trail is saved while a job is active'),
 ('arrival_geofence_m',             '100', 'Mechanic must be within this many metres of the pin to press Arrived'),
 ('cancel_fee_base',                '20',  'PLACEHOLDER: INR base of the after-arrival cancellation fee'),
 ('cancel_fee_per_km',              '5',   'PLACEHOLDER: INR per km of route distance'),
 ('cancel_fee_cap',                 '80',  'PLACEHOLDER: INR maximum cancellation fee'),
 ('cancel_fee_commission_pct',      '10',  'PLACEHOLDER: VLink share of a collected cancellation fee'),
 ('default_commission_pct',         '10',  'PLACEHOLDER: VLink commission % when a service has none of its own'),
 ('mechanic_dues_block_limit',      '500', 'PLACEHOLDER: mechanic stops receiving requests when he owes VLink this much (INR)'),
 ('cash_declaration_window_hours',  '24',  'Customer may declare the cash amount paid within this many hours'),
 ('waive_fee_on_quote_reject',      '0',   '1 = no cancellation fee when the customer rejects the quote after arrival')
on conflict (key) do nothing;

insert into public.services (code, name, description, requires_quote, is_active, sort_order) values
 ('puncture',          'Puncture repair',            'Fixed price per tyre',                         false, true,  10),
 ('jump_start',        'Battery jump-start',         'Fixed price. Enable after price bands are set', false, false, 20),
 ('fuel_delivery',     'Fuel delivery',              'Fixed price. Enable after price bands are set', false, false, 30),
 ('minor_adjustment',  'Minor adjustment',           'Fixed price. Enable after price bands are set', false, false, 40),
 ('general_repair',    'General repair',             'Quote after inspection',                       true,  true,  50),
 ('battery_issue',     'Battery problem',            'Quote after inspection',                       true,  true,  60),
 ('towing',            'Towing',                     'Quote after inspection',                       true,  true,  70)
on conflict (code) do nothing;

-- PLACEHOLDER price bands (INR). Set from what the pilot mechanics actually charge.
insert into public.service_price_bands (service_id, vehicle_type, min_price, max_price)
select s.id, v.vt, v.lo, v.hi
from public.services s
join (values ('bike'::public.vehicle_type, 100, 400), ('car'::public.vehicle_type, 200, 700)) as v(vt, lo, hi) on true
where s.code = 'puncture'
on conflict do nothing;
