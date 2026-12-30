-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_pending_actions_current(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(
    p_workspace_id, 'operations.pending_actions_current', p_from, p_to);
  v_requests int;
  v_joins int;
begin
  -- What waits on a decision of the space now: the requests its validators
  -- have not decided, and the people asking to join. Read as they stand;
  -- nothing is expired or swept by reading.
  select count(*) into v_requests from public.events e
   where e.workspace_id = p_workspace_id and e.status = 'pending';
  select count(*) into v_joins from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'pending';
  return jsonb_build_object(
    'kpi', 'operations.pending_actions_current', 'version', 1,
    'from', p_from, 'to', p_to,
    'value', v_requests + v_joins, 'count', v_requests + v_joins,
    'currency', '',
    'quality', case when (v_scope ->> 'current')::boolean then '[]'::jsonb
                    else '["not_recorded"]'::jsonb end,
    'reasons', case when (v_scope ->> 'current')::boolean then '[]'::jsonb
                    else '["current_state"]'::jsonb end,
    'computed_at', public.business_now(p_workspace_id));
end
$function$
