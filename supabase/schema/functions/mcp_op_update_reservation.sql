CREATE OR REPLACE FUNCTION public.mcp_op_update_reservation(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid;
  v_refusal jsonb;
  v_args jsonb;
begin
  select o.reservation_id, o.refusal into v, v_refusal from public.mcp_own_reservation(c, p_args) o;
  if v_refusal is not null then return v_refusal; end if;
  v_args := public.mcp_apply_period(c.workspace_id, p_args);
  perform public.update_reservation(v, public.mcp_time_arg(v_args, 'starts_at'), public.mcp_time_arg(v_args, 'ends_at'));
  return public.mcp_reservation_outcome('completed', v);
end;
$function$
