-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_stock_below_minimum(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'stock.below_minimum', p_from, p_to);
  v_count bigint;
begin
  perform public.require_overview_functions(p_workspace_id, array['stockManagement', 'stockReorder']);
  -- the rows of the page of what is low: one per item and site
  select count(*) into v_count from public.stock_low_rows(p_workspace_id, null);
  return public.overview_count_figure('stock.below_minimum', p_from, p_to, v_scope, v_count);
end
$function$
