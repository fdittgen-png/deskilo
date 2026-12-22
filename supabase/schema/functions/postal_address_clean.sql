-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.postal_address_clean(p_address jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(k, btrim(p_address ->> k)), '{}'::jsonb)
    from unnest(array['street', 'postal_code', 'city', 'subdivision', 'country_code']) k
   where p_address ? k and jsonb_typeof(p_address -> k) = 'string';
$function$
