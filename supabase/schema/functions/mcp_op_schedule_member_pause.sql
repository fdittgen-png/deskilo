-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_schedule_member_pause(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_result jsonb;
begin
  if not public.has_permission(c.workspace_id, 'manageMembers') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  if not exists (select 1 from public.members m where m.id = v_member and m.workspace_id = c.workspace_id) then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  begin
    v_result := public.schedule_member_pause(v_member, (p_args->>'from')::date, (p_args->>'to')::date, c.request_id);
  exception when sqlstate '22023' or sqlstate '55000' or sqlstate 'DKN01' then
    return public.mcp_outcome('conflict', jsonb_build_object('reason', left(sqlerrm, 200)), 'refused');
  end;
  return public.mcp_member_outcome(public.mcp_request_outcome(jsonb_build_object('pending', v_result->>'state' = 'pending')),
    jsonb_strip_nulls(jsonb_build_object('change_id', v_result->'change_id', 'state', v_result->'state',
      'event_id', v_result->'event_id', 'replayed', v_result->'replayed', 'due', v_result->'due',
      'first_free', v_result->'first_free',
      'bookings_in_free_months', v_result->'bookings_in_free_months')), v_member);
end;
$function$
