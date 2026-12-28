-- Switch Battery jump-start, Fuel delivery, and Minor adjustment to quote-after-inspection
-- because they have no configured service_price_bands rows.

update public.services
   set requires_quote = true
 where name in (
   'Battery jump-start',
   'Fuel delivery',
   'Minor adjustment'
 );
