-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_request_refund(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  begin
    v_result := public.request_refund(public.mcp_uuid_arg(p_args, 'invoice_id'), left(coalesce(p_args->>'note', ''), 500),
      p_request_id => c.request_id);
  -- a closed period, or an id that already holds another request
  exception when sqlstate 'DKB08' or sqlstate 'DKG30' then
    raise exception '%', sqlerrm using errcode = 'DK409';
  end;
  return public.mcp_invoice_outcome(v_result, jsonb_strip_nulls(jsonb_build_object('event_id', v_result->'event_id')),
    public.mcp_uuid_arg(p_args, 'invoice_id', false), false);
end;
$function$
