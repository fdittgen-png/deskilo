-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_id_list(p_list jsonb)
 RETURNS uuid[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_list is null or p_list = 'null'::jsonb then '{}'::uuid[]
    when jsonb_typeof(p_list) <> 'array'
      or jsonb_path_exists(p_list, 'strict $[*] ? (@.type() != "string" || !(@ like_regex "^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$" flag "i"))') then null
    else array(select distinct x::uuid from jsonb_array_elements_text(p_list) x)
  end
$function$
