-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rights_in_form(p_list jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_list is null or jsonb_typeof(p_list) <> 'array' or jsonb_path_exists(p_list, 'strict $[*] ? (@.type() <> "string")') then
    raise exception 'the rights of a role are a list of names' using errcode = 'DKN02', detail = 'configuration';
  end if;
  return array(select x from jsonb_array_elements_text(p_list) with ordinality l(x, n) group by x order by min(n));
end
$function$
