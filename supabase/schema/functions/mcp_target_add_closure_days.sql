-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_add_closure_days(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  perform public.mcp_setup_target_guard(p_workspace_id, p_args, array['workspace_id', 'request_id', 'days', 'reason']);
  v := public.setup_closure_plan(p_workspace_id, p_args);
  if v->'days' = '[]'::jsonb then
    raise exception 'every one of these days is already closed' using errcode = '22023';
  end if;
  return jsonb_build_object('kind', 'closure_days', 'days', v->'days', 'reason', v->>'reason',
    'revision', v->>'revision');
end;
$function$
