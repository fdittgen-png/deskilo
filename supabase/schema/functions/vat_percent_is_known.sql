-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_percent_is_known(p_workspace uuid, p_percent numeric)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_percent is null
      or exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace and r.active and r.percent = p_percent);
$function$
