-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_input_split(p_gross bigint, p_percent numeric, p_share numeric)
 RETURNS TABLE(net_cents bigint, deductible_cents bigint)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select n, round((p_gross - n)::numeric * greatest(0, least(100, p_share)) / 100)::bigint
    from (select public.vat_split_net(p_gross, p_percent) as n) x;
$function$
