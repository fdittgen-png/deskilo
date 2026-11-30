-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_set_opening_hours(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  perform public.mcp_setup_target_guard(p_workspace_id, p_args, array['workspace_id', 'request_id',
    'open_weekdays', 'work_start_minutes', 'half_boundary_minutes', 'work_end_minutes']);
  v := public.setup_hours_plan(p_workspace_id, p_args);
  if v->'changes' = '[]'::jsonb then
    raise exception 'the hours change nothing' using errcode = '22023';
  end if;
  return jsonb_build_object('kind', 'opening_hours', 'changes', v->'changes', 'revision', v->>'revision');
end;
$function$
