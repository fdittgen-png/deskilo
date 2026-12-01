-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_request_reservation_deletion(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid;
  v_refusal jsonb;
  v_event uuid;
begin
  select o.reservation_id, o.refusal into v, v_refusal from public.mcp_own_reservation(c, p_args) o;
  if v_refusal is not null then return v_refusal; end if;
  v_event := public.request_reservation_deletion(v, left(coalesce(p_args->>'reason', ''), 500));
  return public.mcp_reservation_outcome(
    case when (select status from public.events where id = v_event) = 'pending' then 'pending_validation'
         else 'completed' end,
    v, jsonb_build_object('event_id', v_event));
end;
$function$
