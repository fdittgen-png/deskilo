-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profile_person_name(p profiles)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when btrim(coalesce(p.first_name, '')) = '' then upper(btrim(coalesce(p.last_name, '')))
    when btrim(coalesce(p.last_name, ''))  = '' then btrim(p.first_name)
    else btrim(p.first_name) || ' ' || upper(btrim(p.last_name))
  end;
$function$
