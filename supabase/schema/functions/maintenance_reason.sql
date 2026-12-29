-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.maintenance_reason(p_sqlstate text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when public.billing_run_collided(p_sqlstate) then 'met_another_run'
    when p_sqlstate like 'DK%' or p_sqlstate = 'P0001' then 'refused'
    when left(p_sqlstate, 2) in ('23', '27', '44') then 'broken_rule'
    when left(p_sqlstate, 2) = '22' then 'bad_value'
    when p_sqlstate = '42501' or left(p_sqlstate, 2) = '28' then 'not_allowed'
    else 'other' end
$function$
