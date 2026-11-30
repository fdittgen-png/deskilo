-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.put_away_receipt_v1(p_workspace_id uuid, p_receipt_id uuid, p_request_id uuid, p_allocations jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_out jsonb;
begin
  v_me := public.stock_receiving_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_allocations::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'receipt_put_away', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  v_out := public.stock_put_away_apply(p_workspace_id, v_me, p_request_id, p_receipt_id, p_allocations);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'receipt_put_away', v_digest,
    jsonb_build_object('receipt_id', p_receipt_id, 'allocations', v_out, 'replayed', false));
end;
$function$
