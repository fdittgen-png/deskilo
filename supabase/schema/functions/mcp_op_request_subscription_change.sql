-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_request_subscription_change(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_result jsonb;
begin
  if (select subscription_pct from public.members where id = v_member) = (p_args->>'pct')::integer then
    return public.mcp_member_outcome('completed', jsonb_build_object('unchanged', true), v_member);
  end if;
  v_result := public.request_subscription_change(v_member, (p_args->>'pct')::integer);
  return public.mcp_member_outcome(public.mcp_request_outcome(v_result),
    jsonb_strip_nulls(jsonb_build_object('event_id', v_result->'event_id')), v_member);
end;
$function$
