-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.plan_month_fee(p_workspace_id uuid, p_share integer)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select b.fee_cents::bigint from public.fee_bands b
   where b.workspace_id = p_workspace_id and b.from_pct < p_share and p_share <= b.to_pct
   limit 1;
$function$
