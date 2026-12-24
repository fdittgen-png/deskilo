-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_mirror_asked(p_accept boolean, p_mirror text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_mirror text := coalesce(p_mirror, 'none');
begin
  if v_mirror not in ('none', 'new')
     and v_mirror !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or v_mirror <> 'none' and not p_accept then
    raise exception 'a confirmation names no record, a new one or one of its own' using errcode = 'DKU07';
  end if;
  return v_mirror;
end;
$function$
