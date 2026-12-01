-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_respond_to_validation(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event uuid := public.mcp_uuid_arg(p_args, 'event_id');
  v_status text;
begin
  perform public.respond_to_event(v_event, (p_args->>'accept')::boolean);
  v_status := (select status from public.events where id = v_event);
  return public.mcp_outcome(case when v_status = 'pending' then 'pending_validation' else 'completed' end,
    jsonb_build_object('event_id', v_event, 'event_status', v_status,
      'decision_recorded', exists (select 1 from public.event_decisions d
                                    where d.event_id = v_event and d.member_id = c.member_id),
      'effect_applied', v_status in ('applied', 'confirmed')));
end;
$function$
