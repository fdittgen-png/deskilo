-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.known_rights(p_list jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_rights text[] := public.rights_in_form(p_list);
  v_unknown text[] := public.rights_beyond(v_rights, public.role_permission_catalog());
begin
  if cardinality(v_unknown) > 0 then
    raise exception 'unknown permission %', v_unknown[1] using errcode = 'DKN02', detail = 'permission';
  end if;
  return v_rights;
end
$function$
