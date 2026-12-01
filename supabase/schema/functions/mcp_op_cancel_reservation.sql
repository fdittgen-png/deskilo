-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_cancel_reservation(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid;
  v_refusal jsonb;
begin
  select o.reservation_id, o.refusal into v, v_refusal from public.mcp_own_reservation(c, p_args) o;
  if v_refusal is not null then return v_refusal; end if;
  perform public.cancel_reservation(v);
  return public.mcp_reservation_outcome('completed', v);
end;
$function$
