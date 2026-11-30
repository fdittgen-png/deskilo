-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_memberships_current(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(
    p_workspace_id, 'people.active_memberships_current', p_from, p_to);
  v_count int;
begin
  select count(*) into v_count from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active';
  return jsonb_build_object(
    'kpi', 'people.active_memberships_current', 'version', 1,
    'from', p_from, 'to', p_to,
    'value', v_count, 'count', v_count, 'currency', '',
    'quality', case when (v_scope ->> 'current')::boolean then '[]'::jsonb
                    else '["not_recorded"]'::jsonb end,
    'reasons', case when (v_scope ->> 'current')::boolean then '[]'::jsonb
                    else '["current_state"]'::jsonb end,
    'computed_at', now());
end
$function$
