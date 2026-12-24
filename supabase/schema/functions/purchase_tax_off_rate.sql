-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_tax_off_rate(p_gross bigint, p_rate numeric, p_tax bigint)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select abs(p_tax - (p_gross - public.vat_split_net(p_gross, p_rate))) > 1;
$function$
