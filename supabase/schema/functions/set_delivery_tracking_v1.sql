-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_delivery_tracking_v1(p_workspace_id uuid, p_delivery_id uuid, p_carrier_name text, p_tracking_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_carrier text := nullif(btrim(coalesce(p_carrier_name, '')), '');
  v_code text := nullif(btrim(coalesce(p_tracking_code, '')), '');
  v_row public.goods_deliveries;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  if char_length(v_carrier) > 80 or v_carrier ~ '[[:cntrl:]]' then
    raise exception 'the carrier is a name of up to 80 characters' using errcode = 'DKJ08', detail = 'carrier_name';
  end if;
  if char_length(v_code) > 64 or v_code ~ '[[:cntrl:]]' then
    raise exception 'the tracking code has up to 64 characters' using errcode = 'DKJ08', detail = 'tracking_code';
  end if;
  perform public.interworkspace_hold_source(d.workspace_id, d.source_kind, d.source_id) from public.goods_deliveries d where d.id = p_delivery_id and d.workspace_id = p_workspace_id;
  select * into v_row from public.goods_deliveries d
   where d.id = p_delivery_id and d.workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown delivery' using errcode = 'DKJ09';
  end if;
  if v_row.carrier_name is distinct from v_carrier or v_row.tracking_code is distinct from v_code then
    update public.goods_deliveries
       set carrier_name = v_carrier, tracking_code = v_code, tracked_at = public.business_now(p_workspace_id), tracked_by_member_id = v_actor.id
     where id = v_row.id;
  end if;
  perform public.interworkspace_tell_source(p_workspace_id, v_row.source_kind, v_row.source_id);
  return jsonb_build_object('delivery_id', v_row.id, 'carrier_name', v_carrier, 'tracking_code', v_code);
end;
$function$
