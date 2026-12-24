-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_tax_country(p_supplier_snapshot jsonb, p_supplier text, p_business text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select upper(btrim(coalesce(nullif(btrim(p_supplier_snapshot ->> 'country_code'), ''), nullif(btrim(p_supplier), ''), p_business, '')));
$function$
