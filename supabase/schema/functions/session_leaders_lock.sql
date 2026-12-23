-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leaders_lock(p_practitioners uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  for v_id in select distinct x from unnest(p_practitioners) x where x is not null order by x loop
    perform pg_advisory_xact_lock(hashtextextended('session_practitioner:' || v_id::text, 0));
  end loop;
end;
$function$
