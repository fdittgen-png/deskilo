-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_of(p_country text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select c.channel from unnest(array['it_sdi', 'es_verifactu', 'pl_ksef', 'ro_efactura']) c(channel)
   where public.national_channel_country(c.channel) = upper(btrim(coalesce(p_country, '')))
$function$
