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
  v_mapping uuid;
  v_m public.supplier_item_mappings;
  v_name text;
  v_unit text;
  v_lines jsonb := '[]'::jsonb;
  v_order jsonb;
  v_currency text;
  v_same boolean;
  v_quantity numeric;
  v_lead int;
  v_without int := 0;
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
  -- the order is saved in the business's currency, so only an article priced in it has a price to give
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  for e in select value from jsonb_array_elements(p_lines) loop
    i := i + 1;
    v_item := public.stock_config_uuid(e, 'item_id', format('lines[%s].item_id', i - 1));
    v_variant := public.stock_config_uuid(e, 'variant_id', format('lines[%s].variant_id', i - 1));
    v_mapping := public.stock_config_uuid(e, 'mapping_id', format('lines[%s].mapping_id', i - 1));
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      perform public.stock_config_refuse(format('lines[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    -- the article that was chosen, or the preferred one when none is named
    select mm.* into v_m from public.supplier_item_mappings mm
     where mm.workspace_id = p_workspace_id and mm.supplier_id = p_supplier_id and mm.item_id = v_item and mm.active
       and case when v_mapping is null
                then mm.preferred and (mm.variant_id is null or mm.variant_id is not distinct from v_variant)
                else mm.id = v_mapping and (mm.variant_id is null or v_variant is null or mm.variant_id = v_variant) end
     order by (mm.variant_id is not null) desc limit 1;
    if v_m.id is null then
      perform public.stock_config_refuse(format('lines[%s]', i - 1), 'mapping_unknown');
    end if;
    select s.name, s.inventory_unit into v_name, v_unit from public.services s where s.id = v_item;
    -- at least the article's minimum, then up to its next whole multiple
    v_quantity := greatest((e ->> 'quantity')::numeric, coalesce(v_m.min_order_quantity, 0));
    if v_m.order_multiple is not null then
      v_quantity := ceil(v_quantity / v_m.order_multiple) * v_m.order_multiple;
    end if;
    -- a price in another currency is never read as an amount of this one: the line stays at 0 and is counted
    v_same := v_m.net_price_cents is not null and upper(v_m.price_currency) = v_currency;
    if not v_same then
      v_without := v_without + 1;
    end if;
    v_lead := greatest(v_lead, v_m.lead_days);
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'service_id', v_item,
      'variant_id', (select x.id from public.item_variants x where x.id = coalesce(v_variant, v_m.variant_id) and x.item_id = v_item and x.active),
      'description', coalesce(nullif(btrim(v_m.purchase_description), ''), v_m.article_ref || ' ' || v_name),
      'quantity', v_quantity::text,
      'unit', coalesce(public.supplier_mapping_unit(p_workspace_id, v_item, v_m.purchase_unit), v_unit),
      'unit_price_cents', case when v_same then v_m.net_price_cents else 0 end));
  end loop;
  -- the longest lead time of the articles decides the day; with none, the supplier's own
  if v_lead is null and public.feature_effective(p_workspace_id, 'supplierContacts') then
    select s.order_lead_days into v_lead from public.suppliers s where s.id = p_supplier_id and s.workspace_id = p_workspace_id;
  end if;
  v_order := public.save_purchase_order_v1(p_workspace_id, md5(p_request_id::text || 'replenishment')::uuid, null,
    jsonb_build_object('supplier_id', p_supplier_id, 'lines', v_lines,
      'expected_on', public.workspace_today(p_workspace_id) + v_lead)) || jsonb_build_object('without_price', v_without);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'replenishment_draft', v_digest, v_order);
end;
$function$
