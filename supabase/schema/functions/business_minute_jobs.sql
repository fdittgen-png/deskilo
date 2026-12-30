-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_minute_jobs()
 RETURNS TABLE(job text, place integer, every integer, minute integer)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  -- the notices come last, so that what the others say is told in the same minute
  select a.job, a.place::integer, case when m = '*' then 1 when m like '*/%' then substr(m, 3)::integer else 60 end, case when m ~ '^\d+$' then m::integer else 0 end
    from unnest(array['deskilo-sessions-ahead', 'deskilo-stock-cycle-counts', 'deskilo-session-room-hire', 'deskilo-session-attendance', 'deskilo-session-deposit-holds',
                      'deskilo-class-purchase-holds', 'deskilo-session-offers', 'deskilo-session-join-requests', 'deskilo-session-notices']) with ordinality a(job, place)
    join public.scheduled_jobs() s on s.job = a.job, split_part(s.schedule, ' ', 1) m
   order by 2
$function$
