-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_default_vat_rate_id(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from public.vat_rates
   where workspace_id = p_workspace_id and is_default and active and public.workspace_charges_vat(p_workspace_id)
   limit 1;
$function$
