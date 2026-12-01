-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profile_postal_block(p profiles, p_workspace_country text DEFAULT ''::text, p_lang text DEFAULT ''::text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array_to_string(array_remove(array[
    case when btrim(coalesce(p.company, '')) <> ''
         then nullif(btrim(concat_ws(' ',
                nullif(public.courtesy_word(p.courtesy, p_lang), ''),
                nullif(public.profile_person_name(p), ''))), '') end,
    nullif(btrim(coalesce(p.street, '')), ''),
    nullif(btrim(concat_ws(' ', nullif(btrim(coalesce(p.postal_code, '')), ''),
                                nullif(upper(btrim(coalesce(p.city, ''))), ''))), ''),
    case when btrim(coalesce(p.country_code, '')) <> ''
          and btrim(coalesce(p_workspace_country, '')) <> ''
          and upper(btrim(p.country_code)) <> upper(btrim(p_workspace_country))
         then upper(btrim(p.country_code)) end
  ], null), E'\n');
$function$
