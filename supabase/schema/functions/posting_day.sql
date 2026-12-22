-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_day(p_at timestamp with time zone, p_tz text, p_utc_days datemultirange)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case when d.utc <@ p_utc_days or d.local <@ p_utc_days then d.utc else d.local end
    from (select (p_at at time zone 'UTC')::date as utc, (p_at at time zone p_tz)::date as local) d;
$function$
