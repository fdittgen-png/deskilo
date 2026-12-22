-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_country(p_channel text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_channel when 'it_sdi' then 'IT' when 'es_verifactu' then 'ES'
                        when 'pl_ksef' then 'PL' when 'ro_efactura' then 'RO' end
$function$
