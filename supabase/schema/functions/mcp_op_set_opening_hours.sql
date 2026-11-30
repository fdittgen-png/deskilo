-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_set_opening_hours(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id',
    'open_weekdays', 'work_start_minutes', 'half_boundary_minutes', 'work_end_minutes']);
  v jsonb;
  ch jsonb;
begin
  if v_refusal is not null then return v_refusal; end if;
  v := public.setup_hours_plan(c.workspace_id, p_args);
  for ch in select e from jsonb_array_elements(v->'changes') e loop
    perform public.set_booking_rule(c.workspace_id, ch->>'field', ch->'to');
  end loop;
  return public.mcp_outcome('completed', jsonb_build_object('changes', v->'changes'));
end;
$function$
