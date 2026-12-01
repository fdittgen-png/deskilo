-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_command_outcome_v1(p_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.purchase_requests;
begin
  perform public.stock_ops_actor(p_workspace_id);
  -- only the stock commands of this family, and only the caller's own request
  select * into v from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id
     and operation in ('stock_transfer', 'stock_transfer_load', 'stock_transfer_receive', 'stock_consumption', 'stock_loss')
     and created_by_user = auth.uid();
  if v.id is null then return null; end if;
  -- the feature and right the command itself asks for
  if v.operation in ('stock_consumption', 'stock_loss') and not public.feature_effective(p_workspace_id, 'stockTakeOut') then
    raise exception 'taking goods out is off in this business' using errcode = 'DKG01';
  end if;
  return jsonb_build_object('operation', v.operation, 'result', v.result);
end;
$function$
