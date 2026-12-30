-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charge_day_facts(p_what text, p_day date)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('kind', 'room_day', 'version', 1, 'values', jsonb_build_object('room', p_what, 'day', p_day::text))
$function$
