-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_days(p_from timestamp with time zone, p_to timestamp with time zone, p_tz text, p_two_from date)
 RETURNS TABLE(day date, begins numeric, ends numeric)
 LANGUAGE sql
 IMMUTABLE
AS $function$
  -- minutes of the clock on the wall: a day of 23 or 25 hours is a day like the others
  select b.s::date + n,
         case when n = 0 then extract(epoch from b.s::time) / 60 else 0 end,
         case when b.s::date + n = b.e::date then extract(epoch from b.e::time) / 60 else 1440 end
    from (select p_from at time zone p_tz as s, p_to at time zone p_tz as e) b
    cross join lateral generate_series(0, greatest(0, b.e::date - b.s::date - (b.e::time = time '00:00')::int)) n
   -- a booking until midnight does not touch the next day; before the first day of the rule one counts on the day it begins only
   where n = 0 or b.s::date + n >= p_two_from
$function$
