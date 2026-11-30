-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_request_invoice_issue(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb := public.request_invoice_issue(c.workspace_id, public.mcp_uuid_arg(p_args, 'member_id'),
    p_args->>'period', coalesce(p_args->>'kind', 'full'));
begin
  return public.mcp_invoice_outcome(v_result,
    jsonb_strip_nulls(jsonb_build_object('event_id', v_result->'event_id', 'invoice_id', v_result->'invoice_id')),
    null, true);
end;
$function$
