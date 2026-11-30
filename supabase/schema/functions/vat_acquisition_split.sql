-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_acquisition_split(p_net bigint, p_percent numeric, p_share numeric)
 RETURNS TABLE(tax_cents bigint, deductible_cents bigint)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select t, round(t::numeric * greatest(0, least(100, p_share)) / 100)::bigint
    from (select round(p_net::numeric * p_percent / 100)::bigint as t) x;
$function$
