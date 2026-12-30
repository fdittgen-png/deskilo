-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_minute_on(p_at timestamp with time zone, p_every integer, p_minute integer)
 RETURNS timestamp with time zone
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select to_timestamp(ceil((extract(epoch from p_at) - 60 * p_minute) / (60 * p_every)) * 60 * p_every + 60 * p_minute)
$function$
