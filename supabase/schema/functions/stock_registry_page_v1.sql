-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_registry_page_v1(p_workspace_id uuid, p_location_id uuid DEFAULT NULL::uuid, p_no_home boolean DEFAULT false, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zero constant uuid := '00000000-0000-0000-0000-000000000000';
  v_name text; v_item uuid; v_var uuid;
  v_cost boolean;
  v_rows jsonb; v_n int; v_last jsonb;
begin
  perform public.stock_page_reader(p_workspace_id, p_limit);
  v_cost := public.stock_sees_cost(p_workspace_id);
  if p_location_id is not null and not exists (
       select 1 from public.stock_locations l where l.id = p_location_id and l.workspace_id = p_workspace_id) then
    raise exception 'not a place of this business' using errcode = 'DKG05';
  end if;
  if p_after is not null then
    begin
      if p_after->>'version' is distinct from '1' then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
      v_name := p_after->>'name';
      v_item := (p_after->>'item_id')::uuid;
      v_var := coalesce((p_after->>'variant_id')::uuid, v_zero);
      if v_name is null or v_item is null then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
    exception when others then
      raise exception 'invalid cursor' using errcode = 'DKG09';
    end;
  end if;
  with base as (
    select s.id as item_id, v.id as variant_id, s.name as item_name, s.inventory_unit as unit,
           coalesce(v.price_cents, s.price_cents) as price_cents,
           coalesce(v.home_location_id, s.home_location_id) as home_id
      from public.services s
      left join public.item_variants v on v.item_id = s.id and v.active
     where s.workspace_id = p_workspace_id and s.stockable
  ), page as (
    select b.*, h.address_path as home_path, h.code as home_code,
           (select c.code from public.item_codes c
             where c.item_id = b.item_id and (c.variant_id = b.variant_id or c.variant_id is null)
             order by (c.variant_id is null), (c.kind <> 'gtin'), c.created_datetime limit 1) as barcode,
           (select (l.total_cost_minor::numeric / l.quantity_received)::text from public.stock_lots l
             where v_cost and l.item_id = b.item_id and l.variant_id is not distinct from b.variant_id
               and l.cost_state = 'known' and l.quantity_received > 0
             order by l.created_datetime desc limit 1) as cost,
           (select coalesce(sum(bal.quantity), 0)::text from public.stock_balances bal
              join public.stock_locations bl on bl.id = bal.location_id
              join public.stock_location_kinds bk on bk.key = bl.kind
             where bal.item_id = b.item_id and bal.variant_id is not distinct from b.variant_id
               and not bk.virtual) as on_hand
      from base b
      left join public.stock_locations h on h.id = b.home_id
     where (not p_no_home or b.home_id is null)
       and (p_location_id is null or b.home_id in (select t.id from public.stock_place_tree(p_workspace_id, p_location_id) t))
       and (p_after is null or (b.item_name, b.item_id, coalesce(b.variant_id, v_zero)) > (v_name, v_item, v_var))
     order by b.item_name, b.item_id, coalesce(b.variant_id, v_zero)
     limit p_limit + 1)
  select count(*), coalesce(jsonb_agg(jsonb_build_object(
           'item_id', item_id, 'item_name', item_name,
           'variant_id', variant_id, 'variant_label', public.stock_variant_label(variant_id),
           'barcode', barcode, 'unit', unit, 'price_cents', price_cents,
           'cost', cost, 'cost_visible', v_cost,
           'home_location_id', home_id, 'home_code', home_code, 'home_address_path', home_path,
           'on_hand', on_hand)
           order by item_name, item_id, coalesce(variant_id, v_zero)), '[]'::jsonb)
    into v_n, v_rows from page;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;                     -- drop the look-ahead row
    v_last := v_rows -> (p_limit - 1);
    return jsonb_build_object('rows', v_rows, 'complete', false, 'next', jsonb_build_object(
      'version', 1, 'name', v_last -> 'item_name', 'item_id', v_last -> 'item_id',
      'variant_id', v_last -> 'variant_id'));
  end if;
  return jsonb_build_object('rows', v_rows, 'complete', true, 'next', null);
end;
$function$
