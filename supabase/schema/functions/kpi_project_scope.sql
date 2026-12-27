-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_project_scope(p_workspace_id uuid, p_scope jsonb, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_months int := (public.setting_value(null, 'kpi.finance_range_months') #>> '{}')::int;
  v_first date := to_date(p_from, 'YYYY-MM');
  v_after date := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date;
begin
  perform public.require_overview_functions(p_workspace_id, array['standaloneInvoicing']);
  if v_after > v_first + make_interval(months => v_months + 1) then
    perform public.refuse('DKB02', '{"reason": "months"}'::jsonb, 'these are too many months for one answer');
  end if;
  return (p_scope - 'current') || jsonb_build_object('version', 1, 'from', p_from, 'to', p_to, 'first_day', v_first,
    'cutoff', v_after - 1, 'over', v_after <= public.workspace_today(p_workspace_id));
end
$function$
