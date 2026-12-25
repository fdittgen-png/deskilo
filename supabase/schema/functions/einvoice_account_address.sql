-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_account_address(p_base_url text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select regexp_replace(lower(coalesce(substring(u from '^[^/]*//[^/]*'), '')), '^(https://.*):443$', '\1')
         || rtrim(coalesce(substring(u from '^[^/]*//[^/]*(/.*)$'), ''), '/')
    from btrim(p_base_url) u;
$function$
