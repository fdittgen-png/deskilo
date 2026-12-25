-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_pick_parts(p_workspace_id uuid, p_item services, p_variant uuid, p_from uuid, p_unit text, p_quantity numeric, p_picks jsonb, p_line_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_by_piece boolean := public.goods_delivery_by_piece(p_workspace_id, p_item);
  v_needed numeric;
  v_named numeric := 0;
  v_lots uuid[] := '{}';
  v_quantities numeric[] := '{}';
  v_pieces uuid[] := '{}';
  v_no int := 0;
  v_reason text;
  v_place text;
  v_lot_id uuid;
  v_piece_id uuid;
  e jsonb;
  t public.stock_tags;
  l public.stock_lots;
  u public.stock_tagged_units;
begin
  if coalesce(p_item.tracking, 'none') = 'none' then
    v_reason := 'untracked';
    v_no := 1;
  elsif jsonb_typeof(p_picks) <> 'array' then
    v_reason := 'malformed';
    v_no := 1;
  else
    for e in select value from jsonb_array_elements(p_picks) loop
      v_no := v_no + 1;
      v_lot_id := null; v_piece_id := null; t := null; l := null; u := null;
      if jsonb_typeof(e) <> 'object'
         or (e ? 'lot_id')::int + (e ? 'piece_id')::int + (e ? 'tag')::int <> 1
         or exists (select 1 from jsonb_object_keys(e) k where k not in ('lot_id', 'piece_id', 'tag', 'quantity'))
         or coalesce(e ->> 'lot_id', e ->> 'piece_id', p_line_id::text) !~ c_uuid
         or (e ? 'quantity' and coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$') then
        v_reason := 'malformed';
        exit;
      end if;
      if e ? 'tag' then
        -- the tag in force under this code, else the last one that was
        select g.* into t from public.stock_tags g
         where g.workspace_id = p_workspace_id and g.code = public.stock_tag_normalize(e ->> 'tag')
           and public.feature_effective(p_workspace_id, 'stockTags')
         order by (g.state = 'active') desc, g.retired_at desc nulls last limit 1;
        v_reason := case when t.id is null then 'unknown' when t.state <> 'active' then 'retired'
                         when t.owner_kind not in ('lot', 'piece') then 'not_a_piece' end;
        exit when v_reason is not null;
        v_lot_id := t.lot_id;
        v_piece_id := t.piece_id;
      else
        v_lot_id := (e ->> 'lot_id')::uuid;
        v_piece_id := (e ->> 'piece_id')::uuid;
      end if;
      if v_piece_id is not null then
        select * into u from public.stock_tagged_units x where x.id = v_piece_id and x.workspace_id = p_workspace_id;
        select sl.code into v_place from public.stock_locations sl where sl.id = u.location_id and u.state = 'in_stock';
        v_reason := case when u.id is null then 'unknown'
                         when u.item_id <> p_item.id or u.variant_id is distinct from p_variant then 'other_item'
                         -- a piece only leaves an item that is kept piece by piece; else its lot is named
                         when not v_by_piece then 'no_pieces'
                         when u.state = 'retired' then 'retired'
                         when u.state <> 'in_stock' then 'gone'
                         when u.location_id <> p_from then 'elsewhere'
                         when u.id = any (v_pieces) then 'twice'
                         when public.stock_lot_expired(u.lot_id, public.workspace_today(p_workspace_id)) then 'expired'
                         when coalesce((e ->> 'quantity')::numeric, 1) <> 1 then 'malformed' end;
        exit when v_reason is not null;
        v_lot_id := u.lot_id;
        v_pieces := v_pieces || u.id;
        v_named := v_named + 1;
      else
        select * into l from public.stock_lots x where x.id = v_lot_id and x.workspace_id = p_workspace_id;
        v_reason := case when l.id is null then 'unknown'
                         when l.item_id <> p_item.id or l.variant_id is distinct from p_variant then 'other_item'
                         when v_by_piece then 'needs_piece'
                         when l.id = any (v_lots) then 'twice'
                         when coalesce((e ->> 'quantity')::numeric, 0) <= 0 then 'malformed'
                         when public.stock_lot_expired(l.id, public.workspace_today(p_workspace_id)) then 'expired' end;
        exit when v_reason is not null;
        v_lots := v_lots || l.id;
        v_quantities := v_quantities || (e ->> 'quantity')::numeric;
        v_named := v_named + (e ->> 'quantity')::numeric;
      end if;
    end loop;
  end if;
  if v_reason is not null then
    perform public.refuse('DKJ10', jsonb_strip_nulls(jsonb_build_object('line_id', p_line_id, 'pick', v_no, 'reason', v_reason,
      'place', case when v_reason = 'elsewhere' then v_place end)), 'this pick cannot leave on this line');
  end if;
  v_needed := case when v_by_piece then public.stock_to_inventory(p_item.id, p_unit, p_quantity) else p_quantity end;
  if v_named <> v_needed then
    perform public.refuse('DKJ11', jsonb_build_object('line_id', p_line_id, 'named', trim_scale(v_named)::text,
      'needed', trim_scale(v_needed)::text), 'the picks name another quantity than the line delivers');
  end if;
  if v_by_piece then
    return (select jsonb_agg(jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text, 'unit', p_item.inventory_unit,
                                                'units', g.units) order by g.lot_id)
              from (select x.lot_id, count(*) n, jsonb_agg(jsonb_build_object('piece_id', x.id) order by x.id) units
                      from public.stock_tagged_units x where x.id = any (v_pieces) group by x.lot_id) g);
  end if;
  return (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('lot_id', x.lot, 'quantity', trim_scale(x.quantity)::text,
                                                                'unit', p_unit)) order by x.lot)
            from unnest(v_lots, v_quantities) x (lot, quantity));
end
$function$
