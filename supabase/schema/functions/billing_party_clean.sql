-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_clean(p_party jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  -- Only the named fields, as trimmed text; anything else is ignored.
  select coalesce(jsonb_object_agg(k, btrim(p_party ->> k)), '{}'::jsonb)
    from unnest(array['courtesy','first_name','last_name','company','street','postal_code',
                      'city','subdivision','country_code','vat_id','legal_id','email','phone']) k
   where p_party ? k and jsonb_typeof(p_party -> k) = 'string';
$function$
