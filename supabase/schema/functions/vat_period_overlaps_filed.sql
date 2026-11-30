-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_period_overlaps_filed(p_workspace_id uuid, p_start date, p_end date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.vat_declarations d
     where d.workspace_id = p_workspace_id and d.status = 'filed'
       and d.period_start <= p_end and d.period_end >= p_start
       and (d.period_start, d.period_end) is distinct from (p_start, p_end));
$function$
