-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_create_reservation(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_args jsonb := public.mcp_apply_period(c.workspace_id, p_args);
  v_id uuid;
begin
  v_id := public.create_reservation_once(c.request_id, c.workspace_id,
    public.mcp_uuid_arg(v_args, 'seat_id', false), public.mcp_uuid_arg(v_args, 'desk_id', false),
    public.mcp_uuid_arg(v_args, 'office_id', false), public.mcp_uuid_arg(v_args, 'level_id', false),
    public.mcp_time_arg(v_args, 'starts_at'), public.mcp_time_arg(v_args, 'ends_at'),
    coalesce((v_args->>'check_in')::boolean, false));
  perform public.mcp_record_reservation_origin(v_id, c.workspace_id, c.member_id, c.client_id, c.request_id);
  return public.mcp_reservation_outcome('completed', v_id, jsonb_build_object('reservation_id', v_id));
end;
$function$
