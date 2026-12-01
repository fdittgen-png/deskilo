-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_cash_reason_active(p_workspace_id uuid, p_code text, p_process text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.counter_cash_reasons r
                  where r.workspace_id = p_workspace_id and r.code = btrim(coalesce(p_code, ''))
                    and not r.archived and p_process = any (r.processes))
$function$
