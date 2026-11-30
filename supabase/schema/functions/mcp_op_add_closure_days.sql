-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_add_closure_days(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id', 'days', 'reason']);
  v jsonb;
begin
  if v_refusal is not null then return v_refusal; end if;
  if not public.has_permission(c.workspace_id, 'workspaceSettings') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v := public.setup_closure_plan(c.workspace_id, p_args);
  insert into public.closure_days (workspace_id, day, reason)
  select c.workspace_id, d::date, v->>'reason' from jsonb_array_elements_text(v->'days') d
  on conflict (workspace_id, day) do nothing;
  return public.mcp_outcome('completed', jsonb_build_object(
    'days', (select coalesce(jsonb_agg(jsonb_build_object('day', d, 'reason', v->>'reason')), '[]'::jsonb)
               from jsonb_array_elements_text(v->'days') d)));
end;
$function$
