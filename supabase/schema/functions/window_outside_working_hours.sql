-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.window_outside_working_hours(p_local_start timestamp without time zone, p_local_end timestamp without time zone, p_ws_start integer, p_ws_end integer)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select not exists (
    select 1
    from generate_series(p_local_start::date::timestamp,
                         (p_local_end - interval '1 second')::date::timestamp,
                         interval '1 day') gd
    where p_local_start < gd + make_interval(mins => p_ws_end)
      and p_local_end   > gd + make_interval(mins => p_ws_start)
  );
$function$
