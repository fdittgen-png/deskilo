-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_receipt_and_put_away_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_received_on date, p_lines jsonb, p_note text, p_request_id uuid, p_allocations jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_receipt jsonb;
  v_out jsonb;
begin
  v_me := public.stock_receiving_actor(p_workspace_id);
  if p_request_id is null then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5(p_order_id::text || '|' || coalesce(p_revision, 0)::text || '|' || coalesce(p_received_on::text, '')
                  || '|' || coalesce(p_lines::text, '') || '|' || coalesce(p_note, '') || '|' || coalesce(p_allocations::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'receipt_and_put_away', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  v_receipt := public.record_purchase_order_receipt_v1(p_workspace_id, p_order_id, p_revision, p_received_on,
    p_lines, p_note, md5(p_request_id::text || ':receipt')::uuid);
  v_out := public.stock_put_away_apply(p_workspace_id, v_me, p_request_id,
    (v_receipt ->> 'receipt_id')::uuid, p_allocations);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'receipt_and_put_away', v_digest,
    jsonb_build_object('receipt_id', v_receipt ->> 'receipt_id', 'order', v_receipt - 'receipt_id',
                       'allocations', v_out, 'replayed', false));
end;
$function$
