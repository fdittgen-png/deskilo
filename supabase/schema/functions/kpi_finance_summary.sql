-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_finance_summary(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- whoever may not read them, or nobody, is refused there
  v_months jsonb := public.kpi_finance_months(p_workspace_id, p_from, p_to);
begin
  if auth.uid() is null then return v_months; end if;
  return v_months || public.kpi_same_days(p_workspace_id, p_from, p_to, v_months ->> 'timezone');
end
$function$
