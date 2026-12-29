-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.add_counterpart_item_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_line_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.interworkspace_orders;
  v_supplier uuid;
  v_line jsonb;
  v_no int;
  v_code text;
  v_unit text;
  v_known boolean;
  v_text text;
  v_item uuid;
  v_made jsonb;
  v_order public.purchase_orders;
  v_said text := 'none';
  v_line_id uuid;
begin
  if auth.uid() is null then raise exception 'items are added by whoever purchases' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then raise exception 'items are added in the app by whoever purchases' using errcode = 'DKN01'; end if;
  v_row := (public.interworkspace_received(p_workspace_id, p_id)).found_order;
  if v_row.origin = 'purchase_order' then raise exception 'unknown proposal' using errcode = 'DKQ01'; end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if v_row.version is distinct from p_version then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if v_row.state = 'refused' then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  select l.e, l.i into v_line, v_no from jsonb_array_elements(v_row.payload -> 'lines') with ordinality l(e, i) where l.e ->> 'id' = p_line_id::text;
  if v_line is null then raise exception 'unknown line' using errcode = 'DKQ01'; end if;
  select l.supplier_id into v_supplier from public.party_links l where l.id = v_row.party_link_id;
  v_code := nullif(btrim(v_line ->> 'article_code'), '');
  v_unit := nullif(btrim(v_line #>> '{unit,code}'), '');
  v_known := public.unit_is_pickable(p_workspace_id, v_unit);
  v_text := public.interworkspace_line_text(v_line, v_known);

  select f.item_id into v_item from public.interworkspace_line_item(p_workspace_id, v_supplier, v_row.items, v_line) f;
  if v_item is null then
    if (v_line ->> 'service')::boolean then raise exception 'a service needs no item' using errcode = 'DKQ21', detail = 'service'; end if;
    v_made := public.create_stock_item_v1(p_workspace_id, md5(p_request_id::text || ':item')::uuid,
      jsonb_build_object('name', v_text, 'inventory_unit', case when v_known and v_unit is not null then v_unit else 'piece' end, 'sellable', false));
    v_item := (v_made ->> 'item_id')::uuid;
    if v_code is not null then
      perform public.save_supplier_item_mapping_v1(p_workspace_id, null, null, md5(p_request_id::text || ':article')::uuid,
        jsonb_build_object('supplier_id', v_supplier, 'item_id', v_item, 'article_ref', v_code, 'net_price_cents', v_line -> 'unit_price_cents',
          'price_currency', v_row.payload -> 'currency'));
    end if;
    update public.interworkspace_orders o set items = o.items || jsonb_build_object(p_line_id::text,
      jsonb_build_object('item_id', v_item, 'names', public.interworkspace_line_names(v_line))) where o.id = v_row.id;
  end if;

  if v_row.purchase_order_id is not null then
    select * into v_order from public.purchase_orders o where o.id = v_row.purchase_order_id for update;
    v_said := case when v_order.state <> 'draft' then 'as_sent'
                   when exists (select 1 from public.purchase_order_lines l where l.order_id = v_order.id and l.service_id = v_item) then 'named'
                   else 'changed' end;
    if v_said = 'changed' then
      -- the line as it was made and not written anew since, at its own place first
      select l.id into v_line_id from public.purchase_order_lines l
       where l.order_id = v_order.id and l.service_id is null and l.description = left(v_text, 500)
         and public.unit_is_convertible(p_workspace_id, v_item, l.unit) order by (l.line_no = v_no) desc, l.line_no limit 1;
      if v_line_id is not null then
        perform public.purchase_order_no_send_in_flight(v_order.id);
        update public.purchase_order_lines set service_id = v_item, variant_id = (select x.id
          from public.interworkspace_line_item(p_workspace_id, v_supplier, v_row.items, v_line) f
          join public.item_variants x on x.id = f.variant_id and x.item_id = v_item and x.active) where id = v_line_id;
        -- a form that is open on the draft hears that it changed, rather than saving its line without the item
        update public.purchase_orders set revision = revision + 1 where id = v_order.id;
        v_said := 'named';
      end if;
    end if;
  end if;
  return jsonb_build_object('id', v_row.id, 'version', v_row.version, 'item_id', v_item, 'created', v_made is not null,
    'order_line', v_said, 'next_order', case when v_code is null then 'unmapped' else 'mapped' end);
end;
$function$
