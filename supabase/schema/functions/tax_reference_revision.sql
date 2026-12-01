-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tax_reference_revision(p_country text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select encode(extensions.digest(convert_to(coalesce(string_agg(
           concat_ws('|', r.domain, r.country, r.key, r.valid_from, r.valid_to, r.value::text),
           E'\n' order by r.domain, r.country, r.key, r.valid_from), ''), 'UTF8'), 'sha256'), 'hex')
    from public.tax_reference r
   where r.country in (upper(btrim(coalesce(p_country, ''))), '*')
$function$
