-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.default_fee_bands()
 RETURNS TABLE(from_pct integer, to_pct integer, fee_cents integer, overage_fee_cents integer)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values (0, 25, 0, 1500), (25, 50, 15000, 800), (50, 100, 25000, 0)
$function$
