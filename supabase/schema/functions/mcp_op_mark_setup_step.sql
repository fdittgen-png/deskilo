-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_mark_setup_step(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id', 'step']);
  v_step text := p_args->>'step';
  v_manual boolean;
begin
  if v_refusal is not null then return v_refusal; end if;
  if public.setup_step_holds_secret(v_step) then
    return public.mcp_outcome('denied', null, 'secret_in_app_only');
  end if;
  v_manual := (public.setup_step_markable(c.workspace_id, v_step)->>'manual')::boolean;
  perform public.setup_step_acknowledge(c.workspace_id, v_step);
  return public.mcp_outcome('completed', jsonb_build_object('step', v_step,
    'state', (select e->>'state' from jsonb_array_elements(public.workspace_setup_status(c.workspace_id)->'steps') e
               where e->>'step' = v_step limit 1),
    'marked', case when v_manual then 'done' else 'set_aside' end));
end;
$function$
