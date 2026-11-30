-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_split_net(p_gross bigint, p_percent numeric)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when coalesce(p_percent, 0) <= 0 then p_gross
              else round(p_gross::numeric * 100 / (100 + p_percent))::bigint end;
$function$
