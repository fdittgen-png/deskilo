-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_replenishment_draft_v1(p_workspace_id uuid, p_request_id uuid, p_supplier_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  e jsonb;
  i int := 0;
  v_item uuid;
  v_variant uuid;
  v_m public.supplier_item_mappings;
  v_name text;
  v_unit text;
  v_lines jsonb := '[]'::jsonb;
  v_order jsonb;
begin
  perform public.purchase_order_actor(p_workspace_id);
  if not (public.feature_effective(p_workspace_id, 'stockManagement')
          and public.feature_effective(p_workspace_id, 'stockReorder')) then
    raise exception 'reorder points are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or coalesce(jsonb_typeof(p_lines), '') <> 'array'
     or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.stock_config_refuse('lines', 'malformed');
  end if;
  v_digest := md5(coalesce(p_supplier_id::text, '') || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'replenishment_draft', v_digest);
  if v_done is not null then return v_done; end if;
  for e in select value from jsonb_array_elements(p_lines) loop
    i := i + 1;
    v_item := public.stock_config_uuid(e, 'item_id', format('lines[%s].item_id', i - 1));
    v_variant := public.stock_config_uuid(e, 'variant_id', format('lines[%s].variant_id', i - 1));
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      perform public.stock_config_refuse(format('lines[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    select mm.* into v_m from public.supplier_item_mappings mm
     where mm.workspace_id = p_workspace_id and mm.supplier_id = p_supplier_id and mm.item_id = v_item
       and mm.preferred and mm.active and (mm.variant_id is null or mm.variant_id is not distinct from v_variant)
     order by (mm.variant_id is not null) desc limit 1;
    if v_m.id is null then
      perform public.stock_config_refuse(format('lines[%s]', i - 1), 'mapping_unknown');
    end if;
    select s.name, s.inventory_unit into v_name, v_unit from public.services s where s.id = v_item;
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'service_id', v_item, 'description', v_m.article_ref || ' ' || v_name, 'quantity', e ->> 'quantity',
      'unit', coalesce(public.supplier_mapping_unit(p_workspace_id, v_item, v_m.purchase_unit), v_unit), 'unit_price_cents', 0));
  end loop;
  v_order := public.save_purchase_order_v1(p_workspace_id, md5(p_request_id::text || 'replenishment')::uuid, null,
    jsonb_build_object('supplier_id', p_supplier_id, 'lines', v_lines));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'replenishment_draft', v_digest, v_order);
end;
$function$
