-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.valuation_bridge(r asset_valuation_rows)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when r.opening_minor is null or r.additions_minor is null or r.disposals_minor is null
      or r.depreciation_minor is null or r.impairment_minor is null or r.closing_minor is null then 'unknown'
    when r.opening_minor + r.additions_minor - r.disposals_minor - r.depreciation_minor - r.impairment_minor
         = r.closing_minor then 'ok'
    else 'mismatch' end;
$function$
