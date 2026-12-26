-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_stock_item_v1(p_workspace_id uuid, p_request_id uuid, p_item jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_allowed constant text[] := array['name', 'price_cents', 'vat_rate_id', 'inventory_unit', 'barcode', 'home_location_id',
                                     'sellable', 'purchasable'];
  v_key text;
  v_name text;
  v_unit text;
  v_barcode text;
  v_home uuid;
  v_digest text;
  v_done jsonb;
  v_item uuid;
  v_saved jsonb;
  v_sold boolean;
  v_bought boolean;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', null, 'not allowed to create an item');
  perform public.command_actor(p_workspace_id, 'manageStock', null, 'not allowed to create an item');
  if p_request_id is null or coalesce(jsonb_typeof(p_item), '') <> 'object' then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  for v_key in select jsonb_object_keys(p_item) loop
    if not (v_key = any (v_allowed)) then
      perform public.stock_config_refuse(v_key, 'malformed');
    end if;
  end loop;
  v_name := btrim(coalesce(p_item ->> 'name', ''));
  v_unit := nullif(btrim(coalesce(p_item ->> 'inventory_unit', '')), '');
  if v_unit is null then
    perform public.stock_config_refuse('inventory_unit', 'unit_unknown');
  end if;
  v_barcode := nullif(btrim(coalesce(p_item ->> 'barcode', '')), '');
  v_home := public.stock_config_uuid(p_item, 'home_location_id', 'home_location_id');
  v_sold := public.stock_config_bool(p_item, 'sellable', 'sellable', true);
  v_bought := public.stock_config_bool(p_item, 'purchasable', 'purchasable', true);
  -- nothing typed is a question, a typed 0 is a price: only what is sold has one
  if v_sold and nullif(btrim(coalesce(p_item ->> 'price_cents', '')), '') is null then
    perform public.refuse('DKG33', '{"field": "price_cents", "reason": "price_missing"}'::jsonb,
      'an item that is sold needs a price, and 0 when it is free of charge');
  end if;

  v_digest := md5('stock_item_create|' || p_item::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_item_create', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;

  -- 1. the service, by the command that owns it
  v_item := (public.create_service_v1(
    p_workspace_id,
    md5(p_request_id::text || ':service')::uuid,
    jsonb_strip_nulls(jsonb_build_object(
      'name', v_name,
      'price_cents', case when v_sold then (p_item ->> 'price_cents')::int else 0 end,
      'vat_rate_id', nullif(p_item ->> 'vat_rate_id', '')))
  ) ->> 'id')::uuid;

  -- 2. its stock settings: kept in stock, bought and sold as said, in its unit, with its barcode
  v_saved := public.save_stock_item_v1(
    p_workspace_id,
    v_item,
    (select s.stock_revision from public.services s where s.id = v_item),
    md5(p_request_id::text || ':settings')::uuid,
    jsonb_build_object(
      'stockable', true, 'purchasable', v_bought, 'sellable', v_sold,
      'inventory_unit', v_unit, 'tracking', 'none', 'shelf_life_days', null,
      'units', '[]'::jsonb,
      'codes', case when v_barcode is null then '[]'::jsonb
                    else jsonb_build_array(jsonb_build_object('code', v_barcode, 'kind', 'own')) end));

  -- 3. its home place, when one is chosen
  if v_home is not null then
    perform public.set_stock_home_v1(p_workspace_id, v_item, null, v_home, md5(p_request_id::text || ':home')::uuid);
  end if;

  return public.request_finish(p_workspace_id, p_request_id, 'stock_item_create', v_digest,
    jsonb_build_object('item_id', v_item, 'revision', (v_saved ->> 'revision')::int, 'replayed', false));
end;
$function$
